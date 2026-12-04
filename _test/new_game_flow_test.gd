extends Node
## Настоящая «Новая игра»: main_menu.tscn -> кнопка NewGameButton -> заставка и все стартовые
## диалоги (реплики листаются настоящим _advance()/нажатием кнопок выбора) -> campaign_screen.
## Печатает каждую показанную реплику и отмечает пустые.

var empty := 0

func _ready() -> void:
	get_tree().current_scene = null
	call_deferred("_run")

func _run() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
	for i in 30: await get_tree().process_frame
	var mm = get_tree().current_scene
	print("SCENE ", mm.scene_file_path)
	var btn: Button = mm.get_node("Center/VBoxContainer/NewGameButton")
	btn.pressed.emit()
	var t0 := Time.get_ticks_msec()
	var last := ""
	var shown := 0
	while Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs != null and cs.scene_file_path.find("campaign_screen") >= 0 and not DialogueManager.is_active():
			for k in 20: await get_tree().process_frame
			if not DialogueManager.is_active(): break
		if not DialogueManager.is_active(): continue
		var p = DialogueManager._player
		if p == null or not p.is_node_ready(): continue
		var key := "%s|%s|%d" % [p._get_dialogue_id(), p.body_label.text, p.get("_current_index") if p.get("_current_index") != null else -1]
		if key == last:
			# та же реплика — листаем дальше
			var buttons: Array = []
			for b in p.choices_container.get_children():
				if b is Button and b.visible and not b.disabled: buttons.append(b)
			if not buttons.is_empty(): buttons[0].pressed.emit()
			else: p._advance()
			for k in 3: await get_tree().process_frame
			continue
		last = key
		shown += 1
		var body: String = p.body_label.text
		var mark := ""
		if body.strip_edges() == "":
			empty += 1; mark = "  <<< ПУСТО"
		var ch: Array = []
		for b in p.choices_container.get_children():
			if b is Button: ch.append(b.text)
		print("LINE [%s] %s: %s %s%s" % [p._get_dialogue_id().get_file(), p.speaker_label.text, body.replace("\n", " ").left(90), ch if not ch.is_empty() else "", mark])
	print("END scene=", get_tree().current_scene.scene_file_path if get_tree().current_scene else null, " lines=", shown, " empty=", empty)
	# ---- 4 бога в ростере, затем настоящий обработчик клика по воротам
	var scr = get_tree().current_scene
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]:
		CampaignState.add_god(g)
	scr._story._check_first_battle_intro_dialogue()
	scr._story._flush_pending_before_first_battle_dialogue()
	for k in 5: await get_tree().process_frame
	while DialogueManager.is_active():
		var p = DialogueManager._player
		print("LINE [%s] %s: %s" % [p._get_dialogue_id().get_file(), p.speaker_label.text, p.body_label.text.replace("\n", " ").left(90)])
		var buttons: Array = []
		for b in p.choices_container.get_children():
			if b is Button and b.visible and not b.disabled: buttons.append(b)
		if not buttons.is_empty(): buttons[0].pressed.emit()
		else: p._advance()
		for k in 3: await get_tree().process_frame
	for k in 30: await get_tree().process_frame
	scr = get_tree().current_scene
	print("BEFORE GATES scene=", scr.scene_file_path, " hints=", scr.get("_active_tutorial_hints"))
	scr._story._on_gates_clicked()
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 6000:
		await get_tree().process_frame
		if get_tree().current_scene != null and get_tree().current_scene.get("_start_button") != null: break
	var ms = get_tree().current_scene
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless": get_viewport().get_texture().get_image().save_png("/tmp/shot_select.png")
	print("SELECT scene=", ms.scene_file_path, " title=", ms.title_label.text.replace("\n", " | "))
	for k in 5: await get_tree().process_frame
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
	var t2 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t2 < 6000:
		await get_tree().process_frame
		if get_tree().current_scene != null and get_tree().current_scene.has_method("_apply_outcome_effects"): break
	for k in 5: await get_tree().process_frame
	var sc = get_tree().current_scene
	print("MISSION scene=", sc.scene_file_path)
	for k in 30: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("/tmp/shot_mission.png")
		print("SHOT saved, body size=", sc.body_label.size, " visible=", sc.body_label.is_visible_in_tree(), " vbox=", sc.body_label.get_parent().size, " scroll=", sc.body_label.get_parent().get_parent().size)
	if sc.has_method("_apply_outcome_effects"):
		print("TITLE=[", sc.title_label.text, "] BODY=[", sc.body_label.text.replace("\n", " "), "]")
		for c in sc.choices_container.get_children():
			if c is Button: print("CHOICE=[", c.text, "] disabled=", c.disabled)
	get_tree().quit(0)
