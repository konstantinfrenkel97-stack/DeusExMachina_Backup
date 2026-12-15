extends RefCounted
class_name CampaignMap

## Карта храма: фон, кликабельные комнаты (маски/многоугольники), подсветка при наведении и обучения, нижняя панель.
##
## Выделено из campaign_screen.gd. Состояние боя/экрана и прочие методы — через `_screen.`
## (типизированная ссылка: парсер Godot проверяет каждое обращение).

var _screen: CampaignScreen

func _init(owner_scene: CampaignScreen) -> void:
	_screen = owner_scene

func _build_campaign_background() -> void:
	_screen._campaign_background_rect = TextureRect.new()
	_screen._campaign_background_rect.texture = load(CampaignScreen.CAMPAIGN_BACKGROUND_PATH) as Texture2D
	_screen._campaign_background_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen._campaign_background_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_screen._campaign_background_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._campaign_background_rect.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_screen.add_child(_screen._campaign_background_rect)
	_layout_campaign_map.call_deferred()

func _build_campaign_room_hit_layer() -> void:
	_screen._campaign_room_hit_layer = Control.new()
	_screen._campaign_room_hit_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._campaign_room_hit_layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_screen._campaign_room_hit_layer.z_index = 20
	_screen.add_child(_screen._campaign_room_hit_layer)

	_screen._campaign_hover_fill = TextureRect.new()
	_screen._campaign_hover_fill.visible = false
	_screen._campaign_hover_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen._campaign_hover_fill.stretch_mode = TextureRect.STRETCH_SCALE
	_screen._campaign_hover_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._campaign_room_hit_layer.add_child(_screen._campaign_hover_fill)

	_screen._campaign_hover_label_panel = PanelContainer.new()
	_screen._campaign_hover_label_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._campaign_hover_label_panel.visible = false
	var hover_label_style := StyleBoxFlat.new()
	hover_label_style.bg_color = CampaignScreen.GOD_DETAIL_BG_COLOR
	hover_label_style.set_corner_radius_all(8)
	hover_label_style.content_margin_left = 16.0
	hover_label_style.content_margin_right = 16.0
	hover_label_style.content_margin_top = 6.0
	hover_label_style.content_margin_bottom = 6.0
	hover_label_style.border_width_left = 1
	hover_label_style.border_width_top = 1
	hover_label_style.border_width_right = 1
	hover_label_style.border_width_bottom = 1
	hover_label_style.border_color = CampaignScreen.GOD_DETAIL_ACCENT_DIM_COLOR
	_screen._campaign_hover_label_panel.add_theme_stylebox_override("panel", hover_label_style)
	_screen._campaign_room_hit_layer.add_child(_screen._campaign_hover_label_panel)

	_screen._campaign_hover_label = Label.new()
	_screen._campaign_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._campaign_hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_screen._campaign_hover_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_screen._campaign_hover_label.theme_type_variation = &"Label24"
	_screen._campaign_hover_label.add_theme_color_override("font_color", CampaignScreen.GOD_DETAIL_ACCENT_COLOR)
	_screen._campaign_hover_label_panel.add_child(_screen._campaign_hover_label)
	_layout_campaign_map.call_deferred()

func _build_campaign_bottom_bar() -> void:
	_screen._campaign_bottom_bar = ColorRect.new()
	_screen._campaign_bottom_bar.color = Color.BLACK
	_screen._campaign_bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._campaign_bottom_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_screen._campaign_bottom_bar.z_index = 30
	_screen.add_child(_screen._campaign_bottom_bar)

	# Круглая золотая кнопка "?" слева, сразу над чёрной областью снизу — позиция
	# считается в _layout_campaign_bottom_bar() (там уже есть top/viewport_size).
	_screen._help_button = HelpButtonFactory.create()
	_screen._help_button.name = "HelpButton"
	# Выше полноэкранного контейнера ростера (root_vb, z 40, ловит мышь по всей площади).
	_screen._help_button.z_index = CampaignScreen.ROSTER_Z_INDEX + 1
	_screen._help_button.pressed.connect(func(): _screen.help.show_topics())
	_screen.add_child(_screen._help_button)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 10)
	_screen._campaign_bottom_bar.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.theme_type_variation = &"HBox28"
	margin.add_child(row)

	_screen._roster._build_currency_bar(row)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_screen._roster._build_artifacts_button(row)

	var pages_box := HBoxContainer.new()
	pages_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pages_box.theme_type_variation = &"HBox8"
	row.add_child(pages_box)

	var pages_title := Label.new()
	pages_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages_title.text = Tr.t("Страницы")
	pages_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pages_title.theme_type_variation = &"Label22"
	pages_box.add_child(pages_title)

	_screen._campaign_pages_label = Label.new()
	_screen._campaign_pages_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen._campaign_pages_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_screen._campaign_pages_label.theme_type_variation = &"Label22"
	pages_box.add_child(_screen._campaign_pages_label)
	_screen._roster._refresh_pages()

func _layout_campaign_map() -> void:
	if _screen._campaign_background_rect == null or not is_instance_valid(_screen._campaign_background_rect):
		return
	var viewport_size: Vector2 = _screen.get_viewport().get_visible_rect().size
	var background_size: Vector2 = _get_campaign_background_display_size()
	var background_height: float = background_size.y
	var bottom_bar_top: float = _get_campaign_bottom_bar_top(viewport_size, background_height)
	_screen._campaign_background_rect.offset_left = 0.0
	_screen._campaign_background_rect.offset_top = 0.0
	_screen._campaign_background_rect.offset_right = 0.0
	_screen._campaign_background_rect.offset_bottom = background_height
	_layout_campaign_bottom_bar(viewport_size, bottom_bar_top)
	if _screen._campaign_room_hit_layer == null or not is_instance_valid(_screen._campaign_room_hit_layer):
		return
	_screen._campaign_room_hit_layer.offset_left = 0.0
	_screen._campaign_room_hit_layer.offset_top = 0.0
	_screen._campaign_room_hit_layer.offset_right = viewport_size.x
	_screen._campaign_room_hit_layer.offset_bottom = background_height
	if _screen._campaign_hover_fill != null and is_instance_valid(_screen._campaign_hover_fill):
		_screen._campaign_hover_fill.position = Vector2.ZERO
		_screen._campaign_hover_fill.size = Vector2(viewport_size.x, background_height)
	if _screen._tutorial_room_highlight != null and is_instance_valid(_screen._tutorial_room_highlight):
		_screen._tutorial_room_highlight.position = Vector2.ZERO
		_screen._tutorial_room_highlight.size = Vector2(viewport_size.x, background_height)
	_update_campaign_hover(_screen.get_viewport().get_mouse_position())

func _get_campaign_bottom_bar_top(viewport_size: Vector2, background_height: float) -> float:
	var natural_top: float = clampf(background_height, 0.0, viewport_size.y)
	if viewport_size.y - natural_top >= CampaignScreen.CAMPAIGN_BOTTOM_BAR_MIN_HEIGHT:
		return natural_top
	return maxf(0.0, viewport_size.y - CampaignScreen.CAMPAIGN_BOTTOM_BAR_MIN_HEIGHT)

func _layout_campaign_bottom_bar(viewport_size: Vector2, top: float) -> void:
	if _screen._campaign_bottom_bar == null or not is_instance_valid(_screen._campaign_bottom_bar):
		return
	_screen._campaign_bottom_bar.offset_left = 0.0
	_screen._campaign_bottom_bar.offset_top = top
	_screen._campaign_bottom_bar.offset_right = viewport_size.x
	_screen._campaign_bottom_bar.offset_bottom = viewport_size.y
	if _screen._help_button != null and is_instance_valid(_screen._help_button):
		_screen._help_button.position = Vector2(16.0, top - HelpButtonFactory.DIAMETER - 10.0)
		_place_help_button_above_roster.call_deferred()

## Ряд портретов богов стоит прямо над чёрной панелью и во всю ширину экрана, поэтому
## «?» на прежнем месте оказывалась под портретами (её не было видно и нельзя было
## нажать). Ставим её над рядом портретов, у левого края; раскладка ряда известна
## только после сортировки контейнеров — поэтому отложенно.
func _place_help_button_above_roster() -> void:
	if _screen._help_button == null or not is_instance_valid(_screen._help_button):
		return
	if _screen._roster_grid == null or not is_instance_valid(_screen._roster_grid):
		return
	var roster_top: float = (_screen._roster_grid.get_parent() as Control).get_global_rect().position.y
	var help_rect: Rect2 = _screen._help_button.get_global_rect()
	if help_rect.end.y > roster_top - 4.0:
		_screen._help_button.position.y = roster_top - HelpButtonFactory.DIAMETER - 8.0

func _campaign_room_input_is_blocked() -> bool:
	# Пока идёт диалог, комнаты за ним не реагируют на клики.
	if DialogueManager.is_active():
		return true
	if _screen._active_tutorial_hints > 0:
		return true
	if _screen._creation_overlay != null and is_instance_valid(_screen._creation_overlay):
		return true
	if _screen._scales_overlay != null and is_instance_valid(_screen._scales_overlay):
		return true
	if _screen._library_overlay != null and is_instance_valid(_screen._library_overlay):
		return true
	if _screen._memory_well_overlay != null and is_instance_valid(_screen._memory_well_overlay):
		return true
	if _screen._god_overlay != null and is_instance_valid(_screen._god_overlay):
		return true
	if _screen._dialog_overlay != null and is_instance_valid(_screen._dialog_overlay):
		return true
	if _screen._menu_popup != null and is_instance_valid(_screen._menu_popup) and _screen._menu_popup.visible:
		return true
	return false

func _campaign_click_hits_real_button() -> bool:
	var hovered := _screen.get_viewport().gui_get_hovered_control()
	while hovered != null:
		if _screen._roster_grid != null and is_instance_valid(_screen._roster_grid) and (_screen._roster_grid == hovered or _screen._roster_grid.is_ancestor_of(hovered)):
			return true
		if _screen._myth_face_slot != null and is_instance_valid(_screen._myth_face_slot) and (_screen._myth_face_slot == hovered or _screen._myth_face_slot.is_ancestor_of(hovered)):
			return true
		if hovered is Button:
			if _screen._campaign_room_hit_layer != null and is_instance_valid(_screen._campaign_room_hit_layer) and _screen._campaign_room_hit_layer.is_ancestor_of(hovered):
				return false
			return true
		hovered = hovered.get_parent() as Control
	return false

func _campaign_section_at_position(position: Vector2) -> String:
	var room: Dictionary = _campaign_room_at_position(position)
	if room.is_empty():
		return ""
	return str(room["section"])

## Комнаты храма: неизменяемые id разделов (от языка не зависят — код сравнивает только
## с ними). Название для игрока — section_label(), переводится в момент показа.
const SECTION_LIBRARY := "library"
const SECTION_MEMORY_WELL := "memory_well"
const SECTION_ALTAR := "altar"
const SECTION_GATES := "gates"
const SECTION_CREATION_GARDEN := "creation_garden"
const SECTION_DECORATION_HALLS := "decoration_halls"
const SECTION_SCALES := "scales"

## id раздела → русское название (ключ перевода).
const SECTION_LABELS := {
	SECTION_LIBRARY: "Бесконечная библиотека",
	SECTION_MEMORY_WELL: "Колодец памяти",
	SECTION_ALTAR: "Алтарь восхваления",
	SECTION_GATES: "Ворота",
	SECTION_CREATION_GARDEN: "Сад творения",
	SECTION_DECORATION_HALLS: "Залы декораций",
	SECTION_SCALES: "Весы переосмысления",
}

## Название комнаты на текущем языке.
static func section_label(section: String) -> String:
	return Tr.t(str(SECTION_LABELS.get(section, section)))

## Комнаты храма в порядке приоритета: section, маска подсветки, рамка для подписи
## (в долях фона). Индекс комнаты = номер в карте попаданий ROOMS_HITMAP_PATH.
const ROOMS := [
	{"section": SECTION_LIBRARY, "mask": "res://Background/Campaign_Hover_library.png", "rect": Rect2(0.008328, 0.079060, 0.137418, 0.758547)},
	{"section": SECTION_MEMORY_WELL, "mask": "res://Background/Campaign_Hover_memory_well.png", "rect": Rect2(0.162403, 0.115385, 0.124331, 0.696581)},
	{"section": SECTION_ALTAR, "mask": "res://Background/Campaign_Hover_altar.png", "rect": Rect2(0.297442, 0.129274, 0.114813, 0.736111)},
	{"section": SECTION_GATES, "mask": "res://Background/Campaign_Hover_gates.png", "rect": Rect2(0.377751, 0.049145, 0.249851, 0.949786)},
	{"section": SECTION_CREATION_GARDEN, "mask": "res://Background/Campaign_Hover_creation_garden.png", "rect": Rect2(0.584771, 0.137821, 0.132064, 0.727564)},
	{"section": SECTION_DECORATION_HALLS, "mask": "res://Background/Campaign_Hover_decoration_halls.png", "rect": Rect2(0.713861, 0.119658, 0.124331, 0.682692)},
	{"section": SECTION_SCALES, "mask": "res://Background/Campaign_Hover_scales.png", "rect": Rect2(0.855443, 0.084402, 0.135634, 0.754274)},
]

## Карта попаданий по комнатам: картинка размером с фон (1681x935), в каждом пикселе —
## номер комнаты × ROOMS_HITMAP_STEP (0 — не комната). Собрана из прежних контуров комнат
## (campaign_room_defs.gd), пересечённых с непрозрачными пикселями масок подсветки, поэтому
## зона клика/наведения совпадает с прежней. Чтобы изменить зону комнаты — перерисовать
## этот PNG (оттенок серого = номер комнаты × 32). Импортируется как Image, без сжатия.
const ROOMS_HITMAP_PATH := "res://Background/Campaign_Rooms_Hitmap.png"
const ROOMS_HITMAP_STEP := 32.0

var _rooms_hitmap: Image = null
var _hover_textures: Dictionary = {}
## Размер фона, для которого уже расставлена подпись наведения (смена размера окна → пересчёт).
var _hover_display_size := Vector2.ZERO

func _get_rooms_hitmap() -> Image:
	if _rooms_hitmap == null:
		_rooms_hitmap = load(ROOMS_HITMAP_PATH) as Image
		if _rooms_hitmap != null and _rooms_hitmap.is_compressed():
			_rooms_hitmap.decompress()
	return _rooms_hitmap

## Номер комнаты (индекс в ROOMS) под точкой экрана или -1. Одно чтение пикселя.
func _campaign_room_index_at_position(position: Vector2) -> int:
	var bg_size: Vector2 = _get_campaign_background_display_size()
	if position.x < 0.0 or position.y < 0.0 or position.x > bg_size.x or position.y > bg_size.y:
		return -1
	var hitmap := _get_rooms_hitmap()
	if hitmap == null or bg_size.x <= 0.0 or bg_size.y <= 0.0:
		return -1
	var map_size := hitmap.get_size()
	var px := clampi(int(position.x / bg_size.x * map_size.x), 0, map_size.x - 1)
	var py := clampi(int(position.y / bg_size.y * map_size.y), 0, map_size.y - 1)
	var index := int(roundf(hitmap.get_pixel(px, py).r * 255.0 / ROOMS_HITMAP_STEP)) - 1
	return index if index >= 0 and index < ROOMS.size() else -1

func _campaign_room_at_position(position: Vector2) -> Dictionary:
	var index := _campaign_room_index_at_position(position)
	if index < 0:
		return {}
	var room: Dictionary = ROOMS[index]
	var bg_size: Vector2 = _get_campaign_background_display_size()
	var r: Rect2 = room["rect"]
	return {"section": str(room["section"]), "rect": Rect2(r.position * bg_size, r.size * bg_size), "mask": str(room["mask"])}

func _hover_texture(mask_path: String) -> Texture2D:
	if not _hover_textures.has(mask_path):
		_hover_textures[mask_path] = load(mask_path) as Texture2D
	return _hover_textures[mask_path]

func _update_campaign_hover(position: Vector2) -> void:
	if _screen._campaign_room_hit_layer == null or not is_instance_valid(_screen._campaign_room_hit_layer):
		return
	if _screen._campaign_hover_fill == null or not is_instance_valid(_screen._campaign_hover_fill):
		return
	if _screen._campaign_hover_label_panel == null or not is_instance_valid(_screen._campaign_hover_label_panel):
		return
	if _campaign_room_input_is_blocked() or _campaign_click_hits_real_button():
		_clear_campaign_hover()
		return
	var room: Dictionary = _campaign_room_at_position(position)
	if room.is_empty():
		_clear_campaign_hover()
		return
	var section: String = str(room["section"])
	var display_size := _get_campaign_background_display_size()
	if section == _screen._campaign_hover_section and display_size == _hover_display_size \
			and _screen._campaign_hover_fill.visible and _screen._campaign_hover_label_panel.visible:
		return
	_hover_display_size = display_size
	_screen._campaign_hover_section = section
	_screen._campaign_hover_fill.visible = true
	_screen._campaign_hover_fill.texture = _hover_texture(str(room.get("mask", "")))
	var room_rect: Rect2 = room.get("rect", Rect2())
	var bg_size: Vector2 = _get_campaign_background_display_size()
	var section_text := section_label(section)
	_screen._campaign_hover_label.text = section_text
	# Ширина плашки — по фактической ширине текста (не по ширине зоны наведения,
	# та бывает у'же длинных названий вроде "Весы переосмысления" — раньше текст
	# из-за этого обрезался). Плашка также не должна вылезать за края экрана.
	var label_font := _screen._campaign_hover_label.get_theme_font("font")
	var label_font_size := _screen._campaign_hover_label.get_theme_font_size("font_size")
	var text_width: float = label_font.get_string_size(section_text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_font_size).x if label_font != null else 200.0
	var panel_width: float = minf(bg_size.x - 16.0, text_width + 32.0)
	var panel_height := 40.0
	_screen._campaign_hover_label_panel.size = Vector2(panel_width, panel_height)
	var panel_x: float = room_rect.position.x + room_rect.size.x * 0.5 - panel_width * 0.5
	panel_x = clampf(panel_x, 4.0, maxf(4.0, bg_size.x - panel_width - 4.0))
	var panel_y: float = maxf(0.0, room_rect.position.y - panel_height - 8.0)
	_screen._campaign_hover_label_panel.position = Vector2(panel_x, panel_y)
	_screen._campaign_hover_label_panel.visible = true

## Комната, единственно доступная сейчас в обучающей последовательности
## ("" = свободный режим, все комнаты доступны). Полностью выводится из уже
## существующего состояния — отдельного флага-стадии не требуется:
## opened_locations пусто И < REQUIRED_GODS_FOR_FIRST_BATTLE богов → только Сад творения;
## opened_locations пусто И богов достаточно → только Ворота (сначала чтобы дойти
## до First_battle, потом чтобы наткнуться на диалог "Миф не может открыть ворота");
## открыта хотя бы одна дверь → обучение полностью пройдено, свободный режим навсегда.
func _tutorial_locked_room_section() -> String:
	if CampaignState.forgetting_tutorial_stage == CampaignState.FORGETTING_TUTORIAL_ACTIVE:
		return SECTION_MEMORY_WELL
	if not CampaignState.opened_locations.is_empty():
		return ""
	if CampaignState.available_gods.size() < CampaignScreen.REQUIRED_GODS_FOR_FIRST_BATTLE:
		return SECTION_CREATION_GARDEN
	return SECTION_GATES

## Как _tutorial_locked_room_section(), но для одной вещи — мигающей подсветки:
## как только показана подсказка "поговорите с богом", ворота перестают мигать
## (следующий шаг игрока — портрет бога в отряде, а не сама комната), хотя клик
## по воротам формально остаётся заблокирован (см. _tutorial_locked_room_section())
## до тех пор, пока дверь не откроет бог.
func _tutorial_highlighted_room_section() -> String:
	var section := _tutorial_locked_room_section()
	if section == SECTION_GATES and CampaignState.ask_a_god_hint_shown:
		return ""
	return section

func _room_mask_path(section: String) -> String:
	for room in ROOMS:
		if str(room.get("section", "")) == section:
			return str(room.get("mask", ""))
	return ""

## Белый мигающий силуэт единственно доступной сейчас комнаты — та же техника
## маски по альфа-каналу, что и обычная подсветка при наведении курсора
## (_update_campaign_hover), но отдельный узел: висит постоянно (не только при
## наведении) и мигает по таймеру вместо реакции на мышь. Вызывается при любом
## изменении, которое может сдвинуть эту стадию (роcтер богов, открытие двери,
## изменение размера окна) — см. вызовы в _ready()/_refresh_roster()/
## _on_dialogue_choice_selected()/_layout_campaign_map().
func _update_tutorial_room_highlight() -> void:
	if _screen._tutorial_room_highlight_tween != null and _screen._tutorial_room_highlight_tween.is_valid():
		_screen._tutorial_room_highlight_tween.kill()
	_screen._tutorial_room_highlight_tween = null
	var section := _tutorial_highlighted_room_section()
	if section == "":
		if _screen._tutorial_room_highlight != null and is_instance_valid(_screen._tutorial_room_highlight):
			_screen._tutorial_room_highlight.visible = false
		return
	if _screen._campaign_room_hit_layer == null or not is_instance_valid(_screen._campaign_room_hit_layer):
		return
	var mask_path := _room_mask_path(section)
	if mask_path == "" or not ResourceLoader.exists(mask_path):
		return
	if _screen._tutorial_room_highlight == null or not is_instance_valid(_screen._tutorial_room_highlight):
		_screen._tutorial_room_highlight = TextureRect.new()
		_screen._tutorial_room_highlight.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_screen._tutorial_room_highlight.stretch_mode = TextureRect.STRETCH_SCALE
		_screen._tutorial_room_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_screen._campaign_room_hit_layer.add_child(_screen._tutorial_room_highlight)
		if _screen._campaign_hover_fill != null and is_instance_valid(_screen._campaign_hover_fill):
			_screen._tutorial_room_highlight.position = _screen._campaign_hover_fill.position
			_screen._tutorial_room_highlight.size = _screen._campaign_hover_fill.size
	_screen._tutorial_room_highlight.texture = load(mask_path) as Texture2D
	_screen._tutorial_room_highlight.visible = true
	_screen._tutorial_room_highlight.modulate = Color(1, 1, 1, 0.15)
	_screen._tutorial_room_highlight_tween = _screen.create_tween()
	_screen._tutorial_room_highlight_tween.set_loops()
	_screen._tutorial_room_highlight_tween.tween_property(_screen._tutorial_room_highlight, "modulate:a", 0.9, 1.0).set_trans(Tween.TRANS_SINE)
	_screen._tutorial_room_highlight_tween.tween_property(_screen._tutorial_room_highlight, "modulate:a", 0.15, 1.0).set_trans(Tween.TRANS_SINE)

func _clear_campaign_hover() -> void:
	_screen._campaign_hover_section = ""
	if _screen._campaign_hover_fill != null and is_instance_valid(_screen._campaign_hover_fill):
		_screen._campaign_hover_fill.visible = false
	if _screen._campaign_hover_label_panel != null and is_instance_valid(_screen._campaign_hover_label_panel):
		_screen._campaign_hover_label_panel.visible = false

func _get_campaign_background_display_size() -> Vector2:
	var viewport_size := _screen.get_viewport().get_visible_rect().size
	if _screen._campaign_background_rect == null or not is_instance_valid(_screen._campaign_background_rect):
		return viewport_size
	var texture := _screen._campaign_background_rect.texture
	if texture == null or texture.get_size().x <= 0.0:
		return viewport_size
	var tex_size := texture.get_size()
	return Vector2(viewport_size.x, viewport_size.x * tex_size.y / tex_size.x)
