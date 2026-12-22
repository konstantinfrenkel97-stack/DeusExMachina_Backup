extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## М5. Настоящий экран выбора миссии локации (mission_choice_screen.tscn), кампания с нуля
## (ничего не пройдено). Настоящей мышью кликаем по каждому трафарету миссии на картинке
## и по каждому кружку полосы внизу:
##  - миссия 1 (приветственная) — переход к подготовке отряда;
##  - миссия, у которой не пройдена предыдущая, — диалог бога-хозяина локации;
##  - миссии, которой ещё нет, — надпись «Эта миссия пока недоступна.» и тот же диалог.
## Картинка и полоса должны вести себя одинаково.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
const LOCATIONS := ["swamp", "stars", "arena"]
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	for loc in LOCATIONS:
		for kind in ["MissionRegion", "MissionSlot"]:
			for idx in range(1, 6):
				CampaignState.reset_all()
				CampaignState.add_god("res://Gods/Thor/thor.tres")
				MissionState.pending_location = loc
				get_tree().change_scene_to_file("res://Doors/mission_choice_screen.tscn")
				var t0 := Time.get_ticks_msec()
				while Time.get_ticks_msec() - t0 < 8000:
					await get_tree().process_frame
					var cs0 = get_tree().current_scene
					if cs0 != null and cs0.get_node_or_null("MissionSlot1") != null: break
				for k in 5: await get_tree().process_frame
				var cs = get_tree().current_scene
				var btn: Control = cs.get_node_or_null("%s%d" % [kind, idx])
				if btn == null:
					if kind == "MissionRegion" and idx <= 2: _f("%s: на картинке нет области миссии %d" % [loc, idx])
					continue
				# настоящий клик мышью в точку внутри маски
				var p := _point_in(btn)
				await _click(p)
				for k in 10: await get_tree().process_frame
				var now = get_tree().current_scene
				var went_prep: bool = now != cs
				var dlg: bool = DialogueManager.is_active()
				var note := ""
				if not went_prep:
					for l in cs.find_children("*", "Label", true, false):
						if l.visible and l.text.contains("недоступна"): note = l.text
				var paths := CampaignState.location_mission_paths(loc)
				var mp: String = paths[idx - 1]
				var exists := mp != "" and ResourceLoader.exists(mp)
				print("%-7s %-13s %d exists=%s → prep=%s dialogue=%s note='%s'" % [loc, kind, idx, exists, went_prep, dlg, note])
				if idx == 1 and not went_prep: _f("%s %s 1: не открылась подготовка отряда" % [loc, kind])
				if idx > 1 and exists and not dlg: _f("%s %s %d: нет диалога «туда ещё нельзя»" % [loc, kind, idx])
				if not exists and (note == "" or not dlg): _f("%s %s %d: миссии нет, но нет надписи/диалога" % [loc, kind, idx])
				if dlg: DialogueManager.close_dialogue()
				await get_tree().process_frame
	print("MISSION LOCKED CLICK TEST FAILS=", fails)
	get_tree().quit(0)

func _point_in(btn: Control) -> Vector2:
	var r := btn.get_global_rect()
	var mask = btn.get("mask")
	if mask is BitMap:
		var sz: Vector2i = mask.get_size()
		for y in range(sz.y / 4, sz.y, max(1, sz.y / 20)):
			for x in range(sz.x / 4, sz.x, max(1, sz.x / 20)):
				if mask.get_bitv(Vector2i(x, y)):
					return r.position + Vector2(x, y) * r.size / Vector2(sz)
	return r.get_center()

func _click(p: Vector2) -> void:
	get_viewport().warp_mouse(p)
	var mv := InputEventMouseMotion.new(); mv.position = p; mv.global_position = p
	Input.parse_input_event(mv)
	await get_tree().process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed
		ev.position = p; ev.global_position = p
		Input.parse_input_event(ev)
		await get_tree().process_frame
