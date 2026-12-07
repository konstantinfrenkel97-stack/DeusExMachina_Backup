extends Node
## Настоящий клик мышью (через Viewport.push_input) по «Назад» на экране выбора богов
## стартовой миссии; ожидание — возврат на экран кампании.
func _ready() -> void:
	get_tree().current_scene = null
	call_deferred("_run")

func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed
		ev.position = pos; ev.global_position = pos
		get_viewport().push_input(ev)
		await get_tree().process_frame

func _run() -> void:
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]:
		CampaignState.add_god(g)
	MissionState.requested_mission_path = CampaignScreen.FIRST_BATTLE_MISSION_PATH
	MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
	get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
	for i in 20: await get_tree().process_frame
	var ms = get_tree().current_scene
	var bb: Button = ms.back_button
	var r := bb.get_global_rect()
	print("BACK rect=", r, " visible=", bb.is_visible_in_tree(), " disabled=", bb.disabled)
	# кто под курсором в центре кнопки
	# сначала как игрок: клик по богу (начинается перетаскивание) и отпускание над слотом
	var st := get_viewport().get_screen_transform()
	for step in [[ms._god_buttons[0], true], [ms._slot_buttons[0], false], [ms._god_buttons[1], true], [ms._god_buttons[1], false]]:
		var p: Vector2 = st * (step[0] as Control).get_global_rect().get_center()
		var mv := InputEventMouseMotion.new(); mv.position = p; mv.global_position = p
		Input.parse_input_event(mv)
		await get_tree().process_frame
		var bt := InputEventMouseButton.new(); bt.button_index = MOUSE_BUTTON_LEFT; bt.pressed = step[1]
		bt.position = p; bt.global_position = p
		Input.parse_input_event(bt)
		for i in 3: await get_tree().process_frame
	print("SELECTED ", ms._selected_heroes, " drag=", ms._drag_path, " sel_god=", ms._selected_god_path, " sel_slot=", ms._selected_slot_index)
	var c := r.get_center()
	var screen_c: Vector2 = get_viewport().get_screen_transform() * c
	print("screen_transform=", get_viewport().get_screen_transform(), " click at window ", screen_c)
	var ev := InputEventMouseMotion.new(); ev.position = screen_c; ev.global_position = screen_c
	Input.parse_input_event(ev)
	for i in 3: await get_tree().process_frame
	print("HOVERED=", get_viewport().gui_get_hovered_control(), " path=", get_viewport().gui_get_hovered_control().get_path() if get_viewport().gui_get_hovered_control() else "")
	for pressed in [true, false]:
		var b := InputEventMouseButton.new(); b.button_index = MOUSE_BUTTON_LEFT; b.pressed = pressed
		b.position = screen_c; b.global_position = screen_c
		Input.parse_input_event(b)
		for i in 3: await get_tree().process_frame
	for i in 20: await get_tree().process_frame
	print("AFTER scene=", get_tree().current_scene.scene_file_path if get_tree().current_scene else "null")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/shot_after_back.png")
	get_tree().quit(0)
