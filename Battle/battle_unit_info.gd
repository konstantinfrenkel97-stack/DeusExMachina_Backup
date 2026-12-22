extends RefCounted
class_name BattleUnitInfo

## Информационная панель юнита при наведении, тултипы способностей, превью попадания по цели.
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
var _formation: BattleFormation:
	get: return _scene.formation
var _hud: BattleHud:
	get: return _scene._hud
var _targeting: BattleTargeting:
	get: return _scene._targeting

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

## Создаёт панель информации о юните (показывается при наведении)
func setup_hover_info_panel():
	# Статус-строка — чисто показательный элемент: не должна перехватывать клики
	# по юнитам (иначе её полоса 16..700 x 268..300 перекрывает Area2D передних врагов).
	if _scene.status_label:
		_scene.status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# === Карточка юнита (показывается при наведении/клике на юнита) ===
	# Слева: имя, сторона и линия, здоровье и характеристики двумя колонками.
	# Справа: вкладки способностей и отдельная кнопка «Пассивно»; под ними — полное
	# описание выбранного (с переносом строк и прокруткой, без обрезки). Большая часть
	# ширины отдана описанию.
	_scene._hover_info_panel = PanelContainer.new()
	_scene._hover_info_panel.name = "UnitCard"
	_scene._hover_info_panel.z_index = 100
	# Панель НЕ перехватывает клики по полю (PASS): иначе она перекрывает Area2D юнитов.
	_scene._hover_info_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var card_style := UiStyle.panel(true, 12.0)
	# Отступ от рамки с угловой филигранью — чтобы имя не наезжало на уголок.
	card_style.content_margin_left = 20
	card_style.content_margin_top = 14
	_scene._hover_info_panel.add_theme_stylebox_override("panel", card_style)
	# Карточка не раздвигается за отведённое место (на заклинания) — лишнее прокручивается.
	_scene._hover_info_panel.clip_contents = true
	# Курсор перешёл с юнита на карточку — не прятать её (иначе по вкладкам не кликнуть).
	# Курсор на карточке — она раскрывается вверх под всё описание (_fit_card_height);
	# ушёл — обычная высота, чтобы не закрывать юнитов, их полоски и иконки эффектов.
	_scene._hover_info_panel.mouse_entered.connect(func():
		_unhover_token += 1
		_card_expanded = true
		_fit_card_height.call_deferred())
	_scene._hover_info_panel.mouse_exited.connect(func():
		if _scene._hover_info_panel.get_global_rect().has_point(_scene._hover_info_panel.get_global_mouse_position()):
			return
		_card_expanded = false
		_fit_card_height.call_deferred()
		if _scene._pinned_hover_unit == null:
			on_unit_unhovered())
	position_hover_info_panel()

	_scene._hover_content = HBoxContainer.new()
	_scene._hover_content.add_theme_constant_override("separation", 14)
	_scene._hover_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_scene._hover_info_panel.add_child(_scene._hover_content)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(CARD_LEFT_WIDTH, 0)
	left.add_theme_constant_override("separation", 2)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene._hover_content.add_child(left)
	_card_name = Label.new()
	UiStyle.apply_name_font(_card_name, CARD_NAME_SIZE)
	_card_name.clip_text = true
	left.add_child(_card_name)
	_card_side = Label.new()
	_card_side.add_theme_font_size_override("font_size", 14)
	_card_side.add_theme_color_override("font_color", UiStyle.MUTED)
	left.add_child(_card_side)
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	left.add_child(hp_row)
	_card_hp_bar = UiStyle.make_bar(UiStyle.HP_ENEMY, Vector2(0, 12))
	_card_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_row.add_child(_card_hp_bar)
	_card_hp_label = Label.new()
	_card_hp_label.add_theme_font_size_override("font_size", 15)
	hp_row.add_child(_card_hp_label)
	_card_majesty_bar = UiStyle.make_bar(UiStyle.MAJESTY, Vector2(0, 5))
	_card_majesty_bar.max_value = 100.0
	_card_majesty_bar.tooltip_text = Tr.t("Величие")
	left.add_child(_card_majesty_bar)
	_card_stats = GridContainer.new()
	_card_stats.columns = 3
	_card_stats.add_theme_constant_override("h_separation", 10)
	_card_stats.add_theme_constant_override("v_separation", 0)
	left.add_child(_card_stats)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	right.mouse_filter = Control.MOUSE_FILTER_PASS
	_scene._hover_content.add_child(right)
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 10)
	tabs_row.mouse_filter = Control.MOUSE_FILTER_PASS
	right.add_child(tabs_row)
	_scene._hover_ability_grid = GridContainer.new()
	_scene._hover_ability_grid.name = "CardTabs"
	_scene._hover_ability_grid.columns = 8
	_scene._hover_ability_grid.add_theme_constant_override("h_separation", 4)
	_scene._hover_ability_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	tabs_row.add_child(_scene._hover_ability_grid)
	# Название вкладки и под ним — кружки позиций способности (с каких линий → по каким).
	var title_row := VBoxContainer.new()
	title_row.add_theme_constant_override("separation", 0)
	title_row.mouse_filter = Control.MOUSE_FILTER_PASS
	right.add_child(title_row)
	_card_tab_title = UiStyle.make_title("", 20)
	_card_tab_title.clip_text = true
	_card_tab_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_card_tab_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_card_tab_title)
	_card_tab_positions = RichTextLabel.new()
	_card_tab_positions.name = "CardPositions"
	_card_tab_positions.bbcode_enabled = true
	_card_tab_positions.fit_content = true
	_card_tab_positions.autowrap_mode = TextServer.AUTOWRAP_OFF
	_card_tab_positions.scroll_active = false
	_card_tab_positions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(_card_tab_positions)

	_scene._hover_label = RichTextLabel.new()
	_scene._hover_label.name = "CardDescription"
	_scene._hover_label.bbcode_enabled = true
	_scene._hover_label.hint_underlined = false
	_scene._hover_label.scroll_following = false
	_scene._hover_label.fit_content = true
	_scene._hover_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scene._hover_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_scene._hover_label.add_theme_font_size_override("normal_font_size", CARD_TEXT_SIZE)
	_scene._hover_label.add_theme_font_size_override("bold_font_size", CARD_TEXT_SIZE)
	_scene._hover_label.add_theme_color_override("default_color", UiStyle.GOLD)
	_scene._hover_label_scroll = ScrollContainer.new()
	_scene._hover_label_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scene._hover_label_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scene._hover_label_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scene._hover_label_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_card_scrollbar(_scene._hover_label_scroll.get_v_scroll_bar())
	_scene._hover_label_scroll.add_child(_scene._hover_label)
	_scene._hover_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_scene._hover_label_scroll)

	_scene.get_node("BattleUI").add_child(_scene._hover_info_panel)
	_scene._hover_info_panel.hide()

## Карточка юнита: ширина левой колонки (характеристики) — остальное под описание.
const CARD_LEFT_WIDTH := 200.0
const CARD_NAME_SIZE := 20
const CARD_TAB_SIZE := Vector2(32.0, 32.0)
const CARD_STAT_ICON := 18.0
## Текст описания в карточке мельче общего (места мало); длинное — прокручивается.
const CARD_TEXT_SIZE := 14
## Кружки позиций под названием способности — мельче, чем в подсказках.
const CARD_POSITION_ICON := 15
## Выше этой доли экрана (снизу) карточка не растёт; дальше — прокрутка.
const CARD_MAX_SCREEN_SHARE := 0.5

## Заметный ползунок прокрутки описания: золотой бегунок на тёмной дорожке.
func _style_card_scrollbar(bar: VScrollBar) -> void:
	if bar == null:
		return
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.04, 0.05, 0.1, 0.9)
	track.content_margin_left = 3
	track.content_margin_right = 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = UiStyle.GOLD
	grab.set_corner_radius_all(3)
	var grab_hi := grab.duplicate()
	grab_hi.bg_color = UiStyle.GOLD_HI
	bar.custom_minimum_size = Vector2(8, 0)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)
var _card_name: Label
var _card_side: Label
var _card_hp_bar: ProgressBar
var _card_hp_label: Label
var _card_majesty_bar: ProgressBar
var _card_stats: GridContainer
var _card_tab_title: Label
var _card_tab_positions: RichTextLabel
## Курсор на карточке — она раскрыта под всё описание.
var _card_expanded := false
var _card_unit: Combatant = null
var _card_tab: int = 0
## Вкладки текущего юнита: [{"title", "text", "button"}], последняя — «Пассивно», если есть.
var _card_tabs: Array = []

func position_hover_info_panel() -> void:
	if _scene._hover_info_panel == null:
		return
	var viewport_size := _scene.get_viewport_rect().size
	var left_block_width := BattleScene.ABILITY_ICON_BUTTON_SIZE.x * 5.0 + BattleScene.ABILITY_BUTTON_GAP * 4.0
	if _scene._ability_actions_row != null:
		left_block_width = maxf(left_block_width, _scene._ability_actions_row.size.x)
	var panel_left := 16.0 + left_block_width + 20.0
	# Ниже полосок здоровья и величия юнитов (величие — тонкая полоска сразу под здоровьем).
	var panel_top := _hud.get_bottom_controls_top() + 6.0
	var panel_right := viewport_size.x - 16.0
	if _scene._spell_panel != null:
		# 2 × 6 px — рамки обеих панелей выступают за свои границы (UiStyle.SKIN_PAD).
		panel_right = minf(panel_right, _scene._spell_panel.offset_left - 12.0 - 2.0 * UiStyle.SKIN_PAD)
	if panel_right - panel_left < 420.0:
		panel_right = minf(viewport_size.x - 16.0, panel_left + 560.0)
	var panel_bottom := viewport_size.y - 10.0
	_scene._hover_info_panel.offset_left = panel_left
	_scene._hover_info_panel.offset_top = panel_top
	_scene._hover_info_panel.offset_right = panel_right
	_scene._hover_info_panel.offset_bottom = panel_bottom
	_scene._hover_info_panel.custom_minimum_size = Vector2(panel_right - panel_left, panel_bottom - panel_top)
	_scene._hover_info_panel.size = _scene._hover_info_panel.custom_minimum_size

func show_unit_info_panel(unit: Combatant) -> void:
	if _scene._hover_info_panel == null or _scene._hover_label == null or unit == null:
		return
	position_hover_info_panel()
	if unit != _card_unit:
		_card_tab = 0
	_card_unit = unit
	_fill_card_left(unit)
	_rebuild_hover_ability_buttons(unit)
	_scene._hover_info_panel.show()

func _fill_card_left(unit: Combatant) -> void:
	_card_name.text = unit.unit_name
	# Длинное имя — шрифт меньше, пока не влезет в колонку.
	UiStyle.fit_font(_card_name, CARD_NAME_SIZE, 11, CARD_LEFT_WIDTH)
	var side := Tr.t("Противник") if unit.is_enemy else Tr.t("Союзник")
	_card_side.text = Tr.f("%s · линия %d", [side, unit.position_index + 1])
	UiStyle.style_bar(_card_hp_bar, UiStyle.HP_ENEMY if unit.is_enemy else UiStyle.HP_ALLY)
	_card_hp_bar.value = float(unit.current_hp) / float(maxi(1, unit.max_hp))
	_card_hp_label.text = "%d / %d" % [unit.current_hp, unit.max_hp]
	_card_majesty_bar.visible = not unit.is_enemy
	_card_majesty_bar.value = unit.current_majesty
	for c in _card_stats.get_children():
		_card_stats.remove_child(c)
		c.queue_free()
	_add_card_stat("attack", Tr.t("Урон"), str(unit.damage), unit.damage - unit.base_damage)
	_add_card_stat("armor", Tr.t("Броня"), str(unit.armor), unit.armor - unit.base_armor)
	_add_card_stat("initiative", Tr.t("Инициатива"), str(unit.initiative), 0)
	_add_card_stat("accuracy", Tr.t("Точность"), "%d%%" % unit.accuracy, unit.accuracy - unit.base_accuracy)
	_add_card_stat("evasion", Tr.t("Уклонение"), "%d%%" % unit.evasion, unit.evasion - unit.base_evasion)
	_add_card_stat("luck", Tr.t("Удача"), "%d%%" % int(round(unit.crit_chance * 100.0)), int(round((unit.crit_chance - unit.base_crit_chance) * 100.0)))

## Одна характеристика: иконка + значение; бафф — зелёным, дебафф — красным, имя — в подсказке.
func _add_card_stat(stat_key: String, caption: String, value: String, diff: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.tooltip_text = caption if diff == 0 else "%s (%+d)" % [caption, diff]
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(CARD_STAT_ICON, CARD_STAT_ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := str(BattleScene.STAT_ICON_PATHS.get(stat_key, ""))
	if path != "" and ResourceLoader.exists(path):
		icon.texture = load(path) as Texture2D
	row.add_child(icon)
	var lbl := Label.new()
	lbl.text = value
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if diff > 0:
		lbl.add_theme_color_override("font_color", UiStyle.GREEN)
	elif diff < 0:
		lbl.add_theme_color_override("font_color", UiStyle.RED)
	row.add_child(lbl)
	_card_stats.add_child(row)

func _apply_hover_ability_button_style(button: Button) -> void:
	button.custom_minimum_size = CARD_TAB_SIZE
	button.size = CARD_TAB_SIZE
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.clip_text = true

## Вкладки карточки: способности юнита (у врагов — значки I/II/III) и «Пассивно».
## Наведение показывает описание вкладки, клик — закрепляет её.
func _rebuild_hover_ability_buttons(unit: Combatant) -> void:
	if _scene._hover_ability_grid == null:
		return
	for child in _scene._hover_ability_grid.get_children():
		_scene._hover_ability_grid.remove_child(child)
		child.queue_free()
	_card_tabs.clear()
	var abilities: Array[AbilityResource] = []
	for ability in unit.active_abilities:
		if ability != null:
			abilities.append(ability)
	if unit.ultimate_ability != null and not abilities.has(unit.ultimate_ability):
		abilities.append(unit.ultimate_ability)
	for i in range(abilities.size()):
		var ability := abilities[i]
		var btn: Button = BattleScene.STAT_ICON_TOOLTIP_BUTTON_SCRIPT.new()
		_apply_hover_ability_button_style(btn)
		_hud.set_ability_button_content(btn, ability)
		if unit.is_enemy and i < BattleScene.ENEMY_ABILITY_ICON_PATHS.size():
			var enemy_icon_path := str(BattleScene.ENEMY_ABILITY_ICON_PATHS[i])
			if ResourceLoader.exists(enemy_icon_path):
				btn.icon = load(enemy_icon_path) as Texture2D
				btn.text = ""
		_card_tabs.append({"title": ability.get_display_name(), "text": _ability_card_text(ability, unit),
			"positions": StatIconFormatter.ability_position_row(ability, unit.is_enemy), "button": btn})
	var passive := DataTables.get_passive_description(unit.special_effect_type)
	var extra := _card_status_lines(unit)
	if passive != "" or extra != "":
		var pbtn := Button.new()
		pbtn.text = Tr.t("Пассивно")
		pbtn.custom_minimum_size = Vector2(0, CARD_TAB_SIZE.y)
		pbtn.add_theme_font_size_override("font_size", 14)
		var text := passive
		if extra != "":
			text = (text + "\n\n" if text != "" else "") + extra
		_card_tabs.append({"title": Tr.t("Пассивно"), "text": text, "button": pbtn})
	if _card_tab >= _card_tabs.size():
		_card_tab = 0
	for i in range(_card_tabs.size()):
		var b: Button = _card_tabs[i]["button"]
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.tooltip_text = ""
		b.mouse_entered.connect(_show_card_tab.bind(i, false))
		b.mouse_exited.connect(func(): _show_card_tab(_card_tab, false))
		b.pressed.connect(_show_card_tab.bind(i, true))
		_scene._hover_ability_grid.add_child(b)
	_show_card_tab(_card_tab, true)

func _show_card_tab(index: int, select: bool) -> void:
	if index < 0 or index >= _card_tabs.size():
		_card_tab_title.text = ""
		_card_tab_positions.text = ""
		_scene._hover_label.text = ""
		return
	if select:
		_card_tab = index
	for i in range(_card_tabs.size()):
		var b: Button = _card_tabs[i]["button"]
		if is_instance_valid(b):
			UiStyle.apply_icon_button(b, i == _card_tab)
	_card_tab_title.text = str(_card_tabs[index]["title"])
	var positions := str(_card_tabs[index].get("positions", ""))
	_card_tab_positions.visible = positions != ""
	_card_tab_positions.text = StatIconFormatter.format_text(positions, CARD_POSITION_ICON)
	# Тот же формат, что у подсказок способностей: значки позиций и характеристик,
	# живые значения урона — золотом.
	_scene._hover_label.text = StatIconFormatter.format_text(str(_card_tabs[index]["text"]))
	_fit_card_height.call_deferred()

## Длинное описание (в карточке обычной высоты видно 3 строки из 5–8; владелец, 17 декабря):
## пока курсор на карточке, она растёт вверх ровно настолько, чтобы описание выбранной
## вкладки поместилось целиком, но не выше CARD_MAX_SCREEN_SHARE экрана. При наведении на
## юнита карточка обычной высоты: выросшая, она закрыла бы самих юнитов, их полоски и иконки
## эффектов (курсор, уходя с юнита вниз, попадал бы на карточку).
func _fit_card_height() -> void:
	var panel: PanelContainer = _scene._hover_info_panel
	var scroll: ScrollContainer = _scene._hover_label_scroll
	if panel == null or scroll == null or not panel.is_inside_tree():
		return
	position_hover_info_panel()  # обычная высота
	if not _card_expanded:
		return
	await _scene.get_tree().process_frame
	if not is_instance_valid(panel) or not panel.is_inside_tree() or not _card_expanded:
		return
	var missing: float = _scene._hover_label.get_content_height() - scroll.size.y
	if missing <= 0.0:
		return
	var min_top: float = _scene.get_viewport_rect().size.y * (1.0 - CARD_MAX_SCREEN_SHARE)
	var new_top: float = maxf(min_top, panel.offset_top - missing - 4.0)
	panel.offset_top = new_top
	panel.custom_minimum_size.y = panel.offset_bottom - new_top
	panel.size.y = panel.custom_minimum_size.y

## Текст способности для карточки: описание и данные без строки-заголовка
## (название уже стоит над текстом).
func _ability_card_text(ability: AbilityResource, unit: Combatant) -> String:
	var lines := AbilityTooltip.build(ability, unit.damage if unit != null else -1, unit != null and unit.is_enemy, false).split("\n")
	if not lines.is_empty() and lines[0].begins_with("==="):
		lines.remove_at(0)
	while not lines.is_empty() and lines[0].strip_edges() == "":
		lines.remove_at(0)
	return "\n".join(lines).strip_edges()

## Состояния, которые раньше шли строками в тексте карточки (оглушение, стойка и т. п.).
func _card_status_lines(unit: Combatant) -> String:
	var lines: Array[String] = []
	if unit.is_stunned:
		lines.append(Tr.t("⚡ Оглушён"))
	if unit.stun_resist_turns > 0 and unit.stun_resist_chance > 0:
		lines.append(Tr.f("🛡 Сопротивление оглушению: %d%% (%d ход.)", [unit.stun_resist_chance, unit.stun_resist_turns]))
	if unit.active_stance:
		lines.append(Tr.f("★ Стойка: %s", unit.active_stance.get_display_name()))
	return "\n".join(lines)

func clear_pinned_unit_info() -> void:
	_scene._pinned_hover_unit = null
	if _scene._hover_info_panel != null:
		_scene._hover_info_panel.hide()
		_card_expanded = false

## Обработчик наведения на юнит
func on_unit_hovered(unit: Combatant):
	_unhover_token += 1
	if _scene._pinned_hover_unit != null:
		return
	show_unit_info_panel(unit)
	_update_ability_target_preview(unit)

## Обработчик ухода курсора с юнита
## Уход курсора обрабатывается с небольшой задержкой: при переходе между частями
## одного юнита (спрайт → полоса здоровья → иконки эффектов) сразу приходит новое
## наведение, и предпросмотр урона не гаснет и не мигает от каждого такого перехода.
const UNHOVER_DELAY_SEC := 0.15
var _unhover_token: int = 0

func on_unit_unhovered():
	_unhover_token += 1
	var token := _unhover_token
	if not _scene.is_inside_tree():
		return
	await _scene.get_tree().create_timer(UNHOVER_DELAY_SEC).timeout
	if token != _unhover_token or not is_instance_valid(_scene):
		return
	if _scene._hover_info_panel and _scene._pinned_hover_unit == null:
		_scene._hover_info_panel.hide()
		_card_expanded = false
	clear_ability_target_preview()

## Предпросмотр цели способности при наведении: для ВСЕХ юнитов, которые реально
## получат эффект выбранной способности (с учётом All_Enemies/All_Allies и
## extra_targets_count — не только тот, на кого наведён курсор), показывает шанс
## попадания и (если способность наносит урон) запускает мигание той части HP-
## полоски, которая пропадёт при попадании. Намеренно игнорирует случайные эффекты
## перенаправления атаки (метка невинности/сатир/провокация) — превью показывает
## НАМЕРЕННУЮ цель игрока, а не то, что может произойти после случайного ролла.
func _update_ability_target_preview(hovered: Combatant) -> void:
	clear_ability_target_preview()
	if not _scene.waiting_for_target or _scene.selected_ability == null or _state.active_unit == null:
		return
	if hovered == null or hovered.current_hp <= 0:
		return
	if _scene.selected_ability.target_type == TargetTypes.SELF or _scene.selected_ability.target_type == TargetTypes.POSITION:
		return
	if not _targeting.can_user_target_unit(_state.active_unit, hovered, _scene.selected_ability):
		return
	var deals_damage: bool = _scene.selected_ability.damage_modifier > 0 and _scene.selected_ability.stance_effect_type != "filibuster_double_hit" and _scene.selected_ability.stance_effect_type != "bombardment_stance"
	for target_value in _resolve_preview_targets(_scene.selected_ability, _state.active_unit, hovered):
		var target: Combatant = target_value as Combatant
		if target == null or target.current_hp <= 0:
			continue
		var enemy_side: bool = target.is_enemy != _state.active_unit.is_enemy
		if not deals_damage and not enemy_side:
			continue
		var vis = _field.find_visual_for_unit(target, _scene.hero_visuals)
		if vis == null:
			vis = _field.find_visual_for_unit(target, _scene.enemy_visuals)
		if vis == null or not vis.has_method("show_target_preview"):
			continue
		var hit_chance: float = 1.0
		if not (deals_damage and _state.active_unit.has_item_effect("baal_eye_never_miss")):
			hit_chance = CombatCalculator.get_hit_chance(_state.active_unit.accuracy, target.evasion)
		var predicted_damage: int = 0
		if deals_damage:
			predicted_damage = CombatCalculator.preview_ability_damage(_state.active_unit, target, _scene.selected_ability)
		vis.show_target_preview(hit_chance, predicted_damage)
		_scene._preview_active_visuals.append(vis)

func clear_ability_target_preview() -> void:
	for vis in _scene._preview_active_visuals:
		if is_instance_valid(vis) and vis.has_method("clear_target_preview"):
			vis.clear_target_preview()
	_scene._preview_active_visuals.clear()

## Разрешение целей способности для превью — та же логика, что в _use_ability()
## (Self/All_Enemies/All_Allies/одиночная цель + extra_targets_count), но БЕЗ
## случайных эффектов перенаправления (см. комментарий у _update_ability_target_preview).
func _resolve_preview_targets(ability: AbilityResource, attacker: Combatant, defender: Combatant) -> Array:
	if ability.target_type == TargetTypes.ALL_ENEMIES or ability.target_type == TargetTypes.ALL_ALLIES:
		return _formation.get_all_targets(ability, attacker)
	var targets: Array = [defender]
	if ability.extra_targets_count > 0:
		var team = _state.enemies_team if defender.is_enemy else _state.heroes_team
		for i in range(ability.extra_targets_count):
			var next_pos = defender.position_index + i + 1
			for unit in team:
				if unit and unit.position_index == next_pos and unit.current_hp > 0:
					targets.append(unit)
					break
	return targets

## Формирует BBCode-текст с полной информацией о юните
func _get_unit_hover_text(unit: Combatant) -> String:
	var lines := []
	lines.append(Tr.f("[b]%s[/b] (линия %d)", [unit.unit_name, unit.position_index + 1]))
	lines.append("%s %d / %d" % [_scene._stat_icon_or_text("health", "HP"), unit.current_hp, unit.max_hp])
	var dmg_diff = unit.damage - unit.base_damage
	var arm_diff = unit.armor - unit.base_armor
	var acc_diff = unit.accuracy - unit.base_accuracy
	var eva_diff = unit.evasion - unit.base_evasion
	var crit_diff = unit.crit_chance - unit.base_crit_chance
	var dmg_suffix = " [color=lime](+%d)[/color]" % dmg_diff if dmg_diff > 0 else (" [color=red](%d)[/color]" % dmg_diff if dmg_diff < 0 else "")
	var arm_suffix = " [color=lime](+%d)[/color]" % arm_diff if arm_diff > 0 else (" [color=red](%d)[/color]" % arm_diff if arm_diff < 0 else "")
	var acc_suffix = " [color=lime](+%d)[/color]" % acc_diff if acc_diff > 0 else (" [color=red](%d)[/color]" % acc_diff if acc_diff < 0 else "")
	var eva_suffix = " [color=lime](+%d)[/color]" % eva_diff if eva_diff > 0 else (" [color=red](%d)[/color]" % eva_diff if eva_diff < 0 else "")
	var crit_suffix = " [color=lime](+%d%%)[/color]" % int(crit_diff * 100) if crit_diff > 0 else (" [color=red](%d%%)[/color]" % int(crit_diff * 100) if crit_diff < 0 else "")
	lines.append("%s %d%s | %s %d%s" % [_scene._stat_icon_or_text("attack", Tr.t("Урон")), unit.damage, dmg_suffix, _scene._stat_icon_or_text("armor", Tr.t("Броня")), unit.armor, arm_suffix])
	lines.append("%s %d%%%s | %s %d%%%s" % [_scene._stat_icon_or_text("accuracy", Tr.t("Точность")), unit.accuracy, acc_suffix, _scene._stat_icon_or_text("evasion", Tr.t("Уклонение")), unit.evasion, eva_suffix])
	lines.append("%s %d%%%s | %s %d" % [_scene._stat_icon_or_text("luck", Tr.t("Удача")), int(unit.crit_chance * 100), crit_suffix, _scene._stat_icon_or_text("initiative", Tr.t("Инициатива")), unit.initiative])
	if not unit.is_enemy:
		lines.append("%s %d / 100" % [_scene._stat_icon_or_text("glory", Tr.t("Величие")), unit.current_majesty])
	var passive = DataTables.get_passive_description(unit.special_effect_type)
	if passive != "":
		lines.append("[color=cyan]%s[/color]" % passive)
	if unit.is_stunned:
		lines.append(Tr.t("[color=red]⚡ Оглушён[/color]"))
	if unit.stun_resist_turns > 0 and unit.stun_resist_chance > 0:
		lines.append(Tr.f("[color=lightblue]🛡 Сопротивление оглушению: %d%% (%d ход.)[/color]", [unit.stun_resist_chance, unit.stun_resist_turns]))
	if unit.active_stance:
		lines.append(Tr.f("★ Стойка: %s", unit.active_stance.get_display_name()))
	return "\n".join(lines)

## Формирует текст тултипа для способности (обычный текст, без BBCode)
func get_ability_tooltip(ability: AbilityResource, user: Combatant) -> String:
	return AbilityTooltip.build(ability, user.damage if user != null else -1, user != null and user.is_enemy)
