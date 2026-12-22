extends Node
## Для раннера: --full — все выборы всех сцен (--all); при нескольких процессах прогон
## делится на части (--shard=i/N). Раньше при одном процессе (Windows) --full не передавался.
const TIMEOUT_SEC := 1800.0
static func test_cases(full: bool, jobs: int) -> Array:
	var extra: Array = ["--all"] if full else []
	if jobs <= 1:
		return [{"args": extra}]
	var out: Array = []
	for i in jobs:
		out.append({"name": "%d/%d" % [i, jobs], "args": ["--shard=%d/%d" % [i, jobs]] + extra})
	return out
## Сквозная проверка на РЕАЛЬНЫХ данных и реальном пути выполнения:
## новая кампания (CampaignState.reset_all, как «Новая игра») -> реальные боги в отряде ->
## реальная mission_scene.tscn с каждой сценой проекта -> нажатие НАСТОЯЩИХ кнопок выбора и
## «Продолжить» -> проверка наград и эффектов -> если исход ведёт в бой: настоящий
## battle_scene.tscn, проверка баффов на бойцах и пассивки Тора -> победа штатным
## BattleOutcome._check_battle_end() -> возврат в миссию и проверка очередей.
## Запуск: godot --headless --path . res://_test/real_flow_test.tscn

var SQUAD := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]
const MISSION_BY_DIR := {
	"ArenaScenes": "res://Missions/Arena/Arena_Mission_2.tres", "CastleScenes": "res://Missions/Castle/castle_mission_2.tres",
	"CloudsScenes": "res://Missions/Clouds/clouds_mission_2.tres", "DepthsScenes": "res://Missions/Depths/depths_mission_2.tres",
	"DesertScenes": "res://Missions/Desert/desert_mission_2.tres", "GardenScenes": "res://Missions/Garden/garden_mission_2.tres",
	"HelheimScenes": "res://Missions/Helheim/helheim_mission_2.tres", "HellScenes": "res://Missions/Hell/hell_mission_2.tres",
	"IslandsScenes": "res://Missions/Islands/islands_mission_2.tres", "JungleScenes": "res://Missions/Jungle/jungle_mission_2.tres",
	"MarshScenes": "res://Missions/Marsh/marsh_mission_2.tres", "MountainsScenes": "res://Missions/Mountains/mountains_mission_2.tres",
	"ShipsScenes": "res://Missions/Ships/ships_mission_2.tres", "StarsScenes": "res://Missions/Stars/stars_mission_2.tres",
	"TunnelsScenes": "res://Missions/Tunnels/tunnels_mission_2.tres", "Scenes": "res://Missions/Stars/stars_mission_2.tres",
}
var fails := 0
var stats := {"grouped_skipped": 0, "cases": 0, "outcomes_covered": 0, "rewards": 0, "effects": 0, "battles": 0, "battle_buffs": 0, "thor_checks": 0, "skipped_disabled": 0}
var covered := {}
var all_outcomes := {}
var only: String = ""
var max_attempts := 16
## --shard=i/n: этот процесс проверяет каждую n-ю сцену, начиная с i (0 ≤ i < n), — чтобы
## гонять проверку в несколько процессов параллельно (Tools/run_real_flow.sh).
## Без --all исходы одного вида прогоняются один раз (см. _outcome_kind).
var exhaustive := false
var kinds_covered := {}
var shard_index := 0
var shard_count := 1

func _f(msg: String) -> void:
	fails += 1
	if fails <= 60:
		printerr("FAIL: ", msg)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
		if a.begins_with("--squad="): SQUAD = Array(a.trim_prefix("--squad=").split(","))
		if a.begins_with("--attempts="): max_attempts = int(a.trim_prefix("--attempts="))
		if a == "--all": exhaustive = true
		if a.begins_with("--shard="):
			var parts := a.trim_prefix("--shard=").split("/")
			shard_index = int(parts[0]); shard_count = maxi(1, int(parts[1]))
	# узел-драйвер должен пережить смену сцен: отвязываем его от current_scene
	get_tree().current_scene = null
	call_deferred("_run")

func _run() -> void:
	var templates_before := ResourceIntegrity.snapshot()  # «ресурс — только шаблон»
	var scenes := _list("res://Scenes")
	scenes.sort()
	# 1) Список прогонов — заранее и одинаково в каждом процессе: выбор берётся, если хотя
	#    бы один его исход — ещё не встречавшегося «вида» (_outcome_kind). Ошибка в коде вида
	#    проявилась бы на любом его исходе; данные КАЖДОГО исхода (ссылки, id, значения)
	#    проверяет быстрый mission_data_test, без прогона сцен. --all — все выборы.
	# 2) Процессы (--shard=i/N) делят уже отобранные прогоны, а не сцены, — виды не
	#    повторяются между процессами.
	var picked: Array = []  # [path, scene, choice_index]
	var kinds := {}
	for path in scenes:
		if only != "" and not (only.split(",") as Array).any(func(x): return path.find(x) >= 0): continue
		var sc = load(path)
		if not (sc is MissionSceneResource): continue
		for ci in sc.choices.size():
			var c = sc.choices[ci]
			if c == null: continue
			var outs := _outcomes_of(c)
			if outs.is_empty(): continue
			var new_kind := exhaustive
			for o in outs:
				all_outcomes[o] = path
				var k := _outcome_kind(c, o)
				if not kinds.has(k):
					kinds[k] = true
					new_kind = true
			if new_kind: picked.append([path, sc, ci])
			else: stats.grouped_skipped += outs.size()
	print("видов исходов: %d, прогонов: %d из выборов с исходами (процесс %d/%d)" % [kinds.size(), picked.size(), shard_index, shard_count])
	for pi in picked.size():
		if pi % shard_count != shard_index: continue
		var path: String = picked[pi][0]
		var sc = picked[pi][1]
		var ci: int = picked[pi][2]
		var c = sc.choices[ci]
		var outs := _outcomes_of(c)
		var has_check: bool = c.get("stat_check") != null
		var seen := {}
		for attempt in (max_attempts if has_check else 1):
			var res = await _run_case(path, sc, ci, attempt)
			if res == null: break
			seen[res] = true
			kinds_covered[_outcome_kind(c, res)] = true
			if seen.size() >= outs.size(): break
	var missing := 0
	for o in all_outcomes.keys():
		if not covered.has(o): missing += 1
	# Виды, которые ни один процесс не дошёл (кнопка выбора недоступна в новой кампании и т.п.).
	if shard_count == 1:
		var unreached: Array = kinds.keys().filter(func(k): return not kinds_covered.has(k))
		print("видов без прогона: %d" % unreached.size())
		for k in unreached: print("  вид без прогона: ", k)
	print("видов исходов проверено: %d" % kinds_covered.size())
	for line in ResourceIntegrity.diff(templates_before): fails += 1; print("FAIL: ", line)
	print("REAL FLOW: ", stats, " outcomes_total=", all_outcomes.size(), " not_reached=", missing, " FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)

func _outcomes_of(c) -> Array:
	var r := []
	for p in ["outcome", "success_outcome", "failure_outcome"]:
		var o = c.get(p)
		if o != null and not r.has(o): r.append(o)
	var fo = c.get("flag_outcomes")
	if fo is Dictionary:
		for k in fo.keys():
			if fo[k] != null and not r.has(fo[k]): r.append(fo[k])
	return r

# ------------------------------------------------------------------ один прогон выбора

func _new_campaign(scene_path: String) -> void:
	Engine.time_scale = 1.0
	CampaignState.reset_all()  # то же, что кнопка «Новая игра» (main_menu.gd)
	# игрок уже прошёл обучение боя (иначе подсказка ставит бой на паузу)
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	for g in SQUAD:
		CampaignState.add_god(g)
		var mx := CampaignState.gods.get_god_max_hp(g)
		CampaignState.gods.set_god_current_hp(g, int(mx / 2.0), mx)
	var heroes: Array[String] = []
	for g in SQUAD: heroes.append(g)
	# то же, что mission_select.gd::_start_selected_mission()
	MissionState.clear_mission_run()
	MissionState.run.heroes = heroes.duplicate()
	MissionState.run.heroes_set = true
	CombatManager.battle.heroes = heroes.duplicate()
	var dir := scene_path.get_base_dir().get_file()
	var mission: MissionResource = load(MISSION_BY_DIR.get(dir, MISSION_BY_DIR["Scenes"]))
	if mission == null or not MissionState.start_mission(mission, heroes):
		_f("миссия для %s не загрузилась" % scene_path)

func _wait_scene(pred: Callable, max_sec: float = 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(max_sec * 1000.0):
		await get_tree().process_frame
		if pred.call(): return true
	return pred.call()

func _run_case(path: String, sc, ci: int, attempt: int):
	_new_campaign(path)
	MissionState.set_current_scene(sc)
	get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	var ms = get_tree().current_scene
	if ms == null or not ms.has_method("_apply_outcome_effects"):
		_f("%s: mission_scene не загрузилась" % path); return null
	var buttons: Array = []
	for b in ms.choices_container.get_children():
		if b is Button and not b.is_queued_for_deletion(): buttons.append(b)
	# кнопки идут по порядку непустых выборов
	var idx := 0; var btn: Button = null
	for i in sc.choices.size():
		if sc.choices[i] == null: continue
		if i == ci: btn = buttons[idx] if idx < buttons.size() else null
		idx += 1
	if btn == null:
		_f("%s: нет кнопки выбора #%d" % [path, ci]); return null
	if btn.disabled:
		stats.skipped_disabled += 1; return null
	stats.cases += 1
	# какой исход выпадет (та же логика и тот же RNG, что у mission_scene._pick_outcome)
	var c = sc.choices[ci]
	var s := 1000 + attempt * 7919
	seed(s)
	var outcome = null
	if c.stat_check != null:
		var chance: float = c.stat_check.success_chance_percent(MissionState.run.heroes, MissionState.run.check_difficulty_delta)
		# Нужный исход — подбором зерна ГСЧ, а не повторами наугад: чётная попытка — успех,
		# нечётная — провал. Бросок делает сама игра (mission_scene._pick_outcome) тем же
		# randf() с этим зерном, так что путь выполнения настоящий; раньше при шансе 76%
		# провал искался до 16 полными прогонами сцены.
		var want_success := attempt % 2 == 0
		for k in 500:
			seed(s + k)
			if (randf() * 100.0 < chance) == want_success:
				s += k
				break
		seed(s)
		outcome = c.success_outcome if randf() * 100.0 < chance else c.failure_outcome
	else:
		outcome = c.outcome
		var fo = c.get("flag_outcomes")
		if fo is Dictionary:
			for k in fo.keys():
				if MissionState.run.flags.get(str(k), false): outcome = fo[k]; break
	seed(s)
	if outcome == null: return null
	var tag := "%s #%d [%s]" % [path.trim_prefix("res://Scenes/"), ci, outcome.resource_name if outcome.resource_name != "" else str(outcome.get_instance_id())]
	var pre := _snapshot()
	# ---- нажать настоящую кнопку выбора, затем «Продолжить»
	btn.pressed.emit()
	await get_tree().process_frame
	var cont: Button = null
	# Исход без текста сразу уводит в бой: экран миссии к этому кадру уже может быть освобождён.
	if is_instance_valid(ms):
		for b in ms.choices_container.get_children():
			if b is Button and not b.is_queued_for_deletion() and b.text == "Продолжить": cont = b
	if cont != null:
		cont.pressed.emit()
	# Случайный разговор богов на передышке (RandomDialoguePool): дочитываем его до конца,
	# дальше миссия продолжается штатно (колбэк конца диалога).
	if DialogueManager.is_active():
		print("RANDOM DIALOGUE ", MissionState.run.played_random_dialogues)
		DialogueManager._player._finish_dialogue()
		await get_tree().process_frame
	covered[outcome] = true
	print("COVERED ", outcome.resource_path)
	stats.outcomes_covered = covered.size()
	_check_rewards(tag, outcome, pre)
	var exp := _check_effects(tag, outcome, pre)
	# ---- бой
	if outcome.get("battle") != null and not bool(outcome.get("end_mission_as_failure")):
		var per := {}
		var team_n: int = CombatManager.battle.hero_buffs.size() + MissionState.run.team_buffs.size()
		for g in SQUAD:
			if CampaignState.gods.get_god_current_hp(g) > 0: per[g] = team_n
		for e in CombatManager.battle.target_effects + MissionState.run.target_buffs:
			if per.has(e["resource_path"]): per[e["resource_path"]] += (e.get("buffs", []) as Array).size()
		for g in CampaignState.permanent_god_buffs.keys():
			if per.has(g): per[g] += (CampaignState.permanent_god_buffs[g] as Array).size()
		# модификаторы боя самой сцены (UnitModifier.buffs) тоже накладываются как «Заклинание»
		for m in CombatManager.battle.hero_modifiers:
			if m == null: continue
			var nb: int = (m.buffs as Array).size()
			if int(m.target_position) <= 0:
				for g in per.keys(): per[g] += nb
			else:
				var gi: int = int(m.target_position) - 1
				if gi < SQUAD.size() and per.has(SQUAD[gi]): per[SQUAD[gi]] += nb
		exp["per_hero"] = per
		var ok = await _wait_scene(func(): return get_tree().current_scene is BattleScene)
		if not ok:
			_f(tag + ": бой не запустился"); return outcome
		await get_tree().process_frame
		await _check_battle(tag, get_tree().current_scene, exp)
	else:
		await get_tree().create_timer(0.9, true, false, true).timeout
	return outcome

# ------------------------------------------------------------------ снимки и проверки

func _snapshot() -> Dictionary:
	var hp := {}; var maj := {}
	for g in CampaignState.available_gods + _all_god_paths():
		hp[g] = CampaignState.gods.get_god_current_hp(g); maj[g] = MissionState.get_hero_majesty(g)
	var cur := {}
	for p in _all_currency_paths(): cur[p] = CampaignState.currencies.get_currency_amount(p)
	return {"hp": hp, "maj": maj, "treasury": CampaignState.treasury.duplicate(), "gods": CampaignState.available_gods.duplicate(),
		"cur": cur, "imm": MissionState.run.location_immunities.duplicate(),
		"q_team": CombatManager.battle.hero_buffs.size(), "q_team_end": MissionState.run.team_buffs.size(),
		"q_enemy": CombatManager.battle.enemy_buffs.size(), "q_target": CombatManager.battle.target_effects.duplicate(true),
		"q_target_end": MissionState.run.target_buffs.duplicate(true), "perm": CampaignState.permanent_god_buffs.duplicate(true)}

var _god_cache: Array = []
func _all_god_paths() -> Array:
	if _god_cache.is_empty():
		for d in DirAccess.get_directories_at("res://Gods"):
			for f in DirAccess.get_files_at("res://Gods/" + d):
				var p := "res://Gods/%s/%s" % [d, f]
				if f.ends_with(".tres") and load(p) is CharacterResource: _god_cache.append(p)
	return _god_cache

var _cur_cache: Array = []
func _all_currency_paths() -> Array:
	if _cur_cache.is_empty():
		for f in DirAccess.get_files_at("res://Essence"):
			if f.ends_with(".tres"): _cur_cache.append("res://Essence/" + f)
	return _cur_cache

func _check_rewards(tag: String, o, pre: Dictionary) -> void:
	var item_counts := {}
	var random_items := 0
	var cur_exp := {}
	for r in o.rewards:
		var rw := r as Reward
		if rw == null: continue
		stats.rewards += 1
		match rw.kind:
			Reward.Kind.LOCATION_IMMUNITY:
				for t in rw.location_immunity_tags:
					if MissionState.run.location_immunities.count(t) <= (pre.imm as Array).count(t): _f(tag + ": иммунитет не выдан: " + t)
			Reward.Kind.ITEM:
				if rw.resource != null: item_counts[rw.resource.resource_path] = int(item_counts.get(rw.resource.resource_path, 0)) + maxi(rw.amount, 1)
				else: random_items += maxi(rw.amount, 1)
			Reward.Kind.CURRENCY, Reward.Kind.ESSENCE:
				if rw.resource != null: cur_exp[rw.resource.resource_path] = int(cur_exp.get(rw.resource.resource_path, 0)) + rw.amount
			Reward.Kind.GOD:
				if rw.resource != null and not CampaignState.available_gods.has(rw.resource.resource_path): _f(tag + ": бог не выдан " + rw.resource.resource_path)
	for p in item_counts.keys():
		var got: int = CampaignState.treasury.count(p) - (pre.treasury as Array).count(p)
		if got != int(item_counts[p]): _f("%s: предмет %s выдан %d раз, ожидалось %d" % [tag, p.get_file(), got, int(item_counts[p])])
	var total_new: int = CampaignState.treasury.size() - (pre.treasury as Array).size()
	var fixed := 0
	for p in item_counts.keys(): fixed += int(item_counts[p])
	if total_new != fixed + random_items: _f("%s: в сокровищницу добавлено %d, ожидалось %d" % [tag, total_new, fixed + random_items])
	for p in cur_exp.keys():
		var want: int = maxi(0, int(pre.cur.get(p, 0)) + int(cur_exp[p]))
		if p == CampaignState.THOUGHTS_PATH:
			for e in o.effects:
				if e is ThoughtsDeltaEffect: want += e.amount
		if CampaignState.currencies.get_currency_amount(p) != want: _f("%s: валюта %s = %d, ожидалось %d" % [tag, p.get_file(), CampaignState.currencies.get_currency_amount(p), want])

## Сверка эффектов исхода с независимо посчитанным ожиданием. Возвращает ожидание для боя.
func _check_effects(tag: String, o, pre: Dictionary) -> Dictionary:
	var alive: Array = []
	for g in SQUAD:
		if int(pre.hp.get(g, 0)) > 0: alive.append(g)
	var exp_hp := {}; var exp_maj := {}
	for g in pre.hp.keys(): exp_hp[g] = int(pre.hp[g]); exp_maj[g] = int(pre.maj[g])
	var random_hp := false
	var team_once := 0; var team_end := 0; var enemy := 0; var random_buffs := 0
	var tgt_once := {}; var tgt_end := {}; var perm := {}; var tgt_hp_next := {}; var tgt_maj_next := {}
	for e in o.effects:
		if e == null: continue
		stats.effects += 1
		if e is EnemyBuffEffect: enemy += e.buffs.size(); continue
		if not (e is HeroTargetEffect): continue  # прочие эффекты не трогают HP/величие/очереди баффов
		var targets: Array = []; var is_random := false
		match e.target:
			HeroTargetEffect.Target.TEAM: targets = alive.duplicate()
			HeroTargetEffect.Target.SPECIFIC:
				if e.specific_god != null and not CampaignState.gods.is_god_dead(e.specific_god.resource_path): targets = [e.specific_god.resource_path]
			HeroTargetEffect.Target.RANDOM:
				if e.preferred_god != null and alive.has(e.preferred_god.resource_path): targets = [e.preferred_god.resource_path]
				else: is_random = true
			HeroTargetEffect.Target.STRONGEST_ATTACK: targets = [_best(alive, "damage")]
			HeroTargetEffect.Target.STRONGEST_ARMOR: targets = [_best(alive, "armor")]
		if e is HeroBuffEffect:
			var n: int = e.buffs.size()
			if e.target == HeroTargetEffect.Target.TEAM and e.duration != HeroBuffEffect.Duration.PERMANENT:
				if e.duration == HeroBuffEffect.Duration.UNTIL_MISSION_END: team_end += n
				else: team_once += n
			elif is_random: random_buffs += n
			else:
				for t in targets:
					var d: Dictionary = perm if e.duration == HeroBuffEffect.Duration.PERMANENT else (tgt_end if e.duration == HeroBuffEffect.Duration.UNTIL_MISSION_END else tgt_once)
					d[t] = int(d.get(t, 0)) + n
		elif e is HeroHpDeltaEffect:
			if e.immediate:
				if is_random: random_hp = true
				for t in targets:
					var mx := CampaignState.gods.get_god_max_hp(t)
					var pct: int = e.percent_delta
					if e.heal_item_bonus and CampaignState.gods.god_has_item_effect(t, "stone_face_bonus_heal"): pct += 2
					var amt: int = int(round(float(mx) * float(pct) / 100.0)) + e.flat_delta
					if amt == 0 and pct != 0: amt = 1 if pct > 0 else -1
					exp_hp[t] = clampi(int(exp_hp.get(t, 0)) + amt, 0, mx)
			else:
				for t in targets: tgt_hp_next[t] = int(tgt_hp_next.get(t, 0)) + e.percent_delta
		elif e is HeroMajestyDeltaEffect:
			if e.immediate:
				var tl: Array = SQUAD if e.target == HeroTargetEffect.Target.TEAM else targets
				for t in tl: exp_maj[t] = clampi(int(exp_maj.get(t, 0)) + e.delta, 0, 100)
			else:
				for t in targets: tgt_maj_next[t] = int(tgt_maj_next.get(t, 0)) + e.delta
	# немедленные HP / величие (кроме исходов с ещё не перенесёнными полями, меняющими HP)
	var other_hp_fields := false
	for e in o.effects:
		if e is GodBonusEffect and e.hp_percent_now != 0: other_hp_fields = true
	if not random_hp and not other_hp_fields:
		for g in exp_hp.keys():
			if CampaignState.gods.get_god_current_hp(g) != int(exp_hp[g]): _f("%s: HP %s = %d, ожидалось %d" % [tag, g.get_file(), CampaignState.gods.get_god_current_hp(g), int(exp_hp[g])])
	elif random_hp:
		var changed := 0
		for g in alive: if CampaignState.gods.get_god_current_hp(g) != int(pre.hp[g]): changed += 1
		if changed != 1: _f("%s: случайное изменение HP затронуло %d богов, ожидался 1" % [tag, changed])
	for g in exp_maj.keys():
		if MissionState.get_hero_majesty(g) != int(exp_maj[g]): _f("%s: величие %s = %d, ожидалось %d" % [tag, g.get_file(), MissionState.get_hero_majesty(g), int(exp_maj[g])])
	# очереди
	var rest_extra := 0
	for e in o.effects:
		if e is RestCounterEffect and e.delta > 0: rest_extra = 1
	var d_team: int = CombatManager.battle.hero_buffs.size() - int(pre.q_team)
	if d_team != team_once and d_team != team_once + rest_extra: _f("%s: баффы отряду на бой %d, ожидалось %d" % [tag, d_team, team_once])
	if MissionState.run.team_buffs.size() - int(pre.q_team_end) != team_end: _f("%s: баффы отряду до конца миссии %d, ожидалось %d" % [tag, MissionState.run.team_buffs.size() - int(pre.q_team_end), team_end])
	if CombatManager.battle.enemy_buffs.size() - int(pre.q_enemy) != enemy: _f("%s: баффы врагам %d, ожидалось %d" % [tag, CombatManager.battle.enemy_buffs.size() - int(pre.q_enemy), enemy])
	var got_once := _per_path(CombatManager.battle.target_effects, pre.q_target)
	var got_end := _per_path(MissionState.run.target_buffs, pre.q_target_end)
	var rnd_seen := 0
	for g in got_once.keys(): rnd_seen += int(got_once[g]) - int(tgt_once.get(g, 0))
	for g in got_end.keys(): rnd_seen += int(got_end[g]) - int(tgt_end.get(g, 0))
	if rnd_seen != random_buffs: _f("%s: адресные баффы не сходятся (лишних/недостающих %d, ожидалось случайных %d)" % [tag, rnd_seen, random_buffs])
	for g in perm.keys():
		var had: int = (pre.perm.get(g, []) as Array).size()
		if (CampaignState.permanent_god_buffs.get(g, []) as Array).size() - had != int(perm[g]): _f("%s: постоянные баффы %s" % [tag, g.get_file()])
	return {"enemy": CombatManager.battle.enemy_buffs.size()}

func _per_path(now: Array, before: Array) -> Dictionary:
	var r := {}
	for i in range(before.size(), now.size()):
		var e: Dictionary = now[i]
		r[e["resource_path"]] = int(r.get(e["resource_path"], 0)) + (e.get("buffs", []) as Array).size()
	return r

func _best(cands: Array, stat: String) -> String:
	var best := ""; var bv := -1
	for p in cands:
		var v: int = int(CampaignState.gods.load_character_resource(p).get(stat))
		if v > bv: bv = v; best = p
	return best

## Ожидаемое число баффов на бойце = то, что лежало в очередях перед боем.
var _queued_before_battle := {}

func _check_battle(tag: String, scn: BattleScene, exp: Dictionary) -> void:
	stats.battles += 1
	# состав боя: враги (HP/макс.) и баффы миссии на богах — для сверки со сценарием сцены
	var en: Array = []
	for e in scn.state.enemies_team:
		if e != null: en.append("%s %d/%d" % [e.unit_name, e.current_hp, e.max_hp])
	var hb := {}
	for h in scn.state.heroes_team:
		if h == null: continue
		for ae in h.active_effects:
			if ae.source_id == &"mission.spell":
				var k := "%s%+d/%dх" % [ae.stat, ae.value, ae.duration]
				hb[k] = int(hb.get(k, 0)) + 1
	print("BATTLE %s | enemies=%s | hero_mission_buffs=%s" % [tag, en, hb])
	# очереди одноразовых баффов должны быть израсходованы стартом боя
	if not CombatManager.battle.hero_buffs.is_empty() or not CombatManager.battle.enemy_buffs.is_empty() or not CombatManager.battle.target_effects.is_empty():
		_f(tag + ": очереди «на следующий бой» не израсходованы при старте боя")
	for t in ["desert", "hell", "island"]:
		if MissionState.run.location_immunities.has(t): _f(tag + ": иммунитет " + t + " не израсходован при старте боя")
	var spell_on_enemies := 0
	for e in scn.state.enemies_team:
		if e == null: continue
		for ae in e.active_effects:
			if ae.source_id == &"mission.spell": spell_on_enemies += 1
	var alive_enemies := 0
	for e in scn.state.enemies_team: if e != null and e.current_hp > 0: alive_enemies += 1
	if int(exp.enemy) > 0 and spell_on_enemies < int(exp.enemy): _f("%s: на врагах %d баффов миссии, ожидалось не меньше %d" % [tag, spell_on_enemies, int(exp.enemy)])
	for h in scn.state.heroes_team:
		if h == null: continue
		var n_spell := 0
		for ae in h.active_effects:
			if ae.source_id == &"mission.spell": n_spell += 1
		stats.battle_buffs += n_spell
		var want_n: int = int((exp.get("per_hero", {}) as Dictionary).get(h.source_resource_path, 0))
		if n_spell != want_n: _f("%s: на бойце %s баффов миссии %d, в очередях было %d" % [tag, h.source_resource_path.get_file(), n_spell, want_n])
		# ---- пассивка Тора в настоящем бою
		if h.special_effect_type == "thor_berserk" and h.current_hp > 0:
			stats.thor_checks += 1
			var b0: int = h.get_thor_berserk_bonus()
			var want0: int = int(floor(float(h.max_hp - h.current_hp) / float(h.max_hp) * 10.0) * 5.0)
			if b0 != want0: _f("%s: бонус Тора %d при HP %d/%d, ожидалось %d" % [tag, b0, h.current_hp, h.max_hp, want0])
			var d0: int = h.damage
			h.take_damage(int(h.max_hp * 0.2))
			if h.current_hp > 0 and h.get_thor_berserk_bonus() <= b0 and h.current_hp < h.max_hp * 0.9: _f(tag + ": бонус Тора не вырос после урона")
			if h.current_hp > 0 and h.damage - d0 != h.get_thor_berserk_bonus() - b0: _f(tag + ": атака Тора не изменилась вместе с бонусом")
			h.apply_stat_change("hp", h.max_hp)
			if h.get_thor_berserk_bonus() != 0: _f(tag + ": бонус Тора не исчез при полном HP")
	# ---- победа штатным кодом и возврат в миссию
	for e in scn.state.enemies_team:
		if e != null: e.current_hp = 0
	scn._outcome.check_battle_end()
	Engine.time_scale = 20.0
	var back = await _wait_scene(func(): return get_tree().current_scene != null and get_tree().current_scene.has_method("_apply_outcome_effects"), 8.0)
	Engine.time_scale = 1.0
	if not back: _f(tag + ": после победы не вернулись в миссию")
	await get_tree().process_frame

func _list(root: String) -> Array:
	var out := []
	for s in DirAccess.get_directories_at(root): out.append_array(_list(root + "/" + s))
	for f in DirAccess.get_files_at(root):
		if f.ends_with(".tres"): out.append(root + "/" + f)
	return out


## «Вид» исхода для группировки: что за выбор (проверка характеристики, флаги, нужный бог),
## какие виды эффектов (класс + режим) и наград, куда ведёт (сцена, та же сцена, бой —
## с модификаторами или без, провал миссии), есть ли постбоевые флаги.
func _outcome_kind(c, o) -> String:
	var parts: Array[String] = []
	parts.append("check" if c.stat_check != null else ("flags" if not (c.flag_outcomes as Dictionary).is_empty() else "plain"))
	if c.required_god != null: parts.append("god")
	var fx: Array[String] = []
	for e in o.effects:
		if e == null: continue
		var k := str(e.get_script().get_global_name())
		for mode in ["kind", "scope", "target"]:
			if mode in e: k += ":" + str(e.get(mode))
		fx.append(k)
	fx.sort()
	parts.append("fx=" + ",".join(fx))
	var rw: Array[String] = []
	for r in o.rewards:
		if r != null: rw.append(str(r.kind) + ("r" if r.use_random_item_type or r.use_random_item_rarity else ""))
	rw.sort()
	parts.append("rw=" + ",".join(rw))
	if o.end_mission_as_failure: parts.append("fail")
	elif o.restart_current_scene: parts.append("restart")
	elif o.battle != null:
		parts.append("battle" + ("+hm" if not o.battle.hero_modifiers.is_empty() else "") + ("+em" if not o.battle.enemy_modifiers.is_empty() else ""))
		if o.zero_hero_majesty_after_battle: parts.append("zero_maj")
		if o.restore_hero_hp_to_pre_battle_after_battle: parts.append("restore_hp")
	elif o.next_scene != null: parts.append("next")
	else: parts.append("end")
	return "|".join(parts)
