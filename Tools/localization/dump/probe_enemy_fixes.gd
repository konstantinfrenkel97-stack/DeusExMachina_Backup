extends Node
## Проверка исправлений на настоящих ресурсах в настоящей battle_scene: способности
## применяются тем же исполнителем, что и в бою (BattleAbilities.use_ability).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "", ""]
	for g in heroes: if g != "": CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var virgo_mode := "--virgo" in OS.get_cmdline_user_args()
	var es: Array[String] = ["res://Enemies/Dungeon/Tunnels/Dwarf_shield/dwarf_shield.tres",
		"res://Enemies/Sky/Mountains/Oni_sorcerer/oni_sorcerer.tres",
		"res://Enemies/Forest/Garden/Unicorn/unicorn.tres",
		"res://Enemies/Sky/Stars/Virgo/virgo.tres"]
	if virgo_mode:
		es = ["res://Enemies/Sky/Stars/Virgo/virgo.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	for k in 10: await get_tree().process_frame
	var scn = get_tree().current_scene
	scn._voice_line_busy_until_msec = 1 << 40
	var by := {}
	for u in scn.state.enemies_team: if u: by[u.unit_name] = u
	var thor = scn.state.heroes_team[0]
	for u in scn.state.heroes_team + scn.state.enemies_team: if u: u.max_hp = 1000; u.current_hp = 900
	var log := []
	scn.events.log_line.connect(func(t): log.append(t))
	print("ENEMIES: ", by.keys())
	if virgo_mode:
		var vg0 = by.get("Дева")
		var ab_d: AbilityResource = null
		for a in vg0.active_abilities: if a.name == "Как повелели звезды": ab_d = a
		var hps0 := {}
		for u in scn.state.enemies_team: if u: hps0[u] = u.current_hp
		scn._abilities.use_ability(vg0, vg0, ab_d)
		await RealTimeWait.wait(self, 1.0)
		for u in hps0:
			print("VIRGO ally %s hp %d -> %d" % [u.unit_name, hps0[u], u.current_hp])
			if u.current_hp < hps0[u]: _f("Дева ранила союзника %s" % u.unit_name)
		print("ENEMY FIXES PROBE FAILS=", fails)
		get_tree().quit(0)
		return
	# 1) Гном-щитовик «Поднять щиты» (цель — сам)
	var dw = by.get("Гном-щитовик")
	var ab_shield: AbilityResource = null
	for a in dw.active_abilities: if a.name == "Поднять щиты": ab_shield = a
	var hp0: int = dw.current_hp
	scn._abilities.use_ability(dw, dw, ab_shield)
	await RealTimeWait.wait(self, 1.0)
	print("DWARF hp %d -> %d armor_effects=%s" % [hp0, dw.current_hp, dw.active_effects.filter(func(e): return e.get("stat","") == "armor")])
	if dw.current_hp < hp0: _f("гном ранил сам себя")
	# 2) Красный Они «Пламенный дождь» (стойка, цель — сам)
	var oni = by.get("Красный Они")
	var ab_rain: AbilityResource = null
	for a in oni.active_abilities: if a.name == "Пламенный дождь": ab_rain = a
	hp0 = oni.current_hp
	scn._abilities.use_ability(oni, oni, ab_rain)
	await RealTimeWait.wait(self, 1.0)
	print("ONI hp %d -> %d stance=%s" % [hp0, oni.current_hp, oni.active_stance.name if oni.active_stance else null])
	if oni.current_hp < hp0: _f("Они ранил сам себя")
	if oni.active_stance == null: _f("Они не встал в стойку")
	# 4) Единорог «Кровь единорога» по союзнику и «Очищающий рог» по Тору с 2 дебаффами
	var uni = by.get("Единорог")
	var ab_blood: AbilityResource = null
	var ab_horn: AbilityResource = null
	for a in uni.active_abilities:
		if a.name == "Кровь единорога": ab_blood = a
		if a.name == "Очищающий рог": ab_horn = a
	dw.current_hp = 300
	var lb := log.size()
	scn._abilities.use_ability(uni, dw, ab_blood)
	await RealTimeWait.wait(self, 1.0)
	print("BLOOD dwarf hp=%d log=%s" % [dw.current_hp, log.slice(lb)])
	if dw.current_hp != dw.max_hp: _f("Кровь единорога не вылечила союзника полностью")
	thor.active_effects.append({"stat": "accuracy", "value": -5, "duration": 3, "source_ability": "probe"})
	thor.active_effects.append({"stat": "evasion", "value": -5, "duration": 3, "source_ability": "probe"})
	uni.accuracy_modifier += 500
	lb = log.size()
	scn._abilities.use_ability(uni, thor, ab_horn)
	await RealTimeWait.wait(self, 1.0)
	var horn := log.slice(lb).filter(func(t): return t.contains("Очищающий рог"))
	print("HORN log=", log.slice(lb))
	if horn.is_empty(): _f("бонус «Очищающего рога» за дебаффы не сработал")
	print("ENEMY FIXES PROBE FAILS=", fails)
	get_tree().quit(0)
