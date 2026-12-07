extends Node
## Сравнение «старый механизм vs новый» для способностей, переведённых на стандартные поля
## AbilityResource (hit_dot_* / crit_stun_*).
##
## Для каждой способности: настоящий battle_scene.tscn, настоящие ресурсы бойцов (владелец
## способности + реальные союзники/боги), настоящий вход BattleAbilities._use_ability() —
## тот же, что зовут ИИ (battle_ai.gd) и выбор цели игроком (battle_targeting.gd).
## Бой прогоняется дважды: BattleAbilities.use_standard_mechanisms = false (старые ветки по
## ability_marker) и = true (общий обработчик). Одинаковые seed перед каждым применением;
## после каждого применения и каждого тика периодического урона снимается полное состояние
## всех бойцов (HP, статы, позиции, оглушение, active_effects) — последовательности обязаны
## совпасть побайтно.
##
## Запуск: godot --headless --path . res://_test/ability_equiv_test.tscn [-- --casts=N]

const HEROES := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]

# ability, владелец, сторона владельца, остальные бойцы его стороны (реальные юниты,
# включая тех, чьи пассивки влияют на механизм: Кикимора/Самди — длительность, Мучитель — реген)
var CASES := [
	["res://Nemesis/Sea/Islands/Yamatano_Orochi/snake_bite.tres", "res://Nemesis/Sea/Islands/Yamatano_Orochi/Orochi.tres", "enemy", []],
	["res://Gods/Osiris/Scorching_light.tres", "res://Gods/Osiris/Osiris.tres", "hero", ["res://Gods/Samdi/Samdi.tres", "res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres"]],
	["res://Enemies/Sky/Stars/Scorpio/poison_sting.tres", "res://Enemies/Sky/Stars/Scorpio/scorpio.tres", "enemy", ["res://Enemies/Forest/Marsh/Kikimora/kikimora.tres"]],
	["res://Enemies/Dungeon/Hell/Hellhound/teeth.tres", "res://Enemies/Dungeon/Hell/Hellhound/hellhound.tres", "enemy", ["res://Enemies/Dungeon/Hell/Tormentor/Tormentor.tres"]],
	["res://Enemies/Dungeon/Tunnels/Dwarf_smith/forge_flame.tres", "res://Enemies/Dungeon/Tunnels/Dwarf_smith/dwarf_smith.tres", "enemy", ["res://Enemies/Dungeon/Hell/Tormentor/Tormentor.tres"]],
	["res://Enemies/Sky/Mountains/Oni_sorcerer/oni_fiery_palms.tres", "res://Enemies/Sky/Mountains/Oni_sorcerer/oni_sorcerer.tres", "enemy", []],
	["res://Enemies/Sea/Depths/Nanahue/flesh_tear.tres", "res://Enemies/Sea/Depths/Nanahue/Nanahue.tres", "enemy", []],
	["res://Enemies/Civilization/Castle/Jester/poison_dagger.tres", "res://Enemies/Civilization/Castle/Jester/Jester.tres", "enemy", []],
	["res://Enemies/Forest/Garden/Thorn_fairy/itching_powder.tres", "res://Enemies/Forest/Garden/Thorn_fairy/thorn_fairy.tres", "enemy", []],
	["res://Enemies/Civilization/Arena/Gladiator/blade_dance.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "enemy", []],
	["res://Enemies/Forest/Jungle/Naga_warrior/tail_strike.tres", "res://Enemies/Forest/Jungle/Naga_warrior/naga_warrior.tres", "enemy", []],
	["res://Enemies/Sea/Islands/Lava_boar/tusk_lift.tres", "res://Enemies/Sea/Islands/Lava_boar/lava_boar.tres", "enemy", []],
	["res://Enemies/Civilization/Castle/Princess/hysteria.tres", "res://Enemies/Civilization/Castle/Princess/Princess.tres", "enemy", []],
]
# противники для бога-владельца (Осирис)
const HERO_CASE_ENEMIES := ["res://Enemies/Dungeon/Hell/Hellhound/hellhound.tres", "res://Enemies/Civilization/Castle/Jester/Jester.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Sky/Stars/Scorpio/scorpio.tres"]

var casts := 120
var fails := 0

func _f(msg: String) -> void:
	fails += 1
	printerr("FAIL: ", msg)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--casts="): casts = int(a.trim_prefix("--casts="))
	get_tree().current_scene = null
	call_deferred("_run")

func _run() -> void:
	for c in CASES:
		var ab: AbilityResource = load(c[0])
		if ab == null or not (ab.has_standard_hit_dot() or ab.has_standard_crit_stun()):
			_f("%s: способность не загрузилась или без стандартных полей" % c[0]); continue
		var r: Dictionary = await _battle(c)
		if r.is_empty(): continue
		var o: Array = r.old.trace; var n: Array = r.new.trace
		var diverge := -1
		for i in maxi(o.size(), n.size()):
			if i >= o.size() or i >= n.size() or o[i] != n[i]: diverge = i; break
		var cov: Dictionary = r.new.cov
		print("RESULT %-22s states=%d/%d | casts=%d hits=%d misses=%d dot_applied=%d stuns=%d ticks=%d deaths=%d | %s" % [
			ab.name, o.size(), n.size(), cov.casts, cov.hits, cov.casts - cov.hits, cov.dots, cov.stuns, cov.ticks, cov.deaths,
			"IDENTICAL" if diverge < 0 else "DIFF @%d" % diverge])
		if diverge >= 0:
			_f("%s: расхождение на шаге %d\n  old: %s\n  new: %s" % [ab.name, diverge, o[diverge] if diverge < o.size() else "<нет>", n[diverge] if diverge < n.size() else "<нет>"])
		if r.old.cov != r.new.cov: _f("%s: разная статистика old=%s new=%s" % [ab.name, r.old.cov, r.new.cov])
		if ab.has_standard_hit_dot() and cov.dots == 0: _f(ab.name + ": периодический урон ни разу не наложен — механизм не проверен")
		if ab.has_standard_crit_stun() and cov.stuns == 0: _f(ab.name + ": стан при крите ни разу не сработал — механизм не проверен")
	BattleAbilities.use_standard_mechanisms = true
	print("ABILITY EQUIV: cases=%d FAILS=%d" % [CASES.size(), fails])
	get_tree().quit(1 if fails > 0 else 0)

func _battle(c: Array) -> Dictionary:
	Engine.time_scale = 1.0
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array = HEROES.duplicate()
	var enemies: Array = []
	if c[2] == "hero":
		heroes = [c[1]] + c[3]
		enemies = HERO_CASE_ENEMIES.duplicate()
	else:
		enemies = [c[1]] + c[3]
	for g in heroes: CampaignState.add_god(g)
	var hs: Array[String] = []
	for g in heroes: hs.append(g)
	CombatManager.selected_heroes = hs
	var es: Array[String] = ["", "", "", ""]
	for i in enemies.size(): es[i] = enemies[i]
	CombatManager.selected_enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	if not (scn is BattleScene):
		_f("%s: battle_scene не загрузился" % c[1]); return {}
	# Дальше — синхронно в одном кадре: ход ИИ/таймеры не вмешиваются. Оба режима стартуют
	# из одного и того же сохранённого состояния этого боя.
	var saved := _save(scn)
	BattleAbilities.use_standard_mechanisms = false
	var old_run := _casts(scn, c)
	_restore(scn, saved)
	BattleAbilities.use_standard_mechanisms = true
	var new_run := _casts(scn, c)
	if old_run.is_empty() or new_run.is_empty(): return {}
	scn.state.battle_running = false
	await get_tree().process_frame
	return {"old": old_run, "new": new_run}

func _casts(scn, c: Array) -> Dictionary:
	var ab: AbilityResource = load(c[0])
	var owner_team: Array = scn.state.heroes_team if c[2] == "hero" else scn.state.enemies_team
	var other_team: Array = scn.state.enemies_team if c[2] == "hero" else scn.state.heroes_team
	var owner: Combatant = null
	for u in owner_team:
		if u != null and u.source_resource_path == c[1]: owner = u; break
	if owner == null:
		_f("%s: владелец не найден в бою" % c[1]); return {}
	var targets: Array = []
	for u in other_team: if u != null: targets.append(u)
	var trace: Array = [_state(scn)]
	var cov := {"casts": 0, "hits": 0, "dots": 0, "stuns": 0, "ticks": 0, "deaths": 0}
	for k in casts:
		# цели и владелец живы и здоровы перед каждым применением (одинаково в обоих режимах):
		# так способность применяется много раз без смертей/перестроений команды
		owner.current_hp = owner.max_hp
		var target: Combatant = targets[k % targets.size()]
		target.current_hp = target.max_hp
		if k % 2 == 0 and target.is_stunned: target.is_stunned = false
		# Реплики богов зависят от реального времени (пауза после прошлой реплики) и при
		# этом тратят randf()/randi() — блокируем их, иначе ряд случайных чисел у «старого»
		# и «нового» прогона расходится в зависимости от загрузки машины.
		scn._voice_line_busy_until_msec = 1 << 62
		seed(7000 + k)
		var before_dots := _count(target, "periodic_damage")
		var was_stunned: bool = target.is_stunned
		var hp_before: int = target.current_hp
		scn._abilities.use_ability(owner, target, ab)
		cov.casts += 1
		if target.current_hp < hp_before: cov.hits += 1
		if target.current_hp <= 0: cov.deaths += 1
		if _count(target, "periodic_damage") > before_dots: cov.dots += 1
		if target.is_stunned and not was_stunned: cov.stuns += 1
		trace.append(_state(scn))
		# каждые 3 применения — настоящий тик периодического урона у всех бойцов
		if k % 3 == 2:
			for u in targets + [owner]:
				if u.current_hp > 0 and _count(u, "periodic_damage") > 0:
					u.trigger_periodic_damage_now(); cov.ticks += 1
			trace.append(_state(scn))
	return {"trace": trace, "cov": cov}

## Полное состояние боя: все script-переменные сцены и каждого бойца (массивы/словари — копии).
func _save(scn) -> Dictionary:
	var units := {}
	for u in scn.state.heroes_team + scn.state.enemies_team:
		if u != null and not units.has(u): units[u] = _props(u)
	return {"scene": _props(scn), "state": _props(scn.state), "units": units}

func _props(o: Object) -> Dictionary:
	var d := {}
	for p in o.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
		var v = o.get(p.name)
		d[p.name] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	return d

func _restore(scn, saved: Dictionary) -> void:
	for k in saved.scene: _assign(scn, k, saved.scene[k])
	for k in saved.state: _assign(scn.state, k, saved.state[k])
	for u in saved.units:
		for k in saved.units[u]: _assign(u, k, saved.units[u][k])

func _assign(o: Object, k: String, v) -> void:
	o.set(k, v.duplicate(true) if (v is Array or v is Dictionary) else v)

func _count(u: Combatant, stat: String) -> int:
	var n := 0
	for e in u.active_effects:
		if e is Dictionary and e.get("stat", "") == stat: n += 1
	return n

func _crit_count(scn) -> int:
	# по журналу боя: строки урона с пометкой крита
	var n := 0
	var lines = scn.get("_combat_log_history")
	if lines is Array:
		for l in lines: if str(l).findn("крит") >= 0: n += 1
	return n

func _state(scn) -> String:
	var parts: Array = []
	for side in [scn.state.heroes_team, scn.state.enemies_team]:
		for u in side:
			if u == null: parts.append("-"); continue
			var effs: Array = []
			for e in u.active_effects:
				if e is Dictionary:
					var d := {}
					for key in e.keys():
						var v = e[key]
						d[key] = (v.unit_name if v is Combatant else str(v)) if v is Object else v
					effs.append(d)
				else:
					effs.append(str(e))
			parts.append(var_to_str([u.unit_name, u.position_index, u.current_hp, u.max_hp, u.damage, u.armor,
				u.accuracy, u.evasion, u.is_stunned, effs]))
	return "|".join(parts)
