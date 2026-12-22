extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## Реальный экран кампании: мышь (настоящие события InputEventMouseMotion) наводится
## на кнопку разговора на портрете бога и на пустое место — курсор не превращается в
## «руку», а подсвечивается (CursorHighlight переключает игровую стрелку на светящуюся).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _move(p: Vector2):
	var ev := InputEventMouseMotion.new(); ev.position = p; ev.global_position = p
	Input.parse_input_event(ev)
	Input.warp_mouse(p)
	for k in 4: await get_tree().process_frame
func _find_buttons(n: Node, out: Array):
	for c in n.get_children():
		if c is BaseButton and c.is_visible_in_tree() and not c.disabled: out.append(c)
		_find_buttons(c, out)
## Строка бога в Колодце памяти — не кнопка, а элемент с «рукой». Раньше проверка курсора
## сама снимала «руку» и подсветка гасла на следующем кадре: держим мышь 20 кадров.
func _check_memory_well_row(cs):
	cs._on_section_button(CampaignMap.SECTION_MEMORY_WELL)
	for k in 5: await get_tree().process_frame
	var ov = cs._memory_well_overlay
	var list: Node = ov.find_child("MemoryWellGodList", true, false) if ov != null else null
	if list == null or list.get_child_count() == 0: _f("Колодец памяти не открылся"); return
	var row: Control = list.get_child(0)
	if row.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND: _f("у строки Колодца системная рука")
	await _move(row.get_global_rect().get_center())
	var lit := 0
	for k in 20:
		await get_tree().process_frame
		if CursorHighlight._highlighted: lit += 1
	print("WELL ROW hovered=", get_viewport().gui_get_hovered_control(), " lit_frames=", lit, "/20")
	if lit != 20: _f("подсветка над строкой Колодца держалась %d из 20 кадров" % lit)

func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	for g in ["res://Gods/Loki/Loki.tres", "res://Gods/Thor/thor.tres"]: CampaignState.add_god(g)
	CampaignState.open_location("helheim")  # Колодец памяти доступен после Хельхейма
	CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	for k in 60: await get_tree().process_frame
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	for k in 10: await get_tree().process_frame
	var cs = get_tree().current_scene
	var btns := []
	_find_buttons(cs, btns)
	var hand := 0
	for b in btns: if b.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND: hand += 1
	print("BUTTONS ", btns.size(), " with_hand=", hand)
	if hand > 0: _f("у %d кнопок курсор-рука" % hand)
	var tested := 0
	for b in btns:
		if tested >= 4: break
		var r: Rect2 = b.get_global_rect()
		if r.size.x < 8: continue
		await _move(r.get_center())
		var hov = get_viewport().gui_get_hovered_control()
		if hov != b: continue
		print("HOVER %s '%s' highlighted=%s shape=%d" % [b.name, b.text if "text" in b else "", CursorHighlight._highlighted, hov.get_cursor_shape()])
		if not CursorHighlight._highlighted: _f("курсор не подсветился над кнопкой " + str(b.name))
		tested += 1
	await _move(Vector2(640, 300))
	print("EMPTY hovered=", get_viewport().gui_get_hovered_control(), " highlighted=", CursorHighlight._highlighted)
	if tested == 0: _f("не удалось навести мышь ни на одну кнопку")
	await _check_memory_well_row(cs)
	print("CURSOR HIGHLIGHT TEST FAILS=", fails)
	get_tree().quit(0)
