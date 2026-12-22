extends Resource
class_name ScalesEconomy
## Цены Весов в мыслях — данные, а не константы экрана: баланс правится в
## Campaign/scales_economy.tres, текст кнопок берёт числа отсюда же.

## Улучшение обычного артефакта до редкого.
@export var common_to_rare_cost: int = 800
## Улучшение редкого артефакта до эпического (плюс одна выбранная эссенция).
@export var rare_to_epic_cost: int = 1200
## Покупка одной эссенции.
@export var buy_essence_cost: int = 600
## Выручка за продажу одной эссенции.
@export var sell_essence_gain: int = 400
