extends Node
## Код-ревью «Состояние между экранами»: состояние миссии — один объект MissionRun, запрос
## боя — новый на каждый бой. Проверка на настоящей миссии и настоящих функциях:
##  1. start_mission() настоящей миссии → состояние прошлой миссии (павшие, флаги, иммунитеты,
##     баффы, величие, награды, статистика, счётчик отдыха, скидка проверки) не переносится.
##  2. clear_mission_run() (конец миссии в mission_scene) → пустая миссия.
##  3. Одноразовые эффекты сцены, положенные в запрос боя, после new_battle_request() (так
##     делает итог боя) в следующий бой не попадают.
##  4. Сохранение → загрузка восстанавливает отряд, павших, величие и миссию.
##  5. Статически: у CombatManager и MissionState больше нет полей одной миссии.

const MISSION := "res://Missions/Hell/welcome_to_hell.tres"
const SQUAD: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]

var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready() -> void:
	CampaignState.reset_all()
	for g in SQUAD: CampaignState.add_god(g)
	var mission := load(MISSION) as MissionResource
	if not MissionState.start_mission(mission, SQUAD): _f("миссия не стартовала"); _end(); return
	var first := MissionState.run
	if first.mission != mission or first.scene == null or first.heroes != SQUAD or not first.heroes_set:
		_f("start_mission: миссия/сцена/отряд не заданы")
	if MissionState.get_hero_majesty(SQUAD[0]) != 0: _f("величие не 0 в начале")
	# Состояние, которое копит прохождение (настоящие функции и поля прохождения).
	MissionState.add_hero_majesty(SQUAD[0], 40)
	MissionState.add_hero_damage_dealt(SQUAD[1], 25)
	first.dead_heroes.append(SQUAD[2])
	first.flags["test_flag"] = true
	first.location_immunities.append(String(Locations.DESERT))
	first.fantasy_regen_per_turn = 3
	first.team_buffs.append(BuffEntry.new())
	first.rest_counter = 2
	first.check_difficulty_delta = -10
	first.granted_rewards.append({"kind": 0, "resource_path": "res://Essence/thoughts.tres", "amount": 5})
	# 4. Сохранение и загрузка — тем же путём, что SaveSystem.
	var saved := MissionState.to_save_dict()
	saved.merge(CombatManager.to_save_dict())
	MissionState.from_save_dict(saved)
	var loaded := MissionState.run
	if loaded == first: _f("загрузка не создала новый объект миссии")
	if loaded.mission != mission or loaded.heroes != SQUAD or not loaded.dead_heroes.has(SQUAD[2]) \
			or MissionState.get_hero_majesty(SQUAD[0]) != 40 or loaded.granted_rewards.size() != 1:
		_f("сохранение → загрузка потеряло состояние миссии: %s" % loaded.to_save_dict())
	# 1. Новая миссия — ничего из прошлой.
	MissionState.start_mission(mission, SQUAD)
	_expect_fresh(MissionState.run, "после start_mission")
	if MissionState.run.mission != mission: _f("новая миссия не задана")
	# 2. Конец миссии.
	MissionState.add_hero_majesty(SQUAD[0], 10)
	MissionState.clear_mission_run()
	_expect_fresh(MissionState.run, "после clear_mission_run")
	if MissionState.run.mission != null or MissionState.run.heroes_set: _f("clear_mission_run оставил миссию/отряд")
	# 3. Запрос боя.
	var req := CombatManager.new_battle_request()
	req.hero_buffs.append(BuffEntry.new()); req.fantasy_delta = 5; req.rum_spell_whole_team = true
	req.zero_hero_majesty_after = true; req.from_mission = true
	var next := CombatManager.new_battle_request()
	if next == req or not next.hero_buffs.is_empty() or next.fantasy_delta != 0 or next.rum_spell_whole_team \
			or next.zero_hero_majesty_after or next.from_mission:
		_f("одноразовые эффекты перетекли в следующий запрос боя")
	_check_static()
	_end()

func _expect_fresh(r: MissionRun, where: String) -> void:
	if not r.dead_heroes.is_empty(): _f(where + ": остались павшие")
	if not r.flags.is_empty(): _f(where + ": остались флаги")
	if not r.location_immunities.is_empty(): _f(where + ": остались иммунитеты")
	if r.fantasy_regen_per_turn != 0 or not r.team_buffs.is_empty() or not r.target_buffs.is_empty(): _f(where + ": остались баффы миссии")
	if r.rest_counter != 0 or r.check_difficulty_delta != 0 or r.forced_failure: _f(where + ": остались счётчики")
	if not r.granted_rewards.is_empty() or not r.hero_battle_stats.is_empty(): _f(where + ": остались награды/статистика")
	for v in r.hero_majesty.values():
		if v != 0: _f(where + ": осталось величие")

func _check_static() -> void:
	var removed := {
		"res://combat_manager.gd": ["mission_heroes", "mission_dead_heroes", "pending_location_immunities",
			"mission_team_buffs", "mission_target_buffs", "mission_fantasy_regen_per_turn", "var is_mission_battle",
			"func reset_mission", "func clear_selection", "selected_background", "selected_location_name"],
		"res://Missions/mission_state.gd": ["var current_mission", "var current_scene", "var hero_majesty",
			"var granted_rewards", "var mission_flags", "var rest_counter", "var hero_battle_stats"],
		"res://Battle/battle_request.gd": ["func clear", "func clear_mission_effects"],
	}
	for path in removed:
		var text := FileAccess.get_file_as_string(path)
		for word in removed[path]:
			var re := RegEx.create_from_string("(?m)^(?!\\s*#).*\\b" + word.replace(" ", "\\s+") + "\\b")
			if re.search(text): _f("%s: снова есть «%s» — состояние одной миссии/боя вне MissionRun/BattleRequest" % [path, word])

func _end() -> void:
	MissionState.clear_mission_run()
	CombatManager.new_battle_request()
	print("MISSION RUN TEST FAILS=", fails)
	get_tree().quit(0)
