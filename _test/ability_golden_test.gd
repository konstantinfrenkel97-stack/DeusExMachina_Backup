extends Node
## Для раннера: эталон долгий (~6 мин).
const TIMEOUT_SEC := 1800.0
## «Золотой эталон» поведения ВСЕХ способностей (разбор _use_ability).
##
## Для каждой способности каждого настоящего бойца (Gods/, Enemies/, Nemesis/) — настоящий
## battle_scene.tscn с владельцем способности в своей команде и настоящими противниками,
## настоящий вход BattleAbilities._use_ability() (тот же, что у ИИ и игрока). Перед каждым
## применением — одинаковый seed и одинаковое восстановление HP; после каждого применения
## снимается полное состояние всех бойцов (все script-поля) и новые строки журнала боя.
##
##   --record=user://ability_golden.json   записать эталон (до рефакторинга)
##   --compare=user://ability_golden.json  сравнить с эталоном (после) — FAILS=число расхождений
##   без аргументов — сравнить с хэшами эталона в репозитории (HASHES_PATH): так тест идёт в
##       общем прогоне. Расхождение называет способность; подробности — --record/--compare
##       на старом и новом коде.
##   --record-hashes  записать хэши эталона в HASHES_PATH (после намеренной правки механики)
##   --only=подстрока                      только способности/владельцы с этой подстрокой
##   --casts=N                             применений на способность (по умолчанию 12)

const HERO_FILLERS := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]
const ENEMY_FILLERS := ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Castle/Jester/Jester.tres", "res://Enemies/Dungeon/Hell/Hellhound/hellhound.tres", "res://Enemies/Sky/Stars/Scorpio/scorpio.tres"]

var casts := 12
var only := ""
var record_path := ""
var compare_path := ""
const HASHES_PATH := "res://_test/data/golden/ability_golden_hashes.json"
var hashes_mode := "compare"  # compare | record | off
var fails := 0

func _f(m: String) -> void:
	fails += 1
	print("FAIL: ", m)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--casts="): casts = int(a.substr(8))
		elif a.begins_with("--only="): only = a.substr(7)
		elif a.begins_with("--record="): record_path = a.substr(9)
		elif a.begins_with("--compare="): compare_path = a.substr(10)
		elif a == "--record-hashes": hashes_mode = "record"
	if hashes_mode == "compare" and (record_path != "" or compare_path != "" or only != ""): hashes_mode = "off"
	# Журнал боя — часть эталона: всегда на русском, какой бы язык ни был в настройках.
	Localization.set_language("ru")
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

var _templates_before := {}

func _run() -> void:
	_templates_before = ResourceIntegrity.snapshot()  # «ресурс — только шаблон»
	var cases := _collect_cases()
	print("GOLDEN cases=%d casts=%d" % [cases.size(), casts])
	var golden := {}
	if compare_path != "":
		var txt := FileAccess.get_file_as_string(compare_path)
		golden = JSON.parse_string(txt) if txt != "" else {}
		if golden == null or golden.is_empty():
			_f("эталон не прочитан: " + compare_path)
			_end(); return
	var out := {}
	var n := 0
	for c in cases:
		n += 1
		var key: String = c.ability + " @ " + c.owner
		var trace: Array = await _battle(c)
		out[key] = trace
		if compare_path != "":
			if not golden.has(key):
				print("NEW (нет в эталоне) ", key)
				continue
			var g: Array = golden[key]
			var d := -1
			for i in maxi(g.size(), trace.size()):
				if i >= g.size() or i >= trace.size() or str(g[i]) != str(trace[i]): d = i; break
			if d >= 0:
				_f("%s: расхождение на шаге %d\n  было:  %s\n  стало: %s" % [key, d,
					str(g[d]).left(900) if d < g.size() else "<нет>", str(trace[d]).left(900) if d < trace.size() else "<нет>"])
		if n % 25 == 0:
			print("  ... %d/%d" % [n, cases.size()])
	if compare_path != "":
		for k in golden.keys():
			if not out.has(k) and (only == "" or str(k).contains(only)): _f("в прогоне нет способности из эталона: " + str(k))
	if hashes_mode != "off":
		var hashes := {}
		for k in out: hashes[k] = JSON.stringify(out[k]).sha256_text()
		if hashes_mode == "record":
			DirAccess.make_dir_recursive_absolute(HASHES_PATH.get_base_dir())
			var fh := FileAccess.open(HASHES_PATH, FileAccess.WRITE)
			fh.store_string(JSON.stringify(hashes, "\t", true))
			fh.close()
			print("GOLDEN хэши записаны: %s (%d)" % [HASHES_PATH, hashes.size()])
		else:
			var ref = JSON.parse_string(FileAccess.get_file_as_string(HASHES_PATH))
			if not (ref is Dictionary): _f("нет хэшей эталона " + HASHES_PATH)
			else:
				for k in ref:
					if not hashes.has(k): _f("в прогоне нет способности из эталона: " + str(k))
					elif hashes[k] != ref[k]: _f("%s: поведение изменилось (хэш эталона не совпал)" % k)
				for k in hashes:
					if not ref.has(k): _f("способности нет в эталоне: %s — перезапишите хэши (--record-hashes)" % k)
	if record_path != "":
		var fa := FileAccess.open(record_path, FileAccess.WRITE)
		fa.store_string(JSON.stringify(out))
		fa.close()
		print("GOLDEN записан: %s (%d способностей)" % [ProjectSettings.globalize_path(record_path), out.size()])
	_end()

func _end() -> void:
	if not _templates_before.is_empty():
		for line in ResourceIntegrity.diff(_templates_before): _f(line)
	print("ABILITY GOLDEN FAILS=", fails)
	get_tree().quit(0)

## Все способности всех настоящих бойцов.
func _collect_cases() -> Array:
	var files: Array = []
	for root in ["res://Gods", "res://Enemies", "res://Nemesis"]:
		_walk(root, files)
	files.sort()
	var cases: Array = []
	var seen := {}
	for f in files:
		var res = load(f)
		if not (res is CharacterResource):
			continue
		var abilities: Array = []
		for ab in res.active_abilities:
			if ab != null: abilities.append(ab)
		if res.ultimate_ability != null and not abilities.has(res.ultimate_ability):
			abilities.append(res.ultimate_ability)
		var is_god: bool = str(f).begins_with("res://Gods")
		for ab in abilities:
			var key := "%s|%s" % [ab.resource_path, f]
			if seen.has(key): continue
			seen[key] = true
			if only != "" and not (str(ab.resource_path).contains(only) or str(f).contains(only) or str(ab.ability_marker).contains(only)):
				continue
			cases.append({"ability": str(ab.resource_path), "owner": f, "hero": is_god})
	return cases

func _walk(dir: String, out: Array) -> void:
	var da := DirAccess.open(dir)
	if da == null: return
	for f in da.get_files():
		if f.ends_with(".tres"): out.append(dir.path_join(f))
	for d in da.get_directories():
		_walk(dir.path_join(d), out)

func _battle(c: Dictionary) -> Array:
	Engine.time_scale = 1.0
	# Сид и до подготовки кампании: у некоторых богов (Шива) характеристики
	# случайны уже при добавлении в ростер.
	seed(4242)
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var heroes: Array = []
	var enemies: Array = []
	if c.hero:
		heroes.append(c.owner)
		for g in HERO_FILLERS:
			if heroes.size() < 4 and g != c.owner: heroes.append(g)
		enemies = ENEMY_FILLERS.duplicate()
	else:
		heroes = HERO_FILLERS.duplicate()
		enemies.append(c.owner)
		for e in ENEMY_FILLERS:
			if enemies.size() < 4 and e != c.owner: enemies.append(e)
	for g in heroes: CampaignState.add_god(g)
	var hs: Array[String] = []
	for g in heroes: hs.append(g)
	CombatManager.battle.heroes = hs
	var es: Array[String] = ["", "", "", ""]
	for i in enemies.size(): es[i] = enemies[i]
	CombatManager.battle.enemies = es
	# Сид — в момент входа сцены боя в дерево (до её _ready): старт боя (порядок ходов,
	# случайные пассивки) не зависит от того, сколько кадров прошло до загрузки.
	# Сразу после _ready боя — стоп: ход ИИ (по таймеру) не должен успеть сработать до
	# первого снимка, сколько бы кадров ни прошло.
	var seeder := func(n: Node) -> void:
		if n is BattleScene:
			seed(12345)
			n.ready.connect(func(): n.state.battle_running = false, CONNECT_ONE_SHOT)
	get_tree().node_added.connect(seeder)
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	get_tree().node_added.disconnect(seeder)
	if not (scn is BattleScene):
		_f("%s: battle_scene не загрузился" % c.owner); return []
	# Дальше всё синхронно в одном кадре: ход ИИ и таймеры не вмешиваются.
	scn.state.battle_running = false
	var ab: AbilityResource = load(c.ability)
	var own_team: Array = scn.state.heroes_team if c.hero else scn.state.enemies_team
	var other_team: Array = scn.state.enemies_team if c.hero else scn.state.heroes_team
	var owner: Combatant = null
	for u in own_team:
		if u != null and u.source_resource_path == c.owner: owner = u; break
	if owner == null:
		_f("%s: владелец не найден в бою" % c.owner); return []
	# Шива: удача случайна в начале каждого раунда (battle_turns._start_new_round) — момент
	# этого броска зависит от кадров загрузки; фиксируем одинаково для обоих прогонов.
	for u in scn.state.heroes_team + scn.state.enemies_team:
		if u != null and u.unit_id == &"shiva":
			u.base_crit_chance = 0.15
	var trace: Array = [_state(scn)]
	for k in casts:
		for u in scn.state.heroes_team + scn.state.enemies_team:
			if u != null:
				u.current_hp = u.max_hp
				if k % 2 == 0: u.is_stunned = false
		owner.current_majesty = 100
		var target: Combatant = _pick_target(ab, owner, own_team, other_team, k)
		seed(9000 + k)
		scn._combat_log_lines.clear()
		scn._abilities.use_ability(owner, target, ab)
		trace.append(_state(scn) + " ## " + "\n".join(scn._combat_log_lines))
		if k % 3 == 2:
			seed(9500 + k)
			for u in scn.state.heroes_team + scn.state.enemies_team:
				if u != null and u.current_hp > 0: u.trigger_periodic_damage_now()
			trace.append(_state(scn))
	scn.state.battle_running = false
	return trace

func _pick_target(ab: AbilityResource, owner: Combatant, own_team: Array, other_team: Array, k: int) -> Combatant:
	var pool: Array = []
	match ab.target_type:
		"Self":
			return owner
		"Ally", "All_Allies":
			for u in own_team: if u != null and u.current_hp > 0: pool.append(u)
		_:
			for u in other_team: if u != null and u.current_hp > 0: pool.append(u)
	if pool.is_empty(): return owner
	return pool[k % pool.size()]

func _state(scn) -> String:
	var parts: Array = []
	for side in [scn.state.heroes_team, scn.state.enemies_team]:
		for u in side:
			if u == null: parts.append("-"); continue
			var d := {}
			for p in u.get_property_list():
				if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
				if IGNORED_FIELDS.has(p.name): continue
				var v = u.get(p.name)
				# Поля комбинаций богов (GodCombo) — в эталон только если не по умолчанию:
				# эталон записан до них, а в его боях комбинаций нет.
				if COMBO_DEFAULTS.has(p.name) and v == COMBO_DEFAULTS[p.name]: continue
				if p.name == "active_effects": v = _canon_sources(v)
				elif p.name == "_turn_start_effects": v = v.filter(func(e): return not e.display_only)
				d[p.name] = _plain(v, 0)
			# Состояние особых механик (Combatant.mech) — тоже состояние боя; раньше лежало
			# в метаданных и в эталон не попадало.
			for p in u.mech.get_property_list():
				if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
					d["mech." + p.name] = _plain(u.mech.get(p.name), 0)
			parts.append(JSON.stringify(d, "", true))
	return "|".join(parts)

## Служебные поля, которых нет в старом коде (id юнита, исходное имя): не влияют на механику.
const IGNORED_FIELDS := ["unit_id", "_source_unit_name", "ai", "_last_debuff_block_text", "mech"]
const SOURCE_KEYS := ["source_ability", "source_id"]
const COMBO_DEFAULTS := {"combo_damage_mult": 1.0, "combo_no_majesty": false, "combo_hp_per_round": 0,
	"combo_lifesteal_percent": 0, "combo_double_action": false, "combo_extra_action_used": false,
	"combo_crit_heal_percent": 0, "combo_attack_ally_damage": 0}

## Источник эффекта сравнивается по СТРУКТУРЕ, а не по значению: у каждого бойца источники
## нумеруются по порядку первого появления (#0, #1…). Так эталон, записанный, когда в эффекте
## лежал текст («Грациозная осанка»), сравним с кодом, где лежит id (unicorn.graceful_posture),
## но любое изменение группировки (какие эффекты считаются одним источником) будет видно.
func _canon_sources(effects) -> Array:
	var out: Array = []
	var seen := {}
	for e in effects:
		# Записи «только для показа» (прежние ауры Тора) — не состояние боя: эталон их не учитывает.
		if e is BattleEffect and e.display_only:
			continue
		if e is BattleEffect:
			e = e.to_dict()
		if e is Dictionary:
			var c: Dictionary = e.duplicate()
			for k in SOURCE_KEYS:
				if c.has(k):
					var key := str(c[k])
					if not seen.has(key): seen[key] = "#%d" % seen.size()
					c.erase(k)
					c["source"] = seen[key]
			out.append(c)
		else:
			out.append(e)
	return out

func _plain(v, depth: int):
	if depth > 4: return "…"
	if v is Combatant: return "<%s>" % v.unit_name
	if v is BattleEffect: return "<display>" if v.display_only else _plain(v.to_dict(), depth)
	if v is Resource: return "<res %s>" % (v.resource_path if v.resource_path != "" else v.get_class())
	if v is Object: return "<obj %s>" % v.get_class()
	if v is Array:
		var a := []
		for x in v: a.append(_plain(x, depth + 1))
		return a
	if v is Dictionary:
		var d := {}
		for key in v.keys(): d[str(_plain(key, depth + 1))] = _plain(v[key], depth + 1)
		return d
	if v is float: return snappedf(v, 0.0001)
	if v == null or v is bool or v is int or v is String: return v
	return str(v)
