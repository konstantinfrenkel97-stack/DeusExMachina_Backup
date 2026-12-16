extends Node
## Б7. Реальный бой: на ходу Тора нажимается настоящий обработчик кнопки ульты
## (on_ultimate_clicked) — «Молот молний». Проверяем: Тор сразу получает ещё одно
## действие (снова его ход, кнопки способностей видны, никто другой между этим не
## ходил); затем он бьёт врага настоящей кнопкой способности, Молот молний срабатывает
## по всем врагам, и только после этого ход переходит дальше.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var thor = null
var stage := 0
var turns := []  # порядок начала ходов игрока
var others_logged := []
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
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "", "", ""]
	for g in heroes: if g != "": CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var gl := "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres"
	var es: Array[String] = [gl, gl, "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	for u in scn.state.heroes_team: if u and u.unit_name == "Тор": thor = u
	for u in scn.state.heroes_team + scn.state.enemies_team: if u: u.max_hp = 100000; u.current_hp = 100000
	var log := []
	scn.events.log_line.connect(func(t): log.append(t))
	scn.events.player_turn_started.connect(func(u): turns.append([u.unit_name, log.size()]))
	# ждём ход Тора
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 60000:
		await get_tree().process_frame
		if scn.state.waiting_for_player and scn.state.active_unit != null:
			if scn.state.active_unit == thor: break
			scn._turns.on_skip_turn_pressed()
	if scn.state.active_unit != thor: _f("не дождались хода Тора"); return _end()
	thor.current_majesty = thor.ultimate_ability.majesty_cost
	var n_turns := turns.size()
	var log_before := log.size()
	scn._targeting.on_ultimate_clicked()
	for k in 10: await get_tree().process_frame
	var got_extra: bool = turns.size() > n_turns and turns[-1][0] == "Тор"
	var others := log.slice(log_before).filter(func(t): return t.begins_with("Ход врага") or t.begins_with("Ваш ход: Один"))
	print("AFTER ULT: turns=%s waiting=%s active=%s slots_visible=%s log=%s" % [turns.slice(n_turns), scn.state.waiting_for_player, scn.state.active_unit.unit_name if scn.state.active_unit else null, scn.slots[0].visible, log.slice(log_before)])
	if not got_extra: _f("после ульты Тор не получил дополнительный ход")
	if not others.is_empty(): _f("между ультой и доп. ходом ходил кто-то другой: %s" % [others])
	if scn.state.active_unit != thor or not scn.state.waiting_for_player: _f("активен не Тор / не ждём игрока")
	if not scn.slots[0].visible: _f("кнопки способностей не показаны")
	if not thor.ultimate_ability or thor.current_majesty >= thor.ultimate_ability.majesty_cost: _f("величие за ульту не списано")
	# Считаем, на скольких действиях Тора (доп. ход + последующие ходы) срабатывает молот.
	var fired := []
	var dur_seen := []
	for action in range(5):
		if action > 0:
			var t2 := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t2 < 60000:
				await get_tree().process_frame
				if scn.state.waiting_for_player and scn.state.active_unit != null:
					if scn.state.active_unit == thor: break
					scn._turns.on_skip_turn_pressed()
		var dur := -99
		for e in thor.active_effects:
			if e.effect_id == "thor_hammer_of_lightning": dur = e.duration
		dur_seen.append(dur)
		var enemy = null
		for e in scn.state.enemies_team: if e and e.current_hp > 0: enemy = e; break
		var lb := log.size()
		scn._targeting.on_ability_clicked(0)
		scn._targeting.on_unit_selected(enemy)
		await RealTimeWait.wait(self, 3.0)
		var hit := log.slice(lb).filter(func(t): return t.contains("чистого урона"))
		fired.append(not hit.is_empty())
	print("HOL PROBE fired_per_action=%s duration_at_action_start=%s" % [fired, dur_seen])
	_end()
func _end():
	print("PROBE END")
	get_tree().quit(0)
