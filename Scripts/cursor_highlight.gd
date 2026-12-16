extends Node
## Курсор игры при наведении на кнопку не превращается в системную «руку с пальцем»,
## а подсвечивается: игровая стрелка сменяется её светящейся версией
## (Icons/Cursor/cursor_highlight.png). Работает на всех экранах и в диалогах —
## каждый кадр смотрит, какой элемент интерфейса под мышью.

const NORMAL := preload("res://Icons/Cursor/cursor.png")
const HIGHLIGHT := preload("res://Icons/Cursor/cursor_highlight.png")

## Элементы, которым автор задал системную «руку» (mouse_default_cursor_shape =
## CURSOR_POINTING_HAND): кликабельны, хотя и не кнопки.
const CLICKABLE_GROUP := &"cursor_clickable"

var _highlighted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	for n in get_tree().root.find_children("*", "Control", true, false):
		_take_over_hand_cursor(n)


func _on_node_added(n: Node) -> void:
	if n is Control:
		_take_over_hand_cursor(n)


## Элемент с системной «рукой» при появлении в дереве: рука заменяется игровой стрелкой
## (подсветку при наведении даёт _process), сам элемент запоминается как кликабельный.
func _take_over_hand_cursor(c: Control) -> void:
	if c.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
		c.mouse_default_cursor_shape = Control.CURSOR_ARROW
		c.add_to_group(CLICKABLE_GROUP)


func _process(_delta: float) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var hovered: Control = vp.gui_get_hovered_control()
	var want := _is_clickable(hovered)
	if want != _highlighted:
		_highlighted = want
		Input.set_custom_mouse_cursor(HIGHLIGHT if want else NORMAL, Input.CURSOR_ARROW)


## Кнопка или элемент с «рукой» (CLICKABLE_GROUP), на который можно нажать. Без побочных
## эффектов: раньше проверка сама убирала «руку» и со второго кадра наведения возвращала
## false — подсветка у таких элементов (строки Колодца памяти) мигала и гасла.
func _is_clickable(c: Control) -> bool:
	if c == null or not c.is_visible_in_tree():
		return false
	if c.is_in_group(CLICKABLE_GROUP):
		return true
	if c is BaseButton:
		return not (c as BaseButton).disabled
	return false
