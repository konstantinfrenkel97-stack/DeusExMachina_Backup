extends Node
## Реальный путь: экран кампании → разговор с богом (как кнопкой на портрете) → меню
## вопросов. Каждая доступная тема проигрывается до конца и должна вернуть в меню.
## --god=res://Gods/Loki/Loki.tres  --opened=helheim (id локации, открыть дверь заранее)
var GOD := "res://Gods/Loki/Loki.tres"
var OPENED := ""
var COMPLETED := ""
var AUTO := false
const EXPECTED_HUB := ["Открыть дверь", "Мнение о богах", "Новый мир", "Твоя помощь", "Выбранный мир", "Завершить диалог"]
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

## Для раннера: хаб диалога у каждого бога — хозяина локации (из данных локаций).
static func test_cases(_full: bool, _jobs: int) -> Array:
	var out: Array = []
	for g in Locations.host_god_paths():
		out.append({"name": g.get_file().get_basename(), "args": ["--god=" + g, "--auto"]})
	return out
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--god="): GOD = a.substr(6)
		if a.begins_with("--opened="): OPENED = a.substr(9)
		if a.begins_with("--completed="): COMPLETED = a.substr(12)
		if a == "--auto": AUTO = true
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
	if AUTO:
		var folder: String = GOD.get_base_dir().get_file()
		var hosted := Locations.hosted_by_folder(folder)
		OPENED = String(hosted.id) if hosted != null else ""
		COMPLETED = hosted.mission_path(0) if hosted != null else ""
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
	if not hub.has("Завершить диалог"): _f("в меню нет «Завершить диалог»")
	if AUTO and hub != EXPECTED_HUB: _f("меню не в общем формате: %s" % [hub])
	for topic in hub:
		if topic == "Открыть дверь" or topic == "Завершить диалог": continue
		var target = null
		for b in _choices(): if b.text == topic: target = b
		if target == null: _f("в меню нет темы " + topic); continue
		target.pressed.emit()
		var n = await _to_choices()
		var now := []
		for b in _choices(): now.append(b.text)
		if now != hub and n >= 0:
			# под-меню (например «Отношение к богам»): после ответа о КАЖДОМ боге —
			# сразу обратно к основным вопросам, а не к выбору бога
			var sub_opts := now.duplicate()
			print(" SUBMENU after '%s': %s" % [topic, sub_opts])
			if not sub_opts.has("Вернуться к вопросам"): _f("в под-меню «%s» нет «Вернуться к вопросам»" % topic)
			for sub in sub_opts:
				# снова открыть под-меню
				var cur := []
				for b in _choices(): cur.append(b.text)
				if cur == hub:
					for b in _choices(): if b.text == topic: b.pressed.emit(); break
					await _to_choices()
				for b in _choices(): if b.text == sub: b.pressed.emit(); break
				await _to_choices()
				var after := []
				for b in _choices(): after.append(b.text)
				print("  OPINION '%s' -> back_to_hub=%s" % [sub, after == hub])
				if after != hub: _f("после ответа о «%s» вернулись не к основным вопросам, а к %s" % [sub, after])
			now = []
			for b in _choices(): now.append(b.text)
		print("TOPIC '%s' -> back_to_hub=%s" % [topic, now == hub])
		if now != hub: _f("после темы «%s» не вернулись в меню вопросов (сейчас %s)" % [topic, now])
	# «Завершить диалог»
	for b in _choices(): if b.text == "Завершить диалог": b.pressed.emit(); break
	for k in 10: await get_tree().process_frame
	print("END pressed -> dialogue_active=", DialogueManager.is_active())
	if DialogueManager.is_active(): _f("«Завершить диалог» не закрыл диалог")
	get_viewport().get_texture().get_image().save_png("user://god_hub.png") if DisplayServer.get_name() != "headless" else null
	print("GOD HUB TEST FAILS=", fails)
	get_tree().quit(0)
