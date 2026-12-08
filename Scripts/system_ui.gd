extends RefCounted
class_name SystemUI

## Слой системного интерфейса: меню, сохранение/загрузка, настройки, подтверждения.
## Свой CanvasLayer над всем, что происходит в игре (поле боя, портреты богов, диалоги
## — 1000, обучающие подсказки — 100), но под всплывающими подсказками (1100) и
## затемнением смены сцены (4096). Правка владельца 8 декабря, И1: окно сохранения
## оказывалось под портретами богов.
const LAYER := 1050
const NODE_NAME := "SystemUILayer"

## CanvasLayer системного интерфейса текущего экрана (создаётся при первом обращении
## и исчезает вместе с экраном).
static func host(screen: Node) -> CanvasLayer:
	var existing := screen.get_node_or_null(NODE_NAME) as CanvasLayer
	if existing != null:
		return existing
	var layer := CanvasLayer.new()
	layer.name = NODE_NAME
	layer.layer = LAYER
	screen.add_child(layer)
	return layer

## Добавить окно системного интерфейса поверх всего.
static func add(screen: Node, node: Node) -> void:
	host(screen).add_child(node)
