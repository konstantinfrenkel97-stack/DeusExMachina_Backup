extends Resource
class_name EssenceResource
## Неизменяемый id (не зависит от языка и места файла). Выдаётся Tools/ids/assign_ids.py.
## Логика игры ссылается на ресурс только по нему; текст — только для показа.
@export var id: StringName = &""

## Эссенция — игровой ресурс/валюта.
## Поля: название, иконка (ссылка на Texture2D), текущее количество.

@export var name: String = ""       # Название
@export var icon: Texture2D         # Ссылка на иконку
@export var amount: int = 0         # Стартовое количество (шаблон; текущее — CampaignCurrencies)
## Короткое имя для Сада творения и Весов («Сила»); пусто — эссенция не участвует в творении.
@export var short_name: String = ""
## Порядок в Саду творения и на Весах; -1 — не эссенция творения.
@export var creation_order: int = -1

func get_short_name() -> String:
	return Tr.t(short_name if short_name != "" else name)
