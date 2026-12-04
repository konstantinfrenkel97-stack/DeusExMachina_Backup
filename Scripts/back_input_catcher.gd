extends Node
class_name BackInputCatcher

## Esc и правая кнопка мыши = «Назад» для модального окна. Вешается ребёнком на
## оверлей окна: _input() идёт в обратном порядке дерева, поэтому самый поздний
## (верхний) оверлей получает событие первым и поглощает его — экран под ним
## (кампания, выбор отряда, сцена миссии, бой) это нажатие уже не увидит.

signal back_requested

static func attach(overlay: Node, on_back: Callable) -> BackInputCatcher:
	var catcher := BackInputCatcher.new()
	catcher.name = "BackInputCatcher"
	catcher.back_requested.connect(on_back)
	overlay.add_child(catcher)
	return catcher

func _input(event: InputEvent) -> void:
	var is_esc: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	var is_rmb: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	if not (is_esc or is_rmb):
		return
	if get_parent() == null or get_parent().is_queued_for_deletion():
		return
	get_viewport().set_input_as_handled()
	back_requested.emit()
