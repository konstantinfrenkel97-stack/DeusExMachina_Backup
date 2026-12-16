extends Node
## Реальный бой: заклинание перемещения (тот же apply_spell_to_target, что и клик по
## заклинанию) двигает бога вперёд. Проверяем переезд вместо телепорта:
## - сразу после заклинания спрайт ещё у старого места, на середине — между позициями;
## - через MOVE_TIME все, кто поменялся местами, стоят ровно на своих позициях;
## - сдвинувшиеся юниты едут одновременно (оба в пути в один и тот же кадр);
## - полоска здоровья едет вместе со спрайтом (смещение от спрайта не меняется).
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
	MissionState.clear_mission_run()
	var heroes: Array[String] = ["res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Thor/thor.tres", "res://Gods/Osiris/Osiris.tres"]
	for g in heroes: CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 60: await get_tree().process_frame
	scn.state.battle_running = false
	Engine.time_scale = 1.0

	var spell: SpellResource = null
	for s in scn.state.available_spells:
		if s.effect_types.has("pull_forward"):
			spell = s
			break
	if spell == null:
		_f("нет заклинания перемещения (pull_forward)"); _end(); return
	# Цель — бог на позиции 3 (индекс 2): «притянуть вперёд» меняет его местами с соседом.
	var target: Combatant = scn.state.heroes_team[2]
	var neighbour: Combatant = scn.state.heroes_team[1]
	var tv = scn._field.find_visual_for_unit(target, scn.hero_visuals)
	var nv = scn._field.find_visual_for_unit(neighbour, scn.hero_visuals)
	var t_from: Vector2 = tv.global_position
	var n_from: Vector2 = nv.global_position
	var bar_off: Vector2 = tv.hp_bar.global_position - tv.global_position
	print("BEFORE target=%s at %s, neighbour=%s at %s" % [target.unit_name, t_from, neighbour.unit_name, n_from])

	scn._spells.apply_spell_to_target(target, spell)
	await get_tree().process_frame
	var new_idx: int = scn.state.heroes_team.find(target)
	print("LOGIC target now index %d (было 2)" % new_idx)
	if new_idx == 2: _f("логика не сдвинула бога"); _end(); return
	var t_goal: Vector2 = scn.get_node("HeroPositions/Pos%d" % (new_idx + 1)).global_position
	var n_idx: int = scn.state.heroes_team.find(neighbour)
	var n_goal: Vector2 = scn.get_node("HeroPositions/Pos%d" % (n_idx + 1)).global_position

	# сразу после — не у цели (не телепорт)
	if tv.global_position.distance_to(t_goal) < 5.0: _f("спрайт сразу оказался на новой позиции — телепорт")
	# середина пути
	await get_tree().create_timer(BattleField.MOVE_TIME * 0.5).timeout
	var t_mid: Vector2 = tv.global_position
	var n_mid: Vector2 = nv.global_position
	print("MID target %s (из %s в %s), neighbour %s" % [t_mid, t_from, t_goal, n_mid])
	var between := func(p: Vector2, a: Vector2, b: Vector2) -> bool:
		return p.x > minf(a.x, b.x) + 5.0 and p.x < maxf(a.x, b.x) - 5.0
	if not between.call(t_mid, t_from, t_goal): _f("на середине бог не между позициями")
	if not between.call(n_mid, n_from, n_goal): _f("сосед не едет одновременно")
	if (tv.hp_bar.global_position - tv.global_position).distance_to(bar_off) > 0.5: _f("полоска здоровья не едет вместе со спрайтом")
	await get_tree().create_timer(BattleField.MOVE_TIME * 0.7).timeout
	print("END target %s цель %s; neighbour %s цель %s" % [tv.global_position, t_goal, nv.global_position, n_goal])
	if tv.global_position.distance_to(t_goal) > 0.5: _f("бог не доехал до новой позиции")
	if nv.global_position.distance_to(n_goal) > 0.5: _f("сосед не доехал до новой позиции")
	if (tv.hp_bar.global_position - tv.global_position).distance_to(bar_off) > 0.5: _f("полоска здоровья отстала от спрайта")
	await RenderingServer.frame_post_draw
	_end()

func _end():
	print("UNIT MOVE ANIMATION TEST FAILS=", fails)
	get_tree().quit(0)
