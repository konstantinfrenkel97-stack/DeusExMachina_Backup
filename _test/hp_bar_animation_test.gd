extends Node
## Реальный бой: юнит теряет здоровье, бой рассылает обычное событие обновления
## (notify_units_changed → visuals_changed). Проверяем, что полоса здоровья убывает
## плавно, а не прыжком, «призрачный» отрезок держится дольше и догоняет, число
## в полоске меняется сразу.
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

	var enemy: Combatant = null
	for e in scn.state.enemies_team: if e != null: enemy = e; break
	var vis = scn._field.find_visual_for_unit(enemy, scn.enemy_visuals)
	var before: float = vis.hp_bar.value
	enemy.apply_stat_change("hp", -20)
	var after_hp: float = enemy.current_hp
	scn.notify_units_changed()
	await get_tree().process_frame
	print("HP %s -> %s; сразу полоса=%.1f, число='%s'" % [before, after_hp, vis.hp_bar.value, vis.hp_label.text])
	if is_equal_approx(vis.hp_bar.value, after_hp): _f("полоса упала сразу — без анимации")
	if not vis.hp_label.text.begins_with(str(int(after_hp))): _f("число в полоске не обновилось сразу")
	await get_tree().create_timer(vis.HP_BAR_TIME * 0.4).timeout
	var mid: float = vis.hp_bar.value
	print("MID полоса=%.1f призрак=%.1f" % [mid, vis._hp_ghost.value])
	if not (mid < before - 0.5 and mid > after_hp + 0.5): _f("на середине полоса не между старым и новым значением")
	if vis._hp_ghost.value < before - 0.5: _f("призрачный отрезок не держится")
	await get_tree().create_timer(vis.HP_GHOST_DELAY + vis.HP_GHOST_TIME + 0.2).timeout
	print("END полоса=%.1f призрак=%.1f" % [vis.hp_bar.value, vis._hp_ghost.value])
	if not is_equal_approx(vis.hp_bar.value, after_hp): _f("полоса не дошла до нового значения")
	if not is_equal_approx(vis._hp_ghost.value, after_hp): _f("призрачный отрезок не догнал")
	_end()

func _end():
	print("HP BAR ANIMATION TEST FAILS=", fails)
	get_tree().quit(0)
