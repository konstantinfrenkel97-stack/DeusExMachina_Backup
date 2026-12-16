extends Node

## Код-ревью п.13: всё, что передаётся СЛЕДУЮЩЕМУ бою (состав, построение, локация,
## модификаторы, одноразовые эффекты сцен миссии, постбоевые флаги), — один объект.
## Описание полей — Battle/battle_request.gd.
var battle: BattleRequest = BattleRequest.new()

# ═══ Состояние на всю МИССИЮ (не про один бой) ═══
# Единая очередь иммунитетов локаций, выданных в миссии и ожидающих применения. Теги:
# "desert"/"hell"/"island" — отряд не получает эффект соответствующей локации в СЛЕДУЮЩЕМ
# бою целиком, независимо от того, в какой локации этот бой на самом деле произойдёт (как
# и раньше) —
# расходуются (и очищаются из этого массива) при старте следующего боя, см.
# Battle/battle_start.gd::_apply_pending_mission_modifiers(). "helheim_fog" — пропуск одного
# туманного раунда Хельхейма; в отличие от трёх тегов выше НЕ расходуется при старте боя —
# переживает бои не в Хельхейме и расходуется по одному заряду за туманный раунд (см.
# battle_locations.gd::_location_helheim()); несколько зарядов копятся как несколько записей
# тега в массиве. Источник: Reward.Kind.LOCATION_IMMUNITY (см. Missions/reward.gd).
var pending_location_immunities: Array[String] = []
# Постоянный (до конца МИССИИ, применяется в каждом бою) бонус к восстановлению фантазии
# в начале раунда — напр. MissionOutcome.mission_fantasy_regen_per_turn_bonus. Складывается
# с обычной регенерацией от предметов (см. battle_scene.gd).
var mission_fantasy_regen_per_turn: int = 0
# Баффы на весь отряд героев, до конца миссии (применяются в каждом бою). Array[BuffEntry].
var mission_team_buffs: Array = []
# Баффы на конкретных богов, до конца миссии (применяются в каждом бою, если бог жив).
# Array[Dictionary]: {"resource_path": String, "buffs": Array[BuffEntry]}.
var mission_target_buffs: Array = []

# ════════════════════════════════════════════════════════════
#  СОСТОЯНИЕ МИССИИ (внутри компании)
#  Компания = глобальный ростер богов + fading на .tres.
#  Миссия = конкретное задание: отряд, смертность, позиции.
# ════════════════════════════════════════════════════════════

## True — текущий бой запущен из миссии.
var is_mission_battle: bool = false

## Пути (.tres) богов, погибших в ТЕКУЩЕЙ МИССИИ.
## Недоступны до конца миссии, но остаются в компании (fading в .tres).
var mission_dead_heroes: Array[String] = []

## Отряд миссии (4 бога). Выбирается ОДИН раз перед первым боем.
## В последующих боях можно менять только позиции, но не состав.
var mission_heroes: Array[String] = ["", "", "", ""]
var mission_heroes_set: bool = false

## Сброс состояния миссии (вызывается при старте новой миссии).
## Часть раздела "mission" файла сохранения: отряд миссии и павшие герои.
func to_save_dict() -> Dictionary:
	return {
		"is_mission_battle": is_mission_battle,
		"mission_heroes": mission_heroes.duplicate(),
		"mission_heroes_set": mission_heroes_set,
		"mission_dead_heroes": mission_dead_heroes.duplicate(),
	}

func from_save_dict(src: Dictionary) -> void:
	is_mission_battle = bool(src.get("is_mission_battle", false))
	mission_heroes.assign((src.get("mission_heroes", ["", "", "", ""]) as Array).map(func(x): return str(x)))
	mission_heroes_set = bool(src.get("mission_heroes_set", false))
	mission_dead_heroes.assign((src.get("mission_dead_heroes", []) as Array).map(func(x): return str(x)))

func reset_mission():
	mission_heroes = ["", "", "", ""]
	mission_heroes_set = false
	mission_dead_heroes = []
	battle.clear_mission_effects()
	pending_location_immunities = []
	mission_fantasy_regen_per_turn = 0
	mission_team_buffs = []
	mission_target_buffs = []
	is_mission_battle = false

# Выбранный бэкграунд (путь к текстуре, "" = нет)
var selected_background: String = ""

# Информация о локации для отображения в бою
var selected_location_name: String = ""
var selected_location_description: String = ""
var selected_location_id: String = ""
var selected_location_category: String = ""

# Хельхейм: путь к туманному фоновому изображению (сменяется на 1 раунд)
var selected_fog_background: String = ""

func clear_selection():
	battle.clear()
	pending_location_immunities = []
	mission_fantasy_regen_per_turn = 0
	mission_team_buffs = []
	mission_target_buffs = []
	selected_background = ""
	selected_location_name = ""
	selected_location_description = ""
	selected_location_id = ""
	selected_location_category = ""
	selected_fog_background = ""
	is_mission_battle = false
	
## Возвращает глобальный множитель урона от способностей (не периодического).
func get_damage_multiplier() -> float:
	if selected_location_id == "arena":
		return 1.2
	return 1.0

## Возвращает true если броня должна игнорироваться.
func is_armor_ignored() -> bool:
	return false

## Возвращает множитель критического урона (по умолчанию x2).
func get_crit_multiplier() -> float:
	if selected_location_id == "jungle":
		return 3.0
	return 2.0

## Возвращает множитель стоимости заклинаний по очкам фантазии.
func get_spell_cost_multiplier() -> float:
	if selected_location_id == "castle":
		return 1.5
	return 1.0

## Возвращает true если можно применить 2 заклинания за раунд (Замок).
func can_cast_two_spells() -> bool:
	return selected_location_id == "castle"

## Возвращает true если данная локация — Корабли (уникальное заклинание «Ром»).
func is_ships_location() -> bool:
	return selected_location_id == "ships"

## Переключение полноэкранного режима: F11 или Alt+Enter.
## Работает во всех сценах, так как CombatManager — автозагрузчик.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var toggle: bool = (event.keycode == KEY_F11) or (event.keycode == KEY_ENTER and event.alt_pressed)
		if toggle:
			var w: Window = get_window()
			if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
				w.mode = Window.MODE_WINDOWED
			else:
				w.mode = Window.MODE_FULLSCREEN
			get_viewport().set_input_as_handled()
