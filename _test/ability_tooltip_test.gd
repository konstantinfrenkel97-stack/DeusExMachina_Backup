extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## Реальный бой: ждём хода героя, наводим настоящий курсор на каждую кнопку способности.
## Описание должно появиться сразу (через 1–2 кадра, без задержки 0.5 с), его нижний край —
## ровно верхний край кнопки, кнопку не перекрывает; стандартная подсказка Godot не всплывает.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _move(p: Vector2):
	var ev := InputEventMouseMotion.new(); ev.position = p; ev.global_position = p
	Input.parse_input_event(ev); get_viewport().warp_mouse(p)
func _tip():
	for c in get_tree().root.get_children():
		if c is CanvasLayer:
			var t = c.get_node_or_null("InstantAbilityTooltip")
			if t != null and t.visible and t.modulate.a > 0.5: return t
	return null
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var heroes: Array[String] = ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Chernobog/Chernobog.tres", "res://Gods/Loki/Loki.tres"]
	for g in heroes: CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	t0 = Time.get_ticks_msec()
	while not (scn.state.waiting_for_player and scn.state.active_unit != null and scn._is_player_hero(scn.state.active_unit)) and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	for k in 20: await get_tree().process_frame
	print("ACTIVE ", scn.state.active_unit.unit_name)
	var buttons: Array = []
	for b in scn.slots: if b.is_visible_in_tree(): buttons.append(b)
	if scn.slot_ult.is_visible_in_tree(): buttons.append(scn.slot_ult)
	var shot := false
	for b in buttons:
		_move(Vector2(5, 300)); for k in 3: await get_tree().process_frame
		var r: Rect2 = b.get_global_rect()
		var p: Vector2 = r.get_center()
		_move(p)
		var frames := 0
		var tip = null
		while frames < 10:
			await get_tree().process_frame; frames += 1
			tip = _tip()
			if tip != null: break
		if tip == null: _f("описание %s не появилось за 10 кадров" % b.name); continue
		var tr: Rect2 = tip.get_global_rect()
		print("BTN %-8s rect=%s tip=%s frames=%d bottom_gap=%.1f overlap=%s" % [b.name, r, tr, frames, r.position.y - tr.end.y, tr.intersects(r)])
		if frames > 3: _f("описание %s появилось не сразу (%d кадров)" % [b.name, frames])
		if absf(tr.end.y - r.position.y) > 1.0: _f("нижний край описания %s не совпадает с верхом кнопки (%.1f)" % [b.name, tr.end.y - r.position.y])
		if tr.intersects(r.grow(-0.5)): _f("описание %s наезжает на кнопку" % b.name)
		if not shot:
			get_viewport().get_texture().get_image().save_png("user://ability_tooltip.png"); shot = true
		await RealTimeWait.wait(self, 1.0)
		for c in b.get_children(true):
			if c is Popup and c.visible: _f("всплыла ещё и стандартная подсказка Godot у %s" % b.name)
	_move(Vector2(5, 300)); for k in 3: await get_tree().process_frame
	if _tip() != null: _f("описание не исчезло после ухода курсора")
	print("ABILITY TOOLTIP TEST FAILS=", fails)
	get_tree().quit(0)
