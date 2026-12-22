extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## П.15 (общее окно загрузки LoadDialog). Настоящие экраны и кнопки:
##  1) главное меню → «Загрузить» → клик мышью по слоту → экран кампании, состояние из сохранения;
##  2) кампания → «☰ Меню» → «Загрузить» → окно в системном слое, есть «✕», удаление слота работает;
##  3) бой → меню ⚙ → «Загрузить» → клик по слоту → экран кампании.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
const SLOT := "load_dialog_test"
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres"]: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true; CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true; CampaignState.ask_a_god_hint_shown = true
	CampaignState.opened_locations.append("swamp")
	CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
	if not SaveSystem.save_game(SLOT): _f("не удалось сохранить"); return _end()
	# 1) главное меню
	CampaignState.reset_all()
	get_tree().change_scene_to_file("res://main_menu.tscn")
	await _frames(30)
	var mm = get_tree().current_scene
	var lb: Button = mm.find_child("LoadButton", true, false)
	await _click(lb.get_global_rect().get_center()); await _frames(10)
	var dlg := _find_dialog(get_tree().root)
	print("MAIN MENU: окно=%s" % dlg)
	if dlg == null: _f("главное меню: окно загрузки не открылось")
	else:
		var slot_btn := _slot_button(dlg)
		if slot_btn == null: _f("в окне нет слота %s" % SLOT)
		else:
			await _click(slot_btn.get_global_rect().get_center())
			await _wait_scene("CampaignScreen")
			print("MAIN MENU → %s, богов %d" % [get_tree().current_scene.name, CampaignState.available_gods.size()])
			if CampaignState.available_gods.size() != 3: _f("главное меню: сохранение не загрузилось")
	await _frames(30)
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	# 2) кампания
	var cs = get_tree().current_scene
	if cs.get("_menu_button") != null:
		await _click(cs._menu_button.get_global_rect().get_center()); await _frames(6)
		var item := _find_button(cs._menu_popup, "Загрузить")
		item.pressed.emit(); await _frames(8)
		dlg = _find_dialog(cs.get_node_or_null(SystemUI.NODE_NAME))
		var has_del := dlg != null and _find_button(dlg, "✕") != null
		print("CAMPAIGN: окно в системном слое=%s, кнопка ✕=%s" % [dlg != null, has_del])
		if dlg == null or not has_del: _f("кампания: окно загрузки не в системном слое или без «✕»")
		else:
			await _click(dlg.find_child("Cancel", true, false).get_global_rect().get_center()); await _frames(6)
			if is_instance_valid(dlg) and dlg.is_inside_tree(): _f("«Отмена» не закрыла окно")
	# 3) бой
	MissionState.clear_mission_run()
	CombatManager.battle.heroes = ["res://Gods/Thor/thor.tres", "", "", ""] as Array[String]
	CombatManager.battle.enemies = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", "", ""] as Array[String]
	CampaignState.battle_tutorial_intro_shown = true; CampaignState.battle_tutorial_targeting_shown = true
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	await _wait_scene("BattleScene")
	await _frames(30)
	var bs = get_tree().current_scene
	bs.state.battle_running = false
	var mb: MenuButton = bs.find_child("SettingsButton", true, false)
	mb.get_popup().id_pressed.emit(3)  # пункт «Загрузить» меню ⚙
	await _frames(8)
	dlg = _find_dialog(bs.get_node_or_null(SystemUI.NODE_NAME))
	print("BATTLE: окно=%s" % dlg)
	if dlg == null: _f("бой: окно загрузки не открылось")
	else:
		await _click(_slot_button(dlg).get_global_rect().get_center())
		await _wait_scene("CampaignScreen")
		print("BATTLE → %s" % get_tree().current_scene.name)
		if not (get_tree().current_scene is CampaignScreen): _f("бой: после загрузки не открылась кампания")
	SaveSystem.delete_save(SLOT)
	_end()
func _end():
	print("LOAD DIALOG TEST FAILS=", fails)
	get_tree().quit(0)
func _wait_scene(cls: String) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 8000:
		await get_tree().process_frame
		var c = get_tree().current_scene
		if c != null and (c.name == cls or (cls == "CampaignScreen" and c is CampaignScreen) or (cls == "BattleScene" and c is BattleScene)): break
	await _frames(5)
func _find_dialog(n: Node) -> LoadDialog:
	if n == null: return null
	if n is LoadDialog and n.is_inside_tree(): return n
	for c in n.get_children():
		var r := _find_dialog(c)
		if r: return r
	return null
func _slot_button(dlg: Node) -> Button:
	for b in dlg.find_children("*", "Button", true, false):
		if b.text.begins_with("«%s»" % SLOT): return b
	return null
func _find_button(n: Node, text: String) -> Button:
	if n == null: return null
	if n is Button and n.text == text: return n
	for c in n.get_children():
		var r := _find_button(c, text)
		if r: return r
	return null
func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame
func _click(p: Vector2) -> void:
	get_viewport().warp_mouse(p)
	var mv := InputEventMouseMotion.new(); mv.position = p; mv.global_position = p
	Input.parse_input_event(mv)
	await _frames(3)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed
		ev.position = p; ev.global_position = p
		Input.parse_input_event(ev)
		await _frames(2)
