extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## Карточка юнита в настоящем бою (Арена: Тор, Локи, Гладиатор — настоящие ресурсы):
##  • при наведении на юнита карточка обычной высоты — не заходит на полоски здоровья;
##  • курсор на карточке (настоящие события мыши) — описание КАЖДОЙ вкладки помещается
##    целиком (владелец, 17 декабря: было видно 3 строки из 5–8);
##  • под названием способности — кружки позиций;
##  • курсор ушёл с карточки — она закрывается.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	_run.call_deferred()

func _move(p: Vector2) -> void:
	for k in 20:
		var ev := InputEventMouseMotion.new(); ev.position = p + Vector2(k % 2, 0); ev.global_position = ev.position
		Input.parse_input_event(ev); get_viewport().warp_mouse(ev.position)
		await get_tree().process_frame
	await RealTimeWait.wait(self, 0.4)

func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	CombatManager.select_location("arena")
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Loki/Loki.tres"]: CampaignState.add_god(g)
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Loki/Loki.tres", "", ""]
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 40: await get_tree().process_frame
	scn.state.battle_running = false
	var panel: Control = scn._hover_info_panel
	var checked := 0
	for u in [scn.state.heroes_team[0], scn.state.heroes_team[1], scn.state.enemies_team[0]]:
		scn._info.on_unit_hovered(u)
		for k in 10: await get_tree().process_frame
		var base_top: float = panel.get_global_rect().position.y
		var hp_bottom: float = scn._hud.get_bottom_controls_top()
		if base_top < hp_bottom: _f("%s: карточка при наведении на юнита заходит на полоски (%.0f < %.0f)" % [u.unit_name, base_top, hp_bottom])
		await _move(panel.get_global_rect().position + Vector2(panel.size.x * 0.7, panel.size.y - 20))
		for i in scn._info._card_tabs.size():
			scn._info._show_card_tab(i, true)
			for k in 6: await get_tree().process_frame
			var content: float = scn._hover_label.get_content_height()
			var visible: float = scn._hover_label_scroll.size.y
			var title: String = scn._info._card_tab_title.text
			var has_pos: bool = scn._info._card_tab_positions.visible
			print("%s / %s: текст %d, видно %d, кружки=%s" % [u.unit_name, title, int(content), int(visible), has_pos])
			if content > visible + 1.0: _f("%s / %s: описание не помещается (%d из %d)" % [u.unit_name, title, int(visible), int(content)])
			var is_ability: bool = str(scn._info._card_tabs[i].get("positions", "")) != "" or i < u.active_abilities.size()
			if is_ability and not has_pos: _f("%s / %s: нет кружков позиций" % [u.unit_name, title])
			checked += 1
		await _move(Vector2(get_viewport().get_visible_rect().size.x * 0.5, 60))
		if panel.visible: _f("%s: курсор ушёл с карточки, а она осталась" % u.unit_name)
	if checked < 10: _f("проверено вкладок: %d" % checked)
	print("UNIT CARD FIT TEST FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)
