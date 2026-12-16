extends Node
## Б5. Реальный бой на арене (настоящие гладиаторы и их способности со звуками), боги
## пропускают ход настоящей кнопкой-обработчиком; замеряем реальное время каждого хода
## врага: от начала хода врага до начала следующего хода. Ход врага не должен длиться
## дольше max(звук/вспышка удара, ENEMY_TURN_DELAY_SEC) + запас — пауза между ходами
## идёт одновременно со звуком удара, а не после него.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var _times: Array = []
var _t_enemy := -1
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
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "", ""]
	for g in heroes: if g != "": CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var gl := "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres"
	var es: Array[String] = [gl, gl, gl, ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for u in scn.state.heroes_team: if u: u.max_hp = 100000; u.current_hp = 100000
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	scn.events.log_line.connect(func(t):
		if t.begins_with("Ход врага"):
			_close(); _t_enemy = Time.get_ticks_msec())
	scn.events.player_turn_started.connect(func(_u):
		_close()
		(func(): scn._turns.on_skip_turn_pressed()).call_deferred())
	var t1 := Time.get_ticks_msec()
	while _times.size() < 8 and Time.get_ticks_msec() - t1 < 90000:
		await get_tree().process_frame
	scn.state.battle_running = false
	var mx := 0
	for t in _times: mx = maxi(mx, t)
	print("ENEMY TURN real ms: ", _times, "  max=", mx, " speed=", GameSettings.battle_speed)
	if _times.size() < 4: _f("слишком мало ходов врага замерено")
	var limit := 1810 + 450  # звук «Танца клинков» 1,81 с + запас; раньше было ~3 с (звук + 1,2 с паузы)
	if mx > limit: _f("ход врага длится %d мс (> %d)" % [mx, limit])
	print("ENEMY TURN TIMING TEST FAILS=", fails)
	get_tree().quit(0)
func _close():
	if _t_enemy >= 0:
		_times.append(Time.get_ticks_msec() - _t_enemy); _t_enemy = -1
