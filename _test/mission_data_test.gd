extends Node
## Быстрая проверка ДАННЫХ всех миссий без прогона сцен (секунды, а не минуты).
## Каждый исход каждой сцены: эффекты (MissionEffect.validate — у каждого вида свои правила),
## награды (есть ресурс нужного типа), бой (построение и враги существуют, локация известна),
## переходы (сцены загружаются), выбор (нужный бог, проверка характеристики).
## Это вторая половина группировки real_flow_test: тот прогоняет по одному исходу каждого
## ВИДА через настоящие кнопки (код вида), а этот — данные КАЖДОГО исхода.
var fails := 0
var checked := {"scenes": 0, "choices": 0, "outcomes": 0, "effects": 0, "rewards": 0, "battles": 0}
func _f(m): fails += 1; if fails <= 80: print("FAIL: ", m)

func _ready():
	var files: Array[String] = []
	_walk("res://Scenes", files)
	files.sort()
	for f in files:
		var sc = load(f)
		if not (sc is MissionSceneResource): continue
		checked.scenes += 1
		for ci in sc.choices.size():
			var c: MissionChoice = sc.choices[ci]
			if c == null: continue
			checked.choices += 1
			var where := "%s #%d" % [f.trim_prefix("res://Scenes/"), ci]
			if c.required_god != null and not GameRegistry.has(c.required_god.id): _f(where + ": нужный бог без id")
			if c.stat_check != null and (c.success_outcome == null or c.failure_outcome == null):
				_f(where + ": проверка характеристики без исхода успеха или провала")
			var outs := {}
			for o in [c.outcome, c.success_outcome, c.failure_outcome]:
				if o != null: outs[o] = true
			for k in c.flag_outcomes:
				if not (c.flag_outcomes[k] is MissionOutcome): _f(where + ": флаг %s ведёт не к исходу" % k)
				else: outs[c.flag_outcomes[k]] = true
			for o in outs: _check_outcome(where, o)
	# Обязательный бог — только у 1-й, 5-й и 10-й миссии локации (решение владельца).
	# Номер миссии — по имени файла: welcome_* = 1, *_mission_N = N.
	var mfiles: Array[String] = []
	_walk("res://Missions", mfiles)
	var with_god := 0
	for f in mfiles:
		var m = load(f)
		if not (m is MissionResource) or m.get_required_god_path() == "": continue
		with_god += 1
		var base := f.get_file().get_basename().to_lower()
		var n := 1 if base.begins_with("welcome") else int(base.get_slice("_mission_", 1)) if base.contains("_mission_") else -1
		if not [1, 5, 10].has(n): _f("%s: обязательный бог у миссии №%d (можно только у 1, 5, 10)" % [f, n])
	print("миссий с обязательным богом: ", with_god)
	print("проверено: ", checked)
	if checked.outcomes < 500: _f("слишком мало исходов (%d) — сцены не нашлись?" % checked.outcomes)
	print("MISSION DATA TEST FAILS=", fails)
	get_tree().quit(fails)

func _check_outcome(where: String, o: MissionOutcome) -> void:
	checked.outcomes += 1
	for i in o.effects.size():
		var e: MissionEffect = o.effects[i]
		if e == null: _f(where + ": пустой эффект #%d" % i); continue
		checked.effects += 1
		for err in e.validate(): _f("%s: %s: %s" % [where, e.get_script().get_global_name(), err])
	for r in o.rewards:
		if r == null: _f(where + ": пустая награда"); continue
		checked.rewards += 1
		var random_item: bool = r.kind == Reward.Kind.ITEM and (r.use_random_item_type or r.use_random_item_rarity)
		if r.kind != Reward.Kind.LOCATION_IMMUNITY and r.resource == null and not random_item:
			_f(where + ": награда без ресурса")
		# Отрицательная валюта — цена выбора (заплатить мысли), это допустимо.
		if r.amount == 0 or (r.amount < 0 and r.kind != Reward.Kind.CURRENCY): _f(where + ": награда с количеством %d" % r.amount)
	if o.battle != null:
		checked.battles += 1
		if o.battle.formation == null: _f(where + ": бой без построения")
		elif o.battle.formation.get("enemies") is Array:
			var any := false
			for en in o.battle.formation.enemies:
				if en != null: any = true
			if not any: _f(where + ": в построении нет врагов")
		if o.battle.location_id != "" and not Locations.exists(StringName(o.battle.location_id)): _f(where + ": неизвестная локация боя " + o.battle.location_id)
	if o.end_mission_as_failure and (o.battle != null or o.next_scene != null): _f(where + ": провал миссии вместе с переходом")

func _walk(dir: String, out: Array[String]) -> void:
	for d in DirAccess.get_directories_at(dir): _walk(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tres"): out.append(dir.path_join(f))
