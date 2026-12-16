extends Node
## Реальный бой (battle_scene.tscn) с богами-озвучками: для каждой способности с репликами
## вызывается штатный путь BattleAbilities._maybe_play_ability_voice_line (первое применение —
## реплика гарантирована) и проверяется, что облачко с текстом видно на экране и что
## одновременно играет не больше одного голосового трека. Скриншоты — в user://voice_*.png.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var HEROES := ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Chernobog/Chernobog.tres", "res://Gods/Loki/Loki.tres"]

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
	for g in HEROES: CampaignState.add_god(g)
	var hs: Array[String] = []
	for g in HEROES: hs.append(g)
	CombatManager.battle.heroes = hs
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 60: await get_tree().process_frame
	scn.state.battle_running = false
	var vp: Vector2 = scn.get_viewport().get_visible_rect().size
	print("VIEWPORT ", vp)
	for u in scn.state.heroes_team:
		if u == null: continue
		var vis = scn._field.find_visual_for_unit(u, scn.hero_visuals)
		var abilities: Array = []
		for ab in u.active_abilities: if ab != null and not ab.voice_lines.is_empty(): abilities.append(ab)
		if u.ultimate_ability != null and not u.ultimate_ability.voice_lines.is_empty(): abilities.append(u.ultimate_ability)
		for ab in abilities:
			scn._abilities.voice_line_busy_until_msec = 0
			scn._abilities.maybe_play_ability_voice_line(u, ab)
			for k in 4: await get_tree().process_frame
			var b = vis._voice_bubble
			var shown: bool = b != null and b.visible and b.is_visible_in_tree()
			var r: Rect2 = b.get_global_rect() if b != null else Rect2()
			var on_screen: bool = shown and r.position.y >= 70 and r.position.x >= 0 and r.end.x <= vp.x and r.end.y <= vp.y
			var txt: String = vis._voice_bubble_label.text if vis._voice_bubble_label else ""
			var playing: int = 0
			for p in _voice_players(scn): if p.playing: playing += 1
			print("VOICE %-10s %-28s shown=%s on_screen=%s rect=%s text='%s' voice_players_playing=%d stance=%s" % [u.unit_name, ab.name, shown, on_screen, r, txt, playing, ab.is_stance])
			if ab.is_stance and (ab.stance_effect_type == "loki_ragnarok" or ab.stance_effect_type == "thunder_wrath"):
				if shown and txt != "": _f("%s: реплика стойки прозвучала при входе в стойку" % ab.name)
			else:
				if not on_screen: _f("%s/%s: облачко не видно на экране (rect=%s)" % [u.unit_name, ab.name, r])
			if playing > 1: _f("%s: одновременно играет %d голосовых дорожек" % [ab.name, playing])
			get_viewport().get_texture().get_image().save_png("user://voice_%s_%s.png" % [u.unit_name, ab.name.validate_filename()]) if DisplayServer.get_name() != "headless" else null
			# дождаться конца реплики
			await RealTimeWait.wait(self, 0.2)
			for p in _voice_players(scn): p.stop()
			if b: b.visible = false
	# Срабатывание стоек: реплика должна прозвучать в момент удара.
	for u in scn.state.heroes_team:
		if u == null: continue
		for ab in u.active_abilities + [u.ultimate_ability]:
			if ab == null or not ab.is_stance: continue
			if ab.stance_effect_type != "thunder_wrath" and ab.stance_effect_type != "loki_ragnarok": continue
			var vis = scn._field.find_visual_for_unit(u, scn.hero_visuals)
			for e in scn.state.enemies_team: if e != null: e.current_hp = e.max_hp
			scn._abilities.voice_line_busy_until_msec = 0
			if vis._voice_bubble: vis._voice_bubble.visible = false
			u.enter_stance(ab)
			if ab.stance_effect_type == "thunder_wrath": scn._passives.trigger_thunder_wrath(u)
			else: scn._passives.trigger_loki_ragnarok(u)
			for k in 4: await get_tree().process_frame
			var shown2: bool = vis._voice_bubble != null and vis._voice_bubble.visible
			print("STANCE TRIGGER %s %s bubble_shown=%s text='%s'" % [u.unit_name, ab.name, shown2, vis._voice_bubble_label.text if vis._voice_bubble_label else ""])
			if not shown2: _f("%s: реплика не прозвучала при срабатывании стойки" % ab.name)
			u.break_stance()
			await RealTimeWait.wait(self, 3.0)
	print("VOICE BUBBLE TEST FAILS=", fails)
	get_tree().quit(0)

func _voice_players(scn) -> Array:
	var out := []
	for v in scn.hero_visuals:
		if v != null and v.get("_voice_audio_player") != null: out.append(v._voice_audio_player)
	return out
