extends Control
## Экран выбора миссии локации: открывается после клика по двери на экране «Ворота».
## Фон — картинка локации из Mission_choice_background.
##
## Области клика (кнопки запуска миссий) НЕ рисуются руками — они определяются
## автоматически по маске "Mission_choice_background_White/<фон>_white.png":
## дизайнер закрашивает белым те места на копии фона, где должна быть кнопка,
## скрипт при загрузке сцены находит белые пятна и ставит поверх них прозрачные
## кнопки нужного размера в нужном месте. Трафареты выстраиваются в порядок вдоль
## пути локации — см. _pick_path_order: по умолчанию от ближайшего к нижнему левому
## углу картинки (там обычно дверь входа) к самому дальнему; для Замка отдельно —
## от самого нижнего трафарета к самому верхнему (у него путь вьётся вверх, а не
## идёт по диагонали от угла). Первый по этому порядку трафарет — приветственная
## миссия локации (CampaignState.LOCATION_TO_WELCOME_MISSION), второй — вторая миссия
## локации (CampaignState.LOCATION_TO_MISSION_2). Остальные трафареты пока не
## привязаны ни к одной миссии — клик по ним ничего не делает.

const DOORS_SCENE := "res://Doors/doors.tscn"
const MISSION_SELECT_SCENE := "res://Missions/mission_select.tscn"
const WHITE_MASK_DIR := "res://Mission_choice_background_White/"

# Путь к CharacterResource бога (MissionResource.get_required_god_path()) → путь к
# короткому одностраничному диалогу "мы туда ещё не можем" — играется, если игрок
# кликает по миссии локации, для которой не пройдена предыдущая миссия этой же
# локации. Бог берётся из required_god самой заблокированной миссии (у всех миссий
# одной локации required_god совпадает — это их "хозяин").
const GOD_PATH_TO_LOCKED_DIALOGUE := {
	"res://Gods/Odin/Odin.tres": "res://Dialogues/Mission_Dialogue/mission_locked_odin.tres",
	"res://Gods/Set/Set.tres": "res://Dialogues/Mission_Dialogue/mission_locked_set.tres",
	"res://Gods/Loki/Loki.tres": "res://Dialogues/Mission_Dialogue/mission_locked_loki.tres",
	"res://Gods/Thor/thor.tres": "res://Dialogues/Mission_Dialogue/mission_locked_thor.tres",
	"res://Gods/Osiris/Osiris.tres": "res://Dialogues/Mission_Dialogue/mission_locked_osiris.tres",
	"res://Gods/Susanoo/Susanoo.tres": "res://Dialogues/Mission_Dialogue/mission_locked_susanoo.tres",
	"res://Gods/Samdi/Samdi.tres": "res://Dialogues/Mission_Dialogue/mission_locked_samdi.tres",
	"res://Gods/Shiva/Shiva.tres": "res://Dialogues/Mission_Dialogue/mission_locked_shiva.tres",
	"res://Gods/Zeus/zeus.tres": "res://Dialogues/Mission_Dialogue/mission_locked_zeus.tres",
	"res://Gods/Hades/Hades.tres": "res://Dialogues/Mission_Dialogue/mission_locked_hades.tres",
	"res://Gods/Poseidon/Poseidon.tres": "res://Dialogues/Mission_Dialogue/mission_locked_poseidon.tres",
	"res://Gods/Danu/Danu.tres": "res://Dialogues/Mission_Dialogue/mission_locked_danu.tres",
	"res://Gods/Morgan/Morgan.tres": "res://Dialogues/Mission_Dialogue/mission_locked_morgan.tres",
	"res://Gods/Koschei/Koschei.tres": "res://Dialogues/Mission_Dialogue/mission_locked_koschei.tres",
	"res://Gods/Chernobog/Chernobog.tres": "res://Dialogues/Mission_Dialogue/mission_locked_chernobog.tres",
}

# id локации (Locations, как в Doors/doors.gd::LOCATIONS_CLOCKWISE) → фон выбора миссии.
const LOCATION_BACKGROUNDS := {
	"helheim": "res://Mission_choice_background/Helheim_mission_choice_background.png",
	"hell": "res://Mission_choice_background/hell_mission_choice_background.png",
	"tunnels": "res://Mission_choice_background/Tunnels_mission_choice_background.png",
	"clouds": "res://Mission_choice_background/clouds_mission_choice_background.png",
	"stars": "res://Mission_choice_background/Stars_mission_choice_background.png",
	"mountains": "res://Mission_choice_background/Peaks_mission_choice_background.png",
	"arena": "res://Mission_choice_background/Arena_mission_choice_background.png",
	"castle": "res://Mission_choice_background/Castle_mission_choice_background.png",
	"desert": "res://Mission_choice_background/Desert_mission_choice_background.png",
	"depths": "res://Mission_choice_background/Deep_mission_choice_background.png",
	"island": "res://Mission_choice_background/islands_mission_choice_background.png",
	"ships": "res://Mission_choice_background/Ships_mission_choice_background.png",
	"jungle": "res://Mission_choice_background/Jungle_mission_choice_background.png",
	"garden": "res://Mission_choice_background/Garden_mission_choice_background.png",
	"swamp": "res://Mission_choice_background/Marsh_mission_choice_background.png",
}

# "Закрашено", если пиксель маски заметно отличается от того же пикселя исходного
# фона (а не "похож на белый по абсолютной яркости") — так стенсиль ловит закраску
# целиком, включая мягкие/полупрозрачные края кисти, и не зависит от того, каким
# именно цветом дизайнер красил. Порог — сумма разниц по r+g+b (каждый канал 0..1).
const DIFF_THRESHOLD := 0.20
# Грубый проход (поиск пятен целиком) — через шаг, ради скорости на всей картинке.
const COARSE_STEP := 4
const MIN_REGION_CELLS := 15
# Точный проход — по каждому пикселю, но только внутри bounding box уже найденного
# пятна (плюс небольшой запас), поэтому остаётся быстрым и при этом кликабельна
# ровно нарисованная фигура, без потери краёв из-за разреженной сетки.
const FINE_PADDING := COARSE_STEP * 2

var _bg_texture_rect: TextureRect = null

# ─── Линейка миссий внизу экрана (Icons/Mission_choice.png) ─────────────────────
# Пять кругов: 4 свитка — миссии локации по порядку, череп — бой с немезидом
# (CampaignState.location_mission_paths). Пройденная миссия — горящая галочка
# поверх своего круга. Галочки берутся из CampaignState.completed_missions, поэтому
# работают и на старых сохранениях — новых данных система не хранит.
const MISSION_STRIP_TEXTURE := preload("res://Icons/Mission_choice.png")
const MISSION_COMPLETE_TEXTURE := preload("res://Icons/Mission_complete.png")
# Центры кругов и их радиус — в пикселях исходной картинки линейки (2172×724).
const STRIP_SLOT_CENTERS := [Vector2(215.5, 356.0), Vector2(651.5, 356.0), Vector2(1085.0, 356.0), Vector2(1517.5, 356.0), Vector2(1951.0, 356.0)]
const STRIP_SLOT_RADIUS := 142.0
# Нижний край нарисованного (ниже — прозрачное поле картинки).
const STRIP_CONTENT_BOTTOM := 652.0
# Ширина линейки на экране (в единицах вьюпорта 1280×720) и отступ снизу.
const STRIP_SCREEN_WIDTH := 640.0
const STRIP_BOTTOM_MARGIN := 10.0
# Галочка размером с круг и чуть приподнята (её «вес» внизу слева рисунка).
const COMPLETE_MARK_SCALE := 1.0
const COMPLETE_MARK_RAISE := 0.18  # доля диаметра круга


func _ready() -> void:
	_build_background()
	_build_mission_strip()
	_build_back_button()
	call_deferred("_build_mission_click_regions")
	_start_location_music()


## "non_battle"-трек локации должен играть с момента, когда игрок вошёл в меню
## выбора миссии — то есть с этого экрана, а не только с экрана подготовки отряда
## (Missions/mission_select.gd), куда попадаешь позже, кликнув по конкретной миссии.
func _start_location_music() -> void:
	var welcome_path: String = str(CampaignState.LOCATION_TO_WELCOME_MISSION.get(MissionState.pending_location, ""))
	if welcome_path == "" or not ResourceLoader.exists(welcome_path):
		return
	var mission := load(welcome_path) as MissionResource
	if mission == null:
		return
	MusicManager.play_mission_non_battle(mission.get_location_id())


func _build_background() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color.BLACK
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var bg := TextureRect.new()
	bg.name = "Background"
	var bg_path: String = str(LOCATION_BACKGROUNDS.get(MissionState.pending_location, ""))
	if bg_path != "" and ResourceLoader.exists(bg_path):
		bg.texture = load(bg_path) as Texture2D
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# Показываем изображение целиком, без обрезки (некоторые фоны почти квадратные,
	# а не 16:9 — при STRETCH_KEEP_ASPECT_COVERED у них обрезался бы верх/низ).
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_bg_texture_rect = bg


func _build_back_button() -> void:
	var back := Button.new()
	back.text = Tr.t("← Назад")
	back.custom_minimum_size = Vector2(170, 56)
	var vp := get_viewport().get_visible_rect().size
	back.position = Vector2(24, vp.y - 80)
	back.theme_type_variation = &"Button20"
	back.z_index = 100
	back.pressed.connect(_go_back)
	add_child(back)


## Строит прозрачные кнопки поверх белых пятен маски (см. комментарий вверху файла).
## Кликабельна именно форма пятна (через BitMap), а не его прямоугольник — иначе
## клик рядом с нарисованной фигурой, но всё ещё внутри её bounding box, тоже
## засчитывался бы.
func _build_mission_click_regions() -> void:
	if _bg_texture_rect == null or _bg_texture_rect.texture == null:
		return
	var mask_path := _white_mask_path_for(MissionState.pending_location)
	if mask_path == "" or not ResourceLoader.exists(mask_path):
		return
	var mask_image := _load_pixel_image(mask_path)
	if mask_image == null:
		return
	var orig_path: String = str(LOCATION_BACKGROUNDS.get(MissionState.pending_location, ""))
	var orig_image := _load_pixel_image(orig_path)
	if orig_image == null:
		return
	if mask_image.get_width() != orig_image.get_width() or mask_image.get_height() != orig_image.get_height():
		push_warning("Маска и исходный фон разного размера — клик-области не построены: " + mask_path)
		return
	var regions := _detect_painted_regions(mask_image, orig_image)
	if regions.is_empty():
		return
	var tex_size: Vector2 = _bg_texture_rect.texture.get_size()
	var control_size: Vector2 = _bg_texture_rect.size
	# Трафареты по порядку пути — те же миссии, что и кружки полосы внизу (М5: клик по
	# картинке ведёт себя так же, как клик по списку, включая «Миссия недоступна»).
	var paths := CampaignState.location_mission_paths(MissionState.pending_location)
	var path_order := _pick_path_order(regions, tex_size.y, MissionState.pending_location)
	for order_i in range(path_order.size()):
		var region: Dictionary = regions[path_order[order_i]]
		var screen_rect := _image_rect_to_screen_rect(region["rect"], tex_size, control_size)
		_add_click_region_button(screen_rect, region["bitmap"], order_i, paths)


## Выстраивает трафареты по порядку вдоль пути миссий локации: от нижнего левого
## угла картинки (там, где обычно дверь входа) к верхнему правому. Индекс 0 —
## приветственная миссия, индекс 1 — вторая миссия локации, и т.д.
## Для Замка отдельно — путь вьётся вверх (а не идёт по диагонали от угла), поэтому
## сортировка идёт по нижнему краю трафарета: от самого нижнего к самому верхнему.
func _pick_path_order(regions: Array, image_height: float, location: String) -> Array[int]:
	var indices: Array[int] = []
	for i in range(regions.size()):
		indices.append(i)
	if location == "castle":
		indices.sort_custom(func(a, b):
			var ra: Rect2 = regions[a]["rect"]
			var rb: Rect2 = regions[b]["rect"]
			return (ra.position.y + ra.size.y) > (rb.position.y + rb.size.y)
		)
		return indices
	indices.sort_custom(func(a, b):
		var ra: Rect2 = regions[a]["rect"]
		var rb: Rect2 = regions[b]["rect"]
		var ca: Vector2 = ra.position + ra.size * 0.5
		var cb: Vector2 = rb.position + rb.size * 0.5
		return ca.distance_to(Vector2(0.0, image_height)) < cb.distance_to(Vector2(0.0, image_height))
	)
	return indices


func _white_mask_path_for(location: String) -> String:
	var bg_path: String = str(LOCATION_BACKGROUNDS.get(location, ""))
	if bg_path == "":
		return ""
	return WHITE_MASK_DIR + bg_path.get_file().get_basename() + "_white.png"


## Загружает картинку как Image с прямым доступом к пикселям (декомпрессирует при необходимости).
func _load_pixel_image(path: String) -> Image:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	return img


func _add_click_region_button(screen_rect: Rect2, mask: BitMap, index: int, paths: Array[String]) -> void:
	var btn := Button.new()
	btn.set_script(load("res://Doors/mask_click_button.gd"))
	btn.set("mask", mask)
	btn.flat = true
	btn.name = "MissionRegion%d" % (index + 1)
	btn.position = screen_rect.position
	btn.size = screen_rect.size
	btn.z_index = 50
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW  # подсветка курсора — CursorHighlight
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_on_mission_slot_pressed.bind(index, paths))
	add_child(btn)


## Клик по миссии с номером index (картинка или кружок полосы — одинаково).
## Миссии ещё нет — «Эта миссия пока недоступна.» и реплика бога-хозяина локации.
func _on_mission_slot_pressed(index: int, paths: Array[String]) -> void:
	var mission_path: String = paths[index] if index < paths.size() else ""
	var prereq_path: String = paths[index - 1] if index > 0 and index - 1 < paths.size() else ""
	if mission_path == "" or not ResourceLoader.exists(mission_path):
		_show_notification(Tr.t("Эта миссия пока недоступна."))
		_play_mission_locked_dialogue("")
		return
	_on_mission_region_pressed(mission_path, prereq_path)


## Клик по области миссии. Три исхода:
## 1. Миссия уже пройдена — всплывающая подсказка, дальше не идём.
## 2. Не пройдена предыдущая миссия локации (prereq_mission_path) — короткий диалог
##    от бога-хозяина локации, миссия не запускается.
## 3. Иначе — обычный переход к подготовке отряда, как раньше.
func _on_mission_region_pressed(mission_path: String, prereq_mission_path: String = "") -> void:
	if mission_path == "" or not ResourceLoader.exists(mission_path):
		push_warning("Не найдена миссия: " + mission_path)
		return
	if CampaignState.is_mission_completed(mission_path):
		_show_notification(Tr.t("Эта миссия уже пройдена."))
		return
	if prereq_mission_path != "" and not CampaignState.is_mission_completed(prereq_mission_path):
		_play_mission_locked_dialogue(mission_path)
		return
	MissionState.requested_mission_path = mission_path
	MissionState.return_scene_path = "res://Doors/mission_choice_screen.tscn"
	get_tree().change_scene_to_file(MISSION_SELECT_SCENE)


## Играет одностраничную реплику бога-хозяина локации ("мы ещё не можем туда пройти"),
## бог берётся из required_god заблокированной миссии.
func _play_mission_locked_dialogue(mission_path: String) -> void:
	# Реплику говорит бог-хозяин ЛОКАЦИИ (CampaignState.GOD_FOLDER_TO_LOCATION), а не
	# required_god миссии: обязательный бог будет только у части миссий, и без него
	# диалог не запускался.
	var god_path := _location_owner_god_path()
	if god_path == "" and mission_path != "" and ResourceLoader.exists(mission_path):
		var mission := load(mission_path) as MissionResource
		if mission != null:
			god_path = mission.get_required_god_path()
	var dialogue_path: String = str(GOD_PATH_TO_LOCKED_DIALOGUE.get(god_path, ""))
	if dialogue_path == "" or not ResourceLoader.exists(dialogue_path):
		return
	DialogueManager.show_dialogue_path(dialogue_path)


func _location_owner_god_path() -> String:
	for folder in CampaignState.GOD_FOLDER_TO_LOCATION:
		if CampaignState.GOD_FOLDER_TO_LOCATION[folder] == MissionState.pending_location:
			for god_path in GOD_PATH_TO_LOCKED_DIALOGUE:
				if str(god_path).contains("/Gods/%s/" % folder):
					return god_path
	return ""


## Короткое всплывающее сообщение по центру экрана (тот же приём, что и в
## Campaign/campaign_screen.gd::_show_notification).
func _show_notification(text: String) -> void:
	var notif := Label.new()
	notif.text = text
	notif.set_anchors_preset(Control.PRESET_FULL_RECT)
	notif.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notif.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notif.theme_type_variation = &"Label28"
	notif.add_theme_color_override("font_color", Color(0.4, 0.9, 0.4))
	notif.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	notif.add_theme_constant_override("shadow_offset_x", 2)
	notif.add_theme_constant_override("shadow_offset_y", 2)
	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_CENTER)
	# Растёт от центра в обе стороны — иначе центр экрана оказывается в левом верхнем углу плашки.
	bg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bg.grow_vertical = Control.GROW_DIRECTION_BOTH
	bg.custom_minimum_size = Vector2(360, 70)
	bg.modulate.a = 0.0
	bg.z_index = 200
	bg.add_child(notif)
	add_child(bg)

	var t := create_tween()
	t.tween_property(bg, "modulate:a", 1.0, 0.2)
	t.tween_interval(1.3)
	t.tween_property(bg, "modulate:a", 0.0, 0.4)
	t.tween_callback(bg.queue_free)


func _build_mission_strip() -> void:
	var vp := get_viewport().get_visible_rect().size
	var tex_size: Vector2 = MISSION_STRIP_TEXTURE.get_size()
	var scale_factor: float = STRIP_SCREEN_WIDTH / tex_size.x
	var origin := Vector2((vp.x - tex_size.x * scale_factor) * 0.5, vp.y - STRIP_BOTTOM_MARGIN - STRIP_CONTENT_BOTTOM * scale_factor)
	var strip := TextureRect.new()
	strip.name = "MissionStrip"
	strip.texture = MISSION_STRIP_TEXTURE
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.stretch_mode = TextureRect.STRETCH_SCALE
	strip.position = origin
	strip.size = tex_size * scale_factor
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.z_index = 60
	add_child(strip)

	var paths := CampaignState.location_mission_paths(MissionState.pending_location)
	var diameter: float = STRIP_SLOT_RADIUS * 2.0 * scale_factor
	for i in range(STRIP_SLOT_CENTERS.size()):
		var center: Vector2 = origin + STRIP_SLOT_CENTERS[i] * scale_factor
		var mission_path: String = paths[i] if i < paths.size() else ""
		var exists := mission_path != "" and ResourceLoader.exists(mission_path)
		if exists and CampaignState.is_mission_completed(mission_path):
			var mark := TextureRect.new()
			mark.name = "MissionComplete%d" % (i + 1)
			mark.texture = MISSION_COMPLETE_TEXTURE
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var mark_size := Vector2.ONE * diameter * COMPLETE_MARK_SCALE
			mark.size = mark_size
			mark.position = center - mark_size * 0.5 - Vector2(0.0, diameter * COMPLETE_MARK_RAISE)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mark.z_index = 61
			add_child(mark)
		var btn := Button.new()
		btn.name = "MissionSlot%d" % (i + 1)
		btn.flat = true
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			btn.add_theme_stylebox_override(state, empty)
		btn.size = Vector2.ONE * diameter
		btn.position = center - btn.size * 0.5
		btn.z_index = 62
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_ARROW  # подсветка курсора — CursorHighlight
		btn.tooltip_text = Tr.t("Бой с немезидом") if i == STRIP_SLOT_CENTERS.size() - 1 else Tr.t("Миссия %d") % (i + 1)
		btn.pressed.connect(_on_mission_slot_pressed.bind(i, paths))
		add_child(btn)


## Переводит прямоугольник в пиксельных координатах ИСХОДНОЙ картинки в координаты
## экрана — с учётом масштаба и отступов от STRETCH_KEEP_ASPECT_CENTERED.
func _image_rect_to_screen_rect(img_rect: Rect2, tex_size: Vector2, control_size: Vector2) -> Rect2:
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return Rect2()
	var scale: float = min(control_size.x / tex_size.x, control_size.y / tex_size.y)
	var displayed_size: Vector2 = tex_size * scale
	var offset: Vector2 = (control_size - displayed_size) * 0.5
	return Rect2(offset + img_rect.position * scale, img_rect.size * scale)


## Находит закрашенные пятна: сначала грубо (по разреженной сетке, на всей картинке —
## только чтобы понять, где вообще есть пятна и какого они примерно размера), затем
## для каждого найденного пятна — точно, по каждому пикселю в его bounding box'е
## (с запасом), чтобы итоговая маска клика повторяла нарисованную фигуру, а не
## обрубала её края разреженной сеткой.
func _detect_painted_regions(mask_image: Image, orig_image: Image) -> Array:
	var w := mask_image.get_width()
	var h := mask_image.get_height()
	var coarse_boxes := _coarse_find_blobs(mask_image, orig_image, w, h)
	var regions: Array = []
	for bbox in coarse_boxes:
		var rx0: int = maxi(bbox.position.x - FINE_PADDING, 0)
		var ry0: int = maxi(bbox.position.y - FINE_PADDING, 0)
		var rx1: int = mini(bbox.position.x + bbox.size.x + FINE_PADDING, w)
		var ry1: int = mini(bbox.position.y + bbox.size.y + FINE_PADDING, h)
		var local_w := rx1 - rx0
		var local_h := ry1 - ry0
		if local_w <= 0 or local_h <= 0:
			continue
		var bitmap := BitMap.new()
		bitmap.create(Vector2i(local_w, local_h))
		var any_bit := false
		for y in range(ry0, ry1):
			for x in range(rx0, rx1):
				if _is_painted_pixel(mask_image, orig_image, x, y):
					bitmap.set_bit(x - rx0, y - ry0, true)
					any_bit = true
		if any_bit:
			regions.append({"rect": Rect2(rx0, ry0, local_w, local_h), "bitmap": bitmap})
	regions.sort_custom(func(a, b): return a["rect"].position.x < b["rect"].position.x)
	return regions


## Грубый проход по разреженной сетке (шаг COARSE_STEP) — только находит примерные
## bounding box'ы пятен через BFS; точная форма строится потом отдельно, см. выше.
func _coarse_find_blobs(mask_image: Image, orig_image: Image, w: int, h: int) -> Array:
	var cols := int(ceil(float(w) / COARSE_STEP))
	var rows := int(ceil(float(h) / COARSE_STEP))
	if cols <= 0 or rows <= 0:
		return []
	var visited: Array = []
	visited.resize(rows)
	for r in range(rows):
		var row: Array = []
		row.resize(cols)
		row.fill(false)
		visited[r] = row

	var is_painted_cell := func(gx: int, gy: int) -> bool:
		var px: int = mini(gx * COARSE_STEP, w - 1)
		var py: int = mini(gy * COARSE_STEP, h - 1)
		return _is_painted_pixel(mask_image, orig_image, px, py)

	var boxes: Array = []
	for gy in range(rows):
		for gx in range(cols):
			if visited[gy][gx]:
				continue
			if not is_painted_cell.call(gx, gy):
				visited[gy][gx] = true
				continue
			var queue: Array = [[gx, gy]]
			visited[gy][gx] = true
			var count := 0
			var min_gx := gx
			var max_gx := gx
			var min_gy := gy
			var max_gy := gy
			while not queue.is_empty():
				var cell: Array = queue.pop_front()
				var cx: int = cell[0]
				var cy: int = cell[1]
				count += 1
				min_gx = mini(min_gx, cx)
				max_gx = maxi(max_gx, cx)
				min_gy = mini(min_gy, cy)
				max_gy = maxi(max_gy, cy)
				for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					var nx: int = cx + d[0]
					var ny: int = cy + d[1]
					if nx >= 0 and nx < cols and ny >= 0 and ny < rows and not visited[ny][nx]:
						if is_painted_cell.call(nx, ny):
							visited[ny][nx] = true
							queue.append([nx, ny])
						else:
							visited[ny][nx] = true
			if count >= MIN_REGION_CELLS:
				var rx0 := min_gx * COARSE_STEP
				var ry0 := min_gy * COARSE_STEP
				var rx1 := mini((max_gx + 1) * COARSE_STEP, w)
				var ry1 := mini((max_gy + 1) * COARSE_STEP, h)
				boxes.append(Rect2i(rx0, ry0, rx1 - rx0, ry1 - ry0))
	return boxes


func _is_painted_pixel(mask_image: Image, orig_image: Image, x: int, y: int) -> bool:
	var mc := mask_image.get_pixel(x, y)
	var oc := orig_image.get_pixel(x, y)
	var diff: float = absf(mc.r - oc.r) + absf(mc.g - oc.g) + absf(mc.b - oc.b)
	return diff > DIFF_THRESHOLD


func _go_back() -> void:
	MissionState.pending_location = ""
	get_tree().change_scene_to_file(DOORS_SCENE)


## Правый клик = назад (тот же жест, что и на экране «Ворота»).
func _input(event: InputEvent) -> void:
	if DialogueManager.is_active():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_go_back()
		get_viewport().set_input_as_handled()
