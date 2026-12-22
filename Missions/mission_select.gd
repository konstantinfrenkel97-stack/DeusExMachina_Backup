extends Control

@export var mission_path: String = ""

const DEFAULT_RETURN_SCENE_PATH := "res://main_menu.tscn"
# Размеры — в единицах холста 1280×720 (как у остальных окон игры).
const SLOT_SIZE := Vector2(150, 150)
const SLOT_FACE_SIZE := 76.0
## Полоса над слотами отряда: картинки активных комбинаций богов (GodCombo).
const COMBO_AREA_HEIGHT := 106.0  # +10% по просьбе владельца (было 96)
const COMBO_GAP := 12.0
## Белый световой контур картинки комбинации при наведении: толщина в пикселях экрана.
const COMBO_GLOW_PX := 3.0
const COMBO_GLOW_SHADER := preload("res://Theme/outline_glow.gdshader")
const SLOT_GAP := 14.0
const CARD_SIZE := Vector2(106, 112)
const CARD_FACE_SIZE := 64.0
const GRID_COLUMNS := 7
const GRID_GAP := 8.0
const INSPECTOR_WIDTH := 372.0
const INSPECTOR_FACE_SIZE := 92.0
const ABILITY_ICON_SIZE := 54.0
const START_BUTTON_SIZE := Vector2(0, 62)
const HELP_BUTTON_DIAMETER := 46.0
const HP_COLOR := Color(0.81, 0.24, 0.2, 1.0)
const BAR_BG_COLOR := Color(0.05, 0.05, 0.08, 0.92)
const MUTED_COLOR := UiStyle.MUTED
const GOOD_FIT_COLOR := Color(0.47, 0.82, 0.58, 1.0)
const REASON_COLOR := Color(0.92, 0.4, 0.34, 1.0)
const BACKGROUND_DIM := Color(0.03, 0.04, 0.09, 0.78)
# Богини — для «обязательна» вместо «обязателен».
const FEMALE_GOD_PATHS := ["res://Gods/Danu/Danu.tres", "res://Gods/Morgan/Morgan.tres"]
# Позиция (hero_index, 0-3) → значок позиции в углу слота и на карточках богов.
# Pos1 (hero_index 0) — ближняя линия, Pos4 (hero_index 3) — дальняя.
const SLOT_ROLE_ICON_PATHS := [
	"res://Icons/Formation/shield.png",
	"res://Icons/Formation/sword.png",
	"res://Icons/Formation/staff.png",
	"res://Icons/Formation/bow.png",
]
const SLOT_ROLE_ICON_SIZE := 26.0

@onready var title_label: Label = $Title
@onready var grid: GridContainer = $Scroll/Grid
@onready var back_button: Button = $BackButton

var mission: MissionResource = null
var _selected_scene = null
var _selected_heroes: Array[String] = ["", "", "", ""]
var _slot_buttons: Array[Button] = []
## Полоса картинок активных комбинаций над слотами отряда; пути богов, для которых она построена.
var _combo_row: HBoxContainer = null
var _combo_row_key: String = "-"
var _god_buttons: Array[Button] = []
var _god_button_paths: Array[String] = []
var _selected_slot_index: int = -1
var _selected_god_path: String = ""
var _drag_path: String = ""
var _drag_source_slot: int = -1
var _drag_preview: TextureRect = null
var _prep_panel: PanelContainer = null
var _prep_root: Control = null
var _prep_text: Label = null
var _start_button: Button = null
var _required_label: Label = null
var _required_god_path: String = ""
var _show_mission_list: bool = false
# Мигающая подсветка приоритетных позиций выбранного/перетаскиваемого бога
# (CharacterResource.priority_positions) — см. _begin_drag()/_clear_drag().
var _priority_blink_overlays: Array[Panel] = [null, null, null, null]
var _priority_blink_tweens: Array[Tween] = []
# Маленькие иконки роли (щит/меч/посох/лук) под каждым слотом — см. SLOT_ROLE_ICON_PATHS.
var _slot_role_icons: Array[TextureRect] = [null, null, null, null]
var help: CampaignHelp = null
var _help_button: Button = null
var _required_portrait: TextureRect = null
var _required_banner: PanelContainer = null
var _inspector: PanelContainer = null
var _inspector_path: String = ""
var _hover_god_path: String = ""
var _start_reason: Label = null

func _ready() -> void:
	help = CampaignHelp.new(self)
	back_button.pressed.connect(_on_back_pressed)
	# _prep_panel (MOUSE_FILTER_STOP, почти во весь экран) добавляется в дерево ПОЗЖЕ
	# back_button и без z_index перехватывал бы клики по нему — back_button лежит
	# визуально поверх/внутри панели (см. _layout_prep_panel), но не является её
	# ребёнком, поэтому по умолчанию проигрывает панели порядок хит-теста.
	back_button.z_index = 10
	UiStyle.apply_title(title_label, 38)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.offset_top = 6
	title_label.offset_bottom = 56
	_reset_back_button_position()
	$Scroll.offset_top = 48
	$Scroll.offset_bottom = -20
	var requested_path: String = MissionState.requested_mission_path.strip_edges()
	if requested_path != "":
		mission_path = requested_path
		_load_and_open_mission(mission_path)
		return
	_show_mission_list = true
	title_label.text = Tr.t("Выбор миссии")
	_build_mission_list()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _prep_panel != null:
		_layout_prep_panel()


func _reset_back_button_position() -> void:
	back_button.offset_left = 20
	back_button.offset_top = 8
	back_button.offset_right = 160
	back_button.offset_bottom = 42

func _window_scale() -> float:
	var transform_scale: Vector2 = get_viewport().get_screen_transform().get_scale()
	var scale_value: float = min(transform_scale.x, transform_scale.y)
	if scale_value >= 1.0:
		return scale_value
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var window_size: Vector2 = Vector2(DisplayServer.window_get_size())
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0 or window_size.x <= 0.0 or window_size.y <= 0.0:
		return 1.0
	var scale_x: float = window_size.x / viewport_size.x
	var scale_y: float = window_size.y / viewport_size.y
	scale_value = min(scale_x, scale_y)
	if scale_value < 1.0:
		return 1.0
	return scale_value

func _canvas_value(visible_value: float) -> float:
	return visible_value / _window_scale()

func _canvas_size(visible_size: Vector2) -> Vector2:
	return visible_size / _window_scale()

func _canvas_font_size(visible_size: int) -> int:
	var scaled: int = int(round(float(visible_size) / _window_scale()))
	if scaled < 8:
		return 8
	return scaled
func _build_buttons() -> void:
	for child in grid.get_children():
		child.queue_free()
	if mission == null:
		return
	if mission.scenes.is_empty() or mission.scenes[0] == null:
		title_label.text = Tr.f("%s\nВ миссии нет первой сцены", title_label.text)
		return
	call_deferred("_open_mission_prep", mission.scenes[0])

func _build_mission_list() -> void:
	for child in grid.get_children():
		child.queue_free()
	grid.columns = 2
	var paths: Array[String] = _get_available_mission_paths()
	if paths.is_empty():
		var empty_label := Label.new()
		empty_label.text = Tr.t("Нет доступных миссий")
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.theme_type_variation = &"Label22"
		empty_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(empty_label)
		return
	for path in paths:
		grid.add_child(_make_mission_button(path))

func _get_available_mission_paths() -> Array[String]:
	var result: Array[String] = []
	for path in CampaignState.available_missions:
		var clean_path: String = str(path).strip_edges()
		if clean_path != "" and ResourceLoader.exists(clean_path) and not result.has(clean_path):
			result.append(clean_path)
	if not result.is_empty():
		return result
	_collect_mission_paths_from_dir("res://Missions", result)
	result.sort()
	return result

func _collect_mission_paths_from_dir(dir_path: String, result: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	while true:
		var file_name: String = dir.get_next()
		if file_name == "":
			break
		if file_name.begins_with("."):
			continue
		var path: String = "%s/%s" % [dir_path, file_name]
		if dir.current_is_dir():
			_collect_mission_paths_from_dir(path, result)
		elif file_name.get_extension().to_lower() == "tres":
			var loaded: Resource = load(path)
			if loaded is MissionResource and not result.has(path):
				result.append(path)
	dir.list_dir_end()

func _make_mission_button(path: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(420, 96)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.text = _get_mission_button_text(path)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.theme_type_variation = &"Button20"
	button.pressed.connect(_load_and_open_mission.bind(path))
	return button

func _get_mission_button_text(path: String) -> String:
	var loaded: Resource = load(path)
	if loaded is MissionResource:
		var mission_res := loaded as MissionResource
		var display_name: String = Localization.text_from(mission_res, "mission_name", mission_res.mission_name)
		if display_name.strip_edges() != "":
			return display_name
	return path.get_file().get_basename()

func _load_and_open_mission(path: String) -> void:
	mission_path = path.strip_edges()
	mission = null
	_required_god_path = ""
	if mission_path != "" and ResourceLoader.exists(mission_path):
		var loaded: Resource = load(mission_path)
		if loaded is MissionResource:
			mission = loaded as MissionResource
	if mission == null:
		title_label.text = Tr.f("Миссия не найдена:\n%s", mission_path)
		_build_buttons()
		return
	if CampaignState.is_mission_completed(mission_path):
		# Полноэкранная панель подготовки отряда (mouse_filter = STOP) могла остаться
		# от предыдущей миссии — если её не убрать, она перехватывает вообще все клики
		# и ПКМ, и с экрана невозможно выйти никак.
		if _prep_panel != null and is_instance_valid(_prep_panel):
			_prep_panel.queue_free()
		_prep_panel = null
		_prep_root = null
		_reset_back_button_position()
		for child in grid.get_children():
			child.queue_free()
		title_label.text = Tr.t("Миссия уже пройдена")
		mission = null
		return
	title_label.text = Localization.text_from(mission, "mission_name", mission.mission_name)
	_required_god_path = mission.get_required_god_path()
	MusicManager.play_mission_non_battle(mission.get_location_id())
	_build_buttons()
func _open_mission_prep(scene) -> void:
	_selected_scene = scene
	_selected_heroes = ["", "", "", ""]
	_selected_slot_index = -1
	_selected_god_path = ""
	_hover_god_path = ""
	_clear_drag()
	if _prep_panel != null:
		_prep_panel.queue_free()
	_build_prep_panel(scene)
	_update_prep_ui()

## Экран подготовки отряда.
##
## Раскладка (в единицах холста 1280×720, как остальные окна игры — без деления на масштаб
## окна, поэтому на 1080p текст не мельчает):
##   слева  — «Отряд»: 4 позиции (слева тыл, справа передний край — как на поле боя), под
##            ними строка обязательного бога, ниже «Боги» — все доступные боги сеткой;
##   справа — карточка бога под курсором (роль, где лучше стоять, характеристики,
##            забвение, способности) и большая кнопка «В путь» с причиной, если идти нельзя.
## Фон — сама локация миссии, сильно притушенная.
func _build_prep_panel(_scene) -> void:
	_prep_panel = PanelContainer.new()
	_prep_panel.name = "MissionPrep"
	_prep_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_prep_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_prep_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_prep_panel)
	# Заголовок и «Назад» — соседи панели; поднимаем их над ней, иначе непрозрачный фон
	# локации закроет заголовок, а панель (MOUSE_FILTER_STOP) заберёт клики по «Назад».
	move_child(title_label, -1)
	move_child(back_button, -1)

	_prep_root = Control.new()
	_prep_root.name = "PrepRoot"
	_prep_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_prep_panel.add_child(_prep_root)
	_add_location_background(_prep_root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prep_root.add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(left)

	left.add_child(_make_section_header(Tr.t("Отряд"), ""))
	# Картинки комбинаций — над слотами, по центру их ряда (_refresh_combo_banners).
	var squad_box := VBoxContainer.new()
	squad_box.name = "SquadBox"
	squad_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	squad_box.add_theme_constant_override("separation", 6)
	squad_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(squad_box)
	_combo_row = HBoxContainer.new()
	_combo_row.name = "ComboBanners"
	_combo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_combo_row.custom_minimum_size = Vector2(0, COMBO_AREA_HEIGHT)
	_combo_row.add_theme_constant_override("separation", int(COMBO_GAP))
	_combo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	squad_box.add_child(_combo_row)
	var slots_row := HBoxContainer.new()
	slots_row.name = "SquadSlots"
	slots_row.add_theme_constant_override("separation", int(SLOT_GAP))
	slots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	squad_box.add_child(slots_row)

	# Слева направо на экране = задняя позиция → передняя (та же логика, что и в
	# battle_setup.gd), т.к. на самом поле боя Pos1 — правая (ближняя к врагам)
	# позиция героев, а Pos4 — левая. Массив индексируется hero_index (= позиции
	# боя), а не порядком слева направо, поэтому дальше по коду ничего менять не нужно.
	_slot_buttons.clear()
	_slot_buttons.resize(4)
	_slot_role_icons.resize(4)
	# Старые оверлеи/твины указывали на узлы прошлого _prep_root (уже свободен, если
	# игрок отменил и открыл подготовку заново) — сбрасываем, иначе _ensure_priority_
	# blink_overlay() посчитает их валидными и попытается работать с висячей ссылкой.
	_stop_priority_position_blink()
	_priority_blink_overlays = [null, null, null, null]
	for visual_index in range(4):
		var hero_index := 3 - visual_index
		var slot := _make_slot_button(hero_index)
		slot.gui_input.connect(_on_slot_gui_input.bind(hero_index))
		slot.mouse_entered.connect(_on_slot_hover.bind(hero_index))
		slot.mouse_exited.connect(_on_hover_end)
		slots_row.add_child(slot)
		_slot_buttons[hero_index] = slot

	left.add_child(_make_required_banner())

	left.add_child(_make_section_header(Tr.t("Боги"), Tr.t("перетащите в отряд или кликните по свободной позиции")))
	var scroll := ScrollContainer.new()
	scroll.name = "GodScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	var god_grid := GridContainer.new()
	god_grid.name = "GodGrid"
	god_grid.columns = GRID_COLUMNS
	god_grid.add_theme_constant_override("h_separation", int(GRID_GAP))
	god_grid.add_theme_constant_override("v_separation", int(GRID_GAP))
	scroll.add_child(god_grid)

	_god_buttons.clear()
	_god_button_paths.clear()
	var available := _get_available_god_paths()
	for i in range(available.size()):
		var god_button := _make_god_card(available[i])
		god_button.gui_input.connect(_on_god_gui_input.bind(i))
		god_button.mouse_entered.connect(_on_god_hover.bind(available[i]))
		god_button.mouse_exited.connect(_on_hover_end)
		god_grid.add_child(god_button)
		_god_buttons.append(god_button)
		_god_button_paths.append(available[i])

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(INSPECTOR_WIDTH, 0)
	right.add_theme_constant_override("separation", 10)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(right)

	_inspector = PanelContainer.new()
	_inspector.name = "GodInspector"
	_inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspector.add_theme_stylebox_override("panel", UiStyle.panel(true, 18.0))
	right.add_child(_inspector)

	_start_button = Button.new()
	_start_button.name = "StartButton"
	_start_button.text = Tr.t("В путь")
	_start_button.custom_minimum_size = START_BUTTON_SIZE
	_start_button.focus_mode = Control.FOCUS_NONE
	UiStyle.apply_button(_start_button)
	UiStyle.apply_title(_start_button, 34)
	_start_button.pressed.connect(_start_selected_mission)
	right.add_child(_start_button)

	_start_reason = Label.new()
	_start_reason.name = "StartReason"
	_start_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_start_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_start_reason.theme_type_variation = &"Label16"
	_start_reason.add_theme_color_override("font_color", REASON_COLOR)
	_start_reason.custom_minimum_size = Vector2(0, 24)
	right.add_child(_start_reason)

	# _prep_root пересоздаётся целиком при каждом открытии подготовки (см. _open_mission_prep) —
	# кнопку помощи тоже создаём заново, а не пытаемся переиспользовать старую ссылку.
	_help_button = HelpButtonFactory.create(HELP_BUTTON_DIAMETER)
	_help_button.pressed.connect(func(): help.show_topics())
	_prep_root.add_child(_help_button)
	call_deferred("_layout_prep_panel")

## Раскладка — контейнерами; вручную ставится только кнопка помощи (правый верхний угол).
func _layout_prep_panel() -> void:
	if _prep_panel == null or _prep_root == null or _help_button == null:
		return
	var d: float = _help_button.size.x
	_help_button.position = Vector2(_prep_root.size.x - d - 14.0, 6.0)

func _add_location_background(parent: Control) -> void:
	var loc_id: String = mission.get_location_id() if mission != null else ""
	var tex_path: String = Locations.find(StringName(loc_id)).background_path if Locations.exists(StringName(loc_id)) else ""
	if tex_path != "" and ResourceLoader.exists(tex_path):
		var bg := TextureRect.new()
		bg.name = "LocationBackground"
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.texture = load(tex_path)
		parent.add_child(bg)
	var dim := ColorRect.new()
	dim.name = "BackgroundDim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = BACKGROUND_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(dim)

func _make_section_header(caption: String, hint: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Label.new()
	title.text = caption
	title.theme_type_variation = &"HeadingLabel"
	row.add_child(title)
	if hint != "":
		var hint_lbl := Label.new()
		hint_lbl.text = hint
		hint_lbl.theme_type_variation = &"Label14"
		hint_lbl.add_theme_color_override("font_color", MUTED_COLOR)
		hint_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(hint_lbl)
	return row

## Строка «<бог> обязателен в этой миссии» под позициями отряда (видна, только если
## миссия требует конкретного бога).
func _make_required_banner() -> Control:
	_required_banner = PanelContainer.new()
	_required_banner.name = "RequiredBanner"
	_required_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_required_banner.add_theme_stylebox_override("panel", UiStyle.panel(false, 10.0))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_required_banner.add_child(hb)
	_required_portrait = TextureRect.new()
	_required_portrait.custom_minimum_size = Vector2(32, 32)
	_required_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_required_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_required_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_required_portrait)
	_required_label = Label.new()
	_required_label.theme_type_variation = &"Label18"
	_required_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_required_label.add_theme_color_override("font_color", _ACCENT)
	_required_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_required_label)
	return _required_banner

## Позиция отряда: значок позиции в углу, портрет, имя, «своя позиция», здоровье и
## шкала забвения. Пустая позиция, куда подходит обязательный бог, показывает его тень.
func _make_slot_button(hero_index: int) -> Button:
	var button := Button.new()
	button.name = "Slot%d" % (hero_index + 1)
	button.custom_minimum_size = SLOT_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.clip_contents = true
	button.toggle_mode = true
	button.text = ""
	_apply_square_style(button)

	var role_icon := TextureRect.new()
	role_icon.name = "RoleIcon"
	# expand_mode — до size: иначе размер упрётся в исходный размер картинки.
	role_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	role_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	role_icon.texture = load(SLOT_ROLE_ICON_PATHS[hero_index])
	role_icon.position = Vector2(8, 8)
	role_icon.size = Vector2(SLOT_ROLE_ICON_SIZE, SLOT_ROLE_ICON_SIZE)
	role_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(role_icon)
	_slot_role_icons[hero_index] = role_icon

	var face := TextureRect.new()
	face.name = "Icon"
	face.position = Vector2((SLOT_SIZE.x - SLOT_FACE_SIZE) * 0.5, 6)
	face.size = Vector2(SLOT_FACE_SIZE, SLOT_FACE_SIZE)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(face)

	var name_lbl := _make_label("Name", &"Label18", Vector2(10, 84), Vector2(SLOT_SIZE.x - 20, 24))
	UiStyle.apply_name_font(name_lbl, 18)
	name_lbl.set_meta("max_font", 18)
	button.add_child(name_lbl)
	var fit := _make_label("Fit", &"Label16", Vector2(10, 105), Vector2(SLOT_SIZE.x - 20, 22))
	button.add_child(fit)
	var hp := _make_flat_bar(HP_COLOR, Vector2(10, 130), Vector2(SLOT_SIZE.x - 20, 7))
	hp.name = "HpBar"
	button.add_child(hp)
	var fg := _make_forgetting_bar(Vector2(10, 140), Vector2(SLOT_SIZE.x - 20, 6), 3)
	button.add_child(fg)

	# Пустая позиция: подсказка «Сюда — <обязательный бог>».
	var hint := _make_label("Hint", &"Label16", Vector2(6, 98), Vector2(SLOT_SIZE.x - 12, 24))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	button.add_child(hint)
	var sub := _make_label("SubHint", &"Label14", Vector2(6, 120), Vector2(SLOT_SIZE.x - 12, 22))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", MUTED_COLOR)
	button.add_child(sub)
	return button

## Карточка бога в сетке: портрет, значки любимых позиций, имя, здоровье, забвение;
## пометки «в отряде» и «нужен» (обязательный и ещё не в отряде).
func _make_god_card(path: String) -> Button:
	var button := Button.new()
	button.name = "God_" + path.get_file().get_basename()
	button.custom_minimum_size = CARD_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.clip_contents = true
	button.text = ""
	_apply_square_style(button)

	var face := TextureRect.new()
	face.name = "Icon"
	face.position = Vector2((CARD_SIZE.x - CARD_FACE_SIZE) * 0.5, 6)
	face.size = Vector2(CARD_FACE_SIZE, CARD_FACE_SIZE)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(face)

	var res := CampaignState.gods.character_view(path)
	if res != null and not res.priority_positions.is_empty():
		var chips := HBoxContainer.new()
		chips.name = "Positions"
		chips.add_theme_constant_override("separation", 1)
		chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var positions: Array[int] = res.priority_positions.duplicate()
		positions.sort()
		positions.reverse()
		for pos in positions:
			var idx := int(pos) - 1
			if idx < 0 or idx >= SLOT_ROLE_ICON_PATHS.size():
				continue
			var chip := TextureRect.new()
			chip.texture = load(SLOT_ROLE_ICON_PATHS[idx])
			chip.custom_minimum_size = Vector2(15, 15)
			chip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			chip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chips.add_child(chip)
		var chip_bg := PanelContainer.new()
		chip_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip_bg.add_theme_stylebox_override("panel", _make_box_style(Color(0.04, 0.05, 0.1, 0.85), Color(0, 0, 0, 0), 0, 3, 2))
		chip_bg.add_child(chips)
		chip_bg.position = Vector2(CARD_SIZE.x - 6 - 17 * positions.size() - 4, 4)
		button.add_child(chip_bg)

	var name_lbl := _make_label("Name", &"Label15", Vector2(4, 72), Vector2(CARD_SIZE.x - 8, 20))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.apply_name_font(name_lbl, 16)
	name_lbl.set_meta("max_font", 16)
	button.add_child(name_lbl)
	var hp := _make_flat_bar(HP_COLOR, Vector2(9, 95), Vector2(CARD_SIZE.x - 18, 5))
	hp.name = "HpBar"
	button.add_child(hp)
	button.add_child(_make_forgetting_bar(Vector2(9, 103), Vector2(CARD_SIZE.x - 18, 4), 2))

	var tag := _make_label("Tag", &"Label16", Vector2(4, 4), Vector2(64, 22))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.visible = false
	button.add_child(tag)
	var in_squad := _make_label("InSquad", &"Label14", Vector2(14, 28), Vector2(CARD_SIZE.x - 28, 22))
	in_squad.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	in_squad.text = Tr.t("в отряде")
	in_squad.add_theme_color_override("font_color", _ACCENT)
	var squad_bg := StyleBoxFlat.new()
	squad_bg.bg_color = Color(0.04, 0.05, 0.1, 0.92)
	in_squad.add_theme_stylebox_override("normal", squad_bg)
	in_squad.visible = false
	button.add_child(in_squad)
	return button

func _make_label(node_name: String, variation: StringName, pos: Vector2, label_size: Vector2) -> Label:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.theme_type_variation = variation
	lbl.position = pos
	lbl.size = label_size
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl

## Плоская полоска: тёмная подложка и сплошная заливка, без рамок и скруглений.
func _make_flat_bar(fill_color: Color, pos: Vector2, bar_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.position = pos
	bar.size = bar_size
	bar.custom_minimum_size = bar_size if pos != Vector2.ZERO else Vector2(0, bar_size.y)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = BAR_BG_COLOR
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

## Шкала забвения из 5 делений (как в Колодце памяти).
func _make_forgetting_bar(pos: Vector2, bar_size: Vector2, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Forgetting"
	row.position = pos
	row.size = bar_size
	row.custom_minimum_size = Vector2(0, bar_size.y) if pos == Vector2.ZERO else bar_size
	row.add_theme_constant_override("separation", gap)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in Forgetting.SEGMENTS:
		var seg := _make_flat_bar(Forgetting.COLOR, Vector2.ZERO, Vector2(0, bar_size.y))
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(seg)
	return row

func _set_forgetting_bar(row: Node, level: float) -> void:
	if row == null:
		return
	var color := Forgetting.bar_color(level)
	for i in row.get_child_count():
		var seg := row.get_child(i) as ProgressBar
		seg.value = clampf(level - float(i), 0.0, 1.0)
		(seg.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = color

func _set_hp_bar(bar: ProgressBar, path: String) -> void:
	var max_hp := maxi(1, CampaignState.gods.get_god_max_hp(path))
	bar.value = float(CampaignState.gods.get_god_current_hp(path)) / float(max_hp)

func _make_box_style(bg: Color, border: Color, border_width: int, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding * 0.75
	style.content_margin_bottom = padding * 0.75
	return style

# --- карточка бога справа ---

func _on_god_hover(path: String) -> void:
	_hover_god_path = path
	_refresh_inspector()

func _on_slot_hover(hero_index: int) -> void:
	var path: String = _selected_heroes[hero_index]
	if path != "":
		_hover_god_path = path
		_refresh_inspector()

func _on_hover_end() -> void:
	_hover_god_path = ""
	_refresh_inspector()

## Кого показывать: бог под курсором → выбранный/перетаскиваемый → обязательный →
## первый в отряде → первый в списке.
func _inspected_god_path() -> String:
	for candidate in [_hover_god_path, _drag_path, _selected_god_path]:
		if str(candidate) != "":
			return str(candidate)
	if _required_god_path != "" and _god_button_paths.has(_required_god_path):
		return _required_god_path
	for path in _selected_heroes:
		if path != "":
			return path
	return _god_button_paths[0] if not _god_button_paths.is_empty() else ""

func _refresh_inspector() -> void:
	if _inspector == null or not is_instance_valid(_inspector):
		return
	var path := _inspected_god_path()
	if path == _inspector_path and _inspector.get_child_count() > 0:
		return
	_inspector_path = path
	for child in _inspector.get_children():
		_inspector.remove_child(child)
		child.queue_free()
	var res := CampaignState.gods.character_view(path) if path != "" else null
	if res == null:
		return
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspector.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	vb.add_child(top)
	var face := TextureRect.new()
	face.custom_minimum_size = Vector2(INSPECTOR_FACE_SIZE, INSPECTOR_FACE_SIZE)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.texture = _load_face_texture(path)
	top.add_child(face)
	var head := VBoxContainer.new()
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_theme_constant_override("separation", 2)
	top.add_child(head)
	var name_lbl := Label.new()
	name_lbl.name = "InspectorName"
	name_lbl.text = _get_god_name(path)
	UiStyle.apply_name_font(name_lbl, 28)
	UiStyle.fit_font(name_lbl, 28, 14, INSPECTOR_WIDTH - INSPECTOR_FACE_SIZE - 64.0)
	head.add_child(name_lbl)
	var role := Label.new()
	role.text = Localization.text_from(res, "role_description", res.role_description)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role.theme_type_variation = &"Label14"
	role.add_theme_color_override("font_color", MUTED_COLOR)
	head.add_child(role)

	if not res.priority_positions.is_empty():
		var pos_row := HBoxContainer.new()
		pos_row.add_theme_constant_override("separation", 8)
		vb.add_child(pos_row)
		var cap := Label.new()
		cap.text = Tr.t("Лучше всего встаёт")
		cap.theme_type_variation = &"Label15"
		cap.add_theme_color_override("font_color", MUTED_COLOR)
		pos_row.add_child(cap)
		var positions: Array[int] = res.priority_positions.duplicate()
		positions.sort()
		positions.reverse()
		for pos in positions:
			var idx := int(pos) - 1
			if idx < 0 or idx >= SLOT_ROLE_ICON_PATHS.size():
				continue
			var ic := TextureRect.new()
			ic.texture = load(SLOT_ROLE_ICON_PATHS[idx])
			ic.custom_minimum_size = Vector2(26, 26)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pos_row.add_child(ic)
	vb.add_child(UiStyle.make_divider())

	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 22)
	stats.add_theme_constant_override("v_separation", 4)
	vb.add_child(stats)
	var hp_text := "%d / %d" % [CampaignState.gods.get_god_current_hp(path), CampaignState.gods.get_god_max_hp(path)]
	for entry in [
		["Health", Tr.t("Здоровье"), hp_text],
		["Attack", Tr.t("Урон"), str(res.damage)],
		["Armor", Tr.t("Броня"), str(res.armor)],
		["Initiative", Tr.t("Инициатива"), str(res.initiative)],
		["Evasion", Tr.t("Уклонение"), str(res.evasion)],
		["Luck", Tr.t("Крит"), "%d%%" % int(round(res.crit_chance * 100.0))],
	]:
		stats.add_child(_make_stat_row(entry[0], entry[1], entry[2]))
	vb.add_child(UiStyle.make_divider())

	var fg_row := HBoxContainer.new()
	vb.add_child(fg_row)
	var fg_cap := Label.new()
	fg_cap.text = Tr.t("Забвение")
	fg_cap.theme_type_variation = &"Label15"
	fg_cap.add_theme_color_override("font_color", MUTED_COLOR)
	fg_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fg_row.add_child(fg_cap)
	var fg_val := Label.new()
	fg_val.text = Tr.f("%s из %d", [Forgetting.format_level(res.forgetting_level), Forgetting.SEGMENTS])
	fg_val.theme_type_variation = &"Label15"
	fg_row.add_child(fg_val)
	var fg_bar := _make_forgetting_bar(Vector2.ZERO, Vector2(0, 10), 4)
	vb.add_child(fg_bar)
	_set_forgetting_bar(fg_bar, res.forgetting_level)
	var levels := floori(res.forgetting_level)
	if levels > 0:
		var penalty := Label.new()
		penalty.text = Tr.f("Штраф −%d%% ко всем характеристикам", (levels * 10))
		penalty.theme_type_variation = &"Label15"
		penalty.add_theme_color_override("font_color", REASON_COLOR)
		vb.add_child(penalty)

	var abilities: Array[AbilityResource] = []
	for ability in res.active_abilities:
		if ability != null:
			abilities.append(ability)
	if res.ultimate_ability != null:
		abilities.append(res.ultimate_ability)
	if not abilities.is_empty():
		var ab_cap := Label.new()
		ab_cap.text = Tr.t("Способности")
		ab_cap.theme_type_variation = &"Label15"
		ab_cap.add_theme_color_override("font_color", MUTED_COLOR)
		vb.add_child(ab_cap)
		var ab_row := HBoxContainer.new()
		ab_row.add_theme_constant_override("separation", 6)
		vb.add_child(ab_row)
		for ability in abilities:
			var ic := TextureRect.new()
			ic.custom_minimum_size = Vector2(ABILITY_ICON_SIZE, ABILITY_ICON_SIZE)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if ability.icon_path != "" and ResourceLoader.exists(ability.icon_path):
				ic.texture = load(ability.icon_path)
			ab_row.add_child(ic)

func _make_stat_row(icon_name: String, caption: String, value: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(150, 0)
	row.add_theme_constant_override("separation", 6)
	var ic := TextureRect.new()
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var icon_path := "res://Icons/Stats/%s.png" % icon_name
	if ResourceLoader.exists(icon_path):
		ic.texture = load(icon_path)
	row.add_child(ic)
	var cap := Label.new()
	cap.text = caption
	cap.theme_type_variation = &"Label14"
	cap.add_theme_color_override("font_color", MUTED_COLOR)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cap)
	var val := Label.new()
	val.text = value
	val.theme_type_variation = &"Label16"
	row.add_child(val)
	return row

## 2.5 → «2,5», 2.0 → «2».
## Навy — та же палитра, что в остальном интерфейсе (кампания, подготовка к бою).
## Общий источник — Scripts/campaign_theme.gd (тот же campaign_screen.gd и battle_setup.gd).
const _PANEL_BG := CampaignTheme.PANEL_BG
const _BUTTON_BG := CampaignTheme.BUTTON_BG
const _BUTTON_BG_HOVER := CampaignTheme.BUTTON_BG_HOVER
const _BUTTON_BG_PRESSED := CampaignTheme.BUTTON_BG_PRESSED
const _BUTTON_BG_DISABLED := CampaignTheme.BUTTON_BG_DISABLED
const _ACCENT := CampaignTheme.ACCENT
const _ACCENT_DIM := CampaignTheme.ACCENT_DIM

func _apply_panel_style(panel: PanelContainer) -> void:
	UiStyle.apply_panel(panel, true)
func _apply_square_style(button: Button) -> void:
	UiStyle.apply_icon_button(button)
	if button.toggle_mode:
		# выбранная позиция отряда — подсвеченная рамка, а не «вдавленная»
		button.add_theme_stylebox_override("pressed", UiStyle.button("hover", 4.0))
func _on_slot_gui_input(event: InputEvent, slot_index: int) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		if _selected_god_path != "":
			_place_god_in_slot(_selected_god_path, slot_index, -1)
		else:
			_selected_slot_index = slot_index
			var path: String = _selected_heroes[slot_index]
			if path != "":
				_begin_drag(path, slot_index)
		_update_prep_ui()
	elif _drag_path != "":
		_drop_drag_at_mouse()

func _on_god_gui_input(event: InputEvent, button_index: int) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var god_path: String = _god_button_paths[button_index]
	if god_path == "":
		return
	if event.pressed:
		if _selected_slot_index >= 0:
			_place_god_in_slot(god_path, _selected_slot_index, -1)
		else:
			_selected_god_path = god_path
			_begin_drag(god_path, -1)
		_update_prep_ui()
	elif _drag_path != "":
		_drop_drag_at_mouse()

func _unhandled_input(event: InputEvent) -> void:
	if DialogueManager.is_active():
		return
	if _selected_scene != null and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_cancel_mission_selection()
		get_viewport().set_input_as_handled()
		return
	if _drag_preview != null and event is InputEventMouseMotion:
		_drag_preview.global_position = get_global_mouse_position() - _drag_preview.size * 0.5
	if _drag_path != "" and event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_drop_drag_at_mouse()

func _begin_drag(god_path: String, source_slot: int) -> void:
	_drag_path = god_path
	_drag_source_slot = source_slot
	if _drag_preview != null:
		_drag_preview.queue_free()
	_drag_preview = TextureRect.new()
	_drag_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Того же размера, что портрет, который тащат (позиция отряда или карточка в сетке).
	var preview_side: float = SLOT_FACE_SIZE if source_slot >= 0 else CARD_FACE_SIZE
	_drag_preview.custom_minimum_size = Vector2(preview_side, preview_side)
	_drag_preview.size = Vector2(preview_side, preview_side)
	_drag_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_drag_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_drag_preview.texture = _load_face_texture(god_path)
	_drag_preview.modulate.a = 0.85
	_drag_preview.z_index = 300
	add_child(_drag_preview)
	_drag_preview.global_position = get_global_mouse_position() - _drag_preview.size * 0.5
	_start_priority_position_blink(god_path)

## Портрет следует за курсором каждый кадр. По событиям движения мыши этого не сделать:
## над карточками и позициями движение забирают сами кнопки, и до _unhandled_input оно
## не доходит — портрет стоял на месте.
func _process(_delta: float) -> void:
	if _drag_preview != null and is_instance_valid(_drag_preview):
		_drag_preview.global_position = get_global_mouse_position() - _drag_preview.size * 0.5

func _drop_drag_at_mouse() -> void:
	var slot_index := _slot_at_mouse()
	if slot_index >= 0 and _drag_path != "":
		_place_god_in_slot(_drag_path, slot_index, _drag_source_slot)
	_clear_drag()
	_update_prep_ui()

func _slot_at_mouse() -> int:
	var pos := get_global_mouse_position()
	for i in range(_slot_buttons.size()):
		if _slot_buttons[i].get_global_rect().has_point(pos):
			return i
	return -1

func _clear_drag() -> void:
	_drag_path = ""
	_drag_source_slot = -1
	if _drag_preview != null:
		_drag_preview.queue_free()
		_drag_preview = null
	_stop_priority_position_blink()

## Пока выбран/перетаскивается бог с непустым priority_positions — слоты этих
## позиций (hero_index = position - 1, см. комментарий в _build_slots()) мигают
## белым, подсказывая куда его лучше поставить.
func _start_priority_position_blink(god_path: String) -> void:
	_stop_priority_position_blink()
	var res := CampaignState.gods.load_character_resource(god_path) as CharacterResource
	if res == null:
		return
	for pos in res.priority_positions:
		var hero_index: int = int(pos) - 1
		if hero_index < 0 or hero_index >= _slot_buttons.size():
			continue
		var overlay := _ensure_priority_blink_overlay(hero_index)
		overlay.visible = true
		overlay.modulate.a = 0.0
		var t := create_tween()
		t.set_loops()
		t.tween_property(overlay, "modulate:a", 0.75, 0.5).set_trans(Tween.TRANS_SINE)
		t.tween_property(overlay, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
		_priority_blink_tweens.append(t)

func _stop_priority_position_blink() -> void:
	for t in _priority_blink_tweens:
		if t != null and t.is_valid():
			t.kill()
	_priority_blink_tweens.clear()
	for overlay in _priority_blink_overlays:
		if overlay != null:
			overlay.visible = false
			overlay.modulate.a = 0.0

## Panel (не ColorRect) со скруглёнными углами — те же 6px, что и у самого слота
## (см. _apply_square_style), иначе прямоугольная подсветка торчала бы за пределы
## скруглённой рамки квадрата.
func _ensure_priority_blink_overlay(hero_index: int) -> Panel:
	if _priority_blink_overlays[hero_index] == null:
		var overlay := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1, 1, 1, 1)
		style.corner_radius_top_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_left = 6
		style.corner_radius_bottom_right = 6
		overlay.add_theme_stylebox_override("panel", style)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		overlay.clip_contents = true
		overlay.visible = false
		overlay.z_index = 5
		_slot_buttons[hero_index].add_child(overlay)
		_priority_blink_overlays[hero_index] = overlay
	return _priority_blink_overlays[hero_index]

func _place_god_in_slot(god_path: String, target_slot: int, source_slot: int) -> void:
	if target_slot < 0 or target_slot >= _selected_heroes.size() or god_path == "":
		return
	var current_slot: int = _selected_heroes.find(god_path)
	var target_current: String = _selected_heroes[target_slot]
	if source_slot >= 0 and source_slot < _selected_heroes.size():
		_selected_heroes[source_slot] = target_current
		_selected_heroes[target_slot] = god_path
	elif current_slot >= 0 and current_slot != target_slot:
		_selected_heroes[current_slot] = target_current
		_selected_heroes[target_slot] = god_path
	else:
		_selected_heroes[target_slot] = god_path
	# Сбрасываем выбор слота после размещения — иначе следующий клик по любому
	# богу в ростере тут же перезаписывает только что заполненный слот.
	_selected_slot_index = -1
	_selected_god_path = ""
	_clear_drag()

func _cancel_mission_selection() -> void:
	_selected_scene = null
	_selected_heroes = ["", "", "", ""]
	_selected_slot_index = -1
	_selected_god_path = ""
	_clear_drag()
	if _prep_panel != null:
		_prep_panel.queue_free()
		_prep_panel = null
		_prep_root = null
		_inspector = null
		_inspector_path = ""
		_reset_back_button_position()
	if _show_mission_list:
		title_label.text = Tr.t("Выбор миссии")

func _start_selected_mission() -> void:
	if _selected_scene == null or not _can_start_mission():
		return
	if not MissionState.start_mission(mission, _selected_heroes):
		return
	CombatManager.new_battle_request()
	CombatManager.battle.heroes = _selected_heroes.duplicate()
	get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")

func _can_start_mission() -> bool:
	return _start_block_reason() == ""

func _update_prep_ui() -> void:
	for i in range(_slot_buttons.size()):
		_update_slot_button(i)
	_refresh_combo_banners()
	for i in range(_god_buttons.size()):
		_update_god_card(_god_buttons[i], _god_button_paths[i])
	var need_required := _required_god_path != ""
	if _required_banner != null:
		_required_banner.visible = need_required
	if _required_label != null:
		if need_required:
			var verb := Tr.t("обязательна") if FEMALE_GOD_PATHS.has(_required_god_path) else Tr.t("обязателен")
			_required_label.text = Tr.f("%s %s в этой миссии", [_get_god_name(_required_god_path), verb])
		else:
			_required_label.text = ""
	if _required_portrait != null:
		_required_portrait.texture = _load_face_texture(_required_god_path) if need_required else null
		_required_portrait.visible = need_required
	if _start_button != null:
		var reason := _start_block_reason()
		_start_button.disabled = reason != ""
		if _start_reason != null:
			_start_reason.text = reason
	_refresh_inspector()

## Картинки комбинаций, все боги которых сейчас в отряде (GodComboList.active_for).
## Наведение — название, эффект и боги комбинации. Нет картинки — название в рамке.
func _refresh_combo_banners() -> void:
	if _combo_row == null or not is_instance_valid(_combo_row):
		return
	var combos := GodComboList.active_for(_selected_heroes)
	var key := ",".join(combos.map(func(c): return c.resource_path))
	if key == _combo_row_key:
		return
	_combo_row_key = key
	for child in _combo_row.get_children():
		child.queue_free()
	if combos.is_empty():
		return
	var row_width: float = SLOT_SIZE.x * 4.0 + SLOT_GAP * 3.0
	var max_w: float = (row_width - COMBO_GAP * float(combos.size() - 1)) / float(combos.size())
	for combo in combos:
		_combo_row.add_child(_make_combo_banner(combo, max_w))

func _make_combo_banner(combo: GodCombo, max_w: float) -> Control:
	var tip := _combo_tooltip(combo)
	if combo.icon != null:
		var tex := TextureRect.new()
		tex.name = "Combo_" + combo.resource_path.get_file().get_basename()
		tex.set_meta("combo", combo.resource_path.get_file().get_basename())
		tex.texture = combo.icon
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var aspect: float = float(combo.icon.get_width()) / maxf(1.0, float(combo.icon.get_height()))
		var h: float = minf(COMBO_AREA_HEIGHT, max_w / aspect)
		tex.custom_minimum_size = Vector2(h * aspect, h)
		tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tex.tooltip_text = tip
		tex.mouse_filter = Control.MOUSE_FILTER_STOP
		# Наведение — белый световой контур вокруг рисунка (как подсветка курсора).
		var mat := ShaderMaterial.new()
		mat.shader = COMBO_GLOW_SHADER
		mat.set_shader_parameter("radius", COMBO_GLOW_PX * float(combo.icon.get_width()) / maxf(1.0, h * aspect))
		tex.material = mat
		tex.mouse_entered.connect(func(): mat.set_shader_parameter("glow", 0.85))
		tex.mouse_exited.connect(func(): mat.set_shader_parameter("glow", 0.0))
		return tex
	# Картинки ещё нет — название комбинации в рамке.
	var panel := PanelContainer.new()
	panel.name = "Combo_" + combo.resource_path.get_file().get_basename()
	panel.set_meta("combo", combo.resource_path.get_file().get_basename())
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_panel_style(panel)
	panel.tooltip_text = tip
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# Наведение — белое свечение вокруг рамки.
	var halo := Panel.new()
	halo.name = "Glow"
	halo.set_anchors_preset(Control.PRESET_FULL_RECT)
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.show_behind_parent = true
	var halo_style := StyleBoxFlat.new()
	halo_style.bg_color = Color(1, 1, 1, 0)
	halo_style.shadow_color = Color(1, 1, 1, 0.85)
	halo_style.shadow_size = int(COMBO_GLOW_PX * 2.0)
	halo_style.set_corner_radius_all(8)
	halo.add_theme_stylebox_override("panel", halo_style)
	halo.visible = false
	panel.add_child(halo)
	panel.mouse_entered.connect(func(): halo.visible = true)
	panel.mouse_exited.connect(func(): halo.visible = false)
	var lbl := Label.new()
	lbl.text = "✦ " + Localization.text_from(combo, "title", combo.title) + " ✦"
	lbl.theme_type_variation = &"Label18"
	UiStyle.apply_name_font(lbl, 18)
	lbl.add_theme_color_override("font_color", CampaignTheme.ACCENT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Одна строка: шрифт меньше, пока название не влезет в ширину картинки.
	var font: Font = lbl.get_theme_font("font")
	var fs := 18
	while fs > 12 and font != null and font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w - 60.0:
		fs -= 1
	lbl.add_theme_font_size_override("font_size", fs)
	var m := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		m.add_theme_constant_override(side, 12)
	for side in ["margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 8)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(lbl)
	panel.add_child(m)
	return panel

func _combo_tooltip(combo: GodCombo) -> String:
	return "%s\n%s" % [Tr.f("Комбинация «%s»", Localization.text_from(combo, "title", combo.title)),
		Localization.text_from(combo, "description", combo.description)]

## Почему нельзя начать миссию ("" — можно). Показывается под кнопкой «В путь».
func _start_block_reason() -> String:
	var has_hero := false
	for path in _selected_heroes:
		if str(path).strip_edges() != "":
			has_hero = true
			break
	if not has_hero:
		return Tr.t("Поставьте в отряд хотя бы одного бога")
	if _required_god_path != "" and not _selected_heroes.has(_required_god_path):
		return Tr.f("Сначала поставьте в отряд: %s", _get_god_name(_required_god_path))
	return ""

## Пустую позицию, куда лучше всего встаёт обязательный бог, помечаем его тенью —
## только первую такую (иначе тень двоилась бы по всем подходящим позициям).
func _required_hint_slot() -> int:
	if _required_god_path == "" or _selected_heroes.has(_required_god_path):
		return -1
	var res := CampaignState.gods.load_character_resource(_required_god_path)
	if res != null:
		for pos in res.priority_positions:
			var idx := int(pos) - 1
			if idx >= 0 and idx < _selected_heroes.size() and _selected_heroes[idx] == "":
				return idx
	for idx in range(_selected_heroes.size()):
		if _selected_heroes[idx] == "":
			return idx
	return -1

func _update_slot_button(index: int) -> void:
	var button: Button = _slot_buttons[index]
	button.button_pressed = index == _selected_slot_index
	var path: String = _selected_heroes[index]
	var face := button.get_node("Icon") as TextureRect
	var hint := button.get_node("Hint") as Label
	var sub := button.get_node("SubHint") as Label
	var filled := path != ""
	for node_name in ["Name", "Fit", "HpBar", "Forgetting"]:
		(button.get_node(node_name) as CanvasItem).visible = filled
	if filled:
		hint.text = ""
		sub.text = ""
		face.modulate = Color.WHITE
		_set_character_button(button, path)
		var res := CampaignState.gods.load_character_resource(path)
		var fit := button.get_node("Fit") as Label
		var good := res != null and res.priority_positions.has(index + 1)
		fit.text = Tr.t("своя позиция") if good else Tr.t("не его позиция")
		fit.add_theme_color_override("font_color", GOOD_FIT_COLOR if good else MUTED_COLOR)
		_set_hp_bar(button.get_node("HpBar") as ProgressBar, path)
		_set_forgetting_bar(button.get_node("Forgetting"), res.forgetting_level if res != null else 0.0)
		return
	var name_lbl := button.get_node("Name") as Label
	name_lbl.text = ""
	if index == _required_hint_slot():
		face.texture = _load_face_texture(_required_god_path)
		face.modulate = Color(0.55, 0.55, 0.6, 0.35)
		hint.text = Tr.f("Сюда — %s", _get_god_name(_required_god_path))
		sub.text = Tr.t("или любой бог")
	else:
		face.texture = null
		hint.text = ""
		sub.text = Tr.t("Свободно")

func _update_god_card(button: Button, path: String) -> void:
	var in_squad := _selected_heroes.has(path)
	button.disabled = in_squad
	_set_character_button(button, path)
	var face := button.get_node("Icon") as TextureRect
	face.modulate = Color(0.35, 0.35, 0.42, 1.0) if in_squad else Color.WHITE
	(button.get_node("Name") as Label).add_theme_color_override("font_color", MUTED_COLOR if in_squad else Color(1.0, 0.9, 0.62))
	(button.get_node("InSquad") as Label).visible = in_squad
	_set_hp_bar(button.get_node("HpBar") as ProgressBar, path)
	var res := CampaignState.gods.character_view(path)
	var fg := res.forgetting_level if res != null else 0.0
	_set_forgetting_bar(button.get_node("Forgetting"), fg)
	var tag := button.get_node("Tag") as Label
	var tag_bg := StyleBoxFlat.new()
	if path == _required_god_path and not in_squad:
		tag.text = Tr.t("нужен")
		tag_bg.bg_color = Color(0.83, 0.72, 0.45, 1.0)
		tag.add_theme_color_override("font_color", Color(0.08, 0.07, 0.12))
		tag.visible = true
	else:
		tag.visible = false
	tag.add_theme_stylebox_override("normal", tag_bg)

func _set_character_button(button: Button, path: String) -> void:
	var icon := button.get_node("Icon") as TextureRect
	var label := button.get_node("Name") as Label
	icon.texture = _load_face_texture(path)
	label.text = _get_god_name(path)
	# Длинное имя — шрифт меньше, пока не влезет.
	UiStyle.fit_font(label, int(label.get_meta("max_font", 18)), 10, label.size.x)

func _clear_character_button(button: Button) -> void:
	var icon := button.get_node("Icon") as TextureRect
	var label := button.get_node("Name") as Label
	icon.texture = null
	label.text = ""

func _get_available_god_paths() -> Array[String]:
	var result: Array[String] = []
	for path in CampaignState.available_gods:
		var god_path := str(path)
		if god_path.strip_edges() == "":
			continue
		if CampaignState.gods.is_god_dead(god_path):
			continue
		if not result.has(god_path):
			result.append(god_path)
	return result

func _get_god_name(path: String) -> String:
	var res := CampaignState.gods.character_view(path)
	if res != null and res.unit_name.strip_edges() != "":
		return res.unit_name
	return path.get_file().get_basename()

func _load_face_texture(path: String) -> Texture2D:
	var res := CampaignState.gods.character_view(path)
	if res != null and res.face_sprite.strip_edges() != "" and ResourceLoader.exists(res.face_sprite):
		return load(res.face_sprite) as Texture2D
	if res != null and res.sprite_path.strip_edges() != "" and ResourceLoader.exists(res.sprite_path):
		return load(res.sprite_path) as Texture2D
	return null

func _on_back_pressed() -> void:
	# Подготовка открыта из встроенного списка миссий — возвращаемся к этому списку.
	if _show_mission_list and _prep_panel != null and is_instance_valid(_prep_panel):
		_cancel_mission_selection()
		return
	var return_path := MissionState.return_scene_path.strip_edges()
	if return_path == "":
		return_path = DEFAULT_RETURN_SCENE_PATH
	MissionState.requested_mission_path = ""
	get_tree().change_scene_to_file(return_path)
