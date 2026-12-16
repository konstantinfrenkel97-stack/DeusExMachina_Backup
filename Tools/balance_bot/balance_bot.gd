extends Node

## Воркер бота баланса: прогоняет пачку боёв режима «Битва» без экрана и пишет результаты.
## Обычно запускается не вручную, а оркестратором Tools/balance_bot/balance_bot.py
## (он генерирует случайных противников, раздаёт задания нескольким воркерам и строит отчёт).
##
## Запуск (из корня проекта):
##   Godot_v4.6.3-stable_win64_console.exe --headless --path . res://Tools/balance_bot/balance_bot.tscn -- --catalog=<out.json>
##   Godot_v4.6.3-stable_win64_console.exe --headless --path . res://Tools/balance_bot/balance_bot.tscn -- --job=<job.json> --out=<results.jsonl>
## Через СЦЕНУ, а не --script: иначе не поднимутся автозагрузки (CombatManager и т.д.).

const BATTLE_SCENE := preload("res://Battle/battle_scene.tscn")
const BotBattleScene := preload("res://Tools/balance_bot/bot_battle_scene.gd")
const BotMissionScene := preload("res://Tools/balance_bot/bot_mission_scene.gd")
const BotPolicy := preload("res://Tools/balance_bot/bot_policy.gd")
const BattleSetupScript := preload("res://battle_setup.gd")

const GODS_DIR := "res://Gods/"
const SPELLS_DIR := "res://Spells/"
## Сколько кадров максимум ждём один бой (ход врага ≈ 1–2 кадра) — дальше бой считается зависшим.
const MAX_FRAMES_PER_BATTLE := 20000
## Ускорение игрового времени: паузы между ходами врагов (create_timer) истекают за 1 кадр.
const TIME_SCALE := 100000.0
const FIRST_BATTLE_MISSION := "res://Missions/First_battle.tres"
## Сколько выборов максимум в одной миссии — случайный выбор может долго ходить по циклам
## вроде «Отдохнуть ещё немного»; дальше миссия считается зависшей.
const MAX_MISSION_STEPS := 200


func _ready() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	Engine.max_fps = 0
	Engine.max_physics_steps_per_frame = 1
	# Без окна (--headless) движок по умолчанию спит ~7 мс между кадрами — бою это не нужно.
	OS.low_processor_usage_mode_sleep_usec = 0
	Engine.set_meta(RealTimeWait.INSTANT_META, true)
	# Только в памяти этого процесса — GameSettings сохраняет файл лишь из панели настроек.
	GameSettings.battle_speed = TIME_SCALE
	var code := 0
	if args.has("catalog"):
		code = _write_catalog(str(args["catalog"]))
	elif args.has("job"):
		code = await _run_job(str(args["job"]), str(args.get("out", "")))
	else:
		printerr("balance_bot: нужен --catalog=<file> или --job=<file> --out=<file>")
		code = 2
	get_tree().quit(code)


func _parse_args(raw: PackedStringArray) -> Dictionary:
	var out := {}
	for a in raw:
		if a.begins_with("--"):
			var eq := a.find("=")
			if eq > 0:
				out[a.substr(2, eq - 2)] = a.substr(eq + 1)
			else:
				out[a.substr(2)] = true
	return out


# ══════════════════════════════════════════════
#  Каталог: боги, локации с пулами врагов, заклинания
# ══════════════════════════════════════════════

func _write_catalog(out_path: String) -> int:
	var gods: Array = []
	for path in _scan_characters(GODS_DIR):
		var res := CampaignState.gods.load_character_resource(path)
		if res == null or res.is_enemy:
			continue
		var d := _character_dict(path, res)
		d["priority_positions"] = Array(res.priority_positions)
		d["role"] = res.role_description
		var abilities: Array = []
		for ab in res.active_abilities:
			if ab != null:
				abilities.append(_ability_dict(ab, false))
		if res.ultimate_ability != null:
			abilities.append(_ability_dict(res.ultimate_ability, true))
		d["abilities"] = abilities
		gods.append(d)
	var locations: Array = []
	for loc in BattleSetupScript.LOCATIONS:
		var enemies: Array = []
		for path in _scan_characters(str(loc["enemy_dir"])):
			var res := load(path) as CharacterResource
			if res == null:
				continue
			var d := _character_dict(path, res)
			d["is_large"] = res.is_large
			d["danger_level"] = res.danger_level
			d["is_boss"] = res.is_boss
			d["is_nemesis"] = res.is_nemesis
			d["has_ai"] = res.ai_script != null
			var abilities: Array = []
			for ab in res.active_abilities:
				if ab != null:
					abilities.append(_ability_dict(ab, false))
			d["abilities"] = abilities
			enemies.append(d)
		locations.append({"id": loc["id"], "name": loc["name"], "category": loc["category"],
			"rule": str(BattleScene.LOCATION_RULE_TEXT.get(str(loc["id"]), "")), "enemies": enemies})
	var spells: Array = []
	for path in _scan_files(SPELLS_DIR, ".tres"):
		var sp := load(path) as SpellResource
		if sp != null:
			spells.append({"path": path, "name": sp.spell_name, "cost": sp.fantasy_cost,
				"target_type": sp.target_type, "effects": Array(sp.effect_types),
				"flat_damage": sp.flat_damage, "location": sp.required_location_id})
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		printerr("balance_bot: не удалось записать ", out_path)
		return 1
	var missions := _mission_catalog()
	f.store_string(JSON.stringify({"gods": gods, "locations": locations, "spells": spells, "missions": missions}, "\t"))
	print("balance_bot: каталог записан — богов %d, локаций %d, миссий %d" % [gods.size(), locations.size(), missions.size()])
	return 0


## Все миссии кампании (вступительная + по две на локацию) и граф их сцен: варианты,
## проверки, исходы (бой, переход, провал, эффекты) — чтобы отчёт мог подписать выборы и бои.
func _mission_catalog() -> Array:
	var entries: Array = [{"path": FIRST_BATTLE_MISSION, "kind": "first", "loc_name": ""}]
	for loc_name in CampaignState.LOCATION_TO_WELCOME_MISSION.keys():
		entries.append({"path": CampaignState.LOCATION_TO_WELCOME_MISSION[loc_name], "kind": "welcome", "loc_name": loc_name})
		if CampaignState.LOCATION_TO_MISSION_2.has(loc_name):
			entries.append({"path": CampaignState.LOCATION_TO_MISSION_2[loc_name], "kind": "mission_2", "loc_name": loc_name})
	var out: Array = []
	for e in entries:
		var m := load(str(e["path"])) as MissionResource
		if m == null:
			printerr("balance_bot: не удалось загрузить миссию ", e["path"])
			continue
		var main_scenes: Array = []
		var queue: Array = []
		for s in m.scenes:
			if s != null:
				main_scenes.append(_scene_key(s))
				queue.append(s)
		var scenes: Array = []
		var seen := {}
		while not queue.is_empty():
			var s: MissionSceneResource = queue.pop_front()
			var key := _scene_key(s)
			if seen.has(key):
				continue
			seen[key] = true
			var choices: Array = []
			for c in s.choices:
				if c == null:
					continue
				var outs: Array = []
				for pair in [["outcome", c.outcome], ["success", c.success_outcome], ["failure", c.failure_outcome]]:
					if pair[1] != null:
						outs.append(_outcome_dict(str(pair[0]), pair[1], queue))
				for flag in c.flag_outcomes.keys():
					var fo = c.flag_outcomes[flag]
					if fo is MissionOutcome:
						outs.append(_outcome_dict("flag:" + str(flag), fo, queue))
				if c.next_scene != null:
					queue.append(c.next_scene)
				var cd := {"text": c.choice_text, "required_god": c.required_god.resource_path if c.required_god != null else "",
					"outcomes": outs}
				if c.stat_check != null:
					cd["check"] = {"stat": c.stat_check.display_stat(), "difficulty": c.stat_check.difficulty,
						"coefficient": c.stat_check.coefficient}
				if c.formation != null or c.launch_battle:
					cd["legacy_battle"] = _formation_names(c.formation)
				choices.append(cd)
			scenes.append({"key": key, "title": s.scene_title, "choices": choices})
		out.append({"path": e["path"], "kind": e["kind"], "name": m.mission_name, "location": m.get_location_id(),
			"loc_name": e["loc_name"], "required_god": m.get_required_god_path(), "main_scenes": main_scenes,
			"scenes": scenes})
	return out


func _scene_key(s: MissionSceneResource) -> String:
	return s.resource_path if s.resource_path != "" else "%s#%d" % [s.scene_title, s.get_instance_id()]


func _formation_names(formation) -> Array:
	var names: Array = []
	if formation == null:
		return names
	for e in formation.get_enemies():
		names.append((e as CharacterResource).unit_name if e is CharacterResource else "")
	return names


## Поля MissionOutcome, которые не являются эффектами (текст, переходы, служебные поля Resource).
const _OUTCOME_SKIP_FIELDS := ["result_text", "next_scene", "battle", "script", "resource_name",
	"resource_path", "resource_local_to_scene", "resource_scene_unique_id"]

## Исход варианта: бой, переход и все ненулевые эффекты (поля MissionOutcome).
func _outcome_dict(kind: String, o: MissionOutcome, queue: Array) -> Dictionary:
	var d := {"kind": kind}
	if o.battle != null:
		d["battle"] = _formation_names(o.battle.formation)
		d["battle_location"] = o.battle.location_id
		d["enemy_modifiers"] = o.battle.enemy_modifiers.size()
		d["hero_modifiers"] = o.battle.hero_modifiers.size()
	if o.next_scene != null:
		d["next"] = _scene_key(o.next_scene)
		queue.append(o.next_scene)
	var effects := {}
	for prop in o.get_property_list():
		if not (int(prop.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var prop_name := str(prop.get("name", ""))
		if prop_name in _OUTCOME_SKIP_FIELDS:
			continue
		var v = o.get(prop_name)
		if v is bool:
			if v:
				effects[prop_name] = true
		elif v is int or v is float:
			if v != 0:
				effects[prop_name] = v
		elif v is String:
			if v != "":
				effects[prop_name] = v
		elif v is Array:
			if prop_name == "effects":
				var list: Array = []
				for e in v:
					if e is MissionEffect:
						list.append(_effect_dict(e))
				if not list.is_empty():
					effects[prop_name] = list
			elif not v.is_empty():
				effects[prop_name] = v.size()
		elif v is Resource:
			effects[prop_name] = v.resource_path if v.resource_path != "" else true
	d["effects"] = effects
	return d


## Эффект исхода для карты миссий: класс и все его НЕнулевые настройки.
func _effect_dict(e: MissionEffect) -> Dictionary:
	var d := {"type": str(e.get_script().get_global_name())}
	for prop in e.get_property_list():
		if not (int(prop.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v = e.get(prop.name)
		if v is bool or v is int or v is float or v is String:
			if v:
				d[prop.name] = v
		elif v is Array:
			if not v.is_empty():
				var items: Array = []
				for x in v:
					items.append(MissionEffect.describe_buff(x).text if x is BuffEntry else str(x))
				d[prop.name] = items
		elif v is Resource:
			d[prop.name] = v.resource_path if v.resource_path != "" else str(v)
	return d


func _character_dict(path: String, res: CharacterResource) -> Dictionary:
	return {"path": path, "name": res.unit_name, "max_hp": res.max_hp, "damage": res.damage,
		"armor": res.armor, "initiative": res.initiative, "accuracy": res.accuracy,
		"evasion": res.evasion, "crit_chance": res.crit_chance, "passive": res.special_effect_type,
		"actions_per_round": res.actions_per_round}


func _ability_dict(ab: AbilityResource, is_ultimate: bool) -> Dictionary:
	return {"name": ab.name, "ultimate": is_ultimate, "target_type": ab.target_type,
		"damage_modifier": ab.damage_modifier, "majesty_cost": ab.majesty_cost,
		"majesty_gain": ab.majesty_gain, "effects": Array(ab.effect_types),
		"usable_from": Array(ab.usable_from_positions), "targetable": Array(ab.targetable_positions),
		"is_stance": ab.is_stance, "description": ab.description}


func _scan_characters(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	for path in _scan_files(dir_path, ".tres"):
		var res = load(path)
		if res is CharacterResource:
			out.append(path)
	out.sort()
	return out


func _scan_files(dir_path: String, ext: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				out.append_array(_scan_files(full, ext))
			elif entry.ends_with(ext) or entry.ends_with(ext + ".remap"):
				out.append(full.replace(".remap", ""))
		entry = dir.get_next()
	dir.list_dir_end()
	return out


# ══════════════════════════════════════════════
#  Задание: список боёв
# ══════════════════════════════════════════════

func _run_job(job_path: String, out_path: String) -> int:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(job_path))
	if not (parsed is Dictionary):
		printerr("balance_bot: не удалось прочитать задание ", job_path)
		return 1
	var job: Dictionary = parsed
	var out := FileAccess.open(out_path, FileAccess.WRITE)
	if out == null:
		printerr("balance_bot: не удалось открыть ", out_path)
		return 1
	var policy = BotPolicy.new()
	policy.mode = str(job.get("mode", "learned"))
	policy.learn = bool(job.get("learn", false))
	policy.temperature = float(job.get("temperature", 1.0))
	policy.lr = float(job.get("lr", 0.05))
	policy.spells_enabled = bool(job.get("spells", true))
	policy.load_file(str(job.get("policy_in", "")))
	var max_rounds := int(job.get("max_rounds", 60))
	var log_first := int(job.get("log_battles", 0))
	var log_dir := str(job.get("log_dir", ""))
	var battles: Array = job.get("battles", [])
	# "missions" — каждый элемент задания — прохождение миссии (см. _run_mission), а не один бой.
	var missions := str(job.get("kind", "battles")) == "missions"
	var choices: Dictionary = job.get("choices", {})
	_choice_mode = str(choices.get("mode", "random"))
	_choice_temp = float(choices.get("temperature", 0.0))
	_choice_epsilon = float(choices.get("epsilon", 0.0))
	_choice_values = choices.get("values", {})
	_choice_default = float(choices.get("default", 0.5))
	var started := Time.get_ticks_msec()
	var counts := {"win": 0, "loss": 0, "timeout": 0, "stalled": 0, "error": 0}
	for i in range(battles.size()):
		var b: Dictionary = battles[i]
		var want_log := i < log_first and log_dir != ""
		var res: Dictionary
		if missions:
			res = await _run_mission(b, policy, max_rounds, want_log)
		else:
			res = await _run_battle(b, policy, max_rounds, want_log)
		counts[res["result"]] = int(counts.get(res["result"], 0)) + 1
		if want_log and res.has("log"):
			var lf := FileAccess.open(log_dir.path_join("battle_%d.log" % int(b.get("id", i))), FileAccess.WRITE)
			if lf != null:
				lf.store_string("\n".join(res["log"]))
			res.erase("log")
		out.store_line(JSON.stringify(res))
		out.flush()
		if (i + 1) % 25 == 0:
			var el := float(Time.get_ticks_msec() - started) / 1000.0
			print("balance_bot: %d/%d боёв, %.1f с (%.2f с/бой) %s" % [i + 1, battles.size(), el, el / float(i + 1), str(counts)])
	out.flush()
	var policy_out := str(job.get("policy_out", ""))
	if policy_out != "":
		policy.save_file(policy_out)
	print("balance_bot: готово — %d боёв за %.1f с %s" % [battles.size(), float(Time.get_ticks_msec() - started) / 1000.0, str(counts)])
	return 0


func _run_battle(b: Dictionary, policy, max_rounds: int, want_log: bool) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	# Все поля задания боя (id, team, enemies, location, tag, …) возвращаются как есть.
	var base: Dictionary = b.duplicate()
	base["id"] = int(b.get("id", -1))
	CombatManager.clear_selection()
	if not BattleSetupScript.apply_location_to_combat_manager(str(b.get("location", ""))):
		base["result"] = "error"
		base["error"] = "unknown location"
		return base
	var heroes: Array[String] = ["", "", "", ""]
	var enemies: Array[String] = ["", "", "", ""]
	var team: Array = b.get("team", [])
	var foes: Array = b.get("enemies", [])
	for i in range(4):
		heroes[i] = str(team[i]) if i < team.size() else ""
		enemies[i] = str(foes[i]) if i < foes.size() else ""
	CombatManager.battle.heroes = heroes
	CombatManager.battle.enemies = enemies

	policy.banned = Array(b.get("ban", []))
	var res: Dictionary = await _play_battle(policy, max_rounds, want_log)
	res.merge(base)
	res["ms"] = Time.get_ticks_msec() - t0
	return res


## Играет один бой по тому, что уже лежит в CombatManager (отряды, локация, модификаторы).
## after_battle(scene, res) вызывается, пока сцена боя ещё жива (возврат в миссию).
func _play_battle(policy, max_rounds: int, want_log: bool, after_battle: Callable = Callable()) -> Dictionary:
	policy.begin_episode()
	var scene = BATTLE_SCENE.instantiate()
	scene.set_script(BotBattleScene)
	scene.install_bot_modules(policy, max_rounds, want_log)
	add_child(scene)
	var frames := 0
	while not scene.bot_finished and frames < MAX_FRAMES_PER_BATTLE:
		await get_tree().process_frame
		frames += 1
	var res: Dictionary = scene.bot_collect_result()
	if want_log:
		res["log"] = Array(scene.bot_log)
	res["turns"] = scene.bot_turn_requests
	# Пара кадров, чтобы отложенные ходы врагов (await create_timer) увидели конец боя.
	for _i in range(3):
		await get_tree().process_frame
	if after_battle.is_valid():
		after_battle.call(scene, res)
	scene.queue_free()
	await get_tree().process_frame

	var reward := _reward(res)
	if res["result"] != "stalled":
		policy.end_episode(reward)
	else:
		policy.begin_episode()
	res["frames"] = frames
	return res


# ══════════════════════════════════════════════
#  Миссии: случайные ответы, бои — ботом
# ══════════════════════════════════════════════

## Проходит миссию отрядом m["team"] (4 пути богов по позициям) с чистого листа кампании
## (боги 1 уровня, без артефактов и забвения). В каждой сцене выбирается случайный ДОСТУПНЫЙ
## вариант (как кнопки в игре: «нужен бог» — только если он в отряде), бои играет бот.
## Вся логика исходов — настоящая mission_scene.gd (через bot_mission_scene.gd).
func _run_mission(m: Dictionary, policy, max_rounds: int, want_log: bool) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var res: Dictionary = m.duplicate()
	res["id"] = int(m.get("id", -1))
	var mission := load(str(m.get("mission", ""))) as MissionResource
	if mission == null:
		res["result"] = "error"
		res["end"] = "error"
		res["error"] = "mission not found"
		return res
	_reset_campaign_for_mission()
	var team: Array[String] = ["", "", "", ""]
	var raw_team: Array = m.get("team", [])
	for i in range(4):
		team[i] = str(raw_team[i]) if i < raw_team.size() else ""
	CombatManager.mission_heroes = team.duplicate()
	CombatManager.mission_heroes_set = true
	CombatManager.battle.heroes = team.duplicate()
	if not MissionState.start_mission(mission, team):
		res["result"] = "error"
		res["end"] = "error"
		res["error"] = "start_mission failed"
		return res
	policy.banned = []
	var ms = BotMissionScene.new()
	var steps: Array = []
	var battles: Array = []
	var log_lines: Array = []
	var end := ""
	ms.bot_enter()
	while ms.bot_action != "finish":
		if steps.size() >= MAX_MISSION_STEPS:
			end = "stuck"
			break
		if ms.bot_action == "battle":
			var b := await _run_mission_battle(policy, max_rounds, want_log, steps.size() - 1)
			if want_log and b.has("log"):
				log_lines.append("──── Бой %d: %s ────" % [battles.size() + 1, ", ".join(b.get("enemy_names", []))])
				log_lines.append_array(b["log"])
				b.erase("log")
			battles.append(b)
			if b["result"] == "timeout":
				end = "battle_timeout"
			elif b["result"] != "win" and b["result"] != "loss":
				end = "error"
			if end != "":
				break
			ms.bot_enter()
			continue
		if ms.bot_action != "choose":
			end = "error"
			res["error"] = "unexpected bot_action '%s'" % ms.bot_action
			break
		var scene_res: MissionSceneResource = MissionState.current_scene
		if scene_res == null:
			end = "dead_end"
			break
		var all_choices: Array = []
		var available: Array = []
		for c in scene_res.choices:
			if c == null:
				continue
			all_choices.append(c)
			if ms.bot_is_choice_available(c):
				available.append(c)
		if available.is_empty():
			end = "dead_end"
			res["dead_end_scene"] = _scene_key(scene_res)
			break
		var choice = _pick_choice(str(m.get("mission", "")), scene_res, available, all_choices)
		var step := {
			"scene": _scene_key(scene_res), "title": scene_res.scene_title, "si": MissionState.current_scene_index,
			"choice": all_choices.find(choice), "text": choice.choice_text,
			"avail": available.size(), "total": all_choices.size(),
		}
		ms.bot_choose(choice)
		if not ms.bot_last_check.is_empty():
			step["check"] = ms.bot_last_check.duplicate()
		step["then"] = ms.bot_action
		steps.append(step)
		if want_log:
			log_lines.append("[%s] → «%s»%s" % [scene_res.scene_title, choice.choice_text,
				(" (проверка %s %.0f%%: %s)" % [step["check"]["stat"], step["check"]["chance"], "успех" if step["check"]["success"] else "провал"]) if step.has("check") else ""])
	if end == "":
		end = ms.bot_end_reason
	else:
		# Прохождение оборвал бот (бой упёрся в лимит раундов, зацикливание и т.п.) — для статистики
		# это провал миссии, и забвение за миссию начисляется так же, как при любом её конце.
		ms._apply_mission_end_forgetting()
	res["end"] = end
	res["result"] = "win" if end == "victory" else ("error" if end in ["error", "stuck", "dead_end"] else "loss")
	res["steps"] = steps
	res["battles"] = battles
	res["heroes"] = _mission_heroes_summary(team)
	res["flags"] = MissionState.mission_flags.keys()
	var rewards: Array = []
	for r in MissionState.granted_rewards:
		rewards.append({"kind": int(r.get("kind", -1)), "path": str(r.get("resource_path", "")), "amount": int(r.get("amount", 1))})
	res["rewards"] = rewards
	if want_log:
		log_lines.append("Итог миссии: %s (%s)" % [res["result"], end])
		res["log"] = log_lines
	ms.free()
	res["ms"] = Time.get_ticks_msec() - t0
	return res


## Как игрок выбирает вариант в сцене (задание "choices"):
##   "random" — любой доступный вариант с равной вероятностью;
##   "value"  — по ценности: для варианта с проверкой шанс × V(успех) + (1 − шанс) × V(провал),
##              шанс — тот же, что игрок видит на кнопке; без проверки — V(исход). V — доля
##              успешных миссий после этого исхода (считает оркестратор по прошлым прохождениям,
##              ключ "миссия|позиция сцены|сцена|номер варианта|success/failure/outcome").
##              temperature 0 — всегда лучший вариант, > 0 — softmax (обычно лучший, но не всегда);
##              epsilon — доля случайных выборов (разведка при уточнении ценностей).
var _choice_mode := "random"
var _choice_temp := 0.0
var _choice_epsilon := 0.0
var _choice_values: Dictionary = {}
var _choice_default := 0.5

func _pick_choice(mission_path: String, scene_res: MissionSceneResource, available: Array, all_choices: Array):
	if _choice_mode != "value" or available.size() == 1 or randf() < _choice_epsilon:
		return available[randi() % available.size()]
	# Ключ — миссия, позиция сцены в ней и сама сцена: одна и та же сцена (патруль) в начале
	# и в конце миссии стоит по-разному.
	var base := "%s|%d|%s" % [mission_path, MissionState.current_scene_index, _scene_key(scene_res)]
	var evs: Array = []
	var best := -INF
	for c in available:
		var k := "%s|%d|" % [base, all_choices.find(c)]
		var ev: float
		if c.stat_check != null:
			var p: float = c.stat_check.success_chance_percent(MissionState.selected_heroes, MissionState.pending_check_difficulty_delta) / 100.0
			ev = p * float(_choice_values.get(k + "success", _choice_default)) \
				+ (1.0 - p) * float(_choice_values.get(k + "failure", _choice_default))
		else:
			ev = float(_choice_values.get(k + "outcome", _choice_default))
		evs.append(ev)
		best = maxf(best, ev)
	if _choice_temp <= 0.001:
		var top: Array = []
		for i in range(available.size()):
			if evs[i] >= best - 1e-9:
				top.append(available[i])
		return top[randi() % top.size()]
	var weights: Array = []
	var total := 0.0
	for ev in evs:
		var w := exp((float(ev) - best) / _choice_temp)
		weights.append(w)
		total += w
	var r := randf() * total
	for i in range(available.size()):
		r -= float(weights[i])
		if r <= 0.0:
			return available[i]
	return available[available.size() - 1]


## Бой миссии: CombatManager уже подготовлен mission_scene.gd::_prepare_direct_battle().
## После боя — возврат в миссию, как в игре (BotOutcome.bot_return_to_mission).
func _run_mission_battle(policy, max_rounds: int, want_log: bool, step_index: int) -> Dictionary:
	var hp_start := {}
	var heroes: Array = []
	for i in range(CombatManager.battle.heroes.size()):
		var path := str(CombatManager.battle.heroes[i]).strip_edges()
		heroes.append(path)
		if path != "":
			hp_start[path] = [CampaignState.gods.get_god_current_hp(path), CampaignState.gods.get_god_max_hp(path)]
	var enemies: Array = Array(CombatManager.battle.enemies).duplicate()
	var enemy_names: Array = []
	for p in enemies:
		var e: CharacterResource = null
		if str(p) != "":
			e = load(str(p)) as CharacterResource
		enemy_names.append(e.unit_name if e != null else "")
	var location := CombatManager.selected_location_id
	var res: Dictionary = await _play_battle(policy, max_rounds, want_log, func(scene, r: Dictionary):
		var outcome = scene._outcome
		var result := str(r.get("result", ""))
		if result == "win" or result == "loss":
			outcome.bot_return_to_mission(result == "win")
	)
	# Из статистики юнитов оставляем только богов — по миссиям нужна выживаемость отряда.
	var hero_units: Array = []
	for u in res.get("units", []):
		if not bool(u.get("enemy", false)) and not bool(u.get("summon", false)):
			hero_units.append({"path": u.get("path", ""), "pos": u.get("pos", -1), "alive": u.get("alive", false),
				"hp_end": u.get("hp_end", 0), "max_hp": u.get("max_hp", 0), "dmg": u.get("dmg_dealt", 0),
				"heal": u.get("heal_done", 0), "taken": u.get("dmg_taken", 0), "kills": u.get("kills", 0)})
	var out := {
		"step": step_index, "heroes": heroes, "enemies": enemies, "enemy_names": enemy_names,
		"location": location, "result": res.get("result", ""), "rounds": res.get("rounds", 0),
		"hero_hp_frac": res.get("hero_hp_frac", 0.0), "enemy_hp_frac": res.get("enemy_hp_frac", 0.0),
		"hp_start": hp_start, "units": hero_units, "frames": res.get("frames", 0),
	}
	if res.has("log"):
		out["log"] = res["log"]
	return out


## Состояние отряда в конце миссии: HP, забвение, гибель (в миссии и окончательная), величие.
func _mission_heroes_summary(team: Array[String]) -> Dictionary:
	var out := {}
	for path in team:
		if path == "":
			continue
		var stats: Dictionary = MissionState.hero_battle_stats.get(path, {})
		out[path] = {
			"hp": CampaignState.gods.get_god_current_hp(path), "max_hp": CampaignState.gods.get_god_max_hp(path),
			"forgetting": CampaignState.gods.get_god_forgetting_level(path),
			"fallen": CombatManager.mission_dead_heroes.has(path), "dead": CampaignState.gods.is_god_dead(path),
			"majesty": MissionState.get_hero_majesty(path),
			"dealt": int(stats.get("dealt", 0)), "taken": int(stats.get("taken", 0)), "healed": int(stats.get("healed", 0)),
		}
	return out


## Чистый лист кампании перед каждой миссией: прохождения не влияют друг на друга.
## Всё — только в памяти процесса воркера (сохранения игрока не трогаются).
func _reset_campaign_for_mission() -> void:
	CampaignState.reset_all()
	CampaignState.defeated_nemeses.clear()
	CampaignState.pending_nemesis_buffs.clear()
	CampaignState.pending_nemesis_enemy_effects.clear()
	CombatManager.reset_mission()
	CombatManager.clear_selection()
	MissionState.clear_mission_run()
	MissionState.pending_campaign_dialogue_path = ""


## Награда для обучения политики: победа 0.5..1 (чем больше HP осталось у богов — тем
## выше), поражение -0.5..-1 (чем больше HP осталось у врагов — тем ниже).
func _reward(res: Dictionary) -> float:
	var hero_frac := float(res.get("hero_hp_frac", 0.0))
	var enemy_frac := float(res.get("enemy_hp_frac", 0.0))
	match str(res.get("result", "")):
		"win":
			return 0.5 + 0.5 * hero_frac
		"loss":
			return -0.5 - 0.5 * enemy_frac
		"timeout":
			return 0.5 * (hero_frac - enemy_frac) - 0.25
	return 0.0
