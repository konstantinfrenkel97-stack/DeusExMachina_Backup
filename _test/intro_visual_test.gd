extends Node
## Настоящая «Новая игра» в рендере: кнопка NewGameButton главного меню, реплики листаются
## настоящим _advance(), Esc — настоящим событием клавиатуры. Снимает скриншоты меню из
## диалога, заставки с лого, экрана кампании во время диалога и после; печатает, какая
## музыка играет в ключевые моменты.

var shots := "/tmp/iv"

func _ready() -> void:
	get_tree().current_scene = null
	call_deferred("_run")

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [shots, name])
	print("SHOT ", name)

func _music() -> String:
	var p: AudioStreamPlayer = MusicManager._player
	var mm = get_tree().current_scene
	var menu_music := ""
	if mm != null and mm.has_node("MusicPlayer"):
		var mp: AudioStreamPlayer = mm.get_node("MusicPlayer")
		menu_music = "menu:%s(%s)" % [mp.stream.resource_path.get_file() if mp.stream else "-", "on" if mp.playing else "off"]
	return "manager:%s(%s) %s" % [p.stream.resource_path.get_file() if p.stream else "-", "on" if p.playing else "off", menu_music]

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new(); ev.keycode = code; ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame

func _run() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
	for i in 30: await get_tree().process_frame
	var mm = get_tree().current_scene
	mm.get_node("Center/VBoxContainer/NewGameButton").pressed.emit()
	var t0 := Time.get_ticks_msec()
	var menu_checked := false
	var logo_shots := 0
	var seen := {}
	while Time.get_ticks_msec() - t0 < 120000:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		# заставка с лого
		if cs != null and cs.has_node("LogoInterlude"):
			var el := Time.get_ticks_msec()
			if logo_shots == 0:
				await get_tree().create_timer(1.6).timeout
				await _shot("logo_black"); logo_shots += 1
				print("MUSIC at black: ", _music())
				await get_tree().create_timer(3.2).timeout
				await _shot("logo_full"); logo_shots += 1
			continue
		if cs != null and cs.scene_file_path.find("campaign_screen") >= 0 and not DialogueManager.is_active():
			for k in 20: await get_tree().process_frame
			if not DialogueManager.is_active(): break
		if not DialogueManager.is_active(): continue
		var p = DialogueManager._player
		if p == null or not p.is_node_ready(): continue
		var did: String = p._get_dialogue_id().get_file()
		var key := "%s#%d" % [did, p._current_index]
		if not seen.has(key):
			seen[key] = true
			if p._current_index == 0 or (did == "Third_intro_dialogue.tres" and p._current_index in [12, 13]):
				for k in 2: await get_tree().process_frame
				print("MUSIC %s: %s" % [key, _music()])
			if not menu_checked and did == "first_dialogue" or (not menu_checked and p._current_index == 2):
				menu_checked = true
				await _key(KEY_ESCAPE)
				for k in 3: await get_tree().process_frame
				print("MENU open=", p._is_menu_open(), " index=", p._current_index)
				await _shot("dialogue_menu")
				# клик мимо меню не листает реплику
				var idx: int = p._current_index
				p._input(_lmb(Vector2(800, 700)))
				print("MENU blocks advance: ", p._current_index == idx)
				await _key(KEY_ESCAPE)
				for k in 3: await get_tree().process_frame
				print("MENU closed=", not p._is_menu_open(), " dialogue_active=", DialogueManager.is_active())
		var buttons: Array = []
		for b in p.choices_container.get_children():
			if b is Button and b.visible and not b.disabled: buttons.append(b)
		if not buttons.is_empty(): buttons[0].pressed.emit()
		else: p._advance()
		for k in 2: await get_tree().process_frame
	var scr = get_tree().current_scene
	print("CAMPAIGN ", scr.scene_file_path, " music: ", _music())
	for k in 30: await get_tree().process_frame
	# открытое окно (Сад творения) + диалог: окно и интерфейс должны спрятаться, не закрыться
	scr._creation._show_creation_window()
	for k in 5: await get_tree().process_frame
	await _shot("campaign_open")
	var overlay = scr._creation_overlay
	var vis_before := _visible_children(scr)
	DialogueManager.show_dialogue_path("res://Dialogues/Instructions/Find_garden_of_creation.tres")
	for k in 5: await get_tree().process_frame
	await _shot("campaign_dialogue")
	print("DURING dialogue: visible children=", _visible_children(scr), " creation overlay valid=", is_instance_valid(overlay))
	DialogueManager._player._finish_dialogue()
	for k in 5: await get_tree().process_frame
	await _shot("campaign_after")
	print("AFTER dialogue: restored=", _visible_children(scr) == vis_before, " overlay visible=", overlay.visible if is_instance_valid(overlay) else "freed")
	get_tree().quit(0)

func _lmb(pos: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true; ev.position = pos
	return ev

func _visible_children(scr) -> Array:
	var r := []
	for c in scr.get_children():
		if (c is CanvasItem and c.visible) or (c is Window and c.visible): r.append(c.name)
	return r
