extends Node
## Реальный бой: способности без обычного удара теперь показывают свою вспышку и звук
## в момент применения (на каждой цели; на противнике — при попадании), ударные — как
## раньше, ровно один раз на удар. Способности и их картинки — настоящие файлы игры.
var fails := 0
var emits: Array = []
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _on_fx(ab, target): emits.append([ab, target])
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var heroes: Array[String] = ["res://Gods/Koschei/Koschei.tres", "res://Gods/Loki/Loki.tres", "res://Gods/Chernobog/Chernobog.tres", ""]
	for h in heroes: if h != "": CampaignState.add_god(h)
	CombatManager.battle.heroes = heroes
	CombatManager.battle.enemies = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Hoplite/Hoplite.tres", "", ""] as Array[String]
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 60: await get_tree().process_frame
	scn.state.battle_running = false
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	scn.events.attack_effects.connect(_on_fx)
	var by_name := {}
	for u in scn.state.heroes_team: if u: by_name[u.unit_name] = u
	var enemy = null
	for e in scn.state.enemies_team: if e: enemy = e; break
	enemy.max_hp = 100000; enemy.current_hp = 100000; enemy.evasion = -1000
	for e in scn.state.enemies_team: if e: e.evasion = -1000
	var cases := [
		["Кощей", "res://Gods/Koschei/Disobedience.tres", 1, "Crush.png"],          # удар — 1 вспышка
		["Локи", "res://Gods/Loki/Mistletoe_arrow.tres", 1, "Arrow.png"],          # без урона, по врагу
		["Чернобог", "res://Gods/Chernobog/chernobog_ab4.tres", -1, "dark_skull.png"], # стойка на всех врагов
	]
	for c in cases:
		var u = by_name.get(c[0])
		var ab: AbilityResource = load(c[1])
		if u == null: _f("нет %s" % c[0]); continue
		# Попадание по врагу — честный бросок: повторяем, пока не попадёт (промах = 0 вспышек).
		var flashes_seen := 0
		for attempt in 8:
			emits.clear()
			var flashes_before := _count_flashes(scn)
			scn._abilities.use_ability(u, enemy, ab)
			flashes_seen = 0
			var tt := Time.get_ticks_msec()
			while Time.get_ticks_msec() - tt < 2500:
				await get_tree().process_frame
				flashes_seen = maxi(flashes_seen, _count_flashes(scn) - flashes_before)
			if u.active_stance: u.active_stance = null
			var want_now: int = c[2] if c[2] > 0 else scn.formation.get_living_team_members(scn.state.enemies_team).size()
			if emits.size() >= want_now: break
		var want: int = c[2] if c[2] > 0 else scn.formation.get_living_team_members(scn.state.enemies_team).size()
		var tex_ok := emits.all(func(e): return e[0] == ab)
		var flashes: int = flashes_seen
		print("%s «%s» (%s): сигналов %d, вспышек на поле %d, ожидалось %d, звук %s" % [c[0], ab.name, ab.attack_effect_texture.resource_path.get_file(), emits.size(), flashes, want, ab.attack_sfx.resource_path.get_file() if ab.attack_sfx else "—"])
		if ab.attack_effect_texture.resource_path.get_file() != c[3]: _f("%s: не та картинка" % ab.name)
		if emits.size() != want or not tex_ok: _f("%s: сигналов %d вместо %d" % [ab.name, emits.size(), want])
		if flashes != want: _f("%s: вспышек %d вместо %d" % [ab.name, flashes, want])
		if u.active_stance: u.active_stance = null
	print("CAST FLASH TEST FAILS=", fails)
	get_tree().quit(0)

func _count_flashes(scn) -> int:
	var n := 0
	for arr in [scn.hero_visuals, scn.enemy_visuals]:
		for v in arr:
			if v == null: continue
			for ch in v.get_children():
				if ch is TextureRect and ch.z_index == 1001 and not ch.is_queued_for_deletion(): n += 1
	return n
