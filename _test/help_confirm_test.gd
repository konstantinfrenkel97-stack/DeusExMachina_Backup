extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## П.15: общие окна HelpWindow и ConfirmDialog на настоящих экранах, настоящей мышью.
## Кампания: «?» → список тем → тема (виден текст) → ПКМ → снова список → «Убрать подсказки» →
## «Отмена» (подсказки остались) → ещё раз → «Да, отключить» (подсказки выключены).
## Бой: меню ⚙ «Помощь» → тема → «Назад» → «Назад» (окно закрыто); «Сдаться» → «Отмена»
## (бой идёт). Настройка подсказок игрока в конце возвращается как была.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var _hints_were := true
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hints_were = GameSettings.tutorial_hints_enabled
	_run.call_deferred()
func _run():
	GameSettings.tutorial_hints_enabled = true
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres"]: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true; CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true; CampaignState.ask_a_god_hint_shown = true
	CampaignState.opened_locations.append("swamp")
	CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _frames(50)
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	var cs = get_tree().current_scene
	# обучающие подсказки экрана (если всплыли) закрываем их же кнопкой
	for k in 6:
		var ok_b := _btn(get_tree().root, "Понятно")
		if ok_b == null: break
		await _click(ok_b.get_global_rect().get_center()); await _frames(6)
	# «Артефакты» в нижней панели (раньше уезжала за правый край): видна и нажимается
	var art: Button = cs.find_child("ArtifactsButton", true, false)
	var vp: Rect2 = get_viewport().get_visible_rect()
	if art == null or not vp.encloses(art.get_global_rect()): _f("«Артефакты» не на экране (%s)" % [art.get_global_rect() if art else null])
	else:
		get_viewport().warp_mouse(art.get_global_rect().get_center())
		var mvx := InputEventMouseMotion.new(); mvx.position = art.get_global_rect().get_center(); mvx.global_position = mvx.position
		Input.parse_input_event(mvx); await _frames(3)
		if get_viewport().gui_get_hovered_control() != art: _f("«Артефакты» закрыта другим элементом")
		await _click(art.get_global_rect().get_center()); await _frames(6)
		var shown := []
		for c in cs._content_grid.get_children():
			if not c.is_queued_for_deletion():
				for l in c.find_children("*", "Label", true, false): shown.append(l.text)
				if c is Label: shown.append(c.text)
		print("«Артефакты» %s → в сетке: %s" % [art.get_global_rect(), shown])
		if not shown.has("Сокровищница пуста"): _f("«Артефакты» не открыли сокровищницу")
		for k in 3:
			await _click(Vector2(640, 300), MOUSE_BUTTON_RIGHT); await _frames(4)
	# 16 слотов ростера целиком на экране
	var last_slot: Control = cs._roster_slots[cs._roster_slots.size() - 1]
	if not vp.encloses(last_slot.get_global_rect()): _f("последний слот ростера за краем экрана: %s" % last_slot.get_global_rect())
	# круглая «?» видна и нажимается мышью (раньше её закрывал ряд портретов богов)
	var hb_center: Vector2 = cs._help_button.get_global_rect().get_center()
	get_viewport().warp_mouse(hb_center)
	var mv0 := InputEventMouseMotion.new(); mv0.position = hb_center; mv0.global_position = hb_center
	Input.parse_input_event(mv0); await _frames(3)
	var under = get_viewport().gui_get_hovered_control()
	print("«?» %s, под курсором: %s" % [cs._help_button.get_global_rect(), under])
	if under != cs._help_button: _f("«?» закрыта другим элементом (%s)" % under)
	await _click(hb_center); await _frames(6)
	var w: HelpWindow = cs.help.overlay
	if w == null:
		print("DBG hovered=", get_viewport().gui_get_hovered_control(), " btn=", cs._help_button.get_global_rect(), " vis=", cs._help_button.is_visible_in_tree())
		_f("кампания: окно помощи не открылось"); return _end()
	print("CAMPAIGN help: тем=%d" % w._list.get_child_count())
	await _click(_btn(w, "Бой").get_global_rect().get_center()); await _frames(4)
	print("  тема: заголовок «%s», текст виден=%s" % [w._title.text, w._body.visible])
	if w._title.text != "Бой" or not w._body.visible or w._body.text == "": _f("тема не открылась")
	await _click(Vector2(640, 700), MOUSE_BUTTON_RIGHT); await _frames(4)
	if w.showing_topic or not is_instance_valid(w): _f("ПКМ не вернул к списку тем")
	await _click(_btn(w, "Убрать подсказки").get_global_rect().get_center()); await _frames(4)
	var dlg := _find(get_tree().root, ConfirmDialog) as ConfirmDialog
	if dlg == null: _f("нет окна подтверждения"); return _end()
	await _click(_btn(dlg, "Отмена").get_global_rect().get_center()); await _frames(4)
	print("  «Отмена» → подсказки включены=%s, окно закрыто=%s" % [GameSettings.tutorial_hints_enabled, not is_instance_valid(dlg)])
	if not GameSettings.tutorial_hints_enabled or is_instance_valid(dlg): _f("«Отмена» сработала неверно")
	await _click(_btn(w, "Убрать подсказки").get_global_rect().get_center()); await _frames(4)
	dlg = _find(get_tree().root, ConfirmDialog) as ConfirmDialog
	await _click(_btn(dlg, "Да, отключить").get_global_rect().get_center()); await _frames(4)
	print("  «Да, отключить» → подсказки включены=%s" % GameSettings.tutorial_hints_enabled)
	if GameSettings.tutorial_hints_enabled: _f("«Да, отключить» не выключило подсказки")
	GameSettings.set_tutorial_hints_enabled(_hints_were)
	await _click(_btn(w, "Назад").get_global_rect().get_center()); await _frames(4)
	if is_instance_valid(w) and w.is_inside_tree(): _f("«Назад» из списка не закрыл окно")
	# бой
	MissionState.clear_mission_run()
	CombatManager.battle.heroes = ["res://Gods/Thor/thor.tres", "", "", ""] as Array[String]
	CombatManager.battle.enemies = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", "", ""] as Array[String]
	CampaignState.battle_tutorial_intro_shown = true; CampaignState.battle_tutorial_targeting_shown = true
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t < 8000: await get_tree().process_frame
	await _frames(40)
	var bs = get_tree().current_scene
	var mb: MenuButton = bs.find_child("SettingsButton", true, false)
	mb.get_popup().id_pressed.emit(1)  # «Помощь»
	await _frames(6)
	var bw: HelpWindow = bs._help_overlay
	if bw == null: _f("бой: окно помощи не открылось")
	else:
		var first_topic: Button = bw._list.get_child(0)
		await _click(first_topic.get_global_rect().get_center()); await _frames(4)
		var ok1: bool = bw.showing_topic
		await _click(_btn(bw, "Назад").get_global_rect().get_center()); await _frames(4)
		var ok2: bool = is_instance_valid(bw) and not bw.showing_topic
		await _click(_btn(bw, "Назад").get_global_rect().get_center()); await _frames(4)
		print("BATTLE help: тема=%s, назад к списку=%s, закрыто=%s" % [ok1, ok2, not is_instance_valid(bw)])
		if not ok1 or not ok2 or is_instance_valid(bw): _f("бой: навигация помощи неверна")
	var running_before: bool = bs.state.battle_running
	var was := GameSettings.confirm_before_surrender
	GameSettings.confirm_before_surrender = true
	mb.get_popup().id_pressed.emit(2)  # «Сдаться»
	await _frames(6)
	var sd := _find(bs, ConfirmDialog) as ConfirmDialog
	if sd == null: _f("бой: нет подтверждения сдачи")
	else:
		var order := []
		for b in sd._buttons.get_children(): order.append(b.text)
		await _click(_btn(sd, "Отмена").get_global_rect().get_center()); await _frames(6)
		print("BATTLE surrender: кнопки %s, бой шёл=%s, после «Отмена» идёт=%s" % [order, running_before, bs.state.battle_running])
		if order[0] != "Сдаться" or bs.state.battle_running != running_before: _f("бой: сдача отменена неверно")
	GameSettings.confirm_before_surrender = was
	_end()
func _end():
	GameSettings.tutorial_hints_enabled = _hints_were
	print("HELP CONFIRM TEST FAILS=", fails)
	get_tree().quit(0)
func _btn(n: Node, text: String) -> Button:
	if n is Button and n.text == text and n.is_visible_in_tree(): return n
	for c in n.get_children():
		var r := _btn(c, text)
		if r: return r
	return null
func _find(n: Node, cls) -> Node:
	if is_instance_of(n, cls) and n.is_inside_tree(): return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r: return r
	return null
func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame
func _click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	get_viewport().warp_mouse(p)
	var mv := InputEventMouseMotion.new(); mv.position = p; mv.global_position = p
	Input.parse_input_event(mv)
	await _frames(3)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new(); ev.button_index = button; ev.pressed = pressed
		ev.position = p; ev.global_position = p
		Input.parse_input_event(ev)
		await _frames(2)
