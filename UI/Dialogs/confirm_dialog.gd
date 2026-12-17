extends Control
class_name ConfirmDialog

## Окно подтверждения «вопрос + Отмена/Да» — одно на отключение подсказок (кампания,
## бой, сама подсказка обучения) и сдачу в бою (было четыре копии,
## собранные кодом). Разметка — confirm_dialog.tscn; ПКМ/Esc = «Отмена».

signal confirmed
signal cancelled

const SCENE := preload("res://UI/Dialogs/confirm_dialog.tscn")

@onready var _dim: ColorRect = %Dim
@onready var _panel: PanelContainer = %Panel
@onready var _margin: MarginContainer = %Margin
@onready var _message: Label = %Message
@onready var _buttons: HBoxContainer = %Buttons
@onready var _cancel: Button = %Cancel
@onready var _confirm: Button = %Confirm

var _opts: Dictionary = {}

## Создать окно. options (всё необязательно):
##   confirm_text, cancel_text — надписи кнопок («Да» / «Отмена»);
##   confirm_first — кнопка подтверждения слева (как у «Сдаться»);
##   notice_only — только сообщение и одна кнопка (confirm_text), без «Отмена»;
##   panel_width (460), margin (0), dim_alpha (0.5), message_variation (&"Label18"),
##   message_color, button_variation (&"Button16"), button_size (160×46), panel_style.
static func create(message: String, options: Dictionary = {}) -> ConfirmDialog:
	var d: ConfirmDialog = SCENE.instantiate()
	d._opts = options.duplicate()
	d._opts["message"] = message
	return d

func _ready() -> void:
	_message.text = str(_opts.get("message", ""))
	_dim.color.a = float(_opts.get("dim_alpha", 0.5))
	_panel.custom_minimum_size.x = float(_opts.get("panel_width", 460.0))
	if _opts.has("panel_style"):
		_panel.add_theme_stylebox_override("panel", _opts["panel_style"])
	var m: Variant = _opts.get("margin", 0)
	var mv: Vector2 = m if m is Vector2 else Vector2(m, m)
	for side in ["margin_left", "margin_right"]:
		_margin.add_theme_constant_override(side, int(mv.x))
	for side in ["margin_top", "margin_bottom"]:
		_margin.add_theme_constant_override(side, int(mv.y))
	_message.theme_type_variation = _opts.get("message_variation", &"Label18")
	if _opts.has("message_color"):
		_message.add_theme_color_override("font_color", _opts["message_color"])
	var bsize: Vector2 = _opts.get("button_size", Vector2(160, 46))
	for b in [_cancel, _confirm]:
		b.custom_minimum_size = bsize
		b.theme_type_variation = _opts.get("button_variation", &"Button16")
	_cancel.text = str(_opts.get("cancel_text", Tr.t("Отмена")))
	_confirm.text = str(_opts.get("confirm_text", Tr.t("Да")))
	if bool(_opts.get("confirm_first", false)):
		_buttons.move_child(_confirm, 0)
	if bool(_opts.get("notice_only", false)):
		_cancel.hide()
	_cancel.pressed.connect(_on_cancel)
	_confirm.pressed.connect(_on_confirm)
	BackInputCatcher.attach(self, _on_cancel)

func _on_cancel() -> void:
	cancelled.emit()
	queue_free()

func _on_confirm() -> void:
	queue_free()
	confirmed.emit()
