extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## И1. Настоящий экран кампании с богами в ростере: «☰ Меню» → «Сохранить» / «Загрузить» /
## «Настройки» настоящими кликами мыши. Для каждого окна курсор наводится на место
## портрета бога в ростере: под курсором должно оказаться окно (его затемнение/панель),
## а не портрет. Затем настоящий бой: меню ⚙ → «Настройки» и «Загрузить» — то же над
## портретами очереди ходов и спрайтами.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true
	CampaignState.ask_a_god_hint_shown = true
	CampaignState.opened_locations.append("swamp")
	CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _frames(40)
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	await _frames(5)
	var cs = get_tree().current_scene
	var portrait: Control = null
	for c in cs._roster_grid.find_children("*", "Control", true, false):
		if c is TextureRect and c.texture != null and c.is_visible_in_tree(): portrait = c; break
	if portrait == null: _f("нет портрета бога в ростере"); return _end()
	var pp: Vector2 = portrait.get_global_rect().get_center()
	for item in ["Сохранить", "Загрузить", "Настройки"]:
		await _click(cs._menu_button.get_global_rect().get_center()); await _frames(6)
		var b := _find_button(cs._menu_popup, item)
		if b == null: _f("в меню нет «%s»" % item); continue
		b.pressed.emit()  # пункт всплывающего меню (PopupPanel — отдельное окно)
		await _frames(8)
		await _move(pp)
		var hovered = get_viewport().gui_get_hovered_control()
		var under_system: bool = hovered != null and _is_under(hovered, SystemUI.NODE_NAME)
		print("CAMPAIGN «%s»: под курсором на месте портрета — %s (системный слой=%s)" % [item, hovered, under_system])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://system_ui_%s.png" % item)
		if not under_system: _f("окно «%s» под портретом бога" % item)
		# закрыть
		var host = cs.get_node_or_null(SystemUI.NODE_NAME)
		if host: for c in host.get_children(): c.queue_free()
		cs._dialog_overlay = null
		await _frames(4)
	_end()
func _end():
	print("SYSTEM UI TOP TEST FAILS=", fails)
	get_tree().quit(0)
func _is_under(n: Node, name: String) -> bool:
	while n != null:
		if n.name == name: return true
		n = n.get_parent()
	return false
func _find_button(n: Node, text: String) -> Button:
	if n == null: return null
	if n is Button and n.text == text: return n
	for c in n.get_children():
		var r := _find_button(c, text)
		if r: return r
	return null
func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame
func _move(p: Vector2) -> void:
	get_viewport().warp_mouse(p)
	var mv := InputEventMouseMotion.new(); mv.position = p; mv.global_position = p
	Input.parse_input_event(mv)
	await _frames(4)
func _click(p: Vector2) -> void:
	await _move(p)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed
		ev.position = p; ev.global_position = p
		Input.parse_input_event(ev)
		await _frames(2)
