extends Node
## Для раннера: у каждого бога-хозяина локации, у которого немезис-диалог уже написан
## (есть строка nemesis_1), — бог и миссия 3 его локации берутся из файла диалога.
static func test_cases(_full: bool, _jobs: int) -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("id=\"nemesis_choice\"\\][\\s\\S]*?required_mission_path = \"([^\"]+)\"")
	for g in Locations.host_god_paths():
		var folder: String = g.get_base_dir().get_file()
		var path := "res://Dialogues/Gods_dialogue/%s_dialogue_1.tres" % folder
		if not FileAccess.file_exists(path):
			continue
		var text := FileAccess.get_file_as_string(path)
		if not text.contains("line_id = \"nemesis_1\""):
			continue
		var m := re.search(text)
		if m == null:
			continue
		out.append({"name": g.get_file().get_basename(), "args": ["--god=" + g, "--mission=" + m.get_string(1)]})
	return out
## Реальный путь: новая кампания → диалог бога в экране кампании (варианта «Немезис» нет) →
## настоящая третья миссия локации через MissionState.start_mission и кнопки mission_scene,
## бои — настоящий battle_scene (завершаются штатной победой BattleOutcome._end_battle(true),
## чтобы не ждать ручных ходов) → итоговые экраны → возврат в кампанию → диалог бога:
## вариант «Немезис» есть, по нему проигрываются реплики и диалог возвращается в меню выбора.
## Аргументы: --god=res://Gods/Set/Set.tres --mission=res://Missions/Arena/Arena_Mission_3.tres

var GOD := ""
var MISSION := ""
var fails := 0

func _f(m: String) -> void:
	fails += 1
	print("FAIL: ", m)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--god="): GOD = a.substr(6)
		if a.begins_with("--mission="): MISSION = a.substr(10)
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _wait(pred: Callable, sec: float = 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame
		if pred.call(): return true
	return pred.call()

func _choice_texts() -> Array:
	var p = DialogueManager._player
	var out := []
	if p == null: return out
	for b in p.choices_container.get_children():
		if b is Button and not b.is_queued_for_deletion(): out.append(b.text)
	return out

## Открывает диалог бога так же, как кнопка на портрете, и проматывает до меню выбора.
func _open_god_dialogue() -> Array:
	var scr = get_tree().current_scene
	scr._story._on_god_dialogue_requested(GOD)
	await _wait(func(): return DialogueManager._player != null)
	for i in 200:
		await get_tree().process_frame
		if _choice_texts().size() > 0: break
		DialogueManager._player._advance()
	return _choice_texts()

func _run() -> void:
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	var squad: Array[String] = [GOD]
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]:
		if squad.size() < 4 and g != GOD: squad.append(g)
	for g in squad: CampaignState.add_god(g)
	# --- до миссии
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _wait(func(): return get_tree().current_scene != null and get_tree().current_scene.get("_story") != null)
	for k in 10: await get_tree().process_frame
	var before := await _open_god_dialogue()
	print("BEFORE choices=", before)
	if before.has("Немезис"): _f("вариант «Немезис» виден до прохождения миссии")
	DialogueManager.close_dialogue()
	for k in 5: await get_tree().process_frame
	# --- миссия
	MissionState.clear_mission_run()
	MissionState.run.heroes = squad.duplicate()
	MissionState.run.heroes_set = true
	CombatManager.battle.heroes = squad.duplicate()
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
			print("DBG idx=", MissionState.run.scene_index, " cur=", MissionState.run.scene.resource_path.get_file() if MissionState.run.scene else "null", " paused=", get_tree().paused, " cs_id=", cs.get_instance_id() if cs else 0, " scene=", cs.scene_file_path if cs else "null", " dlg=", DialogueManager.is_active(), " btns=", btns)
		if cs == null: continue
		if cs.scene_file_path == "res://Campaign/campaign_screen.tscn": break
		if cs is BattleScene:
			for k in 20: await get_tree().process_frame
			# За 20 кадров бой мог закончиться сам и сцена уже освобождена.
			if not is_instance_valid(cs) or not (get_tree().current_scene == cs): continue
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
			var cur = MissionState.run.scene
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
				var before_idx = MissionState.run.scene_index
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
	if get_tree().current_scene == null or get_tree().current_scene.scene_file_path != "res://Campaign/campaign_screen.tscn":
		_f("не вернулись в кампанию"); print("NEMESIS DIALOGUE TEST FAILS=", fails); get_tree().quit(1); return
	print("MISSION completed=", CampaignState.is_mission_completed(MISSION), " scenes=", scenes_seen.size())
	if not CampaignState.is_mission_completed(MISSION): _f("миссия не отмечена пройденной")
	await _wait(func(): return not DialogueManager.is_active(), 5.0)
	for k in 10: await get_tree().process_frame
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	for k in 5: await get_tree().process_frame
	# --- после миссии
	var after := await _open_god_dialogue()
	print("AFTER choices=", after)
	if not after.has("Немезис"):
		_f("вариант «Немезис» не появился")
	else:
		var p = DialogueManager._player
		for b in p.choices_container.get_children():
			if b is Button and b.text == "Немезис": b.pressed.emit()
		var n := 0
		for i in 300:
			await get_tree().process_frame
			if _choice_texts().size() > 0: break
			var line = p._get_current_line()
			if line != null:
				n += 1
				if n <= 3: print("LINE ", line.speaker_name, ": ", line.text)
			p._advance()
		print("NEMESIS lines=", n, " back_to_choices=", _choice_texts().size() > 0)
		if n == 0: _f("ветка «Немезис» пустая")
	print("NEMESIS DIALOGUE TEST FAILS=", fails)
	get_tree().quit(0)
