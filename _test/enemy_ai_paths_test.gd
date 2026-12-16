extends Node
## Код-ревью п.5: скрипты ИИ находят способности по пути файла, а не по отображаемому имени.
##
## 1. Каждая константа-путь в Enemy_logic/*_logic.gd — существующая способность, её имя
##    совпадает с подписью «…» в комментарии (так было в прежнем поиске по имени), и она есть
##    в active_abilities хотя бы у одного настоящего врага с этим скриптом ИИ.
## 2. Редкие ветки, которых нет в эталоне ai_golden_test, — в настоящем бою настоящими
##    врагами: Драугр-джаггернаут «Добивающим ударом» бьёт бога со сниженной на 30+ бронёй,
##    Сирена «На дно» — бога с 3 дебаффами. Решение берётся через BattleAI.get_ai_decision,
##    как в бою; эффекты накладываются настоящим apply_stat_change + active_effects.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run():
	_check_paths()
	await _rare("helheim", "res://Enemies/Dungeon/Helheim/Draugr_Juggernaut/Draugr_Juggernaut.tres",
		"res://Enemies/Dungeon/Helheim/Draugr_Juggernaut/Final_blow.tres",
		[{"stat": "armor", "value": -35, "duration": 2, "source_id": &"draugr_juggernaut.shredding_cut"}])
	await _rare("ships", "res://Enemies/Sea/Ships/Siren/siren.tres",
		"res://Enemies/Sea/Ships/Siren/to_the_bottom.tres",
		[{"stat": "accuracy", "value": -10, "duration": 2, "source_id": &"zeus.cast_down"},
		 {"stat": "evasion", "value": -10, "duration": 2, "source_id": &"zeus.neverending_storm"},
		 {"stat": "armor", "value": -10, "duration": 2, "source_id": &"zeus.overthelming_winds"}])
	print("ENEMY AI PATHS TEST FAILS=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

func _check_paths() -> void:
	var by_script := {}
	for root in ["res://Enemies/", "res://Nemesis/"]:
		for p in _scan(root):
			var r := load(p) as CharacterResource
			if r != null and r.is_enemy and r.ai_script != null:
				var k: String = r.ai_script.resource_path
				if not by_script.has(k): by_script[k] = []
				by_script[k].append(r)
	var n := 0
	for f in DirAccess.get_files_at("res://Enemy_logic/"):
		if not f.ends_with("_logic.gd"): continue
		var sp := "res://Enemy_logic/" + f
		var src := FileAccess.get_file_as_string(sp)
		var re := RegEx.create_from_string("(?m)^const (\\w+) := &\"([a-z0-9_.]+)\"\\s*# «([^»]+)»")
		for m in re.search_all(src):
			n += 1
			var id := StringName(m.get_string(2))
			var path := GameRegistry.path_of(id)
			var ab := GameRegistry.get_resource(id) as AbilityResource
			if ab == null: _f("%s %s: %s — не способность" % [f, m.get_string(1), id]); continue
			if ab.name.to_lower() != m.get_string(3).to_lower():
				_f("%s %s: у способности имя «%s», а искали «%s»" % [f, m.get_string(1), ab.name, m.get_string(3)])
			var owners := 0
			for r in by_script.get(sp, []):
				for a in r.active_abilities:
					if a != null and a.id == id: owners += 1
			if owners == 0: _f("%s %s: ни у одного врага со скриптом нет %s" % [f, m.get_string(1), path])
	print("константы-id: %d" % n)
	# 61 константа до перевода 7 врагов на WeightedAI (их особые способности теперь —
	# special_ability_id в .tres, проверяются ниже).
	if n < 50: _f("слишком мало констант-id (%d)" % n)
	_check_weighted_ai_rules()

func _rare(location: String, enemy_path: String, want_ability: String, effects: Array) -> void:
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	load("res://battle_setup.gd").apply_location_to_combat_manager(location)
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "", ""]
	for h in heroes:
		if h != "": CampaignState.add_god(h)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = [enemy_path, "", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 30: await get_tree().process_frame
	scn.state.battle_running = false
	var monster: Combatant = scn.state.enemies_team[0]
	var target: Combatant = scn.state.heroes_team[1] if scn.state.heroes_team[1] else scn.state.heroes_team[0]
	for e in effects:
		target.apply_stat_change(e["stat"], e["value"])
		target.active_effects.append(e.duplicate())
	var hits := 0
	for i in 20:
		var d: Dictionary = scn._ai.get_ai_decision(monster)
		var ab = d.get("ability")
		if ab != null and ab.resource_path == want_ability and d.get("target") == target: hits += 1
	print("%s → %s по %s: %d из 20" % [monster.unit_name, want_ability.get_file(), target.unit_name, hits])
	if hits != 20: _f("%s не выбрал %s по ослабленному богу (%d из 20)" % [monster.unit_name, want_ability.get_file(), hits])

func _scan(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var stack := [dir_path]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(d): stack.append(d.path_join(sub))
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".tres"): out.append(d.path_join(f))
	return out


## WeightedAI (ai_rule в .tres врага): особая способность и эффект условия — существующие id,
## и способность действительно есть у этого врага.
func _check_weighted_ai_rules() -> void:
	var n := 0
	for id in GameRegistry.ids_of_kind(&"character"):
		var ch := GameRegistry.get_resource(id) as CharacterResource
		if ch == null or ch.ai_rule == null: continue
		n += 1
		var rule: WeightedAI = ch.ai_rule
		if not GameRegistry.has(rule.special_ability_id):
			_f("%s: ai_rule.special_ability_id %s — нет такого id" % [id, rule.special_ability_id]); continue
		var owned := false
		for a in ch.abilities:
			if a != null and a.id == rule.special_ability_id: owned = true
		if not owned: _f("%s: ai_rule ссылается на %s, которой у врага нет" % [id, rule.special_ability_id])
	print("врагов с WeightedAI: %d" % n)
	if n < 7: _f("врагов с WeightedAI меньше 7 (%d)" % n)
