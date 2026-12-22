extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## локации — постоянные id, а не русские названия.
## Настоящее автосохранение владельца (версия 5, открытые двери записаны русскими
## названиями: Хельхейм, Облака, Горы, Звезды) → SaveSystem.load_game (миграция до версии 7)
## → экран Ворот: открыты ровно эти 4 двери → клик настоящей мышью по Хельхейму →
## выбор миссии с фоном Хельхейма.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	_run.call_deferred()
func _run():
	DirAccess.make_dir_recursive_absolute("user://saves")
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://_test/data/saves/owner_autosave_v5.json"), ProjectSettings.globalize_path("user://saves/_owner_auto_check.json"))
	if not SaveSystem.load_game("_owner_auto_check"): _f("сохранение не загрузилось")
	SaveSystem.delete_save("_owner_auto_check")
	print("opened_locations: ", CampaignState.opened_locations)
	if CampaignState.opened_locations != ["helheim", "clouds", "mountains", "stars"]: _f("миграция дверей: %s" % [CampaignState.opened_locations])
	get_tree().change_scene_to_file("res://Doors/doors.tscn")
	for k in 40: await get_tree().process_frame
	var scn = get_tree().current_scene
	var open_btns := []
	var helheim: Button = null
	for b in scn.get_children():
		if b is Button and b.icon != null and b.tooltip_text != "":
			var is_open: bool = b.icon.resource_path.to_lower().contains("open")
			if is_open: open_btns.append(b.tooltip_text)
			if b.tooltip_text == "Хельхейм": helheim = b
	print("открытые двери на экране: ", open_btns)
	for want in ["Хельхейм", "Облака", "Горы", "Звезды"]:
		if not open_btns.has(want): _f("дверь %s не открыта" % want)
	if open_btns.size() != 4: _f("открытых дверей %d, ожидалось 4" % open_btns.size())
	if helheim:
		var c: Vector2 = helheim.get_global_rect().get_center()
		for t in [true, false]:
			var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = t; ev.position = c; ev.global_position = c
			get_viewport().warp_mouse(c); Input.parse_input_event(ev); await get_tree().process_frame
		for k in 60: await get_tree().process_frame
		var cur = get_tree().current_scene
		print("после клика: ", cur.scene_file_path if cur else null, " pending=", MissionState.pending_location)
		if cur == null or not cur.scene_file_path.ends_with("mission_choice_screen.tscn"): _f("клик по Хельхейму не открыл выбор миссии")
		var bg_ok := false
		for n in cur.find_children("*", "TextureRect", true, false):
			if n.texture and n.texture.resource_path.contains("Helheim_mission_choice"): bg_ok = true
		if not bg_ok: _f("на экране выбора миссии нет фона Хельхейма")
	print("LOCATION IDS TEST FAILS=%d" % fails)
	get_tree().quit(fails)
