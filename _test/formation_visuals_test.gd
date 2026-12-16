extends Node
## Код-ревью п.4: перестановки юнитов — логика (BattleFormation), спрайты переставляет
## презентер по событию positions_changed. Настоящий бой в Глубинах: Морская ведьма бьёт
## богов своим настоящим «Водоворотом» (разворот позиций 1↔4, 2↔3) через use_ability,
## затем бог добивает врага на позиции 1 — враги уплотняются. После каждого шага спрайт
## каждого живого юнита должен стоять в узле своей позиции (HeroPositions/PosN / EnemyPositions/PosN).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres", "res://Gods/Poseidon/Poseidon.tres"]
	for h in heroes:
		if ResourceLoader.exists(h): CampaignState.add_god(h)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Sea/Depths/Triton/Triton.tres", "res://Enemies/Sea/Depths/Eel/Eel.tres", "res://Enemies/Sea/Depths/Sea_Witch/Sea_Witch.tres", "res://Enemies/Sea/Depths/Triton/Triton.tres"]
	for e in es:
		if not ResourceLoader.exists(e): _f("нет ресурса " + e)
	CombatManager.battle.enemies = es
	load("res://battle_setup.gd").apply_location_to_combat_manager("depths")
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 60: await get_tree().process_frame
	scn.state.battle_running = false
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	_check(scn, "начало боя")

	var witch: Combatant = null
	for e in scn.state.enemies_team:
		if e and e.unit_name.contains("ведьма"): witch = e
	var whirl: AbilityResource = null
	if witch:
		for ab in witch.active_abilities:
			if ab and ab.resource_path.ends_with("whirlpool.tres"): whirl = ab
	if witch == null or whirl == null:
		_f("нет Морской ведьмы или её «Водоворота»")
	else:
		var before := _order(scn.state.heroes_team)
		var target: Combatant = null
		for h in scn.state.heroes_team: if h: target = h; break
		for attempt in 10:
			scn._abilities.use_ability(witch, target, whirl)
			for k in 10: await get_tree().process_frame
			if _order(scn.state.heroes_team) != before: break
		var after := _order(scn.state.heroes_team)
		print("Водоворот: ", before, " → ", after)
		if after == before: _f("«Водоворот» не переставил богов")
		_check(scn, "после «Водоворота»")

	# Добить врага на позиции 1 настоящей атакой бога → враги уплотняются.
	var front: Combatant = scn.state.enemies_team[0]
	var hero: Combatant = null
	for h in scn.state.heroes_team:
		if h and h.active_abilities.size() > 0: hero = h; break
	var enemies_before := _order(scn.state.enemies_team)
	front.current_hp = 1
	for attempt in 20:
		for ab in hero.active_abilities:
			if ab and front.current_hp > 0 and Combatant.can_be_targeted_at(front, ab) and hero.can_use_ability_from_position(ab):
				scn._abilities.use_ability(hero, front, ab)
				break
		for k in 10: await get_tree().process_frame
		if front.current_hp <= 0: break
	for k in 90: await get_tree().process_frame
	print("враги: ", enemies_before, " → ", _order(scn.state.enemies_team))
	if front.current_hp > 0: _f("враг на позиции 1 не погиб")
	elif _order(scn.state.enemies_team) == enemies_before: _f("враги не уплотнились")
	_check(scn, "после гибели врага на позиции 1")
	print("FORMATION VISUALS TEST FAILS=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

func _order(team: Array) -> Array:
	var out := []
	for u in team: out.append(u.unit_name if u else "-")
	return out

func _check(scn, stage: String) -> void:
	var n := 0
	for pair in [[scn.state.heroes_team, scn.hero_visuals, "HeroPositions"], [scn.state.enemies_team, scn.enemy_visuals, "EnemyPositions"]]:
		var seen := {}
		for i in 4:
			var u: Combatant = pair[0][i]
			if u == null or u.current_hp <= 0 or seen.has(u): continue
			seen[u] = true
			var vis = scn._field.find_visual_for_unit(u, pair[1])
			if vis == null: _f("%s: у %s нет спрайта" % [stage, u.unit_name]); continue
			var want := "%s/Pos%d" % [pair[2], u.position_index + 1]
			var got := str(scn.get_path_to(vis.get_parent()))
			n += 1
			if got != want: _f("%s: %s стоит в %s, а должен в %s" % [stage, u.unit_name, got, want])
	print("%s: проверено спрайтов %d" % [stage, n])
