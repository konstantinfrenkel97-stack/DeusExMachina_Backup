extends Button

var rich_tooltip_text: String = ""
## Если true, rich_tooltip_text уже валидный BBCode (собран кодом, доверенный) —
## показываем как есть, без экранирования/замены слов на иконки (иначе уже
## вставленные теги [b]/[img] превратятся в текст "(b)"/"(img...)").
var rich_tooltip_is_bbcode: bool = false

const _Formatter := preload("res://Scripts/stat_icon_formatter.gd")

## Описание всплывает СРАЗУ при наведении (без задержки стандартной подсказки Godot)
## и стоит над кнопкой: нижний край окна описания = верхний край кнопки, кнопку не
## закрывает. Если сверху не хватает места — окно встаёт под кнопку, тоже вплотную.
const TOOLTIP_LAYER := 1100
const TOOLTIP_SCREEN_MARGIN := 4.0

var _tooltip_layer: CanvasLayer = null
var _tooltip_panel: Control = null
var _tooltip_request: int = 0

# Через _notification, а не сигналы в _ready: в бою скрипт ставится на уже существующие
# кнопки (set_script), и _ready у них повторно не вызывается.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_ENTER:
			_show_instant_tooltip()
		NOTIFICATION_MOUSE_EXIT, NOTIFICATION_EXIT_TREE:
			_hide_instant_tooltip()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				_hide_instant_tooltip()

## Стандартная (с задержкой, у курсора) подсказка Godot не нужна — показываем свою.
func _get_tooltip(_at_position: Vector2) -> String:
	return ""

func _tooltip_source_text() -> String:
	return rich_tooltip_text if rich_tooltip_text != "" else tooltip_text

func _build_tooltip_panel() -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)
	var label := RichTextLabel.new()
	label.name = "TooltipText"
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size = Vector2(420, 0)
	var source := _tooltip_source_text()
	if rich_tooltip_is_bbcode and rich_tooltip_text != "":
		label.text = rich_tooltip_text
	else:
		label.text = _Formatter.format_text(source)
	margin.add_child(label)
	return panel

func _show_instant_tooltip() -> void:
	_hide_instant_tooltip()
	if _tooltip_source_text().strip_edges() == "" or not is_inside_tree():
		return
	_tooltip_request += 1
	var request := _tooltip_request
	_tooltip_layer = CanvasLayer.new()
	_tooltip_layer.layer = TOOLTIP_LAYER
	get_tree().root.add_child(_tooltip_layer)
	_tooltip_panel = _build_tooltip_panel()
	_tooltip_panel.name = "InstantAbilityTooltip"
	# Первый кадр — невидимо: RichTextLabel с fit_content считает высоту только после
	# разметки, а ставить окно надо по его настоящей высоте.
	_tooltip_panel.modulate.a = 0.0
	_tooltip_layer.add_child(_tooltip_panel)
	await get_tree().process_frame
	if request != _tooltip_request or _tooltip_panel == null or not is_instance_valid(_tooltip_panel):
		return
	_tooltip_panel.reset_size()
	_tooltip_panel.size = _tooltip_panel.get_combined_minimum_size()
	_place_tooltip()
	_tooltip_panel.modulate.a = 1.0

func _place_tooltip() -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var xf: Transform2D = get_global_transform_with_canvas()
	var top_left: Vector2 = xf * Vector2.ZERO
	var bottom_right: Vector2 = xf * size
	var tip_size: Vector2 = _tooltip_panel.size
	var x: float = clampf(top_left.x, TOOLTIP_SCREEN_MARGIN, maxf(TOOLTIP_SCREEN_MARGIN, vp_size.x - tip_size.x - TOOLTIP_SCREEN_MARGIN))
	var y: float = top_left.y - tip_size.y
	if y < 0.0:
		y = bottom_right.y
	_tooltip_panel.position = Vector2(x, y)

func _hide_instant_tooltip() -> void:
	_tooltip_request += 1
	if _tooltip_layer != null and is_instance_valid(_tooltip_layer):
		_tooltip_layer.queue_free()
	_tooltip_layer = null
	_tooltip_panel = null
