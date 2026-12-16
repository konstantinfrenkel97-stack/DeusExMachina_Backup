extends Node
## Проверка миссий на реальных данных: для каждой локации — путь из линейки миссий
## (CampaignState.location_mission_paths), загрузка ресурса и настоящий
## MissionState.start_mission; печатает сцены миссии по порядку с типом каждой.
func _ready() -> void:
	call_deferred("_run")

func _kind(sc: MissionSceneResource) -> String:
	var battle := 0; var total := 0
	for c in sc.choices:
		if c == null: continue
		for o in [c.outcome, c.success_outcome, c.failure_outcome]:
			if o == null: continue
			total += 1
			if o.battle != null: battle += 1
	return "%d/%d" % [battle, total]

func _run() -> void:
	var fails := 0
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]
	for loc in Locations.battle_list().filter(func(l): return l.mission_path(1) != "").map(func(l): return String(l.id)):
		var paths := CampaignState.location_mission_paths(loc)
		for mi in [1, 2]:
			var p: String = paths[mi]
			if not ResourceLoader.exists(p):
				print("FAIL нет миссии ", p); fails += 1; continue
			var m: MissionResource = load(p)
			CampaignState.reset_all()
			for g in heroes: CampaignState.add_god(g)
			var ok := MissionState.start_mission(m, heroes)
			var names: Array = []
			for sc in m.scenes:
				names.append("%s[%s]" % [sc.resource_path.get_file().get_basename() if sc.resource_path != "" else sc.scene_title, _kind(sc)])
			print("%s M%d «%s» start=%s (%d): %s" % [loc, mi + 1, m.mission_name, ok, m.scenes.size(), " → ".join(names)])
			if not ok: fails += 1
	print("MISSIONS CHECK FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)
