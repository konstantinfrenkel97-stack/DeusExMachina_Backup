extends Resource
class_name EssenceResource
## Неизменяемый id (не зависит от языка и места файла). Выдаётся Tools/ids/assign_ids.py.
## Логика игры ссылается на ресурс только по нему; текст — только для показа.
@export var id: StringName = &""

## Эссенция — игровой ресурс/валюта.
## Поля: название, иконка (ссылка на Texture2D), текущее количество.

@export var name: String = ""       # Название
@export var icon: Texture2D         # Ссылка на иконку
@export var amount: int = 0         # Текущее количество
