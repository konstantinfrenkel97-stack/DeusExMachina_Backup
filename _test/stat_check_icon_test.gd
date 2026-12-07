extends Node
## Реальный путь: MissionState.start_mission(настоящая миссия) → mission_scene для каждой
## сцены; в кнопках с проверкой вместо названия характеристики должен стоять её значок.
## Затем настоящий клик мышью по такой кнопке — он должен сработать (наложение не мешает).
var MISSION := "res://Missions/Castle/castle_mission_3.tres"
var SQUAD := ["res://Gods/Morgan/Morgan.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args(): if a.begins_with("--mission="): MISSION = a.substr(10)
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	var sq: Array[String] = []
	for g in SQUAD: sq.append(g); CampaignState.add_god(g)
	CombatManager.reset_mission()
	CombatManager.mission_heroes = sq.duplicate(); CombatManager.mission_heroes_set = true
	CombatManager.selected_heroes = sq.duplicate()
	var mission: MissionResource = load(MISSION)
	var clicked := false
	var shot := 0
	for i in mission.scenes.size():
		MissionState.start_mission(mission, sq)
		MissionState.current_scene_index = i
		MissionState.current_scene = mission.scenes[i]
		get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
		for k in 20: await get_tree().process_frame
		var cs = get_tree().current_scene
		for b in cs.choices_container.get_children():
			if not b is Button: continue
			var rt = b.get_node_or_null("ChoiceRichText")
			if "проверка" in b.text:
				print("SCENE %s CHOICE plain='%s' rich=%s" % [mission.scenes[i].resource_path.get_file(), b.text, rt.text if rt else "НЕТ"])
				if rt == null or not "[img" in rt.text: _f("нет значка характеристики: " + b.text)
				elif rt.get_parsed_text().contains("проверка: " + "Атака") or rt.text.find("Удача") >= 0 or rt.text.find("Уклонение") >= 0: _f("название характеристики осталось в тексте")
		if shot < 2:
			for b in cs.choices_container.get_children():
				if b.get_node_or_null("ChoiceRichText") != null:
					get_viewport().get_texture().get_image().save_png("user://stat_icon_%d.png" % shot); shot += 1; break
		if not clicked:
			for b in cs.choices_container.get_children():
				if b.get_node_or_null("ChoiceRichText") != null and not b.disabled:
					var p: Vector2 = b.get_global_rect().get_center()
					var got := [false]
					b.pressed.connect(func(): got[0] = true)
					for pressed in [true, false]:
						var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed
						ev.position = p; ev.global_position = p
						var mv := InputEventMouseMotion.new(); mv.position = p; mv.global_position = p
						Input.parse_input_event(mv); await get_tree().process_frame
						Input.parse_input_event(ev); await get_tree().process_frame
					for k in 10: await get_tree().process_frame
					print("REAL CLICK on '%s' pressed=%s" % [b.text if is_instance_valid(b) else "?", got[0]])
					if not got[0]: _f("клик мышью по кнопке с значком не сработал")
					get_viewport().get_texture().get_image().save_png("user://stat_icon_after_click.png")
					clicked = true; break
	print("STAT CHECK ICON TEST FAILS=", fails)
	get_tree().quit(0)
