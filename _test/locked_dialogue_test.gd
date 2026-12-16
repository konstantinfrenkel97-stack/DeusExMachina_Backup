extends Node
## Реальный путь: экран выбора миссии каждой из 15 локаций (настоящий mission_choice_screen),
## нажатие настоящей кнопки ещё закрытой миссии 2 (первая не пройдена) → должен заиграть
## диалог бога-хозяина локации. Печатает имя говорящего и текст.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	CampaignState.first_battle_completed = true
	for loc in Locations.battle_list().filter(func(l): return l.mission_path(0) != "").map(func(l): return String(l.id)):
		MissionState.pending_location = loc
		get_tree().change_scene_to_file("res://Doors/mission_choice_screen.tscn")
		for k in 15: await get_tree().process_frame
		var cs = get_tree().current_scene
		var btn = cs.get_node_or_null("MissionSlot2")
		if btn == null: _f("%s: нет кнопки миссии 2" % loc); continue
		btn.pressed.emit()
		for k in 15: await get_tree().process_frame
		var active: bool = DialogueManager.is_active()
		var sp := ""; var tx := ""
		if active and DialogueManager._player != null:
			sp = DialogueManager._player.speaker_label.text
			tx = DialogueManager._player.body_label.text
		var m: MissionResource = load(Locations.find(StringName(loc)).mission_path(0))
		var god = load(m.get_required_god_path()) if m.get_required_god_path() != "" else null
		var expect: String = god.unit_name if god != null else ""
		print("LOCKED %-12s active=%s speaker=%s text=%s" % [loc, active, sp, tx.substr(0, 60)])
		if not active: _f("%s: диалог не заиграл" % loc)
		elif expect != "" and sp != expect: _f("%s: говорит %s, ожидался %s" % [loc, sp, expect])
		DialogueManager.close_dialogue() if DialogueManager.has_method("close_dialogue") else null
		for k in 5: await get_tree().process_frame
	print("LOCKED DIALOGUE TEST FAILS=", fails)
	get_tree().quit(0)
