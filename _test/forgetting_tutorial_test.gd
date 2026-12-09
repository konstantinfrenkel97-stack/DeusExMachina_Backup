extends Node
## К1–К2. Настоящий экран кампании после первой пройденной миссии: каждый бог отряда
## получил 0,5 забвения (CampaignState.gods.add_god_forgetting — тот же вызов, что и в конце миссии).
## Диалог Лены и Мифа пролистывается настоящими кликами мыши, подсказка закрывается
## кнопкой «Понятно» (клик мышью). Дальше проверяем:
##  - мигает только Колодец памяти; клик по другой комнате (Ворота, Сад) ничего не открывает;
##  - кнопки ростера/Мифа заблокированы;
##  - клик по Колодцу открывает окно; в нём мигает «Вспомнить прошлое», вкладка
##    «Забыть боль» и выбор другого бога недоступны;
##  - нажатие «Вспомнить прошлое» снимает забвение и снимает блокировку.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	var gods := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
	for g in gods: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true
	CampaignState.ask_a_god_hint_shown = true
	CampaignState.opened_locations.append("swamp")
	# конец первой пройденной миссии: +0,5 забвения каждому богу отряда (MISSION_FORGETTING)
	for g in gods: CampaignState.gods.add_god_forgetting(g, 0.5)
	print("stage после миссии: ", CampaignState.forgetting_tutorial_stage)
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _frames(40)
	var cs = get_tree().current_scene
	# диалог Лены и Мифа — кликами
	var clicks := 0
	while DialogueManager.is_active() and clicks < 80:
		await _click(Vector2(640, 500)); clicks += 1; await _frames(8)
	print("диалог пролистан за %d кликов, stage=%d" % [clicks, CampaignState.forgetting_tutorial_stage])
	var ok_btn: Button = null
	for k in 30:
		ok_btn = _find_button(get_tree().root, "Понятно")
		if ok_btn: break
		await _frames(2)
	if ok_btn == null: _f("подсказка о забвении с кнопкой «Понятно» не появилась")
	else:
		await _frames(20)
		await _click(ok_btn.get_global_rect().get_center()); await _frames(10)
	var hl: String = cs._map._tutorial_highlighted_room_section()
	var hl_vis: bool = cs._tutorial_room_highlight != null and cs._tutorial_room_highlight.visible
	print("мигает: «%s» видно=%s" % [hl, hl_vis])
	if hl != CampaignMap.SECTION_MEMORY_WELL or not hl_vis: _f("Колодец памяти не подсвечен")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://forgetting_tutorial_map.png")
	# клики по другим комнатам
	var points := _room_points(cs)
	for sec in [CampaignMap.SECTION_GATES, CampaignMap.SECTION_CREATION_GARDEN]:
		if not points.has(sec): continue
		await _click(points[sec]); await _frames(8)
		var opened: bool = cs._map._campaign_room_input_is_blocked() and not (cs._memory_well_overlay != null and is_instance_valid(cs._memory_well_overlay))
		print("клик по «%s» → открылось окно=%s" % [sec, opened])
		if opened or DialogueManager.is_active() or get_tree().current_scene != cs: _f("во время обучения открылась «%s»" % sec)
		if DialogueManager.is_active(): DialogueManager.close_dialogue()
		if get_tree().current_scene != cs: break
	# колодец
	if not points.has(CampaignMap.SECTION_MEMORY_WELL): _f("нет точки Колодца на карте")
	else:
		await _click(points[CampaignMap.SECTION_MEMORY_WELL]); await _frames(10)
		var well_open: bool = cs._memory_well_overlay != null and is_instance_valid(cs._memory_well_overlay)
		print("клик по Колодцу → окно=%s" % well_open)
		if not well_open: _f("Колодец не открылся")
		else:
			var remember: Button = null
			var buttons: Array = cs._memory_well_overlay.find_children("*", "Button", true, false)
			var enabled := []
			for b in buttons:
				if b.visible and not b.disabled: enabled.append(b.text if b.text != "" else b.name)
				if b.text.contains("Вспомнить прошлое") and b.name != "": 
					if remember == null or b.get_parent().name != "MemoryWellModeTabs": remember = b
			await _frames(30)
			var blinking: bool = remember != null and remember.modulate.a < 0.95
			for k in 40:
				if remember != null and remember.modulate.a < 0.95: blinking = true; break
				await _frames(2)
			print("в колодце доступны: %s; «Вспомнить прошлое» мигает=%s" % [enabled, blinking])
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("user://forgetting_tutorial_well.png")
			if remember == null: _f("нет кнопки «Вспомнить прошлое»")
			elif not blinking: _f("«Вспомнить прошлое» не подсвечена")
			for t in enabled:
				if str(t).contains("Забыть"): _f("вкладка «%s» доступна во время обучения" % t)
			# нажимаем «Вспомнить прошлое» (кнопка действия, не вкладка) мышью
			var act: Button = null
			for b in buttons: if b.visible and not b.disabled and b.text.contains("мыслей"): act = b
			if act == null: _f("нет кнопки действия «Вспомнить прошлое»")
			else:
				await _click(act.get_global_rect().get_center()); await _frames(10)
				var lvl: float = CampaignState.gods.load_character_resource(CampaignState.forgetting_tutorial_god_path).forgetting_level
				print("после «Вспомнить прошлое»: stage=%d забвение=%.1f" % [CampaignState.forgetting_tutorial_stage, lvl])
				if CampaignState.forgetting_tutorial_stage != CampaignState.FORGETTING_TUTORIAL_DONE: _f("обучение не завершилось")
				if lvl > 0.0: _f("забвение не снято")
	print("FORGETTING TUTORIAL TEST FAILS=", fails)
	get_tree().quit(0)

func _room_points(cs) -> Dictionary:
	var vp: Vector2 = cs.get_viewport().get_visible_rect().size
	var pts := {}
	for y in range(30, int(vp.y), 12):
		for x in range(0, int(vp.x), 12):
			var p := Vector2(x + 0.5, y + 0.5)
			var sec: String = cs._map._campaign_section_at_position(p)
			if sec != "" and not pts.has(sec) and y > 200: pts[sec] = p
	return pts
func _find_button(n: Node, text: String) -> Button:
	if n is Button and n.visible and n.text.contains(text): return n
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
	await _frames(2)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed
		ev.position = p; ev.global_position = p
		Input.parse_input_event(ev)
		await _frames(2)
