extends Node
## Смена языка в любой момент игры — через настоящее окно настроек (выпадающий список
## «Язык»), как это делает игрок.
##
##  1. Бой в Саду, язык русский: Единорог встаёт в «Грациозную осанку» (настоящий
##     исполнитель способностей) → язык меняется на английский → стойка заканчивается.
##     Броня и уклонение Единорога должны вернуться к исходным (раньше эффекты, наложенные
##     на одном языке, не снимались на другом и оставались до конца боя). Интерфейс боя
##     (способности, «Ждать», очередь, карточка бойца) — на английском, без кириллицы.
##  2. Экран кампании: язык → испанский через меню кампании; после закрытия окна экран
##     пересобирается — видимых надписей на русском нет.
##  3. Диалог: язык меняется посреди реплики — реплика и имя сразу на новом языке.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
const CYR := "[А-Яа-яЁё]"

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

var _orig_language := ""

func _run():
	_orig_language = GameSettings.language
	Localization.set_language("ru")
	await _battle_part()
	await _campaign_part()
	await _dialogue_part()
	# Смена языка в тесте шла через настоящее окно настроек — оно записало язык в
	# settings.cfg. Возвращаем тот, что был до теста, иначе следующие тесты идут не на русском.
	GameSettings.set_language(_orig_language)
	GameSettings.flush_save()
	print("LANGUAGE SWITCH TEST FAILS=%d" % fails)
	get_tree().quit(fails)


## Открыть настоящее окно настроек (через opener) и выбрать язык в списке «Язык».
func _switch_language_via_settings(opener: Callable, locale: String) -> SettingsPanel:
	opener.call()
	for k in 3: await get_tree().process_frame
	var panels := get_tree().get_nodes_in_group(SettingsPanel.GROUP)
	if panels.is_empty():
		_f("окно настроек не открылось"); return null
	var panel: SettingsPanel = panels[0]
	var option: OptionButton = null
	for n in panel.find_children("*", "OptionButton", true, false):
		for i in n.item_count:
			if n.get_item_text(i) in ["English", "Español", "Русский"]: option = n
	if option == null:
		_f("в настройках нет списка языков"); return panel
	var names := {"ru": "Русский", "en": "English", "es": "Español"}
	for i in option.item_count:
		if option.get_item_text(i) == names[locale]:
			option.select(i)
			option.item_selected.emit(i)
	for k in 5: await get_tree().process_frame
	if Localization.current_locale != locale: _f("язык не переключился на %s" % locale)
	# Окно перестроилось на новом языке
	panels = get_tree().get_nodes_in_group(SettingsPanel.GROUP)
	var cyr := _cyrillic_texts(panels[0]) if not panels.is_empty() else []
	if locale != "ru" and not cyr.is_empty(): _f("окно настроек после смены языка: %s" % [cyr.slice(0, 3)])
	return panels[0] if not panels.is_empty() else null


func _battle_part() -> void:
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "", ""]
	for h in heroes: if h != "": CampaignState.add_god(h)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Forest/Garden/Unicorn/unicorn.tres", "", "", ""]
	CombatManager.battle.enemies = es
	load("res://battle_setup.gd").apply_location_to_combat_manager("garden")
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	for k in 60: await get_tree().process_frame
	var scn = get_tree().current_scene
	scn.state.battle_running = false
	var uni: Combatant = scn.state.enemies_team[0]
	# Единорог может успеть сам встать в стойку в первом ходе боя — снимаем её, чтобы мерить от чистых значений.
	if uni.active_stance != null: uni.break_stance()
	var armor0 := uni.armor; var evasion0 := uni.evasion
	var grace: AbilityResource = EnemyAI.find_ability(uni, &"unicorn.graceful_posture")
	scn._abilities.use_ability(uni, uni, grace)
	for k in 5: await get_tree().process_frame
	print("  Единорог в стойке (ru): броня %d→%d, уклонение %d→%d" % [armor0, uni.armor, evasion0, uni.evasion])
	if uni.armor == armor0: _f("стойка не дала брони")
	# Ход бога игрока — чтобы на экране были его способности.
	var thor: Combatant = scn.state.heroes_team[0]
	scn.state.active_unit = thor
	scn._hud.show_player_interface(thor)
	scn._info.show_unit_info_panel(uni)
	scn._pinned_hover_unit = uni
	await _switch_language_via_settings(scn._menus._show_settings_panel, "en")
	for p in get_tree().get_nodes_in_group(SettingsPanel.GROUP): p.close_requested.emit()
	for k in 3: await get_tree().process_frame
	uni.break_stance()
	print("  стойка снята (en): броня %d, уклонение %d" % [uni.armor, uni.evasion])
	if uni.armor != armor0 or uni.evasion != evasion0:
		_f("после смены языка стойка не снялась: броня %d (было %d), уклонение %d (было %d)" % [uni.armor, armor0, uni.evasion, evasion0])
	var hud_texts := []
	for b in [scn.slots[0], scn.tactical_button, scn.skip_turn_button]:
		hud_texts.append(b.tooltip_text.left(40))
	print("  подсказки кнопок: ", hud_texts)
	# Кнопки «Ждать»/«Пропустить ход» теперь с подписью (а не подсказкой) — проверяем подпись.
	if scn.tactical_button.text != "Wait": _f("«Ждать» не перевелось: %s" % scn.tactical_button.text)
	var cyr := _cyrillic_texts(scn)
	for b in scn.slots: if b.visible and RegEx.create_from_string(CYR).search(b.tooltip_text): cyr.append("подсказка способности: " + b.tooltip_text.left(40))
	# Журнал боя — история: строки, напечатанные до смены языка, остаются как были.
	cyr = cyr.filter(func(s): return not s.begins_with("[журнал]"))
	if not cyr.is_empty(): _f("в бою после смены языка остались русские надписи: %s" % [cyr.slice(0, 5)])


func _campaign_part() -> void:
	Localization.set_language("ru")
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]: CampaignState.add_god(g)
	CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	for k in 60: await get_tree().process_frame
	while DialogueManager.is_active():
		DialogueManager.call("_finish_current") if DialogueManager.has_method("_finish_current") else null
		await get_tree().process_frame
		break
	var scn = get_tree().current_scene
	var before := _cyrillic_texts(scn).size()
	var panel := await _switch_language_via_settings(scn._menu._menu_settings, "es")
	if panel: panel.close_requested.emit()
	for k in 60: await get_tree().process_frame
	var scn2 = get_tree().current_scene
	var cyr := _cyrillic_texts(scn2)
	print("  кампания: русских надписей до %d, после смены на испанский %d (экран пересобран: %s)" % [before, cyr.size(), scn2 != scn])
	if scn2 == scn: _f("экран кампании не пересобрался")
	if not cyr.is_empty(): _f("в кампании остались русские надписи: %s" % [cyr.slice(0, 5)])


func _dialogue_part() -> void:
	Localization.set_language("ru")
	for k in 60: await get_tree().process_frame  # экран кампании пересобирается на русском
	DialogueManager.show_dialogue_path("res://Dialogues/Introduction/Before_doors.tres")
	for k in 20: await get_tree().process_frame
	var player = null
	for n in get_tree().root.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("dialogue_player.gd"): player = n
	if player == null: _f("диалог не открылся"); return
	var ru_text: String = player.body_label.text
	await _switch_language_via_settings(player._menu_settings, "en")
	print("  диалог: «%s…» → «%s…»" % [ru_text.left(40), player.body_label.text.left(40)])
	if player.body_label.text == ru_text or RegEx.create_from_string(CYR).search(player.body_label.text + player.speaker_label.text):
		_f("реплика не перевелась: %s / %s" % [player.speaker_label.text, player.body_label.text.left(60)])


## Видимые надписи с кириллицей внутри node.
func _cyrillic_texts(node: Node) -> Array:
	var out := []
	var re := RegEx.create_from_string(CYR)
	for n in node.find_children("*", "", true, false):
		if not (n is Control) or not n.is_visible_in_tree(): continue
		var t := ""
		if n is Label or n is Button: t = n.text
		elif n is RichTextLabel: t = n.get_parsed_text()
		if t != "" and re.search(t):
			var in_log := false
			var p = n
			while p != null:
				if p.name.to_lower().contains("log"): in_log = true; break
				p = p.get_parent()
			out.append(("[журнал]" if in_log else "") + "%s: %s" % [n.name, t.left(50)])
	return out
