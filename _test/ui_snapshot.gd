extends Node
## Не тест — утилита для снимков; раннер её не запускает.
static func test_cases(_full: bool, _jobs: int) -> Array: return []
## Снимки основных экранов и окон через настоящие сцены и их обработчики — для пункта 15
## (перенос интерфейса в сцены и тему): снимки до и после правки сравниваются попиксельно
## (Tools/ui_snapshot_compare.py), чтобы перенос не изменил внешний вид.
## Не тест (в общем прогоне не участвует): --out=<папка user://...>
var out := "user://ui_snap"
var _hints_were := true
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	seed(12345)
	# подсказки обучения выключаются только на время снимков (настройка игрока хранится
	# в settings.cfg — вернуть как было в конце)
	_hints_were = GameSettings.tutorial_hints_enabled
	GameSettings.tutorial_hints_enabled = false
	_run.call_deferred()
func _run():
	# главное меню + «Загрузить» + настройки
	_state()
	SaveSystem.save_game("snapshot_slot")
	get_tree().change_scene_to_file("res://main_menu.tscn")
	await _frames(40)
	await _shot("main_menu")
	var mm = get_tree().current_scene
	mm._show_load_dialog(); await _frames(6); await _shot("main_menu_load")
	mm._close_dialog(); await _frames(3)
	if mm.has_method("_on_settings_button_pressed"):
		mm._on_settings_button_pressed(); await _frames(8); await _shot("main_menu_settings")
	# кампания
	_state()
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _frames(50)
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	var cs = get_tree().current_scene
	await _frames(5); await _shot("campaign")
	cs._menu._show_save_dialog(); await _frames(6); await _shot("campaign_save"); cs._close_dialog(); await _frames(3)
	cs._menu._show_load_dialog(); await _frames(6); await _shot("campaign_load"); cs._close_dialog(); await _frames(3)
	cs._menu._menu_settings(); await _frames(8); await _shot("campaign_settings"); _clear_system(cs)
	for pair in [["library", func(): cs._library._show_library_read_window()], ["scales", func(): cs._scales._show_scales_window()],
			["creation", func(): cs._creation._show_creation_window()], ["memory_well", func(): cs._memory_well._show_memory_well_window()],
			["artifacts", func(): cs._artifacts._show_artifact_type_window()], ["god_detail", func(): cs._god_detail._show_god_detail("res://Gods/Thor/thor.tres")],
			["campaign_help", func(): cs.help.show_topics()]]:
		pair[1].call(); await _frames(10); await _shot(pair[0])
		for k in 4:
			cs._try_close_top_overlay(); await _frames(3)
	# тема справки и подтверждение «Убрать подсказки» — настоящими кнопками окна
	cs.help.show_topics(); await _frames(8)
	var hb := _btn(get_tree().root, "Бой"); if hb: hb.pressed.emit()
	await _frames(8); await _shot("campaign_help_topic")
	_clear_system(cs); cs.help.overlay = null; await _frames(3)
	cs.help.show_topics(); await _frames(8)
	var db := _btn(get_tree().root, "Убрать подсказки"); if db: db.pressed.emit()
	await _frames(8); await _shot("campaign_help_disable_confirm")
	_clear_system(cs)
	for c in cs.get_children(): if c.name == "HelpOverlay" or c is ColorRect and c.z_index >= 2000: c.queue_free()
	cs.help.overlay = null; await _frames(4)
	for t in 3:
		cs._tabs._select_tab(t); await _frames(6); await _shot("campaign_tab_%d" % t)
	# подготовка к миссии
	_state()
	MissionState.requested_mission_path = "res://Missions/Marsh/welcome_to_marsh.tres"
	MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
	get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
	await _frames(40); await _shot("mission_select")
	# экран миссии: сцена отдыха, исход «Подлатать раны»
	_state()
	var squad: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
	MissionState.clear_mission_run(); MissionState.run.heroes = squad.duplicate(); MissionState.run.heroes_set = true
	MissionState.start_mission(load("res://Missions/Marsh/welcome_to_marsh.tres"), squad)
	MissionState.run.scene = load("res://Scenes/rest.tres")
	get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
	await _frames(30); await _shot("mission_scene")
	var ms = get_tree().current_scene
	var b0: Button = ms.choices_container.get_children().filter(func(b): return b is Button)[0]
	b0.pressed.emit(); await _frames(8); await _shot("mission_outcome")
	ms._show_mission_result_banner(true); await _frames(10); await _shot("mission_banner")
	# бой
	_state()
	MissionState.clear_mission_run()
	CombatManager.battle.heroes = squad.duplicate()
	CombatManager.battle.enemies = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""] as Array[String]
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	await _frames(20)
	var bs = get_tree().current_scene
	bs.state.battle_running = false
	await _frames(30); await _shot("battle")
	bs._menus._show_settings_panel(); await _frames(8); await _shot("battle_settings"); _clear_system(bs)
	bs._menus._show_battle_load_dialog(); await _frames(8); await _shot("battle_load"); _clear_system(bs)
	bs._menus._show_help_topics(); await _frames(8); await _shot("battle_help")
	var bhb := _btn(get_tree().root, "Эффекты"); if bhb: bhb.pressed.emit()
	await _frames(8); await _shot("battle_help_topic"); _clear_system(bs)
	bs._menus._show_surrender_confirm() if bs._menus.has_method("_show_surrender_confirm") else null
	await _frames(8); await _shot("battle_surrender"); _clear_system(bs)
	# настройка боя (battle_setup)
	_state()
	get_tree().change_scene_to_file("res://battle_setup.tscn")
	await _frames(30); await _shot("battle_setup")
	SaveSystem.delete_save("snapshot_slot")
	GameSettings.tutorial_hints_enabled = _hints_were
	GameSettings.save_settings() if GameSettings.has_method("save_settings") else null
	print("UI SNAPSHOT DONE ", out)
	get_tree().quit(0)

func _state():
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true; CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true; CampaignState.ask_a_god_hint_shown = true
	CampaignState.battle_tutorial_intro_shown = true; CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.opened_locations.append("swamp")
	CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
func _clear_system(scn):
	var host = scn.get_node_or_null(SystemUI.NODE_NAME)
	if host: for c in host.get_children(): c.queue_free()
	if scn.get("_dialog_overlay") != null: scn._dialog_overlay = null
	await _frames(3)
func _shot(label: String) -> void:
	get_viewport().warp_mouse(Vector2(1279, 719))
	await _frames(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, label])
	print("SHOT ", label)
func _btn(n: Node, text: String) -> Button:
	if n is Button and n.text == text and n.is_visible_in_tree(): return n
	for c in n.get_children():
		var r := _btn(c, text)
		if r: return r
	return null
func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame
