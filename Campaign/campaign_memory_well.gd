extends RefCounted
class_name CampaignMemoryWell

## Колодец памяти: снять забвение (забыть боль) / вспомнить прошлое бога.
##
## Выделено из campaign_screen.gd. Состояние боя/экрана и прочие методы — через `_screen.`
## (типизированная ссылка: парсер Godot проверяет каждое обращение).

var _screen: CampaignScreen

func _init(owner_scene: CampaignScreen) -> void:
	_screen = owner_scene

## Колодец памяти. Порядок как в Саду творения: сверху кнопки-вкладки операций
## («Забыть боль» / «Вспомнить прошлое»), под ними — что делает выбранная операция.
## Сначала игрок выбирает, ЧТО забыть, и только потом — бога из ростера и подтверждает.
const MODE_NONE := -1
const MODE_FORGET_PAIN := 0
const MODE_REMEMBER_PAST := 1
const MODE_TITLES := ["Забыть боль", "Вспомнить прошлое"]

var _mode: int = MODE_NONE

func _mode_description(mode: int) -> String:
	match mode:
		MODE_FORGET_PAIN:
			return Tr.t("Бог забывает полученные раны: здоровье полностью восстанавливается.\nСтоимость — %d мыслей.") % CampaignScreen.MEMORY_WELL_COST
		MODE_REMEMBER_PAST:
			return Tr.t("Бог вспоминает, кем был: забвение уменьшается на 1 уровень.\nСтоимость — %d мыслей.") % CampaignScreen.MEMORY_WELL_COST
	return Tr.t("Выберите, что забыть")

func _show_memory_well_window() -> void:
	_close_memory_well_window()
	_screen._memory_well_selected_god_path = ""
	_mode = MODE_NONE
	# Обучение забвению: сразу выбрана операция и бог, с которого нужно снять забвение.
	if _forgetting_tutorial_active():
		_mode = MODE_REMEMBER_PAST
		_screen._memory_well_selected_god_path = _screen._story._forgetting_tutorial_target_god()

	_screen._memory_well_overlay = Control.new()
	_screen._memory_well_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen._memory_well_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen._memory_well_overlay.z_index = 1300
	_screen.add_child(_screen._memory_well_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.75)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.gui_input.connect(_on_memory_well_background_input)
	_screen._memory_well_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._memory_well_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = CampaignScreen.ROOM_PANEL_SIZE
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)

	_screen._memory_well_body = VBoxContainer.new()
	_screen._memory_well_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen._memory_well_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_screen._memory_well_body.theme_type_variation = &"VBox12"
	margin.add_child(_screen._memory_well_body)
	_refresh_memory_well_window()

func _close_memory_well_window() -> void:
	if _screen._memory_well_overlay != null and is_instance_valid(_screen._memory_well_overlay):
		_screen._memory_well_overlay.queue_free()
	_screen._memory_well_overlay = null
	_screen._memory_well_body = null

func _on_memory_well_background_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_close_memory_well_window()
		var viewport := _screen.get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()

func _select_mode(mode: int) -> void:
	if _forgetting_tutorial_active() and mode != MODE_REMEMBER_PAST:
		return
	_mode = mode
	_refresh_memory_well_window()

func _refresh_memory_well_window() -> void:
	var body := _screen._memory_well_body
	if body == null or not is_instance_valid(body):
		return
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()

	var title := Label.new()
	title.text = Tr.t("Колодец памяти")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"Label26"
	body.add_child(title)

	# Кнопки операций сверху — тем же видом, что вкладки «Бог / Артефакт» в Саду творения.
	var tabs: Array = []
	for i in MODE_TITLES.size():
		tabs.append({"text": MODE_TITLES[i], "callback": _select_mode.bind(i)})
	var tab_row: HBoxContainer = _screen._tabs._add_room_tab_bar(body, tabs, _mode)
	tab_row.name = "MemoryWellModeTabs"
	if _forgetting_tutorial_active():
		var forget_tab := tab_row.get_child(MODE_FORGET_PAIN) as Button
		forget_tab.disabled = true
		forget_tab.tooltip_text = Tr.t("Сначала снимите забвение: «Вспомнить прошлое»")

	# Под кнопками — что делает выбранная команда.
	var desc := Label.new()
	desc.name = "MemoryWellModeDescription"
	desc.text = _mode_description(_mode)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.theme_type_variation = &"Label16"
	if _mode == MODE_NONE:
		desc.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	body.add_child(desc)

	if _mode == MODE_NONE:
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(spacer)
		body.add_child(_make_back_button())
		return

	var hint := Label.new()
	hint.text = Tr.t("Выберите бога")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.theme_type_variation = &"Label15"
	hint.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	body.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 240)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for path in CampaignState.available_gods:
		grid.add_child(_make_memory_well_god_card(str(path)))

	var info_label := Label.new()
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.theme_type_variation = &"Label18"
	if _screen._memory_well_selected_god_path == "":
		info_label.text = Tr.t("Бог не выбран")
	else:
		var res := CampaignState.gods.load_character_resource(_screen._memory_well_selected_god_path)
		var cur_hp := CampaignState.gods.get_god_current_hp(_screen._memory_well_selected_god_path)
		var max_hp := CampaignState.gods.get_god_max_hp(_screen._memory_well_selected_god_path)
		var forgetting: float = res.forgetting_level if res != null else 0.0
		info_label.text = Tr.t("%s — Здоровье: %d / %d, Забвение: %.1f / 5.0") % [
			res.unit_name if res != null else "?", cur_hp, max_hp, forgetting
		]
	body.add_child(info_label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.theme_type_variation = &"HBox18"
	body.add_child(actions)
	actions.add_child(_make_back_button())

	var confirm_btn := _screen._scales._make_scales_button(Tr.t("%s\n%d мыслей") % [MODE_TITLES[_mode], CampaignScreen.MEMORY_WELL_COST], Vector2(260.0, 70.0))
	confirm_btn.name = "MemoryWellConfirm"
	var error := _memory_well_forget_pain_error() if _mode == MODE_FORGET_PAIN else _memory_well_remember_past_error()
	confirm_btn.disabled = error != ""
	confirm_btn.tooltip_text = error
	confirm_btn.pressed.connect(_memory_well_forget_pain if _mode == MODE_FORGET_PAIN else _memory_well_remember_past)
	actions.add_child(confirm_btn)
	if _forgetting_tutorial_active():
		_blink_button(confirm_btn)

func _make_back_button() -> Button:
	var back_btn := _screen._scales._make_scales_button(Tr.t("Назад"), Vector2(120, 40))
	back_btn.name = "MemoryWellBack"
	back_btn.add_theme_font_size_override("font_size", 16)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(_close_memory_well_window)
	return back_btn

func _forgetting_tutorial_active() -> bool:
	return CampaignState.forgetting_tutorial_stage == CampaignState.FORGETTING_TUTORIAL_ACTIVE

## Мигание кнопки (как «💬» у портретов): твин привязан к самой кнопке и умирает вместе с ней.
func _blink_button(button: Button) -> void:
	var tween := button.create_tween()
	tween.set_loops()
	tween.tween_property(button, "modulate:a", 0.35, 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_property(button, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)

## Карточка бога в сетке выбора Колодца памяти — клик выбирает бога, рамка
## подсвечивается у выбранной карточки.
func _make_memory_well_god_card(path: String) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(180, 150)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var is_selected := path == _screen._memory_well_selected_god_path
	var style := StyleBoxFlat.new()
	style.bg_color = CampaignScreen.BUTTON_OPAQUE_BG_HOVER_COLOR if is_selected else CampaignScreen.BUTTON_OPAQUE_BG_COLOR
	style.border_color = CampaignScreen.GOD_DETAIL_ACCENT_COLOR if is_selected else CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR
	style.set_border_width_all(2 if is_selected else 1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)

	var vb := VBoxContainer.new()
	vb.theme_type_variation = &"VBox6"
	panel.add_child(vb)

	var res := CampaignState.gods.load_character_resource(path)
	var display_name := Tr.t("Без имени")
	if res != null and res.unit_name != "":
		display_name = res.unit_name
	if res != null and res.is_dead:
		display_name += Tr.t("\n☠ Мёртв")

	var lbl := Label.new()
	lbl.text = display_name
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.theme_type_variation = &"Label16"
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl)

	var hp_lbl := Label.new()
	hp_lbl.text = "HP: %d / %d" % [CampaignState.gods.get_god_current_hp(path), CampaignState.gods.get_god_max_hp(path)]
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_lbl.theme_type_variation = &"Label13"
	vb.add_child(hp_lbl)

	if res != null and res.forgetting_level > 0.0:
		var fade_lbl := Label.new()
		fade_lbl.text = Tr.t("Забвение: %.1f / 5.0") % res.forgetting_level
		fade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fade_lbl.theme_type_variation = &"Label13"
		fade_lbl.add_theme_color_override("font_color", Color(0.9, 0.5, 0.3))
		vb.add_child(fade_lbl)

	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_select_memory_well_god(path)
	)

	return panel

func _select_memory_well_god(path: String) -> void:
	_screen._memory_well_selected_god_path = path
	_refresh_memory_well_window()

func _memory_well_forget_pain_error() -> String:
	# Во время обучения мысли нужны на «Вспомнить прошлое» — иначе игрок застрянет.
	if _forgetting_tutorial_active():
		return Tr.t("Сначала снимите забвение: «Вспомнить прошлое»")
	if _screen._memory_well_selected_god_path == "":
		return Tr.t("Выберите бога")
	if CampaignState.gods.get_god_current_hp(_screen._memory_well_selected_god_path) >= CampaignState.gods.get_god_max_hp(_screen._memory_well_selected_god_path):
		return Tr.t("Здоровье уже полное")
	if CampaignState.currencies.get_currency_amount(CampaignScreen.THOUGHTS_PATH) < CampaignScreen.MEMORY_WELL_COST:
		return Tr.t("Недостаточно мыслей")
	return ""

func _memory_well_remember_past_error() -> String:
	if _screen._memory_well_selected_god_path == "":
		return Tr.t("Выберите бога")
	var res := CampaignState.gods.load_character_resource(_screen._memory_well_selected_god_path)
	if res == null or res.forgetting_level <= 0.0:
		return Tr.t("Нет забвения, снимать нечего")
	if CampaignState.currencies.get_currency_amount(CampaignScreen.THOUGHTS_PATH) < CampaignScreen.MEMORY_WELL_COST:
		return Tr.t("Недостаточно мыслей")
	return ""

## "Забыть боль" — полностью исцеляет выбранного бога за 500 мыслей.
func _memory_well_forget_pain() -> void:
	if _memory_well_forget_pain_error() != "":
		return
	if not CampaignState.currencies.spend_currency_amounts({CampaignScreen.THOUGHTS_PATH: CampaignScreen.MEMORY_WELL_COST}):
		return
	CampaignState.gods.set_god_current_hp(_screen._memory_well_selected_god_path, CampaignState.gods.get_god_max_hp(_screen._memory_well_selected_god_path))
	_screen._roster._refresh_currencies()
	_refresh_memory_well_window()

## "Вспомнить прошлое" — снимает 1 уровень забвения с выбранного бога за 500 мыслей.
func _memory_well_remember_past() -> void:
	if _memory_well_remember_past_error() != "":
		return
	if not CampaignState.currencies.spend_currency_amounts({CampaignScreen.THOUGHTS_PATH: CampaignScreen.MEMORY_WELL_COST}):
		return
	CampaignState.gods.add_god_forgetting(_screen._memory_well_selected_god_path, -1.0)
	_screen._roster._refresh_currencies()
	if _forgetting_tutorial_active():
		_screen._story._finish_forgetting_tutorial()
	_refresh_memory_well_window()
