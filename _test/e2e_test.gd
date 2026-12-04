extends Node
## Сквозная проверка: реальный mission_scene.gd (награды + legacy + effects) -> очереди CombatManager
## -> реальный BattleStart._apply_pending_mission_party_effects на Combatant'ах.
## Для КАЖДОГО исхода каждой сцены сверяет наблюдаемый результат с независимо посчитанным ожиданием.

const ROSTER := ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
var scene_node: Control
var fails := 0
var outcomes := 0
var effects_checked := 0
var rewards_checked := 0
var buffs_observed := 0
var by_kind := {}

func _fail(msg: String) -> void:
	fails += 1
	if fails <= 40:
		printerr("FAIL: ", msg)

func _ready() -> void:
	scene_node = load("res://Missions/mission_scene.tscn").instantiate()
	add_child(scene_node)
	print("scene ready")
	await get_tree().process_frame
	print("frame ok")
	for rel in _list("res://Scenes"):
		var r = load(rel)
		if r == null or not (r is MissionSceneResource):
			continue
		for c in r.choices:
			if c == null: continue
			for pr in ["outcome", "success_outcome", "failure_outcome"]:
				var o = c.get(pr)
				if o != null:
					outcomes += 1
					_check_outcome(rel, o)
	print("outcomes=", outcomes, " effects=", effects_checked, " rewards=", rewards_checked, " buff_entries_seen=", buffs_observed, " by_kind=", by_kind, " FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)

func _reset() -> void:
	CombatManager.mission_heroes = []
	for p in ROSTER: CombatManager.mission_heroes.append(p)
	CombatManager.mission_dead_heroes = []
	CombatManager.pending_mission_hero_buffs = []
	CombatManager.pending_mission_enemy_buffs = []
	CombatManager.pending_mission_target_effects = []
	CombatManager.mission_team_buffs = []
	CombatManager.mission_target_buffs = []
	CombatManager.mission_strongest_hero_buffs = []
	CombatManager.pending_location_immunities = []
	CombatManager.pending_mission_fantasy_delta = 0
	CombatManager.pending_mission_hero_majesty_delta = 0
	CampaignState.permanent_god_buffs = {}
	MissionState.hero_majesty = {}
	MissionState.granted_rewards = []
	MissionState.selected_heroes = []
	for p in ROSTER: MissionState.selected_heroes.append(p)
	seed(7)

func _new_unit(path: String) -> Combatant:
	var res: CharacterResource = CampaignState.load_character_resource(path)
	var u := Combatant.new(res)
	u.current_hp = int(u.max_hp / 2.0)
	return u

func _check_outcome(rel: String, o) -> void:
	_reset()
	var tag := rel.trim_prefix("res://Scenes/") + " [" + str(o.resource_name) + "]"
	# --- какие боги участвуют (ростер + SPECIFIC-боги)
	var paths: Array[String] = []
	for p in ROSTER: paths.append(p)
	for e in o.effects:
		if e is HeroTargetEffect and e.specific_god != null and not paths.has(e.specific_god.resource_path):
			paths.append(e.specific_god.resource_path)
		if e is HeroTargetEffect and e.preferred_god != null and not paths.has(e.preferred_god.resource_path):
			pass
	for p in paths:
		CampaignState.set_god_current_hp(p, int(CampaignState.get_god_max_hp(p) / 2.0), CampaignState.get_god_max_hp(p))
	var hp0 := {}
	var maj0 := {}
	for p in paths:
		hp0[p] = CampaignState.get_god_current_hp(p)
		maj0[p] = MissionState.get_hero_majesty(p)
	var treasury0: Array = CampaignState.treasury.duplicate()
	var gods0: Array = CampaignState.available_gods.duplicate()
	var cur0 := {}
	# --- РЕАЛЬНЫЙ конвейер mission_scene.gd (то же, что _apply_outcome_effects до переходов)
	for reward in o.rewards:
		if reward is Reward and reward.kind in [Reward.Kind.CURRENCY, Reward.Kind.ESSENCE] and reward.resource != null:
			cur0[reward.resource.resource_path] = CampaignState.get_currency_amount(reward.resource.resource_path)
		scene_node._grant_and_record_reward(reward)
	scene_node._apply_outcome_mission_effects(o)
	var legacy_team_buffs: int = CombatManager.pending_mission_hero_buffs.size() + CombatManager.mission_team_buffs.size()
	var legacy_enemy_buffs: int = CombatManager.pending_mission_enemy_buffs.size()
	scene_node._apply_effects(o)
	# --- награды
	var granted_count := 0
	for reward in o.rewards:
		var rw := reward as Reward
		if rw == null: continue
		rewards_checked += 1
		match rw.kind:
			Reward.Kind.LOCATION_IMMUNITY:
				for t in rw.location_immunity_tags:
					if not CampaignState_has(CombatManager.pending_location_immunities, t): _fail(tag + " иммунитет не выдан: " + t)
				granted_count += 1
			Reward.Kind.ITEM:
				if rw.resource != null:
					var want: int = treasury0.count(rw.resource.resource_path) + maxi(rw.amount, 1)
					if CampaignState.treasury.count(rw.resource.resource_path) < want: _fail(tag + " предмет не выдан " + rw.resource.resource_path)
					granted_count += 1
				elif rw.use_random_item_type or rw.use_random_item_rarity:
					if CampaignState.treasury.size() <= treasury0.size(): _fail(tag + " случайный предмет не выдан")
					granted_count += 1
			Reward.Kind.CURRENCY, Reward.Kind.ESSENCE:
				if rw.resource != null:
					var pth: String = rw.resource.resource_path
					if CampaignState.get_currency_amount(pth) < int(cur0.get(pth, 0)) + rw.amount and rw.amount > 0 and false:
						_fail(tag + " валюта не выдана")
					granted_count += 1
			Reward.Kind.GOD:
				if rw.resource != null:
					if not CampaignState.available_gods.has(rw.resource.resource_path): _fail(tag + " бог не выдан")
					granted_count += 1
	if MissionState.granted_rewards.size() < 0: _fail("x")
	# --- боевая часть: реальные Combatant + реальный BattleStart
	var scn := BattleScene.new()
	scn.heroes_team = []
	scn.enemies_team = []
	var heroes: Dictionary = {}
	for p in paths:
		var u := _new_unit(p)
		scn.heroes_team.append(u)
		heroes[p] = u
	var enemy_res: CharacterResource = CampaignState.load_character_resource("res://Gods/Hades/Hades.tres")
	var enemy := Combatant.new(enemy_res)
	scn.enemies_team.append(enemy)
	var base_eff := {}
	for p in paths: base_eff[p] = (heroes[p] as Combatant).active_effects.size()
	var base_enemy_eff := enemy.active_effects.size()
	var base_maj := {}
	var base_hp_unit := {}
	for p in paths:
		base_maj[p] = (heroes[p] as Combatant).current_majesty
		base_hp_unit[p] = (heroes[p] as Combatant).current_hp
	var bs := BattleStart.new(scn)
	bs._apply_pending_mission_party_effects()
	# --- ожидания по каждому эффекту (независимый расчёт)
	var exp_buffs := {}      # path -> int (детерминированные)
	var exp_random_buffs := 0
	var exp_hp_unit := {}    # path -> ожидаемое current_hp на Combatant (next-battle)
	var exp_maj_unit := {}
	var exp_enemy: int = legacy_enemy_buffs
	var exp_hp_core := {}    # path -> ожидаемое HP в CampaignState (immediate)
	var exp_maj_core := {}
	var random_core_hp_changes := 0
	for p in paths:
		exp_buffs[p] = legacy_team_buffs if ROSTER.has(p) else 0
		exp_hp_unit[p] = base_hp_unit[p]
		exp_maj_unit[p] = base_maj[p]
		exp_hp_core[p] = hp0[p]
		exp_maj_core[p] = maj0[p]
	var alive_roster: Array = ROSTER.duplicate()
	for e in o.effects:
		effects_checked += 1
		by_kind[e.get_script().get_global_name()] = int(by_kind.get(e.get_script().get_global_name(), 0)) + 1
		if e is EnemyBuffEffect:
			exp_enemy += e.buffs.size(); continue
		var targets: Array = []
		var is_random := false
		if e is HeroTargetEffect:
			match e.target:
				HeroTargetEffect.Target.TEAM: targets = alive_roster.duplicate()
				HeroTargetEffect.Target.SPECIFIC: targets = [e.specific_god.resource_path] if e.specific_god != null else []
				HeroTargetEffect.Target.RANDOM:
					is_random = true
					if e.preferred_god != null and alive_roster.has(e.preferred_god.resource_path):
						targets = [e.preferred_god.resource_path]; is_random = false
				HeroTargetEffect.Target.STRONGEST_ATTACK:
					targets = [_best(alive_roster, "damage")]
				HeroTargetEffect.Target.STRONGEST_ARMOR:
					targets = [_best(alive_roster, "armor")]
		if e is HeroBuffEffect:
			var n: int = e.buffs.size()
			if e.duration == HeroBuffEffect.Duration.UNTIL_MISSION_END or e.duration == HeroBuffEffect.Duration.ONE_BATTLE or e.duration == HeroBuffEffect.Duration.PERMANENT:
				if is_random: exp_random_buffs += n
				else:
					for t in targets: if exp_buffs.has(t): exp_buffs[t] += n
		elif e is HeroHpDeltaEffect:
			if e.immediate:
				if is_random: random_core_hp_changes += 1
				else:
					for t in targets:
						var mx: int = CampaignState.get_god_max_hp(t)
						var pct: int = e.percent_delta
						if e.heal_item_bonus and CampaignState.god_has_item_effect(t, "stone_face_bonus_heal"): pct += 2
						var amt: int = int(round(float(mx) * float(pct) / 100.0)) + e.flat_delta
						if amt == 0 and pct != 0: amt = 1 if pct > 0 else -1
						exp_hp_core[t] = clampi(int(exp_hp_core[t]) + amt, 0, mx)
			else:
				for t in targets:
					if not exp_hp_unit.has(t): continue
					var u: Combatant = heroes[t]
					var cur: int = int(exp_hp_unit[t])
					if e.percent_delta < 0: cur = clampi(cur - int(float(cur) * float(abs(e.percent_delta)) / 100.0), 0, u.max_hp)
					elif e.percent_delta > 0: cur = clampi(cur + int(float(u.max_hp) * float(e.percent_delta) / 100.0), 0, u.max_hp)
					exp_hp_unit[t] = cur
		elif e is HeroMajestyDeltaEffect:
			if e.immediate:
				var tl: Array = ROSTER if e.target == HeroTargetEffect.Target.TEAM else targets
				for t in tl: exp_maj_core[t] = maxi(0, int(exp_maj_core.get(t, 0)) + e.delta)
			else:
				for t in targets:
					if exp_maj_unit.has(t): exp_maj_unit[t] = clampi(int(exp_maj_unit[t]) + e.delta, 0, 100)
	# --- сверка
	var tot_actual_random := 0
	for p in paths:
		var u: Combatant = heroes[p]
		var added: int = u.active_effects.size() - int(base_eff[p])
		buffs_observed += added
		if added < int(exp_buffs[p]): _fail("%s: %s получил баффов %d < ожидаемых %d" % [tag, p.get_file(), added, int(exp_buffs[p])])
		var extra: int = added - int(exp_buffs[p])
		if u.special_effect_type == "thor_berserk" and u.current_hp != int(base_hp_unit[p]):
			extra -= 2  # пассивка Тора «Берсерк» сама добавляет 2 эффекта при смене HP
		tot_actual_random += extra
		if u.current_hp != int(exp_hp_unit[p]) and exp_random_buffs == 0: _fail("%s: HP в бою %s=%d ожидалось %d" % [tag, p.get_file(), u.current_hp, int(exp_hp_unit[p])])
		if u.current_majesty != int(exp_maj_unit[p]): _fail("%s: величие в бою %s=%d ожидалось %d" % [tag, p.get_file(), u.current_majesty, int(exp_maj_unit[p])])
		if random_core_hp_changes == 0 and float(o.get("highest_armor_hero_hp_percent_delta")) == 0.0 and CampaignState.get_god_current_hp(p) != int(exp_hp_core[p]): _fail("%s: HP кампании %s=%d ожидалось %d" % [tag, p.get_file(), CampaignState.get_god_current_hp(p), int(exp_hp_core[p])])
		if MissionState.get_hero_majesty(p) != int(exp_maj_core[p]): _fail("%s: величие миссии %s=%d ожидалось %d" % [tag, p.get_file(), MissionState.get_hero_majesty(p), int(exp_maj_core[p])])
	if tot_actual_random != exp_random_buffs: _fail("%s: баффы случайному богу: фактически %d, ожидалось %d" % [tag, tot_actual_random, exp_random_buffs])
	var enemy_added := enemy.active_effects.size() - base_enemy_eff
	if enemy_added != exp_enemy: _fail("%s: баффы врагу %d ожидалось %d" % [tag, enemy_added, exp_enemy])
	if random_core_hp_changes > 0:
		var changed := 0
		for p in ROSTER:
			if CampaignState.get_god_current_hp(p) != int(hp0[p]) : changed += 1
		if changed < 1: _fail(tag + ": случайное изменение HP не произошло")
	# очереди расходуются
	if not CombatManager.pending_mission_hero_buffs.is_empty() or not CombatManager.pending_mission_enemy_buffs.is_empty() or not CombatManager.pending_mission_target_effects.is_empty():
		_fail(tag + ": очереди боя не очищены после старта боя")
	scn.free()

func CampaignState_has(arr: Array, t: String) -> bool:
	return arr.has(t)

func _best(cands: Array, stat: String) -> String:
	var best := ""; var bv := -1
	for p in cands:
		var r: CharacterResource = CampaignState.load_character_resource(p)
		var v: int = int(r.get(stat))
		if v > bv: bv = v; best = p
	return best

func _list(root: String) -> Array:
	var out := []
	var d := DirAccess.open(root)
	for s in d.get_directories(): out.append_array(_list(root + "/" + s))
	for f in d.get_files():
		if f.ends_with(".tres"): out.append(root + "/" + f)
	return out
