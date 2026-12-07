extends Node
## Реальный путь: экран кампании → разговор с Локи (как кнопкой на портрете) → меню
## вопросов. Пока диалог открыт, настоящими событиями ввода (Input.parse_input_event)
## щёлкаем по комнатам кампании, жмём ESC и ПКМ — за диалогом ничего не должно
## срабатывать (не открываются комнаты/меню, не меняется сцена). Проверяется и курсор
## над кнопками диалога.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _choices() -> Array:
	var p = DialogueManager._player
	var out := []
	if p == null: return out
	for b in p.choices_container.get_children():
		if b is Button and not b.is_queued_for_deletion(): out.append(b)
	return out
func _state(cs) -> String:
	var parts := []
	for n in ["_dialog_overlay", "_creation_overlay", "_scales_overlay", "_library_overlay", "_memory_well_overlay", "_god_overlay"]:
		var o = cs.get(n)
		if o != null and is_instance_valid(o): parts.append(n)
	if cs._menu_popup != null and is_instance_valid(cs._menu_popup) and cs._menu_popup.visible: parts.append("menu")
	return ",".join(parts)
func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT):
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button; ev.pressed = pressed; ev.position = pos; ev.global_position = pos
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	CampaignState.open_location("Хельхейм")
	for g in ["res://Gods/Loki/Loki.tres", "res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Zeus/zeus.tres"]: CampaignState.add_god(g)
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	for k in 60: await get_tree().process_frame
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	for k in 5: await get_tree().process_frame
	var cs = get_tree().current_scene
	cs._story._on_god_dialogue_requested("res://Gods/Loki/Loki.tres")
	for i in 200:
		await get_tree().process_frame
		if _choices().size() > 0: break
		DialogueManager._player._advance()
	print("HUB ", _choices().map(func(b): return b.text))
	# все точки комнат на экране — по сетке
	var vp: Vector2 = cs.get_viewport().get_visible_rect().size
	var rooms_hit := {}
	for x in range(40, int(vp.x), 120):
		for y in range(120, int(vp.y) - 120, 120):
			var p := Vector2(x, y)
			var sec: String = cs._map._campaign_section_at_position(p)
			if sec == "" or rooms_hit.has(sec): continue
			# не по кнопкам диалога
			var on_btn := false
			for b in _choices(): if b.get_global_rect().has_point(p): on_btn = true
			if on_btn: continue
			rooms_hit[sec] = p
	print("ROOM points ", rooms_hit)
	for sec in rooms_hit:
		var before_scene = get_tree().current_scene
		await _click(rooms_hit[sec])
		for k in 5: await get_tree().process_frame
		var st := _state(cs) if is_instance_valid(cs) else "?"
		var scene_changed: bool = get_tree().current_scene != before_scene
		print("CLICK room=%s -> overlays=[%s] scene_changed=%s dialogue=%s" % [sec, st, scene_changed, DialogueManager.is_active()])
		if st != "" or scene_changed or not DialogueManager.is_active(): _f("клик по комнате «%s» сработал за диалогом" % sec)
		if scene_changed: break
	if is_instance_valid(cs) and get_tree().current_scene == cs:
		var ev := InputEventKey.new(); ev.keycode = KEY_ESCAPE; ev.pressed = true
		Input.parse_input_event(ev)
		for k in 5: await get_tree().process_frame
		var ev2 := InputEventKey.new(); ev2.keycode = KEY_ESCAPE; ev2.pressed = false
		Input.parse_input_event(ev2)
		for k in 5: await get_tree().process_frame
		print("ESC -> overlays=[%s] dialogue=%s" % [_state(cs), DialogueManager.is_active()])
		if "menu" in _state(cs): _f("ESC открыл меню кампании поверх диалога")
		await _click(Vector2(vp.x * 0.5, 200), MOUSE_BUTTON_RIGHT)
		print("RMB -> overlays=[%s] dialogue=%s" % [_state(cs), DialogueManager.is_active()])
	# курсор над кнопками диалога
	if DialogueManager.is_active():
		var p = DialogueManager._player
		var shapes := {}
		for b in _choices(): shapes[b.text] = b.mouse_default_cursor_shape
		for n in ["close_button", "_log_button", "_menu_button"]:
			var b = p.get(n)
			if b != null: shapes[n] = b.mouse_default_cursor_shape
		print("CURSORS ", shapes)
		for k in shapes:
			if shapes[k] != Control.CURSOR_ARROW: _f("курсор над «%s» меняется" % k)
	print("DIALOGUE BLOCK TEST FAILS=", fails)
	get_tree().quit(0)
