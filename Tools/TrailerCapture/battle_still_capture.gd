extends Node
## Trailer stills of two real battles at their first player turn (the "ПОШАГОВЫЕ БОИ"
## card). Rendered natively at the capture size, see capture_window.gd. Pick a shot:
##   ... battle_still_capture.tscn -- --capture-size=3840x2160 --shot=tunnels

const SHOTS := {
	"tunnels": {
		# Left to right on screen: Danu, Zeus, Koschei, Loki (index 0 stands at the front).
		"heroes": ["res://Gods/Loki/Loki.tres", "res://Gods/Koschei/Koschei.tres",
			"res://Gods/Zeus/zeus.tres", "res://Gods/Danu/Danu.tres"],
		"enemies": ["res://Enemies/Dungeon/Tunnels/Dwarf_smith/dwarf_smith.tres",
			"res://Enemies/Dungeon/Tunnels/Dwarf_shield/dwarf_shield.tres",
			"res://Enemies/Dungeon/Tunnels/Kobold/kobold.tres",
			"res://Enemies/Dungeon/Tunnels/Dwarf_smith/dwarf_smith.tres"],
		"background": "res://Background/Tunnels.png",
		"location_id": "tunnels",
		"location_name": "Тоннели",
		"active_hero": 0,
		"info_enemy": -1,
		"settle": 1.0,
	},
	"desert": {
		# Left to right: Hades, Osiris, Set, Shiva; the Immortal's info panel is pinned.
		"heroes": ["res://Gods/Shiva/Shiva.tres", "res://Gods/Set/Set.tres",
			"res://Gods/Osiris/Osiris.tres", "res://Gods/Hades/Hades.tres"],
		"enemies": ["res://Enemies/Civilization/Desert/Immortal/Immortal.tres",
			"res://Enemies/Civilization/Desert/Golden_Scarab/Golden_Scarab.tres",
			"res://Enemies/Civilization/Desert/Mummy/Mummy.tres",
			"res://Enemies/Civilization/Desert/Anubis_Priest/Anubis_Priest.tres"],
		"background": "res://Background/Desert.png",
		"location_id": "desert",
		"location_name": "Пустыня",
		"active_hero": 0,
		"info_enemy": 0,
		# The desert's round-start damage pops "5" over everyone; wait until they fade.
		"settle": 4.0,
	},
}

var battle: BattleScene


func _ready() -> void:
	preload("res://Tools/TrailerCapture/capture_window.gd").apply()
	# The real mouse must not hover units or portraits while the window is recorded.
	get_viewport().gui_disable_input = true
	get_viewport().physics_object_picking = false

	var shot: Dictionary = SHOTS[_shot_name()]
	CombatManager.clear_selection()
	CombatManager.battle.heroes.assign(shot.heroes)
	CombatManager.battle.enemies.assign(shot.enemies)
	CombatManager.selected_background = shot.background
	CombatManager.selected_location_id = shot.location_id
	CombatManager.selected_location_name = shot.location_name
	GameSettings.battle_speed = 1.0

	battle = preload("res://Battle/battle_scene.tscn").instantiate()
	add_child(battle)

	# Let the real round start (location rules such as the desert's 5 damage apply),
	# then wait for the first player turn like a player would.
	var frames := 0
	while not battle.state.waiting_for_player and frames < 300:
		await get_tree().process_frame
		frames += 1
	var wanted: Combatant = battle.state.heroes_team[shot.active_hero]
	if battle.state.active_unit != wanted:
		battle.state.active_unit = wanted
		battle.state.waiting_for_player = true
		battle._hud.show_player_interface(wanted)
		battle._hud.update_turn_order_display()
	if shot.info_enemy >= 0:
		var unit: Combatant = battle.state.enemies_team[shot.info_enemy]
		battle._info.show_unit_info_panel(unit)
		battle._pinned_hover_unit = unit
	print("Trailer still '%s': active %s after %d frames" % [_shot_name(), battle.state.active_unit.unit_name, frames])
	for u in battle.state.heroes_team + battle.state.enemies_team:
		print("  %s %d/%d" % [u.unit_name, u.current_hp, u.max_hp])

	await get_tree().create_timer(shot.settle, true, false, true).timeout
	get_tree().quit()


func _shot_name() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			return arg.trim_prefix("--shot=")
	return "tunnels"
