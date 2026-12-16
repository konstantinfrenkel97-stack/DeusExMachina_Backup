extends RefCounted
class_name BattleMenus

## Меню боя: настройки, помощь, загрузка, сдача, обучающие подсказки, свёртка журнала.
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _field: BattleField:
	get: return _scene._field
var _outcome: BattleOutcome:
	get: return _scene._outcome

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

## Первый бой игрока в его первом прохождении: показывает 3 подсказки подряд
## (инициатива, способности/ждать/пропустить, заклинания) — см.
## TutorialTexts.battle_intro_hints(). Одноразово, флаг не сбрасывается.
## Вторая часть той же обучающей последовательности (цели/линии, характеристики,
## величие) показывается позже, при первом выборе способности — см.
## show_battle_targeting_tutorial_if_needed().
func show_battle_intro_tutorial_if_needed() -> void:
	if not BattleScene.BATTLE_TUTORIALS_ENABLED:
		return
	if CampaignState.battle_tutorial_intro_shown:
		return
	CampaignState.battle_tutorial_intro_shown = true
	_show_blocking_tutorial_sequence(TutorialTexts.battle_intro_hints())

## Вторая часть обучающей последовательности первого боя — при первом выборе
## способности, требующей ручного выбора цели (обычная цель или позиция для
## марки): цели/линии, характеристики, величие. См. TutorialTexts.battle_targeting_hints().
func show_battle_targeting_tutorial_if_needed() -> void:
	if not BattleScene.BATTLE_TUTORIALS_ENABLED:
		return
	if CampaignState.battle_tutorial_targeting_shown:
		return
	CampaignState.battle_tutorial_targeting_shown = true
	_show_blocking_tutorial_sequence(TutorialTexts.battle_targeting_hints())

## Первая подсказка о новой локации за дверью — ТОЛЬКО в первом бою, который
## реально проходит на такой локации (за дверью). Первый бой игрока вообще
## (First_battle) для неё не считается, даже если он почему-то пришёл с
## location_id (напр. если игрок пропустил Ад стартовую миссию кнопкой у
## портрета Мифа — см. _on_skip_first_mission_button_pressed в campaign_screen.gd
## — тогда battle_tutorial_intro_shown ещё false, и эта подсказка откладывается
## до следующего реального боя за дверью, вместо того чтобы наложиться на
## обучающую последовательность первого боя).
func show_location_visited_hint_if_needed(location_id: String) -> void:
	if not BattleScene.BATTLE_TUTORIALS_ENABLED:
		return
	if not CampaignState.battle_tutorial_intro_shown:
		return
	if CampaignState.visited_locations.has(location_id):
		return
	CampaignState.visited_locations.append(location_id)
	_show_blocking_tutorial_hint(TutorialTexts.LOCATION_PROPERTIES_HINT, Tr.t("Всё понятно"))

## Обёртки над TutorialHint.present()/show_sequence(), которые держат
## _active_tutorial_hints синхронизированным — см. объявление переменной выше
## и все места, где она проверяется (ability/wait/skip/заклинания/ПКМ-отмена).
func _show_blocking_tutorial_hint(text: String, button_text: String = "Понятно") -> void:
	if not BattleScene.BATTLE_TUTORIALS_ENABLED:
		return
	_scene._adjust_tutorial_hint_count(1)
	var hint := TutorialHint.present(_scene, text, button_text)
	if hint == null:
		_scene._adjust_tutorial_hint_count(-1)
		return
	hint.dismissed.connect(func(): _scene._adjust_tutorial_hint_count(-1))

func _show_blocking_tutorial_sequence(steps: Array, final_button_text: String = "Понятно") -> void:
	if not BattleScene.BATTLE_TUTORIALS_ENABLED:
		return
	_scene._adjust_tutorial_hint_count(1)
	TutorialHint.show_sequence(_scene, steps, final_button_text, func(): _scene._adjust_tutorial_hint_count(-1))

## Создаёт кнопку-шестерёнку (верхний левый угол) с меню: «Настройки» и «Сдаться».
func setup_settings_button():
	var mb := MenuButton.new()
	mb.name = "SettingsButton"
	mb.text = "⚙"
	mb.position = Vector2(8, 2)
	mb.size = Vector2(40, 30)
	mb.custom_minimum_size = Vector2(40, 30)
	mb.z_index = 200
	mb.theme_type_variation = &"MenuButton22"
	# Тёмная подложка в рамке общего стиля: на светлом небе локации шестерёнка терялась.
	mb.flat = false  # у MenuButton по умолчанию flat — без этого подложка не рисуется
	UiStyle.apply_button(mb, false, 4.0)
	mb.add_theme_color_override("font_color", UiStyle.GOLD_HI)
	var popup = mb.get_popup()
	# Тёмный фон выпадающего меню в рамке общего стиля.
	popup.add_theme_stylebox_override("panel", UiStyle.panel(false, 10.0))
	popup.add_theme_color_override("font_color", UiStyle.GOLD)
	popup.add_theme_color_override("font_hover_color", UiStyle.GOLD_HI)
	popup.add_theme_font_size_override("font_size", 18)
	popup.add_item(Tr.t("Настройки"), 0)
	popup.add_item(Tr.t("Помощь"), 1)
	popup.add_item(Tr.t("Загрузить"), 3)
	popup.add_item(Tr.t("Сдаться"), 2)
	popup.id_pressed.connect(_on_settings_menu_item)
	_add_top_left_shade()
	_scene.get_node("BattleUI").add_child(mb)

## Тёмная мягкая подложка под системными кнопками наверху слева (⚙ — там «Сдаться» и
## выход в главное меню, «Лог», «?»): на светлом небе локаций они сливались с фоном.
func _add_top_left_shade() -> void:
	var shade := Panel.new()
	shade.name = "TopLeftShade"
	shade.position = Vector2(-20.0, -20.0)
	shade.size = Vector2(212.0, 60.0)
	shade.z_index = 190
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.02, 0.025, 0.06, 0.72)
	st.set_corner_radius_all(18)
	st.shadow_color = Color(0.02, 0.025, 0.06, 0.55)
	st.shadow_size = 14
	shade.add_theme_stylebox_override("panel", st)
	_scene.get_node("BattleUI").add_child(shade)

## Круглая золотая кнопка "?" наверху слева, рядом с ⚙ и «Лог» —
## быстрый доступ к тем же подсказкам, что и пункт "Помощь" в меню настроек.
func setup_help_button() -> void:
	# Справка — наверху слева, рядом с настройками и журналом: все системные кнопки
	# в одном месте, и сцена/затемнение снизу её не закрывают.
	var btn := HelpButtonFactory.create(HELP_BUTTON_DIAMETER)
	btn.name = "HelpButton"
	btn.position = Vector2(140.0, 0.0)
	btn.z_index = 200
	btn.pressed.connect(_show_help_topics)
	_scene.get_node("BattleUI").add_child(btn)

const HELP_BUTTON_DIAMETER := 34.0
## Обработка пунктов меню настроек.
func _on_settings_menu_item(id: int) -> void:
	match id:
		0:
			_show_settings_panel()
		1:
			_show_help_topics()
		2:
			_surrender()
		3:
			_show_battle_load_dialog()

func _show_settings_panel() -> void:
	var panel := SettingsPanel.new()
	panel.close_requested.connect(panel.queue_free)
	SystemUI.add(_scene, panel)

## Загрузка сохранения прямо из боя: список слотов (как в кампании/главном меню),
## после загрузки — переход на экран кампании (в бою нет смысла обновлять UI на месте).
func _show_battle_load_dialog() -> void:
	var dlg := LoadDialog.create(Tr.t("Загрузить сохранение"))
	dlg.name = "BattleLoadOverlay"
	# В бою обновлять нечего — после загрузки сразу на экран кампании.
	dlg.loaded.connect(func(_slot): _scene.get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn"))
	SystemUI.add(_scene, dlg)

func _help_topics() -> Dictionary:
	return {
		"Кампания": Tr.t("На экране кампании выбираются разделы, открываются комнаты и запускаются миссии. Правый клик закрывает текущее окно или возвращает назад."),
		"Миссии": Tr.t("В миссиях выбирается отряд богов, затем проходят сцены. Варианты могут требовать конкретного бога, проверять характеристику, выдавать награды или запускать бой."),
		"Бой": Tr.t("Бой идет по очереди. Выберите способность или заклинание, затем цель. Если нужно отменить выбор, нажмите правую кнопку мыши."),
		"Способности": Tr.t("Способности богов и врагов имеют позиции применения, цель, стоимость и эффекты. Наведение на кнопку показывает подробное описание."),
		"Заклинания": Tr.t("Заклинания тратят фантазию. Некоторые доступны только в отдельных локациях. Лимит применений за раунд зависит от правил боя."),
		"Эффекты": Tr.t("Баффы, дебаффы, стойки и уникальные метки отображаются иконками около персонажа. Наведение на иконку показывает активные эффекты."),
		TutorialTexts.REQUIRED_GOD_HELP_TITLE: TutorialTexts.REQUIRED_GOD_HELP_TEXT,
		TutorialTexts.POSITION_PRIORITY_HELP_TITLE: TutorialTexts.POSITION_PRIORITY_HELP_TEXT,
	}

func _show_help_topics() -> void:
	_clear_help_overlay()
	var w := HelpWindow.create(_help_topics(), "battle")
	w.tree_exited.connect(func(): if _scene._help_overlay == w: _scene._help_overlay = null)
	_scene._help_overlay = w
	SystemUI.add(_scene, w)

func handle_help_back() -> bool:
	if _scene._help_overlay == null or not is_instance_valid(_scene._help_overlay):
		return false
	return _scene._help_overlay.handle_back()

func _clear_help_overlay() -> void:
	if _scene._help_overlay != null and is_instance_valid(_scene._help_overlay):
		_scene._help_overlay.queue_free()
	_scene._help_overlay = null

func setup_combat_log_toggle_button() -> void:
	var ui_layer: Node = _scene.get_node_or_null("BattleUI")
	if ui_layer == null:
		return
	if _scene._combat_log_toggle_button == null:
		var existing: Node = _scene.get_node_or_null("BattleUI/CombatLogToggleButton")
		if existing is Button:
			_scene._combat_log_toggle_button = existing
		else:
			_scene._combat_log_toggle_button = Button.new()
			_scene._combat_log_toggle_button.name = "CombatLogToggleButton"
			ui_layer.add_child(_scene._combat_log_toggle_button)
	_scene._combat_log_toggle_button.size = Vector2(76.0, 30.0)
	_scene._combat_log_toggle_button.custom_minimum_size = _scene._combat_log_toggle_button.size
	_scene._combat_log_toggle_button.z_index = 220
	_scene._combat_log_toggle_button.focus_mode = Control.FOCUS_NONE
	_scene._combat_log_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_scene._combat_log_toggle_button.theme_type_variation = &"Button16"
	if not _scene._combat_log_toggle_button.pressed.is_connected(_on_combat_log_toggle_pressed):
		_scene._combat_log_toggle_button.pressed.connect(_on_combat_log_toggle_pressed)
	_apply_combat_log_collapsed_state()

func _on_combat_log_toggle_pressed() -> void:
	_scene._combat_log_collapsed = not _scene._combat_log_collapsed
	_apply_combat_log_collapsed_state()

func _apply_combat_log_collapsed_state() -> void:
	if _scene.combat_log_panel:
		_scene.combat_log_panel.visible = not _scene._combat_log_collapsed
	if _scene._combat_log_toggle_button:
		_scene._combat_log_toggle_button.text = Tr.t("Лог +") if _scene._combat_log_collapsed else Tr.t("Лог -")
		position_combat_log_toggle_button()

func position_combat_log_toggle_button() -> void:
	if _scene._combat_log_toggle_button == null:
		return
	if _scene._combat_log_collapsed or _scene.combat_log_panel == null:
		_scene._combat_log_toggle_button.position = Vector2(56.0, 2.0)
	else:
		var panel_height: float = _scene.combat_log_panel.size.y
		if panel_height <= 0.0:
			panel_height = 200.0
		_scene._combat_log_toggle_button.position = Vector2(_scene.combat_log_panel.position.x, _scene.combat_log_panel.position.y + panel_height + 8.0)

## Сдаться: немедленно окончить бой и вернуться в главное меню.
func _surrender() -> void:
	if GameSettings.confirm_before_surrender:
		_show_surrender_confirm()
		return
	_do_surrender()

func _do_surrender() -> void:
	_state.battle_running = false
	_state.waiting_for_player = false
	_state.active_unit = null
	_field.update_active_highlight()
	if CombatManager.battle.from_mission:
		_apply_surrender_forgetting()
		_scene._set_status(Tr.t("Поражение! Отряд сдался. Возврат в главное меню..."))
		_scene._log_combat(Tr.t("Игрок сдался. Бой окончен."))
	else:
		_scene._log_combat(Tr.t("Игрок сдался. Бой окончен."))
	_outcome.end_battle(false)

## Сдача — не просто побег: весь ЖИВОЙ отряд миссии получает забвение за то, что бросил
## бой (столько же, сколько получает погибший в бою герой — см. _apply_death_fading()).
## Погибших к этому моменту героев не трогаем: им уже начислит своё _apply_death_fading(),
## вызываемый следом из _end_battle() — иначе штраф удвоился бы.
func _apply_surrender_forgetting() -> void:
	for hero_value in _state.heroes_team:
		var hero: Combatant = hero_value as Combatant
		if hero == null or hero.current_hp <= 0:
			continue
		if hero.source_resource_path == "":
			continue
		CampaignState.gods.add_god_forgetting(hero.source_resource_path, 2.0)
		MissionState.add_hero_forgetting_gained(hero.source_resource_path, 2.0)

## Диалог подтверждения сдачи (см. GameSettings.confirm_before_surrender).
func _show_surrender_confirm() -> void:
	var dlg := ConfirmDialog.create(Tr.t("Сдаться и завершить бой?"), {
		"confirm_text": Tr.t("Сдаться"), "confirm_first": true, "panel_width": 380.0, "margin": Vector2(20, 18),
		"dim_alpha": 0.72, "message_variation": &"Label20", "button_size": Vector2(140, 44)})
	dlg.confirmed.connect(_do_surrender)
	SystemUI.add(_scene, dlg)
