extends Node
## Реальный путь: экран кампании → разговор с богом (как кнопкой на портрете) → меню
## вопросов. Каждая доступная тема проигрывается до конца и должна вернуть в меню.
## --god=res://Gods/Loki/Loki.tres  --opened=Хельхейм (открыть дверь заранее)
var GOD := "res://Gods/Loki/Loki.tres"
var OPENED := ""
var COMPLETED := ""
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--god="): GOD = a.substr(6)
		if a.begins_with("--opened="): OPENED = a.substr(9)
		if a.begins_with("--completed="): COMPLETED = a.substr(12)
	_run.call_deferred()
func _choices() -> Array:
	var p = DialogueManager._player
	var out := []
	if p == null: return out
	for b in p.choices_container.get_children():
		if b is Button and not b.is_queued_for_deletion(): out.append(b)
	return out
func _to_choices(limit := 300) -> int:
	var n := 0
	while n < limit:
		await get_tree().process_frame
		if not DialogueManager.is_active(): return -1
		if _choices().size() > 0: return n
		var line = DialogueManager._player._get_current_line()
		if line != null and n < 2: print("   ", line.speaker_name, ": ", line.text.substr(0, 70))
		DialogueManager._player._advance()
		n += 1
	return n
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	for g in [GOD, "res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Zeus/zeus.tres"]: CampaignState.add_god(g)
	if OPENED != "": CampaignState.open_location(OPENED)
	if COMPLETED != "": CampaignState.complete_mission(COMPLETED)
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	for k in 60: await get_tree().process_frame
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	for k in 5: await get_tree().process_frame
	var cs = get_tree().current_scene
	cs._story._on_god_dialogue_requested(GOD)
	await _to_choices()
	var hub := []
	for b in _choices(): hub.append(b.text)
	print("HUB ", hub)
	for topic in hub:
		if topic == "Открыть дверь": continue
		var target = null
		for b in _choices(): if b.text == topic: target = b
		if target == null: _f("в меню нет темы " + topic); continue
		target.pressed.emit()
		var n = await _to_choices()
		var now := []
		for b in _choices(): now.append(b.text)
		# под-меню (например «Отношение к богам») — пройти его варианты и вернуться
		if now != hub and n >= 0:
			print(" SUBMENU after '%s': %s" % [topic, now])
			for sub in now:
				if sub.begins_with("Вернуться"): continue
				for b in _choices(): if b.text == sub: b.pressed.emit(); break
				await _to_choices()
			for b in _choices(): if b.text.begins_with("Вернуться"): b.pressed.emit(); break
			await _to_choices()
			now = []
			for b in _choices(): now.append(b.text)
		print("TOPIC '%s' -> back_to_hub=%s" % [topic, now == hub])
		if now != hub: _f("после темы «%s» не вернулись в меню вопросов (сейчас %s)" % [topic, now])
	get_viewport().get_texture().get_image().save_png("user://god_hub.png") if DisplayServer.get_name() != "headless" else null
	print("GOD HUB TEST FAILS=", fails)
	get_tree().quit(0)
