extends Resource
class_name SpellResource
## Неизменяемый id (не зависит от языка и места файла). Выдаётся Tools/ids/assign_ids.py.
## Логика игры ссылается на ресурс только по нему; текст — только для показа.
@export var id: StringName = &""

@export_file("*.png", "*.jpg", "*.jpeg", "*.webp", "*.svg", "*.res", "*.tres") var icon_path: String = ""

## Исходный русский текст — ключ перевода (в .tres хранится только он). Игроку не показывать.
@export var spell_name_ru: String = "Заклинание"
## Название для показа — перевод при каждом чтении (смена языка видна сразу). Хранится
## исходное поле spell_name_ru; присвоение пишет в него.
var spell_name: String:
	get: return Tr.t(spell_name_ru)
	set(value): spell_name_ru = value
## Путь исходного .tres для копий (улучшенное заклинание — duplicate(), у копии resource_path
## пустой). Опознание конкретного заклинания — по id (копия его сохраняет), см. GameIds.
var origin_path: String = ""
## Боевая копия с улучшением Библиотеки (BattleSpells.get_upgraded_spell): уровень улучшения
## и «враг повержен — можно ещё одно заклинание». В исходном ресурсе всегда 0 / false.
var upgrade_level: int = 0
var refund_on_kill: bool = false

func get_source_path() -> String:
	return resource_path if resource_path != "" else origin_path
@export_multiline var description: String = ""
@export_group("Localization")
@export_group("")
@export var fantasy_cost: int = 0
@export var required_location_id: String = ""

@export var target_type: String = "Enemy"  # Возможные значения: Enemy, Ally, Self, All_Enemies, All_Allies, Any, Position
@export var targetable_positions: Array[bool] = [true, true, true, true]

@export var effect_types: Array[String] = []
@export var effect_values: Dictionary = {}
@export var effect_durations: Dictionary = {}

# Прямой урон (без модификатора, фиксированное значение)
@export var flat_damage: int = 0
@export_enum("Physical", "Pure") var damage_type: String = "Pure"

func get_icon_texture() -> Texture2D:
	if icon_path.strip_edges() == "":
		return null
	if not ResourceLoader.exists(icon_path):
		return null
	return load(icon_path) as Texture2D

func get_display_name() -> String:
	return Tr.t(spell_name_ru)

func get_display_description() -> String:
	return Tr.t(description)
