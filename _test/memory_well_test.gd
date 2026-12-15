extends Node
## Реальный путь: экран кампании → раздел «Колодец памяти» (тот же обработчик, что клик по
## комнате) → кнопки операций сверху → выбор бога кликом по карточке → подтверждение.
## Проверяет порядок (сначала операция, потом бог), описание под кнопками и сами эффекты.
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
	var tabs: HBoxContainer = _find(ov, "MemoryWellModeTabs")
	var desc: Label = _find(ov, "MemoryWellModeDescription")
	var tb := []
	for b in tabs.get_children(): tb.append("%s%s%s" % [b.text, " [нажата]" if b.button_pressed else "", " [off]" if b.disabled else ""])
	print("OPEN tabs=", tb, " desc='", desc.text.replace("\n", " | "), "' grid=", _find(ov, "MemoryWellConfirm") != null)
	# вкладки должны стоять выше описания, описание — сразу под ними
	if not (tabs.get_index() < desc.get_index() and desc.get_index() == tabs.get_index() + 1): _f("описание не сразу под кнопками")
	_shot("1_open")
	if TUTORIAL:
		var conf = _find(ov, "MemoryWellConfirm")
		if conf == null or conf.disabled: _f("в обучении кнопка подтверждения недоступна")
		if not tabs.get_child(1).button_pressed: _f("в обучении не выбрана «Вспомнить прошлое»")
		if not tabs.get_child(0).disabled: _f("в обучении «Забыть боль» доступна")
		conf.pressed.emit(); for k in 5: await get_tree().process_frame
		var r = CampaignState.gods.load_character_resource(THOR)
		print("TUTORIAL thor forgetting=", r.forgetting_level, " stage=", CampaignState.forgetting_tutorial_stage)
		if r.forgetting_level > 0.01: _f("забвение не снято в обучении")
		_shot("t_done"); _end(); return
	if _find(ov, "MemoryWellConfirm") != null: _f("бог/подтверждение доступны до выбора операции")
	if desc.text != "Выберите, что забыть": _f("без операции нет подсказки «Выберите, что забыть»")
	# 1) Забыть боль → Зевс
	tabs.get_child(0).pressed.emit(); await get_tree().process_frame; await get_tree().process_frame
	tabs = _find(ov, "MemoryWellModeTabs"); desc = _find(ov, "MemoryWellModeDescription")
	print("PAIN tab_pressed=", tabs.get_child(0).button_pressed, " desc='", desc.text.replace("\n", " | "), "'")
	if not "здоровье" in desc.text: _f("нет описания «Забыть боль»")
	var conf = _find(ov, "MemoryWellConfirm")
	print("PAIN confirm before god: disabled=", conf.disabled, " tip=", conf.tooltip_text)
	if not conf.disabled: _f("подтверждение доступно без бога")
	_shot("2_pain")
	_click_card(ov, "Зевс"); await get_tree().process_frame; await get_tree().process_frame
	conf = _find(ov, "MemoryWellConfirm")
	print("PAIN zeus selected confirm disabled=", conf.disabled)
	_shot("3_pain_zeus")
	conf.pressed.emit(); await get_tree().process_frame; await get_tree().process_frame
	print("PAIN result zeus hp=", CampaignState.gods.get_god_current_hp(ZEUS), "/", CampaignState.gods.get_god_max_hp(ZEUS), " thoughts=", CampaignState.currencies.get_currency_amount(TH))
	if CampaignState.gods.get_god_current_hp(ZEUS) != CampaignState.gods.get_god_max_hp(ZEUS): _f("Зевс не исцелён")
	if CampaignState.currencies.get_currency_amount(TH) != t0 - CampaignScreen.MEMORY_WELL_COST: _f("мысли списаны неверно")
	# 2) Вспомнить прошлое → Тор
	tabs = _find(ov, "MemoryWellModeTabs")
	tabs.get_child(1).pressed.emit(); await get_tree().process_frame; await get_tree().process_frame
	desc = _find(ov, "MemoryWellModeDescription")
	print("PAST desc='", desc.text.replace("\n", " | "), "'")
	if not "забвение" in desc.text: _f("нет описания «Вспомнить прошлое»")
	_click_card(ov, "Тор"); await get_tree().process_frame; await get_tree().process_frame
	_shot("4_past_thor")
	_find(ov, "MemoryWellConfirm").pressed.emit(); await get_tree().process_frame
	var thor = CampaignState.gods.load_character_resource(THOR)
	print("PAST result thor forgetting=", thor.forgetting_level, " thoughts=", CampaignState.currencies.get_currency_amount(TH))
	if thor.forgetting_level > 0.01: _f("забвение Тора не снято")
	_find(ov, "MemoryWellBack").pressed.emit(); for k in 3: await get_tree().process_frame
	if cs._memory_well_overlay != null: _f("«Назад» не закрыл колодец")
	_end()
func _click_card(ov, god_name: String):
	var grid = ov.find_children("*", "GridContainer", true, false)[0]
	for c in grid.get_children():
		for lb in c.find_children("*", "Label", true, false):
			if lb.text.begins_with(god_name): _click(c); return
	_f("нет карточки " + god_name)
func _end():
	print("MEMORY WELL TEST FAILS=", fails)
	get_tree().quit(0)
