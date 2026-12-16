extends Node
## Реальный бой (battle_scene.tscn): Локи применяет каждую свою способность штатным
## _use_ability по живым врагам (и «Рагнарек» — через вход в стойку и её срабатывание
## на следующем ходу). Каждый кадр проверяется: сколько голосовых дорожек
## (Sounds/Voices/**) звучит одновременно во всём дереве и совпадает ли текст
## облачка с проигрываемым файлом.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var HEROES := ["res://Gods/Loki/Loki.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Chernobog/Chernobog.tres"]
var text_by_stream := {}
var max_concurrent := 0
var REALISTIC := false
var mismatches := 0
var heard := {}

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	REALISTIC = OS.get_cmdline_user_args().has("--realistic")
	_run.call_deferred()

func _all_players(n: Node, out: Array):
	for c in n.get_children():
		if c is AudioStreamPlayer: out.append(c)
		_all_players(c, out)

func _sample(scn):
	var ps := []
	_all_players(get_tree().root, ps)
	var playing := []
	for p in ps:
		if p.playing and p.stream != null and p.stream.resource_path.contains("/Voices/"):
			playing.append(p)
	max_concurrent = maxi(max_concurrent, playing.size())
	if playing.size() > 1:
		var names := []
		for p in playing: names.append(p.stream.resource_path.get_file())
		_f("одновременно %d голосовые дорожки: %s" % [playing.size(), names])
	for p in playing:
		var vis = p.get_parent()
		if vis.get("_voice_bubble_label") != null and vis._voice_bubble.visible:
			var want = text_by_stream.get(p.stream.resource_path, "?")
			heard[p.stream.resource_path.get_file()] = true
			if vis._voice_bubble_label.text != want:
				mismatches += 1
				_f("текст облачка '%s' не совпадает с дорожкой %s ('%s')" % [vis._voice_bubble_label.text, p.stream.resource_path.get_file(), want])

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
	var G := "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres"
	var es: Array[String] = [G, G, G, G]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 30: await get_tree().process_frame
	scn.state.battle_running = false
	var loki: Combatant = null
	for u in scn.state.heroes_team: if u != null and u.unit_id == &"loki": loki = u
	for ab in loki.active_abilities + [loki.ultimate_ability]:
		if ab == null: continue
		for vl in ab.voice_lines: text_by_stream[vl.audio.resource_path] = vl.text
	for rep in (3 if not REALISTIC else 12):
		for ab in loki.active_abilities + [loki.ultimate_ability]:
			if ab == null: continue
			for e in scn.state.enemies_team: if e != null: e.current_hp = e.max_hp
			loki.current_hp = loki.max_hp
			var target: Combatant = null
			for e in scn.state.enemies_team: if e != null and e.current_hp > 0: target = e; break
			if not REALISTIC:
				scn._abilities.voice_line_busy_until_msec = 0
				scn._abilities.voice_line_first_cast_seen.clear()
			scn.state.active_unit = loki
			if ab.is_stance:
				loki.enter_stance(ab) if loki.has_method("enter_stance") else null
				scn._abilities.use_ability(loki, target, ab)
				for k in 30: _sample(scn); await get_tree().process_frame
				# срабатывание стойки на следующем ходу
				if loki.active_stance == ab:
					scn._passives.trigger_loki_ragnarok(loki)
					loki.break_stance()
			else:
				scn._abilities.use_ability(loki, target, ab)
			var t1 := Time.get_ticks_msec()
			var wait_ms := 3500 if not REALISTIC else randi_range(300, 1500)
			while Time.get_ticks_msec() - t1 < wait_ms:
				_sample(scn)
				await get_tree().process_frame
			print("CAST %-22s heard_so_far=%s" % [ab.name, heard.keys()])
	print("LOKI VOICE: max_concurrent=%d mismatches=%d FAILS=%d" % [max_concurrent, mismatches, fails])
	get_tree().quit(0)
