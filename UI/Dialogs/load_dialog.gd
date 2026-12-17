extends Control
class_name LoadDialog

## Окно «Загрузить» — одно на главное меню, кампанию и бой (раньше три
## почти одинаковые копии по ~80 строк, собранные кодом). Разметка — load_dialog.tscn,
## шрифты — вариации темы main_theme.tres (DialogTitle, SlotButton, DialogButton,
## EmptyListLabel). Что делать после загрузки, решает вызывающий экран (сигнал loaded).

signal loaded(slot_name: String)
signal closed

const SCENE := preload("res://UI/Dialogs/load_dialog.tscn")

@export var title_text: String = "Загрузить кампанию"
## Кнопка «✕» удаления слота (только в кампании).
@export var allow_delete: bool = false

@onready var _title: Label = %Title
@onready var _list: VBoxContainer = %SlotList
@onready var _cancel: Button = %Cancel

static func create(title: String, with_delete: bool = false) -> LoadDialog:
	var d: LoadDialog = SCENE.instantiate()
	d.title_text = title
	d.allow_delete = with_delete
	return d

func _ready() -> void:
	_title.text = title_text
	_cancel.pressed.connect(close)
	_fill()

func close() -> void:
	closed.emit()
	queue_free()

func _fill() -> void:
	for c in _list.get_children():
		c.queue_free()
	var slots := SaveSystem.get_save_slots()
	if slots.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.theme_type_variation = &"EmptyListLabel"
		empty_lbl.text = Tr.t("Нет сохранений")
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list.add_child(empty_lbl)
		return
	for slot_info in slots:
		var slot_name: String = slot_info["slot"]
		var row := HBoxContainer.new()
		row.theme_type_variation = &"HBox10"
		var info_btn := _slot_button(Tr.f("«%s»\n%s | Богов: %d", [SaveSystem.slot_display_name(slot_name), slot_info["timestamp"], slot_info["gods_count"]]), Vector2(320, 50))
		info_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var load_btn := _slot_button(Tr.t("Загрузить"), Vector2(110, 50))
		row.add_child(info_btn)
		row.add_child(load_btn)
		load_btn.pressed.connect(_load.bind(slot_name))
		info_btn.pressed.connect(_load.bind(slot_name))
		if allow_delete:
			var del_btn := _slot_button("✕", Vector2(40, 50))
			del_btn.pressed.connect(func():
				SaveSystem.delete_save(slot_name)
				_fill())
			row.add_child(del_btn)
		_list.add_child(row)

func _slot_button(text: String, min_size: Vector2) -> Button:
	var b := Button.new()
	b.theme_type_variation = &"SlotButton"
	b.text = text
	b.custom_minimum_size = min_size
	return b

func _load(slot_name: String) -> void:
	if SaveSystem.load_game(slot_name):
		loaded.emit(slot_name)
		queue_free()
	else:
		push_warning("Не удалось загрузить: " + slot_name)
