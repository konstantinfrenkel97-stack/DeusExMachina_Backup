extends Node
## Код-ревью п.14: пассивка Суккуба (-30% урона от богов, кроме Дану, Морганы, Чернобога)
## опознаёт богов по пути ресурса, а не по имени. Настоящий бой в Аду, настоящие атаки.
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
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Danu/Danu.tres", "res://Gods/Morgan/Morgan.tres", ""]
	for h in heroes: if h != "": CampaignState.add_god(h)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Dungeon/Hell/Succubus/Succubus.tres", "", "", ""]
	CombatManager.battle.enemies = es
	load("res://battle_setup.gd").apply_location_to_combat_manager("hell")
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	for k in 60: await get_tree().process_frame
	var scn = get_tree().current_scene
	scn.state.battle_running = false
	var lines := []
	scn.events.log_line.connect(func(t): lines.append(t))
	var suc: Combatant = scn.state.enemies_team[0]
	for h in scn.state.heroes_team:
		if h == null: continue
		var ab: AbilityResource = null
		for a in h.active_abilities:
			if a and a.damage_modifier > 0 and a.target_type == "Enemy" and Combatant.can_be_targeted_at(suc, a) and h.can_use_ability_from_position(a): ab = a; break
		if ab == null: print("нет атаки у ", h.unit_name); continue
		var got := false
		for i in 15:
			suc.current_hp = suc.max_hp
			var before := lines.size()
			scn._abilities.use_ability(h, suc, ab)
			for k in 5: await get_tree().process_frame
			var chunk := "\n".join(lines.slice(before))
			if chunk.contains("урона") and not chunk.contains("промах"):
				got = true
				var has := chunk.contains("[Суккуб]")
				print("%s → Суккуб: резист %s" % [h.unit_name, has])
				var want: bool = not GameIds.SUCCUBUS_RESIST_IGNORED_BY.has(h.source_resource_path)
				if has != want: _f("%s: резист %s, ожидалось %s" % [h.unit_name, has, want])
				break
		if not got: _f("%s не попал за 15 ударов" % h.unit_name)
	print("SUCCUBUS RESIST TEST FAILS=%d" % fails)
	get_tree().quit(fails)
