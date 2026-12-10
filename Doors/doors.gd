extends Control
## Сцена выбора локаций (открывается кнопкой «Ворота» из кампании).
## Локации расположены по кругу, начиная с верхней, по часовой стрелке, равноудалённо.
## «Назад» (внизу слева) и правый клик возвращают в кампанию.

const CAMPAIGN_SCENE := "res://Campaign/campaign_screen.tscn"
const MISSION_CHOICE_SCENE := "res://Doors/mission_choice_screen.tscn"

# id локаций (Locations) по кругу по часовой стрелке, начиная с самой верхней.
const LOCATIONS_CLOCKWISE: Array[String] = [
	"clouds", "depths", "island", "desert", "arena",
	"castle", "ships", "tunnels", "helheim", "hell",
	"jungle", "swamp", "garden", "mountains", "stars",
]

# Иконка-дверь (закрытая) для каждой локации.
const LOCATION_DOORS := {
	"stars": "res://Doors/Stars_door.png",
	"clouds": "res://Doors/Clouds_door.png",
	"island": "res://Doors/islands_door.png",
	"ships": "res://Doors/Ships_door.png",
	"depths": "res://Doors/Depth_door.png",
	"helheim": "res://Doors/Helheim_door.png",
	"hell": "res://Doors/Hell_Door (1).png",
	"tunnels": "res://Doors/Tunnels_door.png",
	"swamp": "res://Doors/Marsh_door.png",
	"garden": "res://Doors/Garden_door.png",
	"jungle": "res://Doors/Jungle_door.png",
	"desert": "res://Doors/Desert_door.png",
	"castle": "res://Doors/Castle_door (1).png",
	"arena": "res://Doors/Arena_door (1).png",
	"mountains": "res://Doors/Peaks_door.png",
}

# Иконка-дверь (открытая) для каждой локации — показывается вместо закрытой,
# как только соответствующий бог согласился открыть дверь в своём диалоге
# (CampaignState.is_location_opened). Имена файлов — как есть на диске
# (в паре мест с опечатками в исходных ассетах).
const LOCATION_DOORS_OPEN := {
	"stars": "res://Doors/Starts_door_open.png",
	"clouds": "res://Doors/Clouds_door_open.png",
	"island": "res://Doors/Islands_door_open.png",
	"ships": "res://Doors/Ships_door_open.png",
	"depths": "res://Doors/Depth_door_open.png",
	"helheim": "res://Doors/Helheim_door_open.png",
	"hell": "res://Doors/Hell_door_Open (1).png",
	"tunnels": "res://Doors/tunnels_door_open.png",
	"swamp": "res://Doors/Marsh_door_open.png",
	"garden": "res://Doors/Garden_door_open.png",
	"jungle": "res://Doors/Jungle_door_open.png",
	"desert": "res://Doors/Desert_door_open.png",
	"castle": "res://Doors/Castle_door_open.png",
	"arena": "res://Doors/Arena_door_open.png",
	"mountains": "res://Doors/Peaks_door_open.png",
}


const DOOR_SIZE := Vector2(92, 110)

func _ready() -> void:
	_build_locations()


## Центр двери с индексом i: овал (шире по горизонтали, чтобы 15 дверей не наезжали
## друг на друга), равноудалённо по часовой, 0 = самая верхняя локация.
static func door_center(i: int, vp: Vector2) -> Vector2:
	var center := vp * 0.5
	var rx := vp.x * 0.42
	var ry := vp.y * 0.36
	var theta := TAU / float(LOCATIONS_CLOCKWISE.size()) * float(i)
	return Vector2(center.x + rx * sin(theta), center.y - ry * cos(theta))


## Картинка двери локации с учётом того, открыта ли она.
static func door_texture_path(loc: String) -> String:
	var door_path: String = LOCATION_DOORS.get(loc, "")
	if CampaignState.is_location_opened(loc):
		door_path = LOCATION_DOORS_OPEN.get(loc, door_path)
	return door_path


## Неинтерактивная копия экрана дверей (карта мира World + все 15 дверей на своих
## местах) — фон для диалогов, например Before_doors (см. CampaignStory._on_gates_clicked).
static func build_world_view(vp: Vector2) -> Control:
	var root := Control.new()
	root.name = "WorldWithDoors"
	root.size = vp
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := TextureRect.new()
	bg.texture = load("res://Background/World.png") as Texture2D
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	for i in range(LOCATIONS_CLOCKWISE.size()):
		var path := door_texture_path(LOCATIONS_CLOCKWISE[i])
		if path == "":
			continue
		var door := TextureRect.new()
		door.texture = load(path) as Texture2D
		door.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		door.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		door.size = DOOR_SIZE
		door.position = door_center(i, vp) - DOOR_SIZE * 0.5
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(door)
	return root


func _build_locations() -> void:
	var vp := get_viewport().get_visible_rect().size
	# Задний фон под дверями — карта мира.
	var bg := TextureRect.new()
	bg.name = "WorldBackground"
	bg.texture = load("res://Background/World.png") as Texture2D
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var count := LOCATIONS_CLOCKWISE.size()
	for i in range(count):
		var loc := LOCATIONS_CLOCKWISE[i]
		var pos := door_center(i, vp)
		var btn := Button.new()
		btn.text = "" # только иконка-дверь, без текста
		btn.tooltip_text = Locations.display_name(loc)
		btn.flat = true # без рамки кнопки — видна только дверь
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.custom_minimum_size = DOOR_SIZE
		btn.position = pos - btn.custom_minimum_size * 0.5
		var door_path := door_texture_path(loc)
		if door_path != "":
			btn.icon = load(door_path) as Texture2D
		btn.pressed.connect(_on_location_selected.bind(loc))
		add_child(btn)

	# Кнопка «Назад» в нижнем левом углу.
	var back := Button.new()
	back.text = Tr.t("← Назад")
	back.custom_minimum_size = Vector2(170, 56)
	back.position = Vector2(24, vp.y - 80)
	back.theme_type_variation = &"Button20"
	back.pressed.connect(_go_back)
	add_child(back)


## Возврат в кампанию.
func _go_back() -> void:
	get_tree().change_scene_to_file(CAMPAIGN_SCENE)


## Правый клик = назад.
func _input(event: InputEvent) -> void:
	if DialogueManager.is_active():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_go_back()
		get_viewport().set_input_as_handled()


## Выбор локации. Дверь должна быть открыта (см. CampaignState.is_location_opened),
## иначе — ничего не происходит. Открывает экран выбора миссии локации (фон +
## кнопка «Назад»; кнопка запуска миссии появится там позже).
func _on_location_selected(location: String) -> void:
	if not CampaignState.is_location_opened(location):
		print("Дверь ещё закрыта: ", location)
		return
	MusicManager.stop_campaign()
	MissionState.pending_location = location
	get_tree().change_scene_to_file(MISSION_CHOICE_SCENE)
