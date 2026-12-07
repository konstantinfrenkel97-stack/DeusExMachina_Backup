extends Node
## Реальный путь стартовой обучающей миссии: новая игра (CampaignState.reset_all),
## 4 бога в ростере, campaign_story._launch_first_battle_mission() -> mission_select.tscn,
## нажатия настоящих кнопок богов и «Вперед» -> mission_scene.tscn. Печатает, что видно на экране.

const GODS := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]

func _ready() -> void:
	get_tree().current_scene = null
	call_deferred("_run")

func _wait(pred: Callable, sec := 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000):
		await get_tree().process_frame
		if pred.call(): return true
	return false

func _run() -> void:
	CampaignState.reset_all()
	for g in GODS: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true
	# то же, что campaign_story._launch_first_battle_mission()
	MissionState.requested_mission_path = CampaignScreen.FIRST_BATTLE_MISSION_PATH
	MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
	get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
	await _wait(func(): return get_tree().current_scene != null and get_tree().current_scene.get("_start_button") != null)
	var ms = get_tree().current_scene
	print("SELECT title=", ms.title_label.text.replace("\n", " | "))
	# клик по богу, затем клик по слоту — настоящие обработчики gui_input экрана подготовки
	var slot_i := 0
	for i in ms._god_buttons.size():
		if ms._god_button_paths[i] == "" or slot_i >= 4: continue
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
		ms._god_buttons[i].gui_input.emit(ev)
		ms._slot_buttons[slot_i].gui_input.emit(ev)
		slot_i += 1
		await get_tree().process_frame
	print("SELECTED ", ms._selected_heroes)
	ms._start_button.pressed.emit()
	var ok = await _wait(func(): return get_tree().current_scene != null and get_tree().current_scene.has_method("_apply_outcome_effects"))
	if not ok:
		print("FAIL: mission_scene не открылась, текущая сцена: ", get_tree().current_scene)
		get_tree().quit(1); return
	await get_tree().process_frame
	await get_tree().process_frame
	var sc = get_tree().current_scene
	print("MISSION current_scene_res=", MissionState.get("current_scene"))
	print("TITLE=[", sc.title_label.text, "]")
	print("BODY=[", sc.body_label.text, "]")
	var n := 0
	for c in sc.choices_container.get_children():
		if c is Button: n += 1; print("CHOICE=[", c.text, "]")
	print("CHOICES=", n)
	get_tree().quit(0)
