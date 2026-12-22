extends Node
## М1. Настоящий экран подготовки миссии (mission_select.tscn, как его открывает дверь
## локации) для каждой миссии с обязательным богом: на экране должны быть надпись
## «Нужен: <бог>» и его портрет, оба видимые и в пределах панели; «Вперёд» заблокирована,
## пока бог не в отряде. Скриншоты — user://required_prep_<миссия>.png.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	var missions := []
	for d in DirAccess.get_directories_at("res://Missions"):
		for f in DirAccess.get_files_at("res://Missions/" + d):
			if f.ends_with(".tres"):
				var r = load("res://Missions/%s/%s" % [d, f])
				if r is MissionResource and r.get_required_god_path() != "": missions.append(r.resource_path)
	print("MISSIONS with required god: ", missions.size())
	for mp in missions.slice(0, 3):  # раскладка одинаковая, проверяем на трёх
		CampaignState.reset_all()
		var gods := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
		var req: String = load(mp).get_required_god_path()
		if not gods.has(req): gods.append(req)
		for g in gods: CampaignState.add_god(g)
		CampaignState.before_first_battle_played = true
		MissionState.requested_mission_path = mp
		MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
		get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 8000:
			await get_tree().process_frame
			var cs = get_tree().current_scene
			if cs != null and cs.get("_start_button") != null and cs.get("_required_label") != null: break
		for k in 5: await get_tree().process_frame
		var ms = get_tree().current_scene
		var lbl: Label = ms._required_label
		var por: TextureRect = ms._required_portrait
		var panel: Control = ms._prep_panel
		var lr := lbl.get_global_rect(); var pr := por.get_global_rect(); var panr := panel.get_global_rect()
		var lbl_ok := lbl.is_visible_in_tree() and lbl.text.contains("обязател") and lr.size.x > 20 and panr.encloses(lr)
		var por_ok := por.is_visible_in_tree() and por.texture != null and pr.size.x > 10 and panr.encloses(pr)
		print("%-40s text='%s' label=%s %s portrait=%s %s start_disabled=%s" % [mp.get_file(), lbl.text, lbl_ok, lr, por_ok, pr, ms._start_button.disabled])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://required_prep_%s.png" % mp.get_file().get_basename())
		if not lbl_ok: _f("%s: надпись «Нужен» не видна" % mp)
		if not por_ok: _f("%s: портрет обязательного бога не виден" % mp)
		# строка обязательного бога — сразу под позициями отряда, от их левого края
		var slots_l: float = INF; var slots_b: float = -INF
		for sb in ms._slot_buttons: slots_l = minf(slots_l, sb.get_global_rect().position.x); slots_b = maxf(slots_b, sb.get_global_rect().end.y)
		var banner_r: Rect2 = ms._required_banner.get_global_rect()
		if banner_r.position.y < slots_b - 1.0 or banner_r.position.y - slots_b > 30.0: _f("%s: строка обязательного бога не сразу под отрядом (верх %.0f, низ слотов %.0f)" % [mp, banner_r.position.y, slots_b])
		if absf(banner_r.position.x - slots_l) > 4.0: _f("%s: строка обязательного бога не от левого края отряда" % mp)
		# тень обязательного бога — в пустой позиции
		var ghost := false
		for sb in ms._slot_buttons: ghost = ghost or (sb.get_node("Hint") as Label).text.begins_with("Сюда")
		if not ghost: _f("%s: нет подсказки «Сюда — …» в пустой позиции" % mp)
		if not ms._start_button.disabled: _f("%s: «В путь» доступна без обязательного бога" % mp)
	# Обратное: у 2-й и 3-й миссии обязательного бога нет (только 1, 5, 10 — решение владельца).
	# Тот же настоящий экран подготовки, в отряде нет хозяина локации — надписи нет, «В путь» доступна.
	for mp in ["res://Missions/Helheim/helheim_mission_2.tres", "res://Missions/Helheim/helheim_mission_3.tres", "res://Missions/Hell/hell_mission_2.tres"]:
		CampaignState.reset_all()
		for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres"]: CampaignState.add_god(g)
		CampaignState.before_first_battle_played = true
		MissionState.requested_mission_path = mp
		MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
		get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < 8000:
			await get_tree().process_frame
			var cs2 = get_tree().current_scene
			if cs2 != null and cs2.get("_start_button") != null and cs2.get("_required_label") != null: break
		for k in 5: await get_tree().process_frame
		var ms2 = get_tree().current_scene
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
		ms2._god_buttons[0].gui_input.emit(ev)
		ms2._slot_buttons[0].gui_input.emit(ev)
		for k in 3: await get_tree().process_frame
		var tags := []
		for gb in ms2._god_buttons:
			var tag = gb.find_child("Tag", true, false)
			if tag != null and tag.visible: tags.append(tag.text)
		print("%-28s banner_visible=%s start_disabled=%s reason='%s' tags=%s" % [mp.get_file(), ms2._required_banner.visible, ms2._start_button.disabled, ms2._start_reason.text, tags])
		if ms2._required_banner.visible: _f("%s: показана строка обязательного бога" % mp)
		if ms2._start_button.disabled: _f("%s: «В путь» недоступна: %s" % [mp, ms2._start_reason.text])
		if tags.has("нужен"): _f("%s: на карточке бога пометка «нужен»" % mp)
	print("REQUIRED GOD PREP TEST FAILS=", fails)
	get_tree().quit(0)
