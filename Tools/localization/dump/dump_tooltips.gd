extends Node
## Снимает ТЕКУЩИЕ описания всех способностей (боги, враги, немезисы) настоящим генератором
## боя (BattleUnitInfo.get_ability_tooltip) в настоящей battle_scene.tscn, с настоящим
## Combatant каждого бойца (живые значения атаки). Включая улучшенные версии способностей.
##   godot --headless --path . res://Tools/localization/dump/dump_tooltips.tscn -- --out=/tmp/tooltips.txt [--locale=en]
var out_path := "/tmp/tooltips.txt"
var locale := "ru"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_path = a.substr(6)
		elif a.begins_with("--locale="): locale = a.substr(9)
	get_tree().current_scene = null
	_run.call_deferred()

func _collect(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null: return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		var p := dir.path_join(f)
		if d.current_is_dir():
			if not f.begins_with("."): _collect(p, out)
		elif f.ends_with(".tres"):
			var txt := FileAccess.get_file_as_string(p)
			if txt.contains("unit_name = ") and txt.contains("active_abilities"):
				out.append(p)
		f = d.get_next()

func _run() -> void:
	Localization.set_language(locale)
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "", "", ""]
	CampaignState.add_god(heroes[0])
	CombatManager.battle.heroes = heroes
	CombatManager.battle.enemies = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", "", ""]
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	for k in 10: await get_tree().process_frame
	var scn: BattleScene = get_tree().current_scene
	var paths: Array = []
	for root in ["res://Gods", "res://Enemies", "res://Nemesis"]:
		_collect(root, paths)
	paths.sort()
	var lines: PackedStringArray = []
	for p in paths:
		var res := load(p) as CharacterResource
		if res == null: continue
		var unit := Combatant.new(res)
		lines.append("######## %s  [%s]  атака=%d" % [unit.unit_name, p, unit.damage])
		var abs: Array = []
		for ab in res.active_abilities:
			if ab != null: abs.append(ab)
		if res.ultimate_ability != null: abs.append(res.ultimate_ability)
		for ab in abs:
			var chain: Array = [ab]
			if ab.upgraded_ability != null: chain.append(ab.upgraded_ability)
			for i in chain.size():
				var a: AbilityResource = chain[i]
				lines.append("---- %s%s  [%s]" % [a.name, " (УЛУЧШЕННАЯ)" if i > 0 else "", a.resource_path])
				lines.append(scn._info.get_ability_tooltip(a, unit))
		if res.special_effect_type != "":
			lines.append("---- ПАССИВКА %s" % res.special_effect_type)
			lines.append(DataTables.get_passive_description(res.special_effect_type))
		lines.append("")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	print("DUMPED ", paths.size(), " units -> ", out_path)
	get_tree().quit()
