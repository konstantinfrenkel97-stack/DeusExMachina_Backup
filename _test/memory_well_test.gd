extends Node
## Реальный путь: экран кампании → раздел «Колодец памяти» (тот же обработчик, что клик по
## комнате) → выбор бога кликом по строке списка → кнопка ритуала («Забыть боль» /
## «Вспомнить прошлое»). Проверяет порядок списка, штраф под шкалой забвения и сами эффекты.
## --tutorial: режим обучения забвению. Скриншоты: user://well_*.png
var fails := 0
var TUTORIAL := false
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	TUTORIAL = OS.get_cmdline_user_args().has("--tutorial")
	_run.call_deferred()
func _shot(n): if DisplayServer.get_name() != "headless": get_viewport().get_texture().get_image().save_png("user://well_%s.png" % n)
func _find(n: Node, name: String) -> Node: return n.find_child(name, true, false)
func _click(c: Control):
	var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
	c.gui_input.emit(ev)
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	var ZEUS := "res://Gods/Zeus/zeus.tres"; var THOR := "res://Gods/Thor/thor.tres"
	for g in [ZEUS, THOR, "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]: CampaignState.add_god(g)
	CampaignState.open_location("helheim")
	CampaignState.gods.set_god_current_hp(ZEUS, 10)
	CampaignState.gods.add_god_forgetting(THOR, 1.0)
	CampaignState.currencies.add_currency_amount("res://Currencies/thoughts.tres", 1500) if ResourceLoader.exists("res://Currencies/thoughts.tres") else null
	if TUTORIAL:
		CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_ACTIVE
		CampaignState.forgetting_tutorial_god_path = THOR
	else:
		CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	for k in 60: await get_tree().process_frame
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	var cs = get_tree().current_scene
	var TH: String = CampaignScreen.THOUGHTS_PATH
	if CampaignState.currencies.get_currency_amount(TH) < 1500: CampaignState.currencies.add_currency_amount(TH, 1500)
	var t0 := CampaignState.currencies.get_currency_amount(TH)
	cs._on_section_button(CampaignMap.SECTION_MEMORY_WELL)
	for k in 5: await get_tree().process_frame
	var ov = cs._memory_well_overlay
	if ov == null: _f("колодец не открылся"); _end(); return
	var list: VBoxContainer = _find(ov, "MemoryWellGodList")
	if list == null: _f("нет списка богов"); _end(); return
	var order := []
	for r in list.get_children(): order.append(r.get_meta("god_path").get_file())
	print("OPEN list=", order, " selected=", cs._memory_well_selected_god_path.get_file())
	# список — все боги, сверху тот, у кого забвение (Тор), бог выбран сразу
	if list.get_child_count() != CampaignState.available_gods.size(): _f("в списке не все боги")
	if order.is_empty() or order[0] != THOR.get_file(): _f("сверху не бог с забвением")
	if cs._memory_well_selected_god_path == "": _f("бог не выбран по умолчанию")
	var pain: Button = _find(ov, "MemoryWellForgetPain")
	var past: Button = _find(ov, "MemoryWellRememberPast")
	if pain == null or past == null: _f("нет кнопок ритуалов"); _end(); return
	var penalty: Label = _find(ov, "MemoryWellPenalty")
	print("OPEN penalty='", penalty.text if penalty else "-", "' pain_disabled=", pain.disabled, " past_disabled=", past.disabled)
	_shot("1_open")
	if TUTORIAL:
		if cs._memory_well_selected_god_path != THOR: _f("в обучении выбран не тот бог")
		if past.disabled: _f("в обучении «Вспомнить прошлое» недоступна")
		if not pain.disabled: _f("в обучении «Забыть боль» доступна")
		_click_card(ov, "Зевс"); await get_tree().process_frame
		if cs._memory_well_selected_god_path != THOR: _f("в обучении бога можно сменить")
		past = _find(ov, "MemoryWellRememberPast")
		past.pressed.emit(); for k in 5: await get_tree().process_frame
		var r = CampaignState.gods.load_character_resource(THOR)
		print("TUTORIAL thor forgetting=", r.forgetting_level, " stage=", CampaignState.forgetting_tutorial_stage)
		if r.forgetting_level > 0.01: _f("забвение не снято в обучении")
		_shot("t_done"); _end(); return
	# у Тора здоровье полное — «Забыть боль» недоступна и под кнопкой видно почему
	if not pain.disabled: _f("«Забыть боль» доступна при полном здоровье")
	if penalty == null or not "−10%" in penalty.text: _f("нет штрафа −10%% под шкалой (" + (penalty.text if penalty else "") + ")")
	# 1) Забыть боль → Зевс (выбор кликом по строке списка)
	_click_card(ov, "Зевс"); await get_tree().process_frame; await get_tree().process_frame
	if cs._memory_well_selected_god_path != ZEUS: _f("клик по Зевсу не выбрал его")
	pain = _find(ov, "MemoryWellForgetPain")
	print("PAIN zeus selected disabled=", pain.disabled, " tip=", pain.tooltip_text)
	if pain.disabled: _f("«Забыть боль» недоступна раненому Зевсу")
	_shot("3_pain_zeus")
	pain.pressed.emit(); await get_tree().process_frame; await get_tree().process_frame
	print("PAIN result zeus hp=", CampaignState.gods.get_god_current_hp(ZEUS), "/", CampaignState.gods.get_god_max_hp(ZEUS), " thoughts=", CampaignState.currencies.get_currency_amount(TH))
	if CampaignState.gods.get_god_current_hp(ZEUS) != CampaignState.gods.get_god_max_hp(ZEUS): _f("Зевс не исцелён")
	if CampaignState.currencies.get_currency_amount(TH) != t0 - CampaignScreen.MEMORY_WELL_COST: _f("мысли списаны неверно")
	if not _find(ov, "MemoryWellForgetPain").disabled: _f("после исцеления «Забыть боль» осталась доступна")
	# 2) Вспомнить прошлое → Тор
	_click_card(ov, "Тор"); await get_tree().process_frame; await get_tree().process_frame
	_shot("4_past_thor")
	_find(ov, "MemoryWellRememberPast").pressed.emit(); await get_tree().process_frame
	var thor = CampaignState.gods.load_character_resource(THOR)
	print("PAST result thor forgetting=", thor.forgetting_level, " thoughts=", CampaignState.currencies.get_currency_amount(TH))
	if thor.forgetting_level > 0.01: _f("забвение Тора не снято")
	if not _find(ov, "MemoryWellRememberPast").disabled: _f("без забвения «Вспомнить прошлое» доступна")
	_find(ov, "MemoryWellBack").pressed.emit(); for k in 3: await get_tree().process_frame
	if cs._memory_well_overlay != null: _f("«Назад» не закрыл колодец")
	_end()
func _click_card(ov, god_name: String):
	var list = _find(ov, "MemoryWellGodList")
	for c in list.get_children():
		for lb in c.find_children("*", "Label", true, false):
			if lb.text.begins_with(god_name): _click(c); return
	_f("нет карточки " + god_name)
func _end():
	print("MEMORY WELL TEST FAILS=", fails)
	get_tree().quit(0)
