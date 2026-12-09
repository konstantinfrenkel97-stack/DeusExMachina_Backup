extends RefCounted
class_name GodState

## Состояние одного бога кампании (п.6 код-ревью): забвение, гибель, уровень,
## улучшенные способности, эссенции создания, текущее HP, экипировка.
## Раньше это был словарь с семью ключами, который каждый сеттер CampaignState
## пересобирал целиком, передавая восемь позиционных аргументов в прежний set_god_state().
## Теперь CampaignState.gods (CampaignGods) хранит GodState и меняет только нужное поле
## (CampaignState.gods.update_god_state). В сохранение пишется to_dict() — формат прежний.

const MAX_FORGETTING := 5.0
const SLOT_COUNT := 3  # оружие, броня, безделушка

var forgetting_level: float = 0.0
var is_dead: bool = false
var level: int = 1
var upgraded_abilities: Array[String] = []
var creation_essence_paths: Array[String] = []
## -1 — HP ещё не трогали (бог с полным здоровьем).
var current_hp: int = -1
## Пути к ItemResource по слотам [оружие, броня, безделушка]; "" — пусто.
var equipment_paths: Array[String] = ["", "", ""]

## Из словаря сохранения (или чего угодно): недостающие ключи — значения по умолчанию,
## типы и границы приводятся так же, как раньше в CampaignState._normalize_god_state().
static func from_dict(value: Variant) -> GodState:
	var d: Dictionary = value if value is Dictionary else {}
	var s := GodState.new()
	s.forgetting_level = float(d.get("forgetting_level", 0.0))
	s.is_dead = bool(d.get("is_dead", false))
	s.level = int(d.get("level", CampaignGods.MIN_GOD_LEVEL))
	s.upgraded_abilities = _strings(d.get("upgraded_abilities", []))
	s.creation_essence_paths = _unique_strings(d.get("creation_essence_paths", []))
	s.current_hp = int(d.get("current_hp", -1))
	s.equipment_paths = _equipment(d.get("equipment_paths", []))
	s.level = clampi(s.level, CampaignGods.MIN_GOD_LEVEL, CampaignGods.MAX_GOD_LEVEL)
	return s

func to_dict() -> Dictionary:
	return {
		"forgetting_level": forgetting_level,
		"is_dead": is_dead,
		"level": level,
		"upgraded_abilities": upgraded_abilities.duplicate(),
		"creation_essence_paths": creation_essence_paths.duplicate(),
		"current_hp": current_hp,
		"equipment_paths": equipment_paths.duplicate(),
	}

func copy() -> GodState:
	return GodState.from_dict(to_dict())

## Границы, которые соблюдаются при каждой записи в CampaignState.
func normalize() -> void:
	forgetting_level = clampf(forgetting_level, 0.0, MAX_FORGETTING)
	level = clampi(level, CampaignGods.MIN_GOD_LEVEL, CampaignGods.MAX_GOD_LEVEL)
	upgraded_abilities = _strings(upgraded_abilities)
	creation_essence_paths = _unique_strings(creation_essence_paths)
	equipment_paths = _equipment(equipment_paths)

func equipment_path(slot: int) -> String:
	return equipment_paths[slot] if slot >= 0 and slot < equipment_paths.size() else ""

static func _strings(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item in value:
			result.append(str(item))
	return result

static func _unique_strings(value: Variant) -> Array[String]:
	var result: Array[String] = []
	for item in _strings(value):
		var clean := item.strip_edges()
		if clean != "" and not result.has(clean):
			result.append(clean)
	return result

static func _equipment(value: Variant) -> Array[String]:
	var result: Array[String] = ["", "", ""]
	var raw := _strings(value)
	for i in range(mini(SLOT_COUNT, raw.size())):
		result[i] = raw[i].strip_edges()
	return result
