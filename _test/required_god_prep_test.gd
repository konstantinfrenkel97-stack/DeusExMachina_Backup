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
		var lbl_ok := lbl.is_visible_in_tree() and lbl.text.begins_with("Нужен") and lr.size.x > 20 and panr.encloses(lr)
		var por_ok := por.is_visible_in_tree() and por.texture != null and pr.size.x > 10 and panr.encloses(pr)
		print("%-40s text='%s' label=%s %s portrait=%s %s start_disabled=%s" % [mp.get_file(), lbl.text, lbl_ok, lr, por_ok, pr, ms._start_button.disabled])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://required_prep_%s.png" % mp.get_file().get_basename())
		if not lbl_ok: _f("%s: надпись «Нужен» не видна" % mp)
		if not por_ok: _f("%s: портрет обязательного бога не виден" % mp)
		# над слотами отряда: низ портрета — не ниже верха иконок ролей, по центру ряда слотов
		var icon_top: float = ms._slot_role_icons[0].get_global_rect().position.y
		var slots_l: float = INF; var slots_r: float = -INF
		for sb in ms._slot_buttons: slots_l = minf(slots_l, sb.get_global_rect().position.x); slots_r = maxf(slots_r, sb.get_global_rect().end.x)
		var mid: float = (lr.position.x + pr.end.x) * 0.5
		if pr.end.y > icon_top + 1.0 or icon_top - maxf(pr.end.y, lr.end.y) > 30.0: _f("%s: «Нужен» не сразу над иконками слотов (низ %.0f, иконки %.0f)" % [mp, pr.end.y, icon_top])
		if absf(mid - (slots_l + slots_r) * 0.5) > 4.0: _f("%s: «Нужен» не по центру над слотами" % mp)
		if not ms._start_button.disabled: _f("%s: «Вперёд» доступна без обязательного бога" % mp)
	print("REQUIRED GOD PREP TEST FAILS=", fails)
	get_tree().quit(0)
