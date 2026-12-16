extends Node
## Стойка Дану «В гармонии с природой» (жалоба владельца 15 декабря: «не отменяет дебаффы»).
## Настоящий бой: Тор, Дану, Один против настоящего врага; Дану принимает стойку настоящим
## use_ability. Затем КАЖДАЯ способность каждого врага игры, бьющая по противнику, — через
## настоящий BattleAbilities.use_ability по Тору. Под стойкой на Тора не должно лечь ни одного
## дебаффа (отрицательная характеристика, оглушение, периодический урон), а каждая отмена —
## лечить. Раньше пассивки, марки и особые механики клали дебаффы напрямую, мимо иммунитета.
## Контроль: те же способности без стойки — дебаффы ложатся (иначе проверка ничего не значит).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _negative(e) -> bool:
	if not (e is Dictionary): return false
	var st := str(e.get("stat", ""))
	if st == "stun" or st == "periodic_damage": return true
	if st in ["trigger_marker", "regeneration", "provocation_mark", "shield", "hp"]: return false
	return int(e.get("value", 0)) < 0

func _run():
	Localization.set_language("ru")
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Danu/Danu.tres", "res://Gods/Odin/Odin.tres", ""]
	for h in heroes: if h != "": CampaignState.add_god(h)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	while not (get_tree().current_scene is BattleScene): await get_tree().process_frame
	var scn: BattleScene = get_tree().current_scene
	for k in 30: await get_tree().process_frame
	scn.state.battle_running = false
	var danu: Combatant = null; var thor: Combatant = null
	for u in scn.state.heroes_team:
		if u and u.unit_id == &"danu": danu = u
		if u and u.unit_id == &"thor": thor = u
	var monster: Combatant = scn.state.enemies_team[0]
	var abilities: Array[AbilityResource] = []
	for id in GameRegistry.ids_of_kind(&"ability"):
		var ab: AbilityResource = GameRegistry.get_resource(id)
		if ab == null or ab.is_stance or not (ab.target_type in ["Enemy", "All_Enemies"]): continue
		if not (GameRegistry.path_of(id).begins_with("res://Enemies") or GameRegistry.path_of(id).begins_with("res://Nemesis")): continue
		abilities.append(ab)
	# Контроль без стойки
	var landed_without := _hit_all(scn, monster, thor, abilities, null)
	# Стойка
	scn._abilities.use_ability(danu, danu, GameRegistry.get_resource(&"danu.duna_ab4"))
	if danu.active_stance == null: _f("Дану не встала в стойку")
	var heals := [0]
	var landed_with := _hit_all(scn, monster, thor, abilities, heals)
	print("способностей врагов: %d; дебафф лёг без стойки: %d, под стойкой: %d; лечений от отмены: %d" % [abilities.size(), landed_without.size(), landed_with.size(), heals[0]])
	for s in landed_with: _f("под стойкой Дану лёг дебафф: " + s)
	if landed_without.size() < 20: _f("без стойки дебаффы легли лишь от %d способностей — проверка ничего не значит" % landed_without.size())
	if heals[0] == 0: _f("отменённые дебаффы не лечили")
	print("DEBUFF IMMUNITY TEST FAILS=", fails)
	get_tree().quit(fails)

func _hit_all(scn: BattleScene, monster: Combatant, thor: Combatant, abilities: Array[AbilityResource], heals) -> Array:
	var landed: Array = []
	for ab in abilities:
		seed(7)
		thor.max_hp = 100000; thor.current_hp = 50000
		thor.armor = 0; thor.evasion = 0
		monster.current_hp = monster.max_hp; monster.accuracy = 1000; monster.is_stunned = false
		thor.is_stunned = false; thor.stun_resist_chance = 0; thor.stun_resist_turns = 0
		var before := thor.active_effects.duplicate()
		var hp_before := thor.current_hp
		scn._abilities.use_ability(monster, thor, ab)
		var fresh := thor.active_effects.filter(func(e): return not before.has(e) and _negative(e) and e.get("source_id", &"") != &"danu.duna_ab4")
		if not fresh.is_empty(): landed.append("%s → %s" % [ab.id, fresh])
		if heals != null and thor.current_hp > hp_before: heals[0] += 1
		# убрать всё отрицательное и обновить Тору характеристики
		thor.active_effects = thor.active_effects.filter(func(e): return not _negative(e))
		thor.is_stunned = false
	return landed
