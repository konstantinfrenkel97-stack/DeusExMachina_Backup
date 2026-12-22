extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## Перетаскивание портрета настоящими событиями мыши (нажатие → движение → отпускание):
## 1) выбор отряда перед миссией (mission_select): портрет следует за курсором на каждом
##    шаге, бог встаёт в позицию, над которой отпустили;
## 2) режим «Битва» (battle_setup): то же самое для героя.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame

func _move(p: Vector2) -> void:
	get_viewport().warp_mouse(p)
	var ev := InputEventMouseMotion.new()
	ev.position = p; ev.global_position = p
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0
	Input.parse_input_event(ev)
	await _frames(2)

func _button(p: Vector2, pressed: bool) -> void:
	get_viewport().warp_mouse(p)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed
	ev.position = p; ev.global_position = p
	Input.parse_input_event(ev)
	await _frames(3)

## Тащит от from к to шагами; проверяет, что превью (если есть) центрировано на курсоре.
func _drag(from: Vector2, to: Vector2, preview_getter: Callable, label: String) -> void:
	await _move(from)
	await _button(from, true)
	var followed := 0
	for i in range(1, 9):
		var p := from.lerp(to, i / 8.0)
		await _move(p)
		var pv: Control = preview_getter.call()
		if pv != null and is_instance_valid(pv):
			var c := pv.get_global_rect().get_center()
			if c.distance_to(p) <= 2.0: followed += 1
			elif i == 4: print("%s: шаг %d курсор %s, центр портрета %s" % [label, i, p, c])
	print("%s: портрет следовал за курсором на %d из 8 шагов" % [label, followed])
	if followed < 7: _f("%s: портрет не следует за курсором" % label)
	await _button(to, false)

func _run():
	var screen_scale: Vector2 = get_viewport().get_screen_transform().get_scale()
	# --- 1. выбор отряда перед миссией ---
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres"]: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true
	MissionState.requested_mission_path = "res://Missions/Garden/welcome_to_garden.tres"
	MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
	get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
	await _frames(40)
	var ms = get_tree().current_scene
	var st: Transform2D = get_viewport().get_screen_transform()
	var god_i: int = ms._god_button_paths.find("res://Gods/Zeus/zeus.tres")
	var from: Vector2 = st * ms._god_buttons[god_i].get_global_rect().get_center()
	var to: Vector2 = st * ms._slot_buttons[3].get_global_rect().get_center()
	await _drag(from, to, func(): return ms._drag_preview, "МИССИЯ")
	print("МИССИЯ: отряд ", ms._selected_heroes)
	if ms._selected_heroes[3] != "res://Gods/Zeus/zeus.tres": _f("МИССИЯ: Зевс не встал в позицию, над которой отпустили")
	await RenderingServer.frame_post_draw

	# --- 2. режим «Битва» ---
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres"]: CampaignState.add_god(g)
	MissionState.clear_mission_run()
	get_tree().change_scene_to_file("res://battle_setup.tscn")
	await _frames(40)
	var bs = get_tree().current_scene
	var card: Button = null
	for c in bs._hero_picker_grid.get_children():
		if c is Button and c.tooltip_text == "Тор": card = c
	if card == null: _f("БИТВА: нет карточки Тора"); _end(); return
	# рамки панели выбора: карточки целиком внутри панели
	var pr: Rect2 = bs._hero_picker_panel.get_global_rect().grow(-4.0)
	for c in bs._hero_picker_grid.get_children():
		if c is Control and not pr.encloses(c.get_global_rect()): _f("БИТВА: карточка %s выходит на рамку панели" % c.tooltip_text)
	st = get_viewport().get_screen_transform()
	from = st * card.get_global_rect().get_center()
	to = st * bs._hero_slot_buttons[1].get_global_rect().get_center()
	await _drag(from, to, func(): return bs._drag_preview, "БИТВА")
	print("БИТВА: герои ", CombatManager.battle.heroes)
	if CombatManager.battle.heroes[1] != "res://Gods/Thor/thor.tres": _f("БИТВА: Тор не встал в позицию, над которой отпустили")
	_end()

func _end():
	print("PORTRAIT DRAG TEST FAILS=", fails)
	get_tree().quit(0)
