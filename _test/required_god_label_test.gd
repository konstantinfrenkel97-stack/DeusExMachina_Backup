extends Node
## Реальный путь: MissionState.start_mission(настоящая миссия) → mission_scene; печатает
## тексты кнопок выбора каждой сцены, где есть вариант для конкретного бога, и проверяет,
## что в тексте написано «нужен <Бог>». --mission=... --squad=a,b,c
var MISSION := "res://Missions/Marsh/marsh_mission_3.tres"
var SQUAD := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mission="): MISSION = a.substr(10)
		if a.begins_with("--squad="): SQUAD = Array(a.substr(8).split(","))
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	var sq: Array[String] = []
	for g in SQUAD: sq.append(g); CampaignState.add_god(g)
	CombatManager.reset_mission()
	CombatManager.mission_heroes = sq.duplicate()
	CombatManager.mission_heroes_set = true
	CombatManager.selected_heroes = sq.duplicate()
	var mission: MissionResource = load(MISSION)
	print("MISSION required_god=", mission.get("required_god"))
	for i in mission.scenes.size():
		MissionState.start_mission(mission, sq)
		MissionState.current_scene_index = i
		MissionState.current_scene = mission.scenes[i]
		get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
		for k in 20: await get_tree().process_frame
		var cs = get_tree().current_scene
		var texts := []
		for b in cs.choices_container.get_children(): if b is Button: texts.append(b.text + (" [off]" if b.disabled else ""))
		var has_god := false
		for ch in mission.scenes[i].choices: if ch != null and ch.get("required_god") != null: has_god = true
		print("SCENE %s: %s" % [mission.scenes[i].resource_path.get_file(), texts])
		if has_god:
			var ok := false
			for t in texts: if "нужен" in t or "нужна" in t: ok = true
			if not ok: _f("в сцене %s не написано, какой бог нужен" % mission.scenes[i].resource_path.get_file())
	print("REQUIRED GOD LABEL TEST FAILS=", fails)
	get_tree().quit(0)
