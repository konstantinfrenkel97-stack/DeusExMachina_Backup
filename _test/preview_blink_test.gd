extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## Реальный бой (battle_scene.tscn, настоящие боги и враги). Ждём хода героя, нажимаем
## настоящую кнопку первой способности, водим настоящий курсор (события InputEventMouseMotion)
## по спрайту врага с дрожанием — как это делает игрок — и 3 секунды снимаем прозрачность
## белой полосы будущего урона. Считаем число вспышек (локальных максимумов): должно быть ~1/сек.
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
	var heroes: Array[String] = ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Chernobog/Chernobog.tres", "res://Gods/Loki/Loki.tres"]
	for g in heroes: CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	var idx := -1
	for attempt in 8:
		t0 = Time.get_ticks_msec()
		while not (scn.state.waiting_for_player and scn.state.active_unit != null and scn._is_player_hero(scn.state.active_unit)) and Time.get_ticks_msec() - t0 < 30000:
			await get_tree().process_frame
		for k in 10: await get_tree().process_frame
		print("ACTIVE ", scn.state.active_unit.unit_name)
		for i in scn.slots.size():
			var b = scn.slots[i]
			var ab = scn.state.active_unit.active_abilities[i] if i < scn.state.active_unit.active_abilities.size() else null
			if b.visible and not b.disabled and ab != null and ab.damage_modifier > 0 and ab.target_type == "Enemy":
				idx = i; break
		if idx >= 0: break
		scn.skip_turn_button.pressed.emit()
		for k in 10: await get_tree().process_frame
	if idx < 0: _f("нет атакующей способности"); _done(); return
	scn.slots[idx].pressed.emit()
	await get_tree().process_frame
	print("ABILITY ", scn.selected_ability.name, " waiting_for_target=", scn.waiting_for_target)
	var enemy = null
	for e in scn.state.enemies_team: if e != null and e.current_hp > 0: enemy = e; break
	var vis = scn._field.find_visual_for_unit(enemy, scn.enemy_visuals)
	var center: Vector2 = vis.get_global_transform_with_canvas() * vis.sprite.position
	var samples: Array[float] = []
	var start := Time.get_ticks_msec()
	var k := 0
	while Time.get_ticks_msec() - start < 3000:
		k += 1
		var hp_c: Vector2 = vis.get_global_transform_with_canvas() * (vis.hp_bar.position + vis.hp_bar.size * 0.5)
		var p: Vector2 = center.lerp(hp_c, 0.5 + 0.5 * sin(k * 0.3)) + Vector2(sin(k * 0.7) * 25.0, 0)
		var ev := InputEventMouseMotion.new()
		ev.position = p; ev.global_position = p
		Input.parse_input_event(ev)
		get_viewport().warp_mouse(p)
		await get_tree().process_frame
		var ov = vis._preview_overlay
		samples.append(ov.modulate.a if ov != null and ov.visible else -1.0)
	var visible_frames := 0
	for a in samples: if a >= 0.0: visible_frames += 1
	var peaks := 0
	for i in range(2, samples.size() - 2):
		var a: float = samples[i]
		if a < 0: continue
		if a > 0.6 and a >= samples[i-1] and a > samples[i+1] and a >= samples[i-2] and a > samples[i+2]:
			peaks += 1
	var vis_toggles := 0
	for i in range(1, samples.size()):
		if (samples[i] < 0) != (samples[i-1] < 0): vis_toggles += 1
	print("FRAMES=%d visible=%d peaks_in_3s=%d visibility_toggles=%d" % [samples.size(), visible_frames, peaks, vis_toggles])
	if visible_frames < samples.size() * 0.9: _f("полоса превью не видна большую часть времени")
	if peaks < 2 or peaks > 4: _f("вспышек за 3 секунды: %d (нужно ~3)" % peaks)
	if vis_toggles > 2: _f("полоса превью пропадает/появляется: %d раз" % vis_toggles)
	_done()

func _done():
	print("PREVIEW BLINK TEST FAILS=", fails)
	get_tree().quit(0)
