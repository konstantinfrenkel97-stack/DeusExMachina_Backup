extends RefCounted
class_name CampaignMemoryWell

## Колодец памяти: снять забвение (забыть боль) / вспомнить прошлое бога.
##
## Выделено из campaign_screen.gd. Состояние боя/экрана и прочие методы — через `_screen.`
## (типизированная ссылка: парсер Godot проверяет каждое обращение).
##
## Раскладка: слева — все боги списком с прокруткой (сверху те, кому хуже: больше забвение,
## меньше здоровья), справа — выбранный бог (здоровье, шкала забвения из 5 делений и штраф
## под ней) и два ритуала карточками: «Забыть боль» и «Вспомнить прошлое», у каждого своя
## кнопка с ценой. Бог выбран всегда (по умолчанию — первый в списке), поэтому пустого
## окна «выберите, что забыть» больше нет.

var _screen: CampaignScreen

func _init(owner_scene: CampaignScreen) -> void:
	_screen = owner_scene

const RITUAL_FORGET_PAIN := 0
const RITUAL_REMEMBER_PAST := 1

const WINDOW_SIZE := Vector2(1100, 660)
const LIST_WIDTH := 400.0
const LIST_ROW_HEIGHT := 66.0
const LIST_FACE_SIZE := 52.0
const DETAIL_FACE_SIZE := 120.0
const RITUAL_ICON_SIZE := 96.0  # картинка со свечением; сам медальон — 2/3 от неё
const FORGETTING_SEGMENTS := 5
const FORGETTING_DANGER_LEVEL := 4.0

const ICON_FORGET_PAIN := "res://UI/Rooms/well_forget_pain.png"
const ICON_REMEMBER_PAST := "res://UI/Rooms/well_remember_past.png"
const THOUGHTS_ICON := "res://Essence/Thoughts.png"

const HP_FILL_COLOR := Color(0.81, 0.24, 0.2, 1.0)
const BAR_BG_COLOR := Color(0.05, 0.05, 0.08, 0.9)
const FORGETTING_COLOR := Color(0.67, 0.51, 0.9, 1.0)
const FORGETTING_DANGER_COLOR := Color(0.9, 0.31, 0.27, 1.0)
const SEGMENT_BORDER_COLOR := Color(0.35, 0.31, 0.43, 1.0)
const PENALTY_COLOR := Color(0.92, 0.4, 0.34, 1.0)
const EFFECT_COLOR := Color(0.47, 0.82, 0.58, 1.0)
const FLAVOR_COLOR := Color(0.70, 0.64, 0.51, 1.0)

func _show_memory_well_window() -> void:
	_close_memory_well_window()
	_screen._memory_well_selected_god_path = ""
	# Обучение забвению: сразу выбран бог, с которого нужно снять забвение.
	if _forgetting_tutorial_active():
		_screen._memory_well_selected_god_path = _screen._story._forgetting_tutorial_target_god()

	_screen._memory_well_overlay = Control.new()
	_screen._memory_well_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen._memory_well_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen._memory_well_overlay.z_index = 1300
	_screen.add_child(_screen._memory_well_overlay)

	var bg := UiStyle.make_backdrop()
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.gui_input.connect(_on_memory_well_background_input)
	_screen._memory_well_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._memory_well_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = WINDOW_SIZE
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

## Боги для списка: сначала те, кому хуже (больше забвение, потом меньше доля здоровья),
## погибшие — в самом конце.
func _sorted_god_paths() -> Array[String]:
	var paths: Array[String] = []
	for p in CampaignState.available_gods:
		paths.append(str(p))
	var info := {}
	for p in paths:
		var res := CampaignState.gods.load_character_resource(p)
		var max_hp := maxi(1, CampaignState.gods.get_god_max_hp(p))
		info[p] = {
			"dead": res != null and res.is_dead,
			"forgetting": res.forgetting_level if res != null else 0.0,
			"hp_frac": float(CampaignState.gods.get_god_current_hp(p)) / float(max_hp),
		}
	paths.sort_custom(func(a: String, b: String) -> bool:
		var ia: Dictionary = info[a]
		var ib: Dictionary = info[b]
		if ia["dead"] != ib["dead"]:
			return not ia["dead"]
		if not is_equal_approx(ia["forgetting"], ib["forgetting"]):
			return ia["forgetting"] > ib["forgetting"]
		return ia["hp_frac"] < ib["hp_frac"])
	return paths

func _refresh_memory_well_window() -> void:
	var body := _screen._memory_well_body
	if body == null or not is_instance_valid(body):
		return
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()

	var gods := _sorted_god_paths()
	if not gods.has(_screen._memory_well_selected_god_path):
		_screen._memory_well_selected_god_path = gods[0] if not gods.is_empty() else ""

	var title := Label.new()
	title.text = Tr.t("Колодец памяти")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"TitleLabel"
	body.add_child(title)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 24)
	body.add_child(columns)
	columns.add_child(_make_god_list(gods))
	columns.add_child(_make_detail())

	body.add_child(_make_back_button())

# --- список богов слева ---

func _make_god_list(gods: Array[String]) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	col.add_theme_constant_override("separation", 6)

	var head := HBoxContainer.new()
	col.add_child(head)
	var head_title := Label.new()
	head_title.text = Tr.t("Боги")
	head_title.theme_type_variation = &"Label20"
	head_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_title)
	var head_hint := Label.new()
	head_hint.text = Tr.t("сначала в опасности")
	head_hint.theme_type_variation = &"Label14"
	head_hint.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	head_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(head_hint)

	var scroll := ScrollContainer.new()
	scroll.name = "MemoryWellGodScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	col.add_child(scroll)

	var list := VBoxContainer.new()
	list.name = "MemoryWellGodList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for path in gods:
		list.add_child(_make_god_row(path))
	return col

## Строка бога: портрет, имя, полоска здоровья и шкала забвения. Клик выбирает бога.
func _make_god_row(path: String) -> Control:
	var is_selected := path == _screen._memory_well_selected_god_path
	var row := PanelContainer.new()
	row.name = "MemoryWellGod"
	row.set_meta("god_path", path)
	row.custom_minimum_size = Vector2(0, LIST_ROW_HEIGHT)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var style := UiStyle.button("hover" if is_selected else "normal", 10.0)
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", style)

	var res := CampaignState.gods.load_character_resource(path)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)
	hb.add_child(_make_face(res, LIST_FACE_SIZE))

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 4)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(mid)
	var name_lbl := Label.new()
	name_lbl.text = _god_name(res)
	name_lbl.theme_type_variation = &"Label18"
	if is_selected:
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	mid.add_child(name_lbl)
	var cur_hp := CampaignState.gods.get_god_current_hp(path)
	var max_hp := CampaignState.gods.get_god_max_hp(path)
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	mid.add_child(hp_row)
	var hp_bar := _make_flat_bar(float(cur_hp), float(maxi(1, max_hp)), HP_FILL_COLOR, Vector2(0, 8))
	hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_row.add_child(hp_bar)
	var hp_lbl := Label.new()
	hp_lbl.text = "%d/%d" % [cur_hp, max_hp]
	hp_lbl.theme_type_variation = &"Label13"
	hp_lbl.custom_minimum_size = Vector2(58, 0)
	hp_row.add_child(hp_lbl)

	var fg := res.forgetting_level if res != null else 0.0
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 4)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(right)
	var fg_head := HBoxContainer.new()
	right.add_child(fg_head)
	var fg_lbl := Label.new()
	fg_lbl.text = Tr.t("забвение")
	fg_lbl.theme_type_variation = &"Label12"
	fg_lbl.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	fg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fg_head.add_child(fg_lbl)
	var fg_val := Label.new()
	fg_val.text = _format_level(fg)
	fg_val.theme_type_variation = &"Label13"
	if fg >= FORGETTING_DANGER_LEVEL:
		fg_val.add_theme_color_override("font_color", FORGETTING_DANGER_COLOR)
	fg_head.add_child(fg_val)
	right.add_child(_make_forgetting_segments(fg, Vector2(104, 8), 3))

	row.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_select_memory_well_god(path)
	)
	_set_children_mouse_ignore(hb)
	return row

# --- выбранный бог справа ---

func _make_detail() -> Control:
	var col := VBoxContainer.new()
	col.name = "MemoryWellDetail"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	var path := _screen._memory_well_selected_god_path
	if path == "":
		var none := Label.new()
		none.text = Tr.t("Бог не выбран")
		none.theme_type_variation = &"Label18"
		col.add_child(none)
		return col
	var res := CampaignState.gods.load_character_resource(path)
	var cur_hp := CampaignState.gods.get_god_current_hp(path)
	var max_hp := CampaignState.gods.get_god_max_hp(path)
	var fg := res.forgetting_level if res != null else 0.0

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	col.add_child(top)
	top.add_child(_make_face(res, DETAIL_FACE_SIZE))
	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 6)
	top.add_child(stats)

	var name_lbl := Label.new()
	name_lbl.name = "MemoryWellGodName"
	name_lbl.text = _god_name(res)
	name_lbl.theme_type_variation = &"TitleLabel"
	stats.add_child(name_lbl)
	stats.add_child(_make_value_row(Tr.t("Здоровье"), "%d / %d" % [cur_hp, max_hp]))
	stats.add_child(_make_flat_bar(float(cur_hp), float(maxi(1, max_hp)), HP_FILL_COLOR, Vector2(0, 12)))
	stats.add_child(_make_value_row(Tr.t("Забвение"), Tr.t("%s из %d") % [_format_level(fg), FORGETTING_SEGMENTS]))
	var segments := _make_forgetting_segments(fg, Vector2(0, 14), 6)
	segments.name = "MemoryWellForgettingBar"
	stats.add_child(segments)
	var penalty := Label.new()
	penalty.name = "MemoryWellPenalty"
	penalty.theme_type_variation = &"Label16"
	var levels := floori(fg)
	if levels > 0:
		penalty.text = Tr.t("Штраф −%d%% ко всем характеристикам") % (levels * 10)
		penalty.add_theme_color_override("font_color", PENALTY_COLOR)
	elif fg > 0.0:
		penalty.text = Tr.t("Штрафа пока нет — он начнётся с 1-го уровня")
		penalty.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	else:
		penalty.text = Tr.t("Бог помнит себя — штрафа нет")
		penalty.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	stats.add_child(penalty)

	var rituals := HBoxContainer.new()
	rituals.name = "MemoryWellRituals"
	rituals.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rituals.add_theme_constant_override("separation", 20)
	col.add_child(rituals)
	rituals.add_child(_make_ritual_card(RITUAL_FORGET_PAIN))
	rituals.add_child(_make_ritual_card(RITUAL_REMEMBER_PAST))
	return col

## Карточка ритуала: медальон, название, строка-образ, что даёт и кнопка с ценой.
func _make_ritual_card(ritual: int) -> Control:
	var forget := ritual == RITUAL_FORGET_PAIN
	var error := _memory_well_forget_pain_error() if forget else _memory_well_remember_past_error()
	var enabled := error == ""

	var card := PanelContainer.new()
	card.name = "MemoryWellForgetPainCard" if forget else "MemoryWellRememberPastCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := UiStyle.panel(enabled, 16.0)
	style.content_margin_top = 12
	style.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", style)
	if not enabled:
		card.self_modulate = Color(0.75, 0.75, 0.8, 1.0)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var icon := TextureRect.new()
	icon.texture = load(ICON_FORGET_PAIN if forget else ICON_REMEMBER_PAST)
	icon.custom_minimum_size = Vector2(RITUAL_ICON_SIZE, RITUAL_ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not enabled:
		icon.modulate = Color(0.55, 0.55, 0.6, 0.6)
	vb.add_child(icon)

	var title := Label.new()
	title.text = Tr.t("Забыть боль") if forget else Tr.t("Вспомнить прошлое")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	if not enabled:
		title.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	vb.add_child(title)

	var flavor := Label.new()
	flavor.text = Tr.t("Воды колодца смывают раны — бог забывает, что ему было больно.") if forget \
		else Tr.t("Из глубины поднимается имя, которое бог начал забывать.")
	flavor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flavor.theme_type_variation = &"Label15"
	flavor.add_theme_color_override("font_color", FLAVOR_COLOR)
	vb.add_child(flavor)

	var effect := Label.new()
	effect.text = Tr.t("Полное восстановление") if forget else Tr.t("−1 уровень забвения")
	effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	effect.theme_type_variation = &"Label18"
	effect.add_theme_color_override("font_color", EFFECT_COLOR if enabled else CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	vb.add_child(effect)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var btn := _screen._scales._make_scales_button(Tr.t("%d мыслей") % CampaignScreen.MEMORY_WELL_COST, Vector2(0, 48))
	btn.name = "MemoryWellForgetPain" if forget else "MemoryWellRememberPast"
	if ResourceLoader.exists(THOUGHTS_ICON):
		btn.icon = load(THOUGHTS_ICON)
		btn.expand_icon = false
		btn.add_theme_constant_override("icon_max_width", 34)
	btn.disabled = not enabled
	btn.tooltip_text = error
	btn.pressed.connect(_memory_well_forget_pain if forget else _memory_well_remember_past)
	vb.add_child(btn)
	if not forget and enabled and _forgetting_tutorial_active():
		_blink_button(btn)

	# Почему нельзя — сразу видно под кнопкой, а не только в подсказке при наведении.
	var reason := Label.new()
	reason.name = "MemoryWellReason"
	reason.text = error
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.theme_type_variation = &"Label14"
	reason.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	reason.custom_minimum_size = Vector2(0, 20)
	vb.add_child(reason)
	return card

# --- мелкие детали ---

func _make_back_button() -> Button:
	var back_btn := _screen._scales._make_scales_button(Tr.t("Назад"), Vector2(120, 40))
	back_btn.name = "MemoryWellBack"
	back_btn.add_theme_font_size_override("font_size", 16)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(_close_memory_well_window)
	return back_btn

func _make_face(res: CharacterResource, side: float) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(side, side)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.15, 1.0)
	style.border_color = CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR
	style.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", style)
	var tex := TextureRect.new()
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if res != null and res.face_sprite != "" and ResourceLoader.exists(res.face_sprite):
		tex.texture = load(res.face_sprite)
	if res != null and res.is_dead:
		tex.modulate = Color(0.45, 0.45, 0.45, 1.0)
	frame.add_child(tex)
	return frame

func _make_value_row(caption: String, value: String) -> Control:
	var row := HBoxContainer.new()
	var cap := Label.new()
	cap.text = caption
	cap.theme_type_variation = &"Label16"
	cap.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cap)
	var val := Label.new()
	val.text = value
	val.theme_type_variation = &"Label16"
	row.add_child(val)
	return row

## Плоская полоска без рамки, теней и скруглений.
func _make_flat_bar(value: float, max_value: float, fill_color: Color, min_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_value
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = min_size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = BAR_BG_COLOR
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

## Шкала забвения: 5 делений, каждое — один уровень; дробная часть заполняет деление частично.
## С 4-го уровня деления краснеют: на 5-м бог растворяется.
func _make_forgetting_segments(level: float, min_size: Vector2, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = min_size
	row.add_theme_constant_override("separation", gap)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var color := FORGETTING_DANGER_COLOR if level >= FORGETTING_DANGER_LEVEL else FORGETTING_COLOR
	for i in FORGETTING_SEGMENTS:
		var seg := _make_flat_bar(clampf(level - float(i), 0.0, 1.0), 1.0, color, Vector2(0, min_size.y))
		seg.step = 0.0
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg := StyleBoxFlat.new()
		bg.bg_color = BAR_BG_COLOR
		bg.border_color = SEGMENT_BORDER_COLOR
		bg.set_border_width_all(1)
		seg.add_theme_stylebox_override("background", bg)
		row.add_child(seg)
	return row

func _set_children_mouse_ignore(node: Node) -> void:
	for c in node.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_children_mouse_ignore(c)

func _god_name(res: CharacterResource) -> String:
	var display_name := Tr.t("Без имени")
	if res != null and res.unit_name != "":
		display_name = res.unit_name
	if res != null and res.is_dead:
		display_name += Tr.t(" ☠")
	return display_name

## 2.5 → «2,5», 2.0 → «2».
func _format_level(level: float) -> String:
	if is_equal_approx(level, roundf(level)):
		return str(int(roundf(level)))
	return ("%.1f" % level).replace(".", ",")

func _forgetting_tutorial_active() -> bool:
	return CampaignState.forgetting_tutorial_stage == CampaignState.FORGETTING_TUTORIAL_ACTIVE

## Мигание кнопки (как «💬» у портретов): твин привязан к самой кнопке и умирает вместе с ней.
func _blink_button(button: Button) -> void:
	var tween := button.create_tween()
	tween.set_loops()
	tween.tween_property(button, "modulate:a", 0.35, 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_property(button, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)

func _select_memory_well_god(path: String) -> void:
	# В обучении бог закреплён: снять забвение нужно именно с него.
	if _forgetting_tutorial_active():
		return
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
