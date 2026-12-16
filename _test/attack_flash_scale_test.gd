extends Node
## Реальный бой: на настоящем визуале врага показываем вспышки настоящих способностей
## (show_attack_effect_flash — то же, что делает удар). Разрезы (red_slash / Blue_slash)
## остаются прежнего размера, все остальные картинки — ровно на 15% меньше, центр на месте.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _flash_rect(vis, ab: AbilityResource) -> Rect2:
	vis.show_attack_effect_flash(ab.attack_effect_texture, ab.attack_effect_scale)
	var fl: TextureRect = vis.get_child(vis.get_child_count() - 1)
	var r := Rect2(fl.position, fl.size)
	fl.queue_free()
	return r

func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "", "", ""]
	CampaignState.add_god(heroes[0])
	CombatManager.battle.heroes = heroes
	CombatManager.battle.enemies = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", "", ""] as Array[String]
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 60: await get_tree().process_frame
	scn.state.battle_running = false
	var enemy = null
	for e in scn.state.enemies_team: if e: enemy = e; break
	var vis = scn._field.find_visual_for_unit(enemy, scn.enemy_visuals)
	var cases := {
		"res://Gods/Susanoo/Swift_slash.tres": true,       # red_slash
		"res://Gods/Thor/hammer_strike.tres": false,
		"res://Gods/Zeus/thunder_strike.tres": false,
	}
	# Ожидаемый размер считаем по прежней формуле (до правки) из тех же данных.
	for path in cases:
		var ab: AbilityResource = load(path)
		if ab.attack_effect_texture == null:
			_f("%s: нет картинки" % path); continue
		var r := _flash_rect(vis, ab)
		var h0: float = vis._get_scaled_opaque_height()
		if h0 <= 0.0: h0 = 180.0
		var full_h: float = h0 * maxf(0.01, ab.attack_effect_scale)
		var center_y: float = vis.SPRITE_FEET_Y - full_h * 0.5
		var old_h: float = full_h * vis.ATTACK_FLASH_SIZE_MULT
		var want: float = old_h if cases[path] else old_h * 0.85
		print("%s  %s  было %.1f  стало %.1f  ожидалось %.1f" % [ab.name, ab.attack_effect_texture.resource_path.get_file(), old_h, r.size.y, want])
		if absf(r.size.y - want) > 0.5: _f("%s: размер %.1f вместо %.1f" % [path, r.size.y, want])
		if absf(r.get_center().y - center_y) > 0.5: _f("%s: центр съехал" % path)
	print("ATTACK FLASH SCALE TEST FAILS=", fails)
	get_tree().quit(0)
