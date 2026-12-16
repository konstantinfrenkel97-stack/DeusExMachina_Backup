extends Node
## Код-ревью «новые замечания»: пауза боя без Engine.time_scale = 0.
## Настоящий бой на арене (настоящие гладиаторы, их способности со звуком и вспышкой),
## боги пропускают ход настоящим обработчиком кнопки. Проверяем:
##  1) за весь бой Engine.time_scale ни разу не 0 — всегда скорость боя из настроек;
##  2) звук/вспышка удара по-прежнему держат паузу (пауза наблюдается во время ходов врага);
##  3) пока на экране подсказка (тот же счётчик, что у настоящих подсказок боя), ход врага
##     не заканчивается, а после её закрытия — заканчивается;
##  4) после боя Engine.time_scale возвращается к 1.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
# Поля, а не локальные переменные: лямбды GDScript захватывают локальные по значению.
var enemy_turns := 0
var turn_ended_during_hint := false
var hint_held := false

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run():
	Localization.set_language("ru")
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "", ""]
	for g in heroes: if g != "": CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var gl := "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres"
	var es: Array[String] = [gl, gl, "", ""]
	CombatManager.battle.enemies = es
	var speed_before := GameSettings.battle_speed
	GameSettings.battle_speed = 2.0
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn: BattleScene = get_tree().current_scene
	for k in 10: await get_tree().process_frame
	for u in scn.state.heroes_team: if u: u.max_hp = 100000; u.current_hp = 100000
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	scn.events.log_line.connect(func(t: String):
		if t.begins_with("Ход врага"):
			enemy_turns += 1)
	scn.events.player_turn_started.connect(func(_u):
		if hint_held: turn_ended_during_hint = true
		_skip_when_allowed.call_deferred(scn))
	var min_scale := 1000.0
	var paused_frames := 0
	var hint_done := false
	var t1 := Time.get_ticks_msec()
	while enemy_turns < 6 and Time.get_ticks_msec() - t1 < 90000:
		await get_tree().process_frame
		min_scale = minf(min_scale, Engine.time_scale)
		if scn._is_battle_paused(): paused_frames += 1
		# На втором ходе врага — «подсказка» на 3 с прямо посреди его хода.
		if enemy_turns == 2 and not hint_done:
			hint_done = true
			hint_held = true
			scn._adjust_tutorial_hint_count(1)
			var th := Time.get_ticks_msec()
			while Time.get_ticks_msec() - th < 3000:
				await get_tree().process_frame
				min_scale = minf(min_scale, Engine.time_scale)
			if turn_ended_during_hint: _f("ход врага закончился, пока подсказка была на экране")
			hint_held = false
			scn._adjust_tutorial_hint_count(-1)
			var tr := Time.get_ticks_msec()
			var before := enemy_turns
			var resumed := false
			while Time.get_ticks_msec() - tr < 8000:
				await get_tree().process_frame
				if enemy_turns > before or scn.state.waiting_for_player: resumed = true; break
			if not resumed: _f("после закрытия подсказки бой не пошёл дальше")
	print("ходов врага: %d, кадров на паузе: %d, мин. Engine.time_scale: %.2f" % [enemy_turns, paused_frames, min_scale])
	if enemy_turns < 4: _f("слишком мало ходов врага")
	if min_scale < 1.99: _f("Engine.time_scale опускался до %.2f (скорость боя 2.0)" % min_scale)
	if paused_frames == 0: _f("звук/вспышка удара не держали паузу ни одного кадра")
	scn.state.battle_running = false
	get_tree().change_scene_to_file("res://main_menu.tscn")
	for k in 20: await get_tree().process_frame
	if not is_equal_approx(Engine.time_scale, 1.0): _f("после боя Engine.time_scale = %.2f" % Engine.time_scale)
	GameSettings.battle_speed = speed_before
	print("BATTLE PAUSE TEST FAILS=", fails)
	get_tree().quit(fails)


## Как игрок: жмёт «Пропустить ход», когда кнопка снова принимает нажатия (не на паузе).
func _skip_when_allowed(scn: BattleScene) -> void:
	while is_instance_valid(scn) and scn._is_battle_paused():
		await get_tree().process_frame
	if is_instance_valid(scn) and scn.state.waiting_for_player:
		scn._turns.on_skip_turn_pressed()
