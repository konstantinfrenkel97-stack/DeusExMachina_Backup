extends Resource
class_name LocationResource

## Локация кампании и поля боя — единственный источник правды о ней: раньше эти данные были размазаны по 11 таблицам в разных скриптах
## (battle_setup.LOCATIONS, Locations.NAMES, двери, фоны, музыка, папки врагов…).
## Файлы — Locations/<id>.tres; получать через Locations.find(id) / Locations.all().

## Постоянный id (helheim, hell…): по нему локацию хранят сохранения и миссии.
@export var id: StringName = &""
@export var location_name: String = "Локация"
## Группа на экране выбора боя: Подземелье, Небо, Цивилизация, Море, Лес, Особое.
@export var category: String = ""
@export_multiline var description: String = ""
## Правила локации — подсказка над иконкой двери в бою.
@export_multiline var rule_text: String = ""
## Кратко об эффекте — строка в журнале при старте боя.
@export var effect_summary: String = ""
## Место двери на экране Ворот (по часовой от верхней); -1 — двери нет.
@export var door_order: int = -1
## Место в списке экрана выбора боя; -1 — не показывается (особые локации).
@export var battle_list_order: int = -1
## Бог-хозяин: его победа открывает дверь, он говорит реплику у закрытой миссии.
@export var host_god_id: StringName = &""
## Миссии локации по порядку (первая — «Добро пожаловать»), id реестра.
@export var mission_ids: Array[StringName] = []

@export_group("Картинки")
@export var background_path: String = ""
## Хельхейм: туманный фон на туманный раунд.
@export var fog_background_path: String = ""
@export var mission_choice_background_path: String = ""
@export var door_path: String = ""
@export var door_open_path: String = ""

@export_group("Враги")
@export var enemy_dir: String = ""
## Немезиды локации (необязательно).
@export var nemesis_dir: String = ""

@export_group("Музыка")
@export var battle_music_path: String = ""
@export var non_battle_music_path: String = ""

## Числовые правила боя на локации (текст правила для игрока — rule_text).
## Особые механики локаций, которые не сводятся к числу, — в Battle/battle_locations.gd.
@export_group("Правила боя")
## Множитель урона от способностей (не действует на периодический урон).
@export var ability_damage_multiplier: float = 1.0
## Множитель критического урона.
@export var crit_multiplier: float = 2.0
## Множитель стоимости заклинаний в очках фантазии.
@export var spell_cost_multiplier: float = 1.0
## Можно применить два заклинания за раунд.
@export var two_spells_per_round: bool = false

func get_display_name() -> String:
	return Tr.t(location_name)

func get_display_description() -> String:
	return Tr.t(description)

## Путь к миссии локации по номеру (0 — «Добро пожаловать»), "" — нет такой.
func mission_path(index: int) -> String:
	if index < 0 or index >= mission_ids.size():
		return ""
	return GameRegistry.path_of(mission_ids[index])

## Путь к богу-хозяину, "" — нет.
func host_god_path() -> String:
	return GameRegistry.path_of(host_god_id) if host_god_id != &"" else ""
