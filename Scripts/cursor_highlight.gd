extends Node
## Курсор игры при наведении на кнопку не превращается в системную «руку с пальцем»,
## а подсвечивается: игровая стрелка сменяется её светящейся версией
## (Icons/Cursor/cursor_highlight.png). Работает на всех экранах и в диалогах —
## каждый кадр смотрит, какой элемент интерфейса под мышью.

const NORMAL := preload("res://Icons/Cursor/cursor.png")
const HIGHLIGHT := preload("res://Icons/Cursor/cursor_highlight.png")

var _highlighted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var hovered: Control = vp.gui_get_hovered_control()
	var want := _is_clickable(hovered)
	if want != _highlighted:
		_highlighted = want
		Input.set_custom_mouse_cursor(HIGHLIGHT if want else NORMAL, Input.CURSOR_ARROW)


## Кнопка (или элемент, которому раньше задавали курсор-«руку»), на которую можно нажать.
## Заодно убирает у элемента системную «руку», чтобы вместо неё была игровая стрелка.
func _is_clickable(c: Control) -> bool:
	if c == null or not c.is_visible_in_tree():
		return false
	if c.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
		c.mouse_default_cursor_shape = Control.CURSOR_ARROW
		return true
	if c is BaseButton:
		return not (c as BaseButton).disabled
	return false
