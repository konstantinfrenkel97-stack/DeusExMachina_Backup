extends Node
## Реальный бой (настоящие боги/враги арены): герой бьёт врага своей настоящей атакой
## через тот же use_ability, что и кнопка. Проверяем красную вспышку (Б4): у задетого
## врага flash_sprite реально становится видимым (alpha > 0.5) в течение ~0.1–0.3 с
## реального времени, и пиксели спрайта на экране краснеют.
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
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "", "", ""]
	CampaignState.add_god(heroes[0])
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 60: await get_tree().process_frame
	scn.state.battle_running = false
	var hero = null; var enemy = null
	for u in scn.state.heroes_team: if u: hero = u; break
	for e in scn.state.enemies_team: if e: enemy = e; break
	var vis = scn._field.find_visual_for_unit(enemy, scn.enemy_visuals)
	enemy.max_hp = 100000; enemy.current_hp = 100000
	# Точность/уклонение пересчитываются из эффектов, поэтому попадание/промах — честный
	# бросок: бьём, пока не выпадет нужный исход (до 15 попыток).
	var ab = hero.active_abilities[0]
	# скорость боя ×3 (настройка игрока) — вспышка всё равно должна быть заметной
	GameSettings.battle_speed = 3.0; Engine.time_scale = 3.0
	print("ABILITY ", ab.name, " GameSettings.battle_speed=", GameSettings.battle_speed)
	var before: int = enemy.current_hp
	var img_before: Image = get_viewport().get_texture().get_image()
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	for attempt in 15:
		scn._abilities.use_ability(hero, enemy, ab)
		if enemy.current_hp < before: break
		await RealTimeWait.wait(self, 1.5)
	var visible_ms := 0
	var max_a := 0.0; var max_red := 0.0
	var t1 := Time.get_ticks_msec()
	var shot_done := false
	while Time.get_ticks_msec() - t1 < 5000:
		await get_tree().process_frame
		var a: float = vis.flash_sprite.modulate.a if vis.flash_sprite else -1.0
		max_a = maxf(max_a, a)
		if a > 0.4: visible_ms += int(get_process_delta_time() * 1000.0 / maxf(Engine.time_scale, 0.001)) if Engine.time_scale > 0.0 else 16
		if a > 0.5 and not shot_done:
			shot_done = true
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png("user://damage_flash.png")
			max_red = _red_shift(img_before, img, vis)
	print("HP %d -> %d  flash max alpha=%.2f  red shift=%.3f  flash_tex_same=%s z=%d/%d" % [before, enemy.current_hp, max_a, max_red, vis.flash_sprite.texture == vis.sprite.texture, vis.flash_sprite.z_index, vis.sprite.z_index])
	if enemy.current_hp >= before: _f("урон не прошёл")
	print("FLASH visible ~%d ms real time" % visible_ms)
	if visible_ms < 250: _f("вспышка видна меньше 0.25 с реального времени (%d мс)" % visible_ms)
	if max_a < 0.5: _f("вспышка не стала видимой (alpha=%.2f)" % max_a)
	if max_red < 0.05: _f("на экране спрайт не покраснел (сдвиг %.3f)" % max_red)
	# Б3: промах — надпись «Промах» держится ≥1 с реального времени (скорость ×3)
	await RealTimeWait.wait(self, 1.0)
	var t_miss := -1; var t_gone := -1
	var t2 := 0
	for attempt in 15:
		var hp0: int = enemy.current_hp
		scn._abilities.use_ability(hero, enemy, ab)
		if enemy.current_hp == hp0: break
		await RealTimeWait.wait(self, 1.5)
	t2 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t2 < 4000:
		await get_tree().process_frame
		var has := false
		for c in vis.get_children():
			if c is Label and c.text == "Промах" and c.modulate.a > 0.9: has = true
		if has and t_miss < 0: t_miss = Time.get_ticks_msec()
		if not has and t_miss >= 0 and t_gone < 0: t_gone = Time.get_ticks_msec()
	print("MISS label fully visible %d ms" % (t_gone - t_miss))
	if t_miss < 0: _f("надпись «Промах» не появилась")
	elif t_gone - t_miss < 950: _f("«Промах» исчез раньше 1 с (%d мс)" % (t_gone - t_miss))
	print("DAMAGE FLASH TEST FAILS=", fails)
	get_tree().quit(0)

## Средний прирост доли красного в прямоугольнике спрайта врага.
func _red_shift(a: Image, b: Image, vis) -> float:
	var c: Vector2 = vis.get_global_transform_with_canvas() * vis.sprite.position
	var r := Rect2i(Vector2i(c) - Vector2i(40, 60), Vector2i(80, 120)).intersection(Rect2i(Vector2i.ZERO, b.get_size()))
	var sa := 0.0; var sb := 0.0; var n := 0
	for y in range(r.position.y, r.end.y, 3):
		for x in range(r.position.x, r.end.x, 3):
			var ca := a.get_pixel(x, y); var cb := b.get_pixel(x, y)
			sa += ca.r - (ca.g + ca.b) * 0.5; sb += cb.r - (cb.g + cb.b) * 0.5; n += 1
	return (sb - sa) / maxf(1.0, n)
