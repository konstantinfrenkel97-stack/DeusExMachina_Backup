extends Node
## Реальный путь: настоящая миссия First_battle (MissionState.start_mission, кнопки
## mission_scene, настоящий battle_scene, итоговые экраны) → возврат в кампанию →
## диалог After_first_battle проигрывается до конца → интерфейс кампании (всё, что было
## видно сразу после диалога у других экранов) снова видим.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
var GOD := "res://Gods/Zeus/zeus.tres"
var MISSION := "res://Missions/First_battle.tres"

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _wait(pred: Callable, sec: float = 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame
		if pred.call(): return true
	return pred.call()

func _visible_top(cs) -> Array:
	var out := []
	for c in cs.get_children():
		if (c is CanvasItem and c.visible) or (c is Window and c.visible):
			out.append(String(c.name) if not String(c.name).begins_with("@") else c.get_class())
	out.sort()
	return out

func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	var squad: Array[String] = [GOD, "res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
	for g in squad: CampaignState.add_god(g)
	# эталон: какие элементы кампании видны без диалога
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _wait(func(): return get_tree().current_scene != null and get_tree().current_scene.get("_story") != null)
	for k in 20: await get_tree().process_frame
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	for k in 5: await get_tree().process_frame
	var cs0 = get_tree().current_scene
	cs0._restore_after_dialogue()
	for k in 5: await get_tree().process_frame
	var baseline := _visible_top(cs0)
	print("BASELINE visible=", baseline)
	# --- миссия
	CombatManager.reset_mission()
	CombatManager.mission_heroes = squad.duplicate()
	CombatManager.mission_heroes_set = true
	CombatManager.selected_heroes = squad.duplicate()
	var mission: MissionResource = load(MISSION)
	if not MissionState.start_mission(mission, squad):
		_f("миссия не стартовала"); get_tree().quit(1); return
	get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
	var t0 := Time.get_ticks_msec()
	var scenes_seen := []
	while Time.get_ticks_msec() - t0 < 240000:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if (Time.get_ticks_msec() - t0) % 3000 < 20:
			var btns := []
			if cs != null and cs.get("choices_container") != null:
				for b in cs.choices_container.get_children(): if b is Button: btns.append("%s%s" % [b.text, "(off)" if b.disabled else ""])
			print("DBG idx=", MissionState.current_scene_index, " cur=", MissionState.current_scene.resource_path.get_file() if MissionState.current_scene else "null", " paused=", get_tree().paused, " cs_id=", cs.get_instance_id() if cs else 0, " scene=", cs.scene_file_path if cs else "null", " dlg=", DialogueManager.is_active(), " btns=", btns)
		if cs == null: continue
		if cs.scene_file_path == "res://Campaign/campaign_screen.tscn": break
		if cs is BattleScene:
			for k in 20: await get_tree().process_frame
			if not cs.state.battle_ending:
				print("BATTLE won (штатный _end_battle(true))")
				cs._outcome.end_battle(true)
			await _wait(func(): return not (get_tree().current_scene is BattleScene), 10.0)
			continue
		if cs.has_method("_apply_outcome_effects"):
			if cs._mission_stats_overlay != null and is_instance_valid(cs._mission_stats_overlay):
				cs._on_mission_stats_continue_pressed(); continue
			if cs._mission_reward_overlay != null and is_instance_valid(cs._mission_reward_overlay):
				cs._on_mission_reward_continue_pressed(); continue
			if cs._mission_banner_overlay != null and is_instance_valid(cs._mission_banner_overlay):
				var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
				cs._on_mission_banner_input(ev); continue
			var cur = MissionState.current_scene
			if cur != null and not scenes_seen.has(cur.resource_path):
				scenes_seen.append(cur.resource_path)
				print("SCENE ", cur.resource_path.get_file())
			var pick: Button = null
			for b in cs.choices_container.get_children():
				if b is Button and not b.is_queued_for_deletion() and not b.disabled:
					if b.text == "Продолжить": pick = b; break
					if pick == null: pick = b
			if pick != null:
				var before_id = cs.get_instance_id()
				var before_idx = MissionState.current_scene_index
				var before_btn = pick.text
				pick.pressed.emit()
				# не жмём повторно, пока идёт переход (повторное нажатие перезапускает переход)
				await _wait(func():
					var c2 = get_tree().current_scene
					if c2 == null or c2.get_instance_id() != before_id: return true
					if c2.get("_mission_banner_overlay") != null or c2.get("_mission_reward_overlay") != null: return true
					for b in c2.choices_container.get_children():
						if b is Button and not b.is_queued_for_deletion() and b.text != before_btn: return true
					return false, 8.0)
	var cs = get_tree().current_scene
	if cs == null or cs.scene_file_path != "res://Campaign/campaign_screen.tscn":
		_f("не вернулись в кампанию"); print("AFTER BATTLE UI TEST FAILS=", fails); get_tree().quit(1); return
	await _wait(func(): return DialogueManager.is_active(), 5.0)
	print("DIALOGUE active=", DialogueManager.is_active())
	var n := 0
	while DialogueManager.is_active() and n < 400:
		var p = DialogueManager._player
		var btns := []
		for b in p.choices_container.get_children():
			if b is Button and not b.is_queued_for_deletion(): btns.append(b)
		if btns.size() > 0: btns[0].pressed.emit()
		else: p._advance()
		n += 1
		await get_tree().process_frame
	for k in 20: await get_tree().process_frame
	# если следом пошли другие диалоги — доигрываем и их
	var m := 0
	while DialogueManager.is_active() and m < 800:
		var p2 = DialogueManager._player
		var b2 := []
		for b in p2.choices_container.get_children():
			if b is Button and not b.is_queued_for_deletion(): b2.append(b)
		if b2.size() > 0: b2[0].pressed.emit()
		else: p2._advance()
		m += 1
		await get_tree().process_frame
	for k in 20: await get_tree().process_frame
	cs = get_tree().current_scene
	var after := _visible_top(cs)
	print("AFTER dialogue steps=", n, " visible=", after)
	if after != baseline: _f("после диалога интерфейс не восстановлен: было %s, стало %s" % [baseline, after])
	get_viewport().get_texture().get_image().save_png("user://after_first_battle_ui.png") if DisplayServer.get_name() != "headless" else null
	print("AFTER BATTLE UI TEST FAILS=", fails)
	get_tree().quit(0)
