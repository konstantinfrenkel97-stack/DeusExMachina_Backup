extends Node
## Перевод на всех экранах (третье ревью, ошибка №1): язык — английский, настоящие экраны
## (главное меню, кампания со всеми окнами и вкладками, подготовка к миссии, экран миссии,
## бой с окнами, настройка боя) и настоящие ресурсы: боги, предметы в инвентаре и на Торе,
## открытые локации. На каждом шаге ищем кириллицу в видимых надписях, кнопках, тексте и
## подсказках (tooltip_text). Маршрут — как у _test/ui_snapshot.gd.
## Разрешено по-русски только название языка «Русский» в списке языков.
const CYR := "[А-Яа-яЁё]"
const ALLOWED := ["Русский"]
const ITEMS := ["res://Items/Trinkets/Rare/phoenix_feather.tres", "res://Items/Trinkets/Common/Common_ring.tres",
	"res://Items/Armor/Common/Armor_item3.tres"]
var fails := 0
var _seen := {}
var _re := RegEx.create_from_string(CYR)
var _locale_was := ""
func _f(m): fails += 1; print("FAIL: ", m)

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_locale_was = Localization.current_locale
	_run.call_deferred()

func _run():
	Localization.set_language("en")
	_state()
	SaveSystem.save_game("english_test_slot")
	get_tree().change_scene_to_file("res://main_menu.tscn")
	await _frames(40); _scan("main_menu")
	var mm = get_tree().current_scene
	mm._show_load_dialog(); await _frames(6); _scan("main_menu_load")
	# Слот автосохранения (имя файла — по-русски) в списке сохранений — переведён. Сам слот
	# тест не создаёт: на компьютере владельца это затёрло бы его автосохранение.
	var auto_name := SaveSystem.slot_display_name(CampaignState.AUTOSAVE_SLOT_NAME)
	if _re.search(auto_name): _f("имя слота автосохранения в списке: «%s»" % auto_name)
	mm._close_dialog(); await _frames(3)
	if mm.has_method("_on_settings_button_pressed"):
		mm._on_settings_button_pressed(); await _frames(8); _scan("main_menu_settings")
	# кампания
	_state()
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _frames(50)
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	var cs = get_tree().current_scene
	await _frames(5); _scan("campaign")
	for pair in [["library", func(): cs._library._show_library_read_window()], ["scales", func(): cs._scales._show_scales_window()],
			["creation", func(): cs._creation._show_creation_window()], ["memory_well", func(): cs._memory_well._show_memory_well_window()],
			["artifacts", func(): cs._artifacts._show_artifact_type_window()], ["god_detail", func(): cs._god_detail._show_god_detail("res://Gods/Thor/thor.tres")],
			["campaign_help", func(): cs.help.show_topics()]]:
		pair[1].call(); await _frames(10); _scan(pair[0])
		for k in 4:
			cs._try_close_top_overlay(); await _frames(3)
	for t in 3:
		cs._tabs._select_tab(t); await _frames(6); _scan("campaign_tab_%d" % t)
	# подготовка к миссии
	_state()
	MissionState.requested_mission_path = "res://Missions/Marsh/welcome_to_marsh.tres"
	MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
	get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
	await _frames(40); _scan("mission_select")
	# экран миссии
	_state()
	var squad: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
	MissionState.clear_mission_run(); MissionState.run.heroes = squad.duplicate(); MissionState.run.heroes_set = true
	MissionState.start_mission(load("res://Missions/Marsh/welcome_to_marsh.tres"), squad)
	MissionState.run.scene = load("res://Scenes/rest.tres")
	get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
	await _frames(30); _scan("mission_scene")
	var ms = get_tree().current_scene
	var b0: Button = ms.choices_container.get_children().filter(func(b): return b is Button)[0]
	b0.pressed.emit(); await _frames(8); _scan("mission_outcome")
	# бой
	_state()
	MissionState.clear_mission_run()
	CombatManager.battle.heroes = squad.duplicate()
	CombatManager.battle.enemies = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""] as Array[String]
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	await _frames(20)
	var bs = get_tree().current_scene
	bs.state.battle_running = false
	await _frames(30); _scan("battle")
	for u in [bs.state.heroes_team[0], bs.state.enemies_team[0]]:
		bs._info.show_unit_info_panel(u); await _frames(6)
		for i in bs._info._card_tabs.size():
			bs._info._show_card_tab(i, true); await _frames(3); _scan("battle_card")
	bs._menus._show_settings_panel(); await _frames(8); _scan("battle_settings"); _clear_system(bs)
	bs._menus._show_help_topics(); await _frames(8); _scan("battle_help"); _clear_system(bs)
	# настройка боя
	_state()
	get_tree().change_scene_to_file("res://battle_setup.tscn")
	await _frames(30); _scan("battle_setup")
	# Карточка бойца при наведении (ошибка №2 третьего ревью: служебный id пассивки).
	var setup = get_tree().current_scene
	setup._show_character_info("res://Gods/Koschei/Koschei.tres"); await _frames(6); _scan("battle_setup_info")
	var info: String = setup._build_character_info_text(load("res://Gods/Koschei/Koschei.tres"))
	if info.contains("koschei_") or RegEx.create_from_string("\\b[a-z]+_[a-z_]+\\b").search(info.replace("res://", "")) != null:
		_f("в карточке бойца служебный id: %s" % info.replace("\n", " / ").left(160))
	SaveSystem.delete_save("english_test_slot")
	Localization.set_language(_locale_was)
	print("ENGLISH SCREENS: найдено русских текстов: %d" % _seen.size())
	print("ENGLISH SCREENS TEST FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)

func _state():
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]: CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true; CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true; CampaignState.ask_a_god_hint_shown = true
	CampaignState.battle_tutorial_intro_shown = true; CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.opened_locations.append("swamp")
	CampaignState.open_location("helheim")
	CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
	for it in ITEMS: CampaignState.add_item(it)
	var feather := load(ITEMS[0]) as ItemResource
	CampaignState.gods.set_god_equipment_path("res://Gods/Thor/thor.tres", feather.item_type, ITEMS[0])

func _clear_system(scn):
	var host = scn.get_node_or_null(SystemUI.NODE_NAME)
	if host: for c in host.get_children(): c.queue_free()
	if scn.get("_dialog_overlay") != null: scn._dialog_overlay = null
	await _frames(3)

## Кириллица в видимом тексте и подсказках. Каждый текст сообщается один раз.
func _scan(where: String) -> void:
	for n in get_tree().root.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree(): continue
		var texts: Array[String] = []
		if c is Label or c is Button or c is LineEdit: texts.append(str(c.text))
		elif c is RichTextLabel: texts.append((c as RichTextLabel).get_parsed_text())
		if c is OptionButton:
			for i in (c as OptionButton).item_count: texts.append((c as OptionButton).get_item_text(i))
		texts.append(c.tooltip_text)
		for raw in texts:
			# Что видит игрок: у элементов с автопереводом (надписи из .tscn) движок
			# показывает перевод исходного текста.
			var t: String = c.atr(raw) if c.can_auto_translate() else raw
			if t == "" or not _re.search(t) or t in ALLOWED: continue
			var key := t.left(60)
			if _seen.has(key): continue
			_seen[key] = true
			_f("[%s] %s (%s): «%s»" % [where, c.name, c.get_class(), t.left(70).replace("\n", " / ")])

func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame
