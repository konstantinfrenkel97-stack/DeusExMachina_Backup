extends Node
## Для раннера: эталон долгий; в обычном прогоне — по одному бою на врага, в --full — все.
const TIMEOUT_SEC := 1800.0
static func test_cases(full: bool, _jobs: int) -> Array:
	return [{"args": [] if full else ["--seeds=1"]}]

## Эталон решений ИИ врагов.
##
## Настоящие бои настоящих врагов: настоящая сцена боя, способности, локации и скрипты ИИ из
## Enemy_logic. Богов ведёт бот баланса (случайный игрок с фиксированным зерном), как в
## Tools/balance_bot. Записывается каждое решение ИИ (кто, с какой позиции, какая способность,
## по кому) и весь журнал боя.
##
## Составы:
##   • все бои из настоящих миссий кампании (построения Formation из MissionOutcome.battle);
##   • каждый враг каждой локации (Enemies/** и Nemesis/**) — с соседями из той же локации,
##     на разных позициях; так в эталон попадают все 92 скрипта ИИ, а не только те враги,
##     что сейчас стоят в миссиях.
## Модификаторы миссии (enemy_modifiers/hero_modifiers) не применяются — только состав и локация.
##
##   --record=user://ai_golden.json   записать эталон
##   --compare=user://ai_golden.json  сравнить с эталоном (печатает AI GOLDEN FAILS=N)
##   --seeds=N  (по умолчанию 3) — сколько боёв на каждого врага
##   без --record/--compare — сравнить с хэшами эталона в репозитории (HASHES_PATH): так тест
##       идёт в общем прогоне; --record-hashes — записать их (после намеренной правки ИИ).

const BATTLE_SCENE := preload("res://Battle/battle_scene.tscn")
const BotBattleScene := preload("res://Tools/balance_bot/bot_battle_scene.gd")
const BotPolicy := preload("res://Tools/balance_bot/bot_policy.gd")
const BattleSetupScript := preload("res://battle_setup.gd")
const MAX_FRAMES := 20000
const MAX_ROUNDS := 40

## Зерно случайности ставится прямо перед расстановкой отрядов: _ready сцены зовёт randomize(),
## а пассивки при расстановке (удача Шивы и т.п.) уже бросают кубики.
class SeededStart extends "res://Tools/balance_bot/bot_battle_scene.gd".BotStart:
	var battle_seed := 0
	func spawn_teams_from_resources():
		seed(battle_seed)
		super()

class RecordingAI extends BattleAI:
	var records: Array = []
	var scripts: Dictionary = {}
	func get_ai_decision(monster: Combatant) -> AIDecision:
		var d: AIDecision = super(monster)
		var ab = d.ability
		var t = d.target
		if monster.ai != null:
			scripts[monster.ai.get_script().resource_path.get_file()] = true
		records.append("r%d %s@%d %s -> %s" % [
			_state.current_round, monster.unit_name, monster.position_index,
			(ab.resource_path if ab.resource_path != "" else ab.name) if ab != null else "-",
			("%s@%d%s" % [t.unit_name, t.position_index, "e" if t.is_enemy else "h"]) if t is Combatant else str(t)])
		return d

var _gods: Array[String] = []

const HASHES_PATH := "res://_test/data/golden/ai_golden_hashes.json"

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			args[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	# Журнал боя — часть эталона: всегда на русском, какой бы язык ни был в настройках.
	Localization.set_language("ru")
	Engine.max_fps = 0
	OS.low_processor_usage_mode_sleep_usec = 0
	RealTimeWait.instant = true
	GameSettings.battle_speed = 100000.0
	var seeds := int(args.get("seeds", "3"))
	var templates_before := ResourceIntegrity.snapshot()  # «ресурс — только шаблон»
	for p in _scan("res://Gods/"):
		var r := CampaignState.gods.load_character_resource(p)
		if r != null and not r.is_enemy:
			_gods.append(p)
	_gods.sort()
	var battles := _mission_battles() + _coverage_battles(seeds)
	print("AI GOLDEN: боёв %d, богов %d" % [battles.size(), _gods.size()])
	var out := {}
	var scripts := {}
	var decisions := 0
	var t0 := Time.get_ticks_msec()
	for i in range(battles.size()):
		var b: Dictionary = battles[i]
		# Зерно — от ключа боя, а не от его номера: тогда бой играется одинаково и в полном
		# прогоне (--seeds=3), и в сокращённом (--seeds=1), и его хэш сверяется с эталоном.
		var res := await _play(b, absi(hash(str(b["key"]))) % 1000000007)
		out[b["key"]] = res
		decisions += (res["ai"] as Array).size()
		for s in res["scripts"]:
			scripts[s] = true
		if (i + 1) % 50 == 0:
			print("  %d/%d, %.0f с" % [i + 1, battles.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	print("AI GOLDEN: решений ИИ %d, скриптов ИИ задействовано %d" % [decisions, scripts.size()])
	var code := 0
	if args.has("record"):
		var f := FileAccess.open(str(args["record"]), FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "\t", true))
		f.close()
		print("AI GOLDEN: записано в ", ProjectSettings.globalize_path(str(args["record"])))
	if not args.has("record") and not args.has("compare"):
		var hashes := {}
		for k in out: hashes[k] = JSON.stringify(out[k]).sha256_text()
		if "--record-hashes" in OS.get_cmdline_user_args():
			DirAccess.make_dir_recursive_absolute(HASHES_PATH.get_base_dir())
			var fh := FileAccess.open(HASHES_PATH, FileAccess.WRITE)
			fh.store_string(JSON.stringify(hashes, "\t", true))
			fh.close()
			print("AI GOLDEN: хэши записаны в ", HASHES_PATH)
		else:
			var href = JSON.parse_string(FileAccess.get_file_as_string(HASHES_PATH))
			var hf := 0
			for line in ResourceIntegrity.diff(templates_before): hf += 1; print("FAIL: ", line)
			if not (href is Dictionary): hf += 1; print("FAIL: нет хэшей эталона ", HASHES_PATH)
			else:
				# Эталон записан с --seeds=3; в общем прогоне идёт --seeds=1 — сверяются бои,
				# которые этот прогон сыграл (все бои миссий + первый бой каждого врага).
				for k in hashes:
					if not href.has(k): hf += 1; print("FAIL: НОВЫЙ БОЙ ", k)
					elif hashes[k] != href[k]: hf += 1; print("FAIL: РАСХОЖДЕНИЕ ", k)
				print("AI GOLDEN: сверено боёв %d из %d в эталоне" % [hashes.size(), href.size()])
			print("AI GOLDEN FAILS=%d" % hf)
			code = 1 if hf > 0 else 0
	if args.has("compare"):
		var ref = JSON.parse_string(FileAccess.get_file_as_string(str(args["compare"])))
		var fails := 0
		for k in ref.keys():
			if not out.has(k):
				fails += 1; print("НЕТ БОЯ ", k); continue
			if JSON.stringify(ref[k]) != JSON.stringify(out[k]):
				fails += 1
				print("РАСХОЖДЕНИЕ ", k)
				for part in ["ai", "log"]:
					var a: Array = ref[k][part]; var c: Array = out[k][part]
					for j in range(maxi(a.size(), c.size())):
						var x = a[j] if j < a.size() else "<нет>"
						var y = c[j] if j < c.size() else "<нет>"
						if x != y:
							print("   %s[%d] было: %s\n   %s[%d] стало: %s" % [part, j, x, part, j, y]); break
		for k in out.keys():
			if not ref.has(k):
				fails += 1; print("НОВЫЙ БОЙ ", k)
		print("AI GOLDEN FAILS=%d" % fails)
		code = 1 if fails > 0 else 0
	get_tree().quit(code)

func _play(b: Dictionary, battle_seed: int) -> Dictionary:
	CombatManager.new_battle_request(); MissionState.clear_mission_run()
	CombatManager.select_location(str(b["location"]))
	var heroes: Array[String] = []
	var enemies: Array[String] = []
	for p in b["heroes"]: heroes.append(str(p))
	for p in b["enemies"]: enemies.append(str(p))
	CombatManager.battle.heroes = heroes
	CombatManager.battle.enemies = enemies
	var policy = BotPolicy.new()
	policy.mode = "random"
	policy._rng.seed = battle_seed
	policy.begin_episode()
	var scene = BATTLE_SCENE.instantiate()
	scene.set_script(BotBattleScene)
	scene.install_bot_modules(policy, MAX_ROUNDS, true)
	var ai := RecordingAI.new(scene)
	scene._ai = ai
	var start := SeededStart.new(scene)
	start.battle_seed = battle_seed
	scene._start = start
	add_child(scene)
	var frames := 0
	while not scene.bot_finished and frames < MAX_FRAMES:
		await get_tree().process_frame
		frames += 1
	var res: Dictionary = scene.bot_collect_result()
	var out := {"result": str(res.get("result", "")), "ai": ai.records, "log": Array(scene.bot_log), "scripts": ai.scripts.keys()}
	for _i in range(3):
		await get_tree().process_frame
	scene.queue_free()
	await get_tree().process_frame
	return out

## Бои из настоящих миссий: все построения врагов из исходов с боем.
func _mission_battles() -> Array:
	var paths: Array = [BalanceBotPaths.FIRST]
	for loc in Locations.battle_list():
		for mi in 2:
			if loc.mission_path(mi) != "":
				paths.append(loc.mission_path(mi))
	var out: Array = []
	var seen := {}
	for mp in paths:
		var m := load(str(mp)) as MissionResource
		if m == null:
			continue
		var queue: Array = []
		for s in m.scenes:
			if s != null: queue.append(s)
		var visited := {}
		while not queue.is_empty():
			var s: MissionSceneResource = queue.pop_front()
			if visited.has(s): continue
			visited[s] = true
			for c in s.choices:
				if c == null: continue
				if c.next_scene != null: queue.append(c.next_scene)
				var outs: Array = [c.outcome, c.success_outcome, c.failure_outcome]
				for fo in c.flag_outcomes.values(): outs.append(fo)
				for o in outs:
					if not (o is MissionOutcome): continue
					if o.next_scene != null: queue.append(o.next_scene)
					if o.battle == null or o.battle.formation == null: continue
					var en: Array[String] = o.battle.formation.get_enemy_paths()
					var loc := str(o.battle.location_id) if str(o.battle.location_id) != "" else m.get_location_id()
					var key := "mission|%s|%s" % [loc, ",".join(en)]
					if seen.has(key): continue
					seen[key] = true
					out.append({"key": key, "location": loc, "enemies": en, "heroes": _heroes_for(key)})
	out.sort_custom(func(a, b): return a["key"] < b["key"])
	return out

## Каждый враг каждой локации на разных позициях, соседи — враги той же локации.
func _coverage_battles(seeds: int) -> Array:
	var out: Array = []
	var dirs: Array = []
	for loc in Locations.battle_list():
		dirs.append([String(loc.id), loc.enemy_dir])
	for loc in Locations.battle_list():
		if loc.nemesis_dir != "":
			dirs.append([String(loc.id), loc.nemesis_dir])
	var pools := {}
	for pair in dirs:
		for p in _scan(str(pair[1])):
			var r := load(p) as CharacterResource
			if r == null or not r.is_enemy: continue
			if not pools.has(pair[0]): pools[pair[0]] = []
			if not (pools[pair[0]] as Array).has(p): pools[pair[0]].append(p)
	var locs: Array = pools.keys()
	locs.sort()
	for loc in locs:
		var pool: Array = pools[loc]
		pool.sort()
		var fillers: Array = pool.filter(func(p): var r := load(p) as CharacterResource; return not r.is_nemesis and not r.is_boss)
		if fillers.is_empty(): fillers = pool
		for p in pool:
			for s in range(seeds):
				var rng := RandomNumberGenerator.new()
				rng.seed = hash("%s|%d" % [p, s])
				var order: Array = [p]
				while order.size() < 4:
					order.append(fillers[rng.randi_range(0, fillers.size() - 1)])
				# Главный враг — на позиции s (насколько позволяют большие соседи).
				var me = order.pop_front()
				order.insert(mini(s, order.size()), me)
				var slots := _layout(order, p)
				var key := "enemy|%s|%s|%d" % [loc, p, s]
				out.append({"key": key, "location": loc, "enemies": slots, "heroes": _heroes_for(key)})
	return out

## Порядок врагов → 4 клетки (после большого — пустая), как layout() бота; главный враг остаётся.
func _layout(order: Array, must: String) -> Array[String]:
	var slots: Array[String] = []
	for e in order:
		var r := load(e) as CharacterResource
		var need := 2 if r.is_large else 1
		if slots.size() + need > 4:
			if e == must:
				# главный враг не влез — убираем соседей с конца
				while slots.size() + need > 4: slots.pop_back()
			else:
				continue
		slots.append(e)
		if r.is_large: slots.append("")
	while slots.size() < 4: slots.append("")
	if not slots.has(must):
		slots = [must, "", "", ""] as Array[String]
	return slots

func _heroes_for(key: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("heroes|" + key)
	var pool := _gods.duplicate()
	var team: Array = []
	for i in 4:
		team.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return team

func _scan(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	var stack := [dir_path]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(d):
			stack.append(d.path_join(sub))
		for f in DirAccess.get_files_at(d):
			var name := f.trim_suffix(".remap")
			if name.ends_with(".tres"):
				out.append(d.path_join(name))
	out.sort()
	return out

class BalanceBotPaths:
	const FIRST := "res://Missions/First_battle.tres"
