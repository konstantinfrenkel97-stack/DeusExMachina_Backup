extends Control
class_name HelpWindow

## Окно «Помощь»: список тем → текст темы. Одно на кампанию, подготовку и экран миссии
## (CampaignHelp) и бой (BattleMenus) — п.15 код-ревью: раньше две почти одинаковые
## копии, собранные кодом. Разметка — help_window.tscn; размеры двух вариантов
## (PRESETS) — как были у прежних окон. ПКМ/Esc: из темы — к списку, из списка — закрыть.

signal closed

const SCENE := preload("res://UI/Dialogs/help_window.tscn")
const DISABLE_TEXT := "Отключить все обучающие подсказки? Включить их обратно можно в Настройках."
const PRESETS := {
	"campaign": {"dim": 0.72, "panel": Vector2(900, 620), "margin": 0, "root_min": Vector2(840, 560),
		"root_variation": &"VBox18", "root_centered": true, "title": &"Label36", "scroll_min_h": 0.0,
		"topic_button": Vector2(640, 58), "topic_button_variation": &"Button24", "topic_button_centered": true,
		"back_button": Vector2(220, 54), "back_variation": &"Button22", "body_min": Vector2(760, 390)},
	"battle": {"dim": 0.74, "panel": Vector2(820, 560), "margin": 24, "root_min": Vector2.ZERO,
		"root_variation": &"VBox12", "root_centered": false, "title": &"Label34", "scroll_min_h": 320.0,
		"topic_button": Vector2(0, 54), "topic_button_variation": &"Button22", "topic_button_centered": false,
		"back_button": Vector2(0, 54), "back_variation": &"Button22", "body_min": Vector2(720, 360)},
}

@onready var _dim: ColorRect = %Dim
@onready var _panel: PanelContainer = %Panel
@onready var _margin: MarginContainer = %Margin
@onready var _root: VBoxContainer = %Root
@onready var _title: Label = %Title
@onready var _scroll: ScrollContainer = %Scroll
@onready var _list: VBoxContainer = %TopicList
@onready var _body: RichTextLabel = %Body
@onready var _disable: Button = %Disable
@onready var _back: Button = %Back

var topics: Dictionary = {}
var _p: Dictionary = PRESETS.campaign
var showing_topic := false

static func create(topic_texts: Dictionary, preset: String = "campaign") -> HelpWindow:
	var w: HelpWindow = SCENE.instantiate()
	w.topics = topic_texts
	w._p = PRESETS.get(preset, PRESETS.campaign)
	return w

func _ready() -> void:
	_dim.color.a = _p.dim
	_panel.custom_minimum_size = _p.panel
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_margin.add_theme_constant_override(side, int(_p.margin))
	_root.custom_minimum_size = _p.root_min
	_root.theme_type_variation = _p.root_variation
	if _p.root_centered:
		_root.alignment = BoxContainer.ALIGNMENT_CENTER
	_scroll.custom_minimum_size.y = _p.scroll_min_h
	_body.custom_minimum_size = _p.body_min
	for b in [_disable]:
		b.custom_minimum_size = _p.topic_button
		b.theme_type_variation = _p.topic_button_variation
	_back.custom_minimum_size = _p.back_button
	_back.theme_type_variation = _p.back_variation
	for topic_name in topics.keys():
		var btn := Button.new()
		btn.text = Tr.t(str(topic_name))  # ключ темы — русский текст; переводится при показе
		btn.custom_minimum_size = _p.topic_button
		btn.theme_type_variation = _p.topic_button_variation
		if _p.topic_button_centered:
			btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.pressed.connect(show_topic.bind(str(topic_name)))
		_list.add_child(btn)
	_disable.pressed.connect(_confirm_disable_tutorial)
	_back.pressed.connect(handle_back)
	BackInputCatcher.attach(self, handle_back)
	show_list()

func show_list() -> void:
	showing_topic = false
	_title.text = Tr.t("Помощь")
	_title.theme_type_variation = _p.title
	_scroll.visible = true
	_disable.visible = true
	_body.visible = false

func show_topic(topic_name: String) -> void:
	showing_topic = true
	_title.text = Tr.t(topic_name)
	_title.theme_type_variation = &"Label32"
	_body.text = Tr.t(str(topics.get(topic_name, "")))
	_scroll.visible = false
	_disable.visible = false
	_body.visible = true

## Назад: из темы — к списку тем, из списка — закрыть окно.
func handle_back() -> bool:
	if showing_topic:
		show_list()
	else:
		close()
	return true

func close() -> void:
	closed.emit()
	queue_free()

func _confirm_disable_tutorial() -> void:
	var dlg := ConfirmDialog.create(DISABLE_TEXT, {"confirm_text": Tr.t("Да, отключить")})
	dlg.confirmed.connect(func(): CampaignState.tutorial_disabled = true)
	get_parent().add_child(dlg)
