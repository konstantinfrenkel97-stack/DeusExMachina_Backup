extends Node
## Б6. Реальный бой: Зевс встаёт в свою настоящую стойку «Гнев Бога Грома» (use_ability,
## как с кнопки), остальные ходы идут своим ходом (боги пропускают ход настоящим
## обработчиком, враги-гладиаторы действуют сами). В начале следующего хода Зевса
## замеряем по реальному времени: каждый удар — вспышка на цели и снятие HP в один и тот
## же момент; удары идут с интервалом THUNDER_WRATH_HIT_GAP_SEC; ход Зевса (кнопки)
## начинается только ПОСЛЕ последнего удара.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var hits := []      # [ms, target, hp_after]
var flashes := []   # [ms, target]
var hp_drops := []  # [ms, target]
var zeus_turn_ms := -1
var zeus = null
var armed := false
var used := false  # член класса: лямбды захватывают локальные переменные по значению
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
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Zeus/zeus.tres", ""]  # Зевс на 3-й линии: стойка доступна с 3–4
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
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	for u in scn.state.heroes_team: if u: u.max_hp = 100000; u.current_hp = 100000
	for u in scn.state.enemies_team: if u: u.max_hp = 100000; u.current_hp = 100000; u.evasion = 0
	for u in scn.state.heroes_team: if u and u.unit_id == &"zeus": zeus = u
	var wrath_idx := -1
	for i in zeus.active_abilities.size():
		var ab = zeus.active_abilities[i]
		if ab and ab.stance_effect_type == "thunder_wrath": wrath_idx = i
	scn.events.log_line.connect(func(t):
		if armed and t.contains("[Удар "): hits.append([Time.get_ticks_msec(), t]))
	scn.events.attack_effects.connect(func(_ab, tgt):
		if armed: flashes.append([Time.get_ticks_msec(), tgt.unit_name]))
	for e in scn.state.enemies_team:
		if e: e.damage_taken.connect(func(_a): if armed: hp_drops.append([Time.get_ticks_msec(), e.unit_name]))
	scn.events.player_turn_started.connect(func(u):
		if u == zeus and not used:
			used = true
			# тот же обработчик, что у кнопки способности
			(func():
				zeus.current_majesty = 1000
				armed = true
				scn._targeting.on_ability_clicked(wrath_idx)).call_deferred()
		elif u == zeus and used:
			zeus_turn_ms = Time.get_ticks_msec()
		else:
			(func(): scn._turns.on_skip_turn_pressed()).call_deferred())
	var t1 := Time.get_ticks_msec()
	while zeus_turn_ms < 0 and Time.get_ticks_msec() - t1 < 90000:
		await get_tree().process_frame
	scn.state.battle_running = false
	print("HITS: ", hits.map(func(h): return h[0]))
	print("FLASHES: ", flashes)
	print("HP DROPS: ", hp_drops)
	print("ZEUS TURN STARTED at ", zeus_turn_ms)
	if hits.size() != 5: _f("ударов %d, ожидалось 5" % hits.size())
	if zeus_turn_ms < 0: _f("ход Зевса не начался")
	elif not hits.is_empty() and zeus_turn_ms < hits[-1][0]: _f("ход Зевса начался ДО последнего удара (%d < %d)" % [zeus_turn_ms, hits[-1][0]])
	# Интервал — между видимыми ударами (вспышками). Нижняя граница 470 мс: пока пауза
	# считалась таймером движка, первая пара после тяжёлого первого удара выходила ~410 мс
	# (см. RealTimeWait), и тест то проходил при границе 400, то нет.
	var moments: Array = flashes if flashes.size() == hits.size() else hits
	var gaps: Array = []
	for i in range(1, moments.size()):
		var gap: int = moments[i][0] - moments[i - 1][0]
		gaps.append(gap)
		if gap < 470 or gap > 900: _f("интервал между ударами %d мс" % gap)
	print("GAPS (", "вспышки" if moments == flashes else "лог", "): ", gaps)
	for h in hp_drops:
		var near := false
		for fl in flashes: if fl[1] == h[1] and absi(fl[0] - h[0]) <= 50: near = true
		if not near: _f("снятие HP у %s в %d без вспышки в тот же момент" % [h[1], h[0]])
	print("THUNDER WRATH SYNC TEST FAILS=", fails)
	get_tree().quit(0)
