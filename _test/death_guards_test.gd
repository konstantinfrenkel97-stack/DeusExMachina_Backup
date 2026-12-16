extends Node
## Щиты «вместо смерти» (DeathGuards) в настоящем бою: настоящие ресурсы Кощея, Тора с
## настоящим «Пером феникса» (надето через снаряжение кампании) и Бессмертного в Пустыне,
## бой через battle_scene. Смертельный урон — Combatant.take_damage, как у способностей.
## Проверяется: кто спасён и с каким HP, расход щита, строка лога, что второй раз щит
## (перо, Бессмертный) не спасает и боец погибает по-настоящему (died → on_unit_killed).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

const THOR := "res://Gods/Thor/thor.tres"
const KOSCHEI := "res://Gods/Koschei/Koschei.tres"
const FEATHER := "res://Items/Trinkets/Rare/phoenix_feather.tres"
const IMMORTAL := "res://Enemies/Civilization/Desert/Immortal/Immortal.tres"

func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	CombatManager.select_location("desert")
	for g in [THOR, KOSCHEI]: CampaignState.add_god(g)
	CampaignState.add_item(FEATHER)
	var feather := load(FEATHER) as ItemResource
	CampaignState.gods.set_god_equipment_path(THOR, feather.item_type, FEATHER)
	var heroes: Array[String] = [THOR, KOSCHEI, "", ""]
	CombatManager.battle.heroes = heroes
	var es: Array[String] = [IMMORTAL, "", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 30: await get_tree().process_frame
	scn.state.battle_running = false
	var log: Array[String] = []
	scn.events.log_line.connect(func(t): log.append(t))
	var thor: Combatant = scn.state.heroes_team[0]
	var kosch: Combatant = scn.state.heroes_team[1]
	var imm: Combatant = scn.state.enemies_team[0]
	if thor == null or kosch == null or imm == null: _f("бой не собрался"); _end(); return
	if not thor.has_item_effect("phoenix_feather"): _f("перо не надето на Тора")

	# Перо феникса: спасает один раз, второй раз — гибель.
	_lethal(thor)
	_check(thor, thor.max_hp, "Перо феникса", log)
	_lethal(thor)
	if thor.current_hp > 0: _f("перо спасло второй раз")

	# Кощей: заряд жизни — 50% HP, заряд расходуется, эффекты сброшены.
	var charges := kosch.life_charges
	kosch.is_stunned = true
	kosch.active_effects.append(BattleEffect.make("armor", -5, 3))
	_lethal(kosch)
	_check(kosch, int(kosch.max_hp * 0.5), "Кощей", log)
	if kosch.life_charges != charges - 1: _f("заряд Кощея не израсходован (%d → %d)" % [charges, kosch.life_charges])
	if kosch.is_stunned or not kosch.active_effects.is_empty(): _f("Кощей воскрес с оглушением/эффектами")

	# Бессмертный: полное HP один раз, затем гибель.
	_lethal(imm)
	_check(imm, imm.max_hp, "Щит смерти", log)
	_lethal(imm)
	if imm.current_hp > 0: _f("щит Бессмертного сработал второй раз")
	_end()

const SAVED_PHRASES := ["гибель предотвращена", "заряд жизни", "вместо гибели"]

func _lethal(u: Combatant) -> void:
	u.take_damage(u.current_hp + 1000)

func _check(u: Combatant, want_hp: int, log_tag: String, log: Array[String]) -> void:
	# Строка щита: метка + фраза о спасении (у Пера феникса есть и строка потери HP за ход).
	var line := ""
	for t in log:
		if t.contains(log_tag) and SAVED_PHRASES.any(func(p): return t.contains(p)):
			line = t
	print("%s: HP %d/%d, лог: %s" % [u.unit_name, u.current_hp, u.max_hp, line])
	if u.current_hp != want_hp: _f("%s: HP %d, ждали %d" % [u.unit_name, u.current_hp, want_hp])
	if line == "": _f("%s: нет строки лога «%s»" % [u.unit_name, log_tag])

func _end():
	print("DEATH GUARDS TEST FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)
