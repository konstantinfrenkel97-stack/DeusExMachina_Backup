extends Node
## Б8. Реальный бой целиком через настоящие обработчики кнопок: на ходу каждого бога
## нажимается кнопка способности (по кругу, первая доступная) и выбирается цель, как
## мышью; враги ходят сами. На каждую прозвучавшую реплику бога (voice_line_used)
## через несколько кадров проверяем: облачко видно, текст реплики в нём, облачко на
## экране, и на скриншоте в его прямоугольнике действительно нарисована рамка цвета бога.
## Боги задаются --heroes=путь,путь,...
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var HEROES := ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Chernobog/Chernobog.tres", "res://Gods/Loki/Loki.tres"]
var checked := {}
var pending := []
var _shot := 0
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--heroes="): HEROES = Array(a.substr(9).split(","))
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var hs: Array[String] = []
	for g in HEROES: CampaignState.add_god(g); hs.append(g)
	CombatManager.battle.heroes = hs
	var gl := "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres"
	var es: Array[String] = [gl, gl, gl, ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for u in scn.state.heroes_team + scn.state.enemies_team: if u: u.max_hp = 100000; u.current_hp = 100000
	for u in scn.state.heroes_team:
		if u == null: continue
		checked[u.unit_name] = 0
		u.voice_line_used.connect(func(text, _a): pending.append([u, text, Engine.get_process_frames()]))
	var press := {}
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 150000:
		await get_tree().process_frame
		# проверка реплик через 6 кадров после события
		for p in pending.duplicate():
			if Engine.get_process_frames() - p[2] < 6: continue
			pending.erase(p)
			await _check(scn, p[0], p[1])
		if checked.values().all(func(v): return v >= 2): break
		if scn._is_battle_paused() or not scn.state.waiting_for_player or scn.state.active_unit == null: continue
		var u = scn.state.active_unit
		if not scn.state.is_player_hero(u): continue
		var k: int = press.get(u.unit_name, 0); press[u.unit_name] = k + 1
		var done := false
		for j in 4:
			var idx: int = (k + j) % 4
			if idx >= u.active_abilities.size() or u.active_abilities[idx] == null: continue
			if not scn._targeting.is_ability_usable(u, u.active_abilities[idx]): continue
			scn._targeting.on_ability_clicked(idx)
			if scn.waiting_for_target:
				var ab = u.active_abilities[idx]
				var pool = scn.state.heroes_team if ab.target_type == "Ally" else scn.state.enemies_team
				for tgt in pool:
					if tgt and tgt.current_hp > 0 and scn._targeting.can_user_target_unit(u, tgt, ab):
						scn._targeting.on_unit_selected(tgt); break
				if scn.waiting_for_target: scn._targeting.cancel_selection(); continue
			done = true; break
		if not done: scn._turns.on_skip_turn_pressed()
	print("VOICE CHECKED: ", checked)
	for n in checked: if checked[n] == 0: print("NOTE: у %s за бой не прозвучало ни одной реплики" % n)
	print("VOICE BUBBLE FLOW TEST FAILS=", fails)
	get_tree().quit(0)

func _check(scn, u, text: String) -> void:
	var vis = scn._field.find_visual_for_unit(u, scn.hero_visuals)
	var b = vis._voice_bubble if vis else null
	if vis == null:
		# Визуала юнита в этот момент нет (пересоздаётся при перестановке) — тогда и звук
		# реплики не играет (он тоже в визуале), то есть «звук без текста» здесь невозможен.
		print("NOTE: %s — визуал не найден в момент реплики «%s», пропуск" % [u.unit_name, text])
		return
	var ok: bool = b != null and b.visible and b.modulate.a > 0.9 and vis._voice_bubble_label.text == text
	var r: Rect2 = b.get_global_rect() if b else Rect2()
	var vp: Rect2 = get_viewport().get_visible_rect()
	var on_screen: bool = vp.encloses(r) and r.size.x > 20
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var col: Color = b.border_color if b else Color.WHITE
	var hits := 0
	if b:
		for x in range(int(r.position.x) + 4, int(r.end.x) - 4, 2):
			for y in [int(r.position.y) + 1, int(r.position.y) + 2]:
				if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
					var c := img.get_pixel(x, y)
					if absf(c.r - col.r) + absf(c.g - col.g) + absf(c.b - col.b) < 0.35: hits += 1
	img.save_png("user://voice_flow_%d.png" % _shot); _shot += 1
	print("VOICE #%d %-9s '%s' visible=%s on_screen=%s rect=%s border_pixels=%d" % [_shot - 1, u.unit_name, text, ok, on_screen, r, hits])
	if not ok or not on_screen or hits < 3:
		_f("%s: реплика «%s» прозвучала, но облачка с текстом на экране нет" % [u.unit_name, text])
		img.save_png("user://voice_flow_fail_%s.png" % u.unit_name)
	# облачко не перекрыто ни баннером способности, ни облачком другого бога
	var banner = scn._ability_banner
	if b and banner and banner.visible and banner.modulate.a > 0.1:
		var font = banner.get_theme_font("font"); var fs: int = banner.get_theme_font_size("font_size")
		var tw: float = font.get_string_size(banner.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var br := Rect2(vp.size.x * 0.5 - tw * 0.5, banner.offset_top, tw, fs * 1.4)
		if br.intersects(r): _f("%s: облачко «%s» под баннером способности %s" % [u.unit_name, text, br])
	for other in scn.hero_visuals:
		if other != vis and is_instance_valid(other) and other._voice_bubble and other._voice_bubble.visible and other._voice_bubble.get_global_rect().intersects(r):
			_f("%s: облачко перекрыто облачком другого бога" % u.unit_name)
	checked[u.unit_name] += 1
