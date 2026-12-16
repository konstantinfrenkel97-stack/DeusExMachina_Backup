extends Node

var battle: BattleScene

func _ready() -> void:
	preload("res://Tools/TrailerCapture/capture_window.gd").apply()
	# A full real battle setup using the same resources, UI, targeting and ability code as gameplay.
	CombatManager.clear_selection()
	CombatManager.battle.heroes = [
		"res://Gods/Thor/thor.tres",
		"res://Gods/Susanoo/Susanoo.tres",
		"res://Gods/Zeus/zeus.tres",
		"res://Gods/Hades/Hades.tres",
	]
	CombatManager.battle.enemies = [
		"res://Enemies/Civilization/Arena/Novice/Novice.tres",
		"res://Enemies/Sky/Clouds/Cupid/cupid.tres",
		"res://Enemies/Dungeon/Helheim/Banshee/banshee.tres",
		"res://Enemies/Civilization/Desert/Golden_Scarab/Golden_Scarab.tres",
	]
	CombatManager.selected_background = "res://Background/Arena.png"
	CombatManager.selected_location_id = "arena"
	CombatManager.selected_location_name = "Арена"
	GameSettings.battle_speed = 1.0

	battle = preload("res://Battle/battle_scene.tscn").instantiate()
	add_child(battle)
	await get_tree().process_frame
	# Hold the battle in a clean, deterministic state before the staged player action.
	battle.state.battle_running = false
	battle.state.waiting_for_player = false
	await get_tree().create_timer(1.0, true, false, true).timeout

	# Simulate the same two steps as a player click: choose Zeus' first ability, then a target.
	var zeus: Combatant = battle.state.heroes_team[2]
	var target: Combatant = battle.state.enemies_team[0]
	battle.state.battle_running = true
	battle.state.active_unit = zeus
	battle.state.waiting_for_player = true
	battle._hud.show_player_interface(zeus)
	battle._targeting.on_ability_clicked(0)
	await get_tree().create_timer(0.55, true, false, true).timeout
	battle._targeting.on_unit_selected(target)

	await get_tree().create_timer(2.3, true, false, true).timeout
	get_tree().quit()
