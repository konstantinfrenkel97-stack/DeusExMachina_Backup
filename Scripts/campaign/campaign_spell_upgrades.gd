extends RefCounted
class_name CampaignSpellUpgrades

## Бесконечная библиотека и улучшение заклинаний (код-ревью п.6). Выделено из
## CampaignState; доступ — CampaignState.spells. Сохраняемые данные
## (library_max_fantasy_bonus, spell_upgrade_levels) остаются полями CampaignState.

var _c: Campaign  # CampaignState (автозагрузка)

func _init(campaign: Campaign) -> void:
	_c = campaign

const LIBRARY_READ_COST := 1000

const LIBRARY_READ_FANTASY_BONUS := 5

const SPELL_UPGRADE_LEVEL_1_COST := 700

const SPELL_UPGRADE_LEVEL_2_COST := 1500

const MAX_SPELL_UPGRADE_LEVEL := 2

const SPELL_UPGRADE_ESSENCE_PATHS := [
	"res://Essence/essence_strength.tres",
	"res://Essence/essence_nature.tres",
	"res://Essence/essence_power.tres",
	"res://Essence/essence_chaos.tres",
	"res://Essence/essence_death.tres",
]

## Покупает том книг: -1000 мыслей, +5 к максимальной фантазии до конца игры.
func read_library_books() -> bool:
	if not _c.currencies.spend_currency_amounts({CampaignState.THOUGHTS_PATH: LIBRARY_READ_COST}):
		return false
	_c.library_max_fantasy_bonus += LIBRARY_READ_FANTASY_BONUS
	return true

func get_spell_upgrade_level(spell_path: String) -> int:
	return int(_c.spell_upgrade_levels.get(spell_path, 0))

func can_upgrade_spell(spell_path: String) -> bool:
	return get_spell_upgrade_level(spell_path) < MAX_SPELL_UPGRADE_LEVEL

## Первая эссенция (любого типа), которой у игрока есть хотя бы 1 штука. "" если нет ни одной.
func _pick_available_essence_path() -> String:
	for path in SPELL_UPGRADE_ESSENCE_PATHS:
		if _c.currencies.get_currency_amount(path) >= 1:
			return path
	return ""

## Стоимость СЛЕДУЮЩЕГО уровня улучшения: {"thoughts": int, "essence_path": String}.
## essence_path == "" — эссенция не нужна (1-й уровень) или её вообще нет в наличии (2-й).
func get_spell_upgrade_next_cost(spell_path: String) -> Dictionary:
	var next_level := get_spell_upgrade_level(spell_path) + 1
	if next_level == 1:
		return {"thoughts": SPELL_UPGRADE_LEVEL_1_COST, "essence_path": ""}
	return {"thoughts": SPELL_UPGRADE_LEVEL_2_COST, "essence_path": _pick_available_essence_path()}

## Улучшает заклинание на 1 уровень. Возвращает false, если уже на максимуме или не
## хватает ресурсов (мыслей и/или эссенции) — тогда ничего не списывается.
func upgrade_spell(spell_path: String) -> bool:
	if spell_path.strip_edges() == "" or not can_upgrade_spell(spell_path):
		return false
	var next_level := get_spell_upgrade_level(spell_path) + 1
	var costs: Dictionary = {CampaignState.THOUGHTS_PATH: SPELL_UPGRADE_LEVEL_1_COST if next_level == 1 else SPELL_UPGRADE_LEVEL_2_COST}
	if next_level == 2:
		var essence_path := _pick_available_essence_path()
		if essence_path == "":
			return false
		costs[essence_path] = 1
	if not _c.currencies.spend_currency_amounts(costs):
		return false
	_c.spell_upgrade_levels[spell_path] = next_level
	return true
