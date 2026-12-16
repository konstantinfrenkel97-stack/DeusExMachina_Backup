extends RefCounted
class_name CampaignCurrencies

## Валюты и эссенции кампании (код-ревью п.6): количество, траты, сброс, сохранение.
## Выделено из CampaignState; доступ — CampaignState.currencies. Сигнал currency_changed
## остаётся на CampaignState. Ресурсы валют (.tres) — только шаблоны: из них берётся
## стартовое количество, текущее хранится здесь (_currency_amounts).

var _c: Campaign  # CampaignState (автозагрузка)

func _init(campaign: Campaign) -> void:
	_c = campaign

const CURRENCY_RESOURCE_PATHS: Array[String] = [
	"res://Essence/essence_power.tres",
	"res://Essence/essence_death.tres",
	"res://Essence/essence_nature.tres",
	"res://Essence/essence_chaos.tres",
	"res://Essence/essence_strength.tres",
	"res://Essence/thoughts.tres",
]

var _default_currency_amounts: Dictionary = {}

## Сколько у игрока каждой валюты. Только здесь: поле amount в .tres эссенций и мыслей —
## стартовое значение (шаблон), его никогда не перезаписываем.
var _currency_amounts: Dictionary = {}

func _capture_default_currency_amounts() -> void:
	if not _default_currency_amounts.is_empty():
		return
	for path in CURRENCY_RESOURCE_PATHS:
		var resource := load(path)
		if resource != null:
			_default_currency_amounts[path] = int(resource.get("amount"))

func get_currency_amount(path: String) -> int:
	_capture_default_currency_amounts()
	if not _currency_amounts.has(path):
		_currency_amounts[path] = int(_default_currency_amounts.get(path, 0))
	return int(_currency_amounts.get(path, 0))

func add_currency_amount(path: String, amount: int) -> void:
	if path.strip_edges() == "" or amount == 0:
		return
	_capture_default_currency_amounts()
	_currency_amounts[path] = maxi(0, get_currency_amount(path) + amount)
	_c.currency_changed.emit()

func spend_currency_amounts(costs: Dictionary) -> bool:
	for path_variant in costs.keys():
		var path := str(path_variant)
		var cost := int(costs[path_variant])
		if cost <= 0:
			continue
		if get_currency_amount(path) < cost:
			return false
	for path_variant in costs.keys():
		var path := str(path_variant)
		var cost := int(costs[path_variant])
		if cost <= 0:
			continue
		_currency_amounts[path] = get_currency_amount(path) - cost
	_c.currency_changed.emit()
	return true

func collect_currency_amounts() -> Dictionary:
	var amounts: Dictionary = {}
	for path in CURRENCY_RESOURCE_PATHS:
		amounts[path] = get_currency_amount(path)
	return amounts

func apply_currency_amounts(amounts: Dictionary) -> void:
	_capture_default_currency_amounts()
	for path in CURRENCY_RESOURCE_PATHS:
		_currency_amounts[path] = int(amounts.get(path, _default_currency_amounts.get(path, 0)))

func reset_currency_amounts() -> void:
	_capture_default_currency_amounts()
	_currency_amounts = _default_currency_amounts.duplicate(true)
