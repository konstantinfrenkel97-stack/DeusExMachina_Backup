extends Control
class_name DialoguePlayer

signal dialogue_closed(dialogue_id: String)
signal choice_selected(dialogue_id: String, choice_id: String)

const SPEAKER_REGISTRY_PATH := "res://Dialogues/speaker_profiles.tres"
const SPEAKER_LINE_HEIGHT := 40.0
const SPEAKER_PLACEHOLDER := " "
const PORTRAIT_BOTTOM_EDGE_RATIO := 4.0 / 3.0
const PORTRAIT_SIDE_OVERHANG := 20.0
const PORTRAIT_TOP_GAP_RATIO := 1.0 / 4.0
const MIRRORED_EDGE_HIDE := 24.0
const CHOICES_PANEL_WIDTH := 680.0
const CHOICE_BUTTON_HEIGHT := 54.0
const CHOICE_BUTTON_FONT_SIZE := 22
const _CURSOR_TEXTURE := preload("res://Icons/Cursor/cursor.png")
## Второй участник диалога (тот, кто говорил раньше) не исчезает, а затемняется —
## остаётся виден на своей стороне экрана, пока снова не заговорит. Альфа = 1.0:
## картинка не становится прозрачной (сквозь неё не видно фон), а умножается на
## тёмный цвет — то же, что наложить на спрайт по его форме чёрный трафарет ~58%.
const SECONDARY_SPEAKER_DIM_COLOR := Color(0.42, 0.42, 0.42, 1.0)
## Монстр в диалоге — спрайт из папок врагов (res://Enemies, res://Nemesis): стоит по
## центру экрана, предыдущий собеседник на это время скрыт, и сам монстр не остаётся
## затемнённым «вторым собеседником» после своей реплики.
const MONSTER_SPRITE_ROOTS: Array[String] = ["res://Enemies/", "res://Nemesis/"]
const MAIN_MENU_SCENE := "res://main_menu.tscn"
const _SettingsPanel := preload("res://Settings/settings_panel.gd")

@onready var close_button: Button = $CloseButton
@onready var portrait_anchor: Control = $PortraitAnchor
@onready var portrait_rect: TextureRect = $PortraitAnchor/Portrait
@onready var speaker_label: Label = $Panel/Margin/VBox/SpeakerName
@onready var body_label: RichTextLabel = $Panel/Margin/VBox/BodyText
@onready var choices_container: VBoxContainer = $Panel/Margin/VBox/Choices

var _dialogue = null
# Диалог, с которого началось общение (до любых переходов по next_dialogue). Нужен
# для DialogueResource.loop_to_root_when_finished — возврата к меню тем вместо закрытия.
var _root_dialogue = null
var _current_index: int = -1
var _speaker_registry: DialogueSpeakerRegistry = null
var _choices_center: Control = null

# ─── Второй портрет (тускнеющий участник) ───────────────────────────────────
var _secondary_portrait_anchor: Control = null
var _secondary_portrait_rect: TextureRect = null
# Последний спрайт/масштаб, показанный на каждой стороне экрана (false = левая,
# true = зеркальная/правая) — Dictionary[bool, Dictionary], чтобы при переключении
# говорящего можно было показать тускло того, кто говорил на другой стороне раньше.
var _side_portraits: Dictionary = {}

# ─── Журнал реплик ───────────────────────────────────────────────────────────
var _history: Array[Dictionary] = []
var _log_button: Button = null
var _log_overlay: Control = null

# ─── Меню из диалога (кнопка «Меню» / Esc) ──────────────────────────────────
var _menu_button: Button = null
var _menu_overlay: Control = null
var _settings_panel: Control = null

func _ready() -> void:
	_load_speaker_registry()
	close_button.pressed.connect(_finish_dialogue)
	# Курсор над кнопками диалога не меняется — остаётся игровая стрелка (как у
	# кнопки «?», см. HelpButtonFactory). Раньше над вариантами ответа он временно
	# заменялся системным курсором Windows. Относится и к кнопкам, что появятся позже
	# (варианты ответа, «Журнал», «Меню», окна журнала/настроек).
	_apply_game_cursor(self)
	get_tree().node_added.connect(_on_tree_node_added)
	speaker_label.custom_minimum_size = Vector2(0, SPEAKER_LINE_HEIGHT)
	speaker_label.gui_input.connect(_on_text_gui_input)
	body_label.gui_input.connect(_on_text_gui_input)
	body_label.bbcode_enabled = true
	body_label.scroll_active = false
	portrait_anchor.clip_contents = true
	portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_setup_secondary_portrait()
	_setup_choices_overlay()
	_setup_log_button()
	_setup_menu_button()
	Localization.language_changed.connect(_on_language_changed)

## Смена языка посреди диалога: текущая реплика, имя говорящего и варианты ответа —
## сразу на новом языке (без повторной музыки и записи в журнал).
func _on_language_changed(_locale: String) -> void:
	var line = _get_current_line()
	if line == null:
		return
	var speaker_name: String = Tr.t(line.speaker_name.strip_edges())
	speaker_label.text = speaker_name if speaker_name != "" else SPEAKER_PLACEHOLDER
	body_label.text = Tr.t(line.text)
	for button in choices_container.get_children():
		var choice = button.get_meta("dialogue_choice", null) if button is Button else null
		if choice != null:
			button.text = Tr.t(choice.choice_text)

func _setup_secondary_portrait() -> void:
	_secondary_portrait_anchor = Control.new()
	_secondary_portrait_anchor.name = "SecondaryPortraitAnchor"
	_secondary_portrait_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_secondary_portrait_anchor.clip_contents = true
	_secondary_portrait_anchor.visible = false
	add_child(_secondary_portrait_anchor)
	move_child(_secondary_portrait_anchor, 1)
	_secondary_portrait_rect = TextureRect.new()
	_secondary_portrait_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_secondary_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_secondary_portrait_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_secondary_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_secondary_portrait_anchor.add_child(_secondary_portrait_rect)

func _setup_log_button() -> void:
	_log_button = Button.new()
	_log_button.text = Tr.t("Журнал")
	_log_button.position = Vector2(close_button.offset_right + 16.0, close_button.offset_top)
	_log_button.size = Vector2(140.0, close_button.offset_bottom - close_button.offset_top)
	_log_button.pressed.connect(_show_log)
	add_child(_log_button)

func _setup_menu_button() -> void:
	_menu_button = Button.new()
	_menu_button.name = "MenuButton"
	_menu_button.text = Tr.t("Меню")
	_menu_button.position = Vector2(_log_button.position.x + _log_button.size.x + 16.0, close_button.offset_top)
	_menu_button.size = Vector2(140.0, close_button.offset_bottom - close_button.offset_top)
	_menu_button.pressed.connect(_show_menu)
	add_child(_menu_button)

## Меню поверх диалога: продолжить, настройки, выход в главное меню. Пока оно открыто,
## реплики не листаются (см. _input/_unhandled_input).
func _show_menu() -> void:
	if _menu_overlay != null and is_instance_valid(_menu_overlay):
		return
	_close_log()
	var overlay := ColorRect.new()
	overlay.name = "DialogueMenu"
	overlay.color = Color(0.0, 0.0, 0.0, 0.6)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 60
	add_child(overlay)
	_menu_overlay = overlay
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.theme_type_variation = &"VBox10"
	margin.add_child(vb)
	var title := Label.new()
	title.text = Tr.t("Меню")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"Label24"
	vb.add_child(title)
	for entry in [[Tr.t("Продолжить"), _close_menu], [Tr.t("Настройки"), _menu_settings], [Tr.t("Главное меню"), _menu_main_menu]]:
		var btn := Button.new()
		btn.text = entry[0]
		btn.custom_minimum_size = Vector2(260, 48)
		btn.theme_type_variation = &"Button20"
		btn.pressed.connect(entry[1])
		vb.add_child(btn)
	# Правый клик по затемнению — закрыть, как и остальные оверлеи проекта.
	overlay.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_close_menu()
	)

func _close_menu() -> void:
	_close_settings()
	if _menu_overlay != null and is_instance_valid(_menu_overlay):
		_menu_overlay.queue_free()
	_menu_overlay = null

func _menu_settings() -> void:
	_close_settings()
	var panel = _SettingsPanel.new()
	panel.z_index = 70
	panel.close_requested.connect(_close_settings)
	add_child(panel)
	_settings_panel = panel

func _close_settings() -> void:
	if _settings_panel != null and is_instance_valid(_settings_panel):
		_settings_panel.queue_free()
	_settings_panel = null

## Выход в главное меню посреди диалога: диалог закрывается без dialogue_finished
## (чтобы не запустились цепочки «после диалога»), затем смена сцены.
func _menu_main_menu() -> void:
	var tree := get_tree()
	DialogueManager.close_dialogue()
	tree.change_scene_to_file(MAIN_MENU_SCENE)

func _is_menu_open() -> bool:
	return _menu_overlay != null and is_instance_valid(_menu_overlay)

func _setup_choices_overlay() -> void:
	var old_parent: Node = choices_container.get_parent()
	if old_parent != null:
		old_parent.remove_child(choices_container)
	_choices_center = Control.new()
	_choices_center.name = "ChoicesCenter"
	_choices_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices_center.z_index = 30
	add_child(_choices_center)
	_choices_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choices_center.offset_left = 0.0
	_choices_center.offset_top = 0.0
	_choices_center.offset_right = 0.0
	_choices_center.offset_bottom = 0.0
	choices_container.custom_minimum_size = Vector2(CHOICES_PANEL_WIDTH, 0)
	choices_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_choices_center.add_child(choices_container)
	_choices_center.visible = false
	_layout_choices_overlay()

func _load_speaker_registry() -> void:
	if not ResourceLoader.exists(SPEAKER_REGISTRY_PATH):
		return
	var loaded: Resource = load(SPEAKER_REGISTRY_PATH)
	_speaker_registry = loaded as DialogueSpeakerRegistry

func start_dialogue(dialogue) -> void:
	if _root_dialogue == null:
		_root_dialogue = dialogue
		_side_portraits = {}
		if _secondary_portrait_anchor != null:
			_secondary_portrait_anchor.visible = false
	_dialogue = dialogue
	_current_index = dialogue.get_start_index() if dialogue != null else -1
	_show_current_line()

func _input(event: InputEvent) -> void:
	if not visible or _dialogue == null:
		return
	if _log_overlay != null and is_instance_valid(_log_overlay):
		return
	if _is_menu_open():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if close_button.get_global_rect().has_point(event.position):
			return
		if _log_button != null and _log_button.get_global_rect().has_point(event.position):
			return
		if _menu_button != null and _menu_button.get_global_rect().has_point(event.position):
			return
		if _can_advance_current_line():
			_advance()
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _dialogue == null:
		return
	if _log_overlay != null and is_instance_valid(_log_overlay):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_close_log()
			get_viewport().set_input_as_handled()
		return
	if _is_menu_open():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			if _settings_panel != null and is_instance_valid(_settings_panel):
				_close_settings()
			else:
				_close_menu()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_show_menu()
			get_viewport().set_input_as_handled()
			return
		if _can_advance_current_line() and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
			_advance()
			get_viewport().set_input_as_handled()

func _show_current_line() -> void:
	_clear_choices()
	var line = _get_current_line()
	if line == null:
		_finish_dialogue()
		return
	var profile: DialogueSpeakerProfile = _get_speaker_profile(line)
	var is_mirrored: bool = _get_effective_mirror_layout(line, profile)
	var line_sprite: Texture2D = _get_effective_sprite(line, profile)
	var portrait_scale_percent := _get_effective_portrait_scale_percent(line, profile)
	var portrait_y_offset_percent := _get_effective_portrait_y_offset_percent(profile)
	_apply_line_layout(is_mirrored)
	var raw_speaker_name: String = line.speaker_name.strip_edges()
	var speaker_name: String = Tr.t(raw_speaker_name)
	speaker_label.text = speaker_name if speaker_name != "" else SPEAKER_PLACEHOLDER
	speaker_label.visible = true
	body_label.text = Tr.t(line.text)
	if body_label.text.strip_edges() != "":
		_history.append({"speaker": speaker_name, "text": body_label.text})
	_apply_music_cue(line)
	if line_sprite != null and _is_monster_sprite(line_sprite):
		# Монстр — по центру, один на экране: предыдущий собеседник скрыт, и сам
		# монстр не запоминается как «второй собеседник».
		portrait_rect.texture = line_sprite
		portrait_rect.modulate = Color.WHITE
		portrait_rect.flip_h = is_mirrored
		_apply_mirrored_edge_hide(portrait_rect, false)
		_update_portrait_geometry(portrait_anchor, portrait_rect, line_sprite, is_mirrored, portrait_scale_percent, portrait_y_offset_percent, true)
		portrait_anchor.visible = true
		if _secondary_portrait_anchor != null:
			_secondary_portrait_anchor.visible = false
	elif line_sprite != null:
		portrait_rect.texture = line_sprite
		portrait_rect.modulate = Color.WHITE
		portrait_rect.flip_h = is_mirrored
		_apply_mirrored_edge_hide(portrait_rect, is_mirrored)
		_update_portrait_geometry(portrait_anchor, portrait_rect, line_sprite, is_mirrored, portrait_scale_percent, portrait_y_offset_percent)
		portrait_anchor.visible = true
		_side_portraits[is_mirrored] = {"sprite": line_sprite, "scale_percent": portrait_scale_percent, "y_offset_percent": portrait_y_offset_percent}
		_update_secondary_portrait(is_mirrored)
	else:
		portrait_rect.texture = null
		portrait_rect.flip_h = false
		_apply_mirrored_edge_hide(portrait_rect, false)
		portrait_anchor.visible = false
		if _secondary_portrait_anchor != null:
			_secondary_portrait_anchor.visible = false
	var dialogue_id := _get_dialogue_id()
	for choice in line.choices:
		if choice == null:
			continue
		var required_mission_path: String = str(choice.get("required_mission_path"))
		if required_mission_path != "" and not CampaignState.is_mission_completed(required_mission_path):
			continue
		var button := Button.new()
		button.text = Tr.t(choice.choice_text)
		button.custom_minimum_size = Vector2(CHOICES_PANEL_WIDTH, CHOICE_BUTTON_HEIGHT)
		button.add_theme_font_size_override("font_size", CHOICE_BUTTON_FONT_SIZE)
		if CampaignState.is_dialogue_choice_read(dialogue_id, choice.choice_id):
			button.modulate.a = 0.5
		button.pressed.connect(_on_choice_pressed.bind(choice))
		button.set_meta("dialogue_choice", choice)
		choices_container.add_child(button)
	if _choices_center != null:
		_layout_choices_overlay()
		_choices_center.visible = choices_container.get_child_count() > 0

func _layout_choices_overlay() -> void:
	if _choices_center == null or choices_container == null:
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	_choices_center.position = Vector2.ZERO
	var count: int = choices_container.get_child_count()
	var separation: int = choices_container.get_theme_constant("separation")
	var height: float = float(count) * CHOICE_BUTTON_HEIGHT + float(maxi(0, count - 1) * separation)
	var panel_size := Vector2(CHOICES_PANEL_WIDTH, height)
	choices_container.custom_minimum_size = panel_size
	choices_container.size = panel_size
	choices_container.position = Vector2(
		floor((viewport_size.x - panel_size.x) * 0.5),
		floor((viewport_size.y - panel_size.y) * 0.5)
	)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_choices_overlay()

func _get_speaker_profile(line) -> DialogueSpeakerProfile:
	if line == null or _speaker_registry == null:
		return null
	return _speaker_registry.find_profile(line.speaker_name)

func _get_effective_mirror_layout(line, profile: DialogueSpeakerProfile) -> bool:
	if line == null:
		return false
	if line.layout_mode == DialogueLine.LAYOUT_LEFT:
		return false
	if line.layout_mode == DialogueLine.LAYOUT_RIGHT:
		return true
	if profile != null and profile.auto_fill_layout:
		return profile.default_mirror_layout
	return line.mirror_layout

func _get_effective_sprite(line, profile: DialogueSpeakerProfile) -> Texture2D:
	if line == null:
		return null
	if line.sprite != null:
		return line.sprite
	if profile != null and profile.auto_fill_sprite:
		return profile.load_default_sprite()
	return null

func _get_effective_portrait_scale_percent(line, profile: DialogueSpeakerProfile) -> float:
	if line != null and line.portrait_scale_percent > 0.0:
		return line.portrait_scale_percent
	if profile != null:
		return profile.get_portrait_scale_percent()
	return 100.0

func _get_effective_portrait_y_offset_percent(profile: DialogueSpeakerProfile) -> float:
	if profile != null:
		return profile.get_portrait_y_offset_percent()
	return 0.0

## Имя говорящего всегда слева, с какой бы стороны ни стоял его портрет.
func _apply_line_layout(_is_mirrored: bool) -> void:
	speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func _apply_mirrored_edge_hide(rect: TextureRect, is_mirrored: bool) -> void:
	rect.offset_top = 0.0
	rect.offset_right = 0.0
	rect.offset_bottom = 0.0
	rect.offset_left = -MIRRORED_EDGE_HIDE if is_mirrored else 0.0

func _is_monster_sprite(texture: Texture2D) -> bool:
	if texture == null:
		return false
	for root in MONSTER_SPRITE_ROOTS:
		if texture.resource_path.begins_with(root):
			return true
	return false

func _apply_music_cue(line) -> void:
	match int(line.get("music_cue") if line.get("music_cue") != null else 0):
		DialogueLine.MUSIC_CUE_CAMPAIGN:
			MusicManager.play_campaign_calm()
		DialogueLine.MUSIC_CUE_DANGER:
			MusicManager.play_danger()

func _update_portrait_geometry(anchor: Control, rect: TextureRect, texture: Texture2D, is_mirrored: bool, scale_percent: float, y_offset_percent: float = 0.0, centered: bool = false) -> void:
	if texture == null:
		return
	var tex_size := texture.get_size()
	if tex_size.y <= 0.0:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var top_gap: float = viewport_size.y * PORTRAIT_TOP_GAP_RATIO
	var bottom_edge: float = viewport_size.y * PORTRAIT_BOTTOM_EDGE_RATIO
	var scale_factor := maxf(0.01, scale_percent / 100.0)
	var target_height: float = (bottom_edge - top_gap) * scale_factor
	var target_width: float = float(tex_size.x) * target_height / tex_size.y
	# Положительный % поднимает портрет вверх — как и battle_sprite_y_offset_percent в бою.
	bottom_edge -= target_height * (y_offset_percent / 100.0)
	var top_edge: float = bottom_edge - target_height
	anchor.anchor_left = 0.0
	anchor.anchor_top = 0.0
	anchor.anchor_right = 0.0
	anchor.anchor_bottom = 0.0
	var left := -PORTRAIT_SIDE_OVERHANG
	if centered:
		left = floor((viewport_size.x - target_width) * 0.5)
	elif is_mirrored:
		left = viewport_size.x - target_width + PORTRAIT_SIDE_OVERHANG
	anchor.offset_left = left
	anchor.offset_top = top_edge
	anchor.offset_right = left + target_width
	anchor.offset_bottom = bottom_edge

## Показывает тускло того, кто говорил на ПРОТИВОПОЛОЖНОЙ стороне экрана последним —
## чтобы при переключении говорящего собеседник не исчезал полностью (см. _side_portraits).
func _update_secondary_portrait(active_mirrored: bool) -> void:
	if _secondary_portrait_anchor == null or _secondary_portrait_rect == null:
		return
	var other_mirrored := not active_mirrored
	var state: Dictionary = _side_portraits.get(other_mirrored, {})
	var sprite: Texture2D = state.get("sprite")
	if sprite == null:
		_secondary_portrait_anchor.visible = false
		return
	_secondary_portrait_rect.texture = sprite
	_secondary_portrait_rect.modulate = SECONDARY_SPEAKER_DIM_COLOR
	_secondary_portrait_rect.flip_h = other_mirrored
	_apply_mirrored_edge_hide(_secondary_portrait_rect, other_mirrored)
	_update_portrait_geometry(_secondary_portrait_anchor, _secondary_portrait_rect, sprite, other_mirrored, float(state.get("scale_percent", 100.0)), float(state.get("y_offset_percent", 0.0)))
	_secondary_portrait_anchor.visible = true

func _on_text_gui_input(event: InputEvent) -> void:
	if not _can_advance_current_line():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()
		get_viewport().set_input_as_handled()

func _on_choice_pressed(choice) -> void:
	emit_signal("choice_selected", _get_dialogue_id(), choice.choice_id)
	if choice.end_dialogue:
		_finish_dialogue()
		return
	if choice.next_dialogue != null:
		start_dialogue(choice.next_dialogue)
		return
	if _jump_to_line(choice.next_line_id):
		return
	_advance_default()

func _advance() -> void:
	var line = _get_current_line()
	if line == null:
		_finish_dialogue()
		return
	if line.next_dialogue != null:
		start_dialogue(line.next_dialogue)
		return
	if _jump_to_line(line.next_line_id):
		return
	_advance_default()

func _advance_default() -> void:
	if _dialogue == null:
		_finish_dialogue()
		return
	var next_index: int = _current_index + 1
	if next_index >= _dialogue.lines.size():
		_finish_dialogue()
		return
	_current_index = next_index
	_show_current_line()

func _jump_to_line(line_id: String) -> bool:
	if _dialogue == null or line_id.strip_edges() == "":
		return false
	var index: int = _dialogue.find_line_index(line_id)
	if index == -1:
		return false
	_current_index = index
	_show_current_line()
	return true

func _can_advance_current_line() -> bool:
	var line = _get_current_line()
	return line != null and line.choices.is_empty()

func _get_current_line():
	if _dialogue == null or _current_index < 0 or _current_index >= _dialogue.lines.size():
		return null
	return _dialogue.lines[_current_index]

func _clear_choices() -> void:
	if _choices_center != null:
		_choices_center.visible = false
	for child in choices_container.get_children():
		child.queue_free()

## Журнал реплик — как в визуальных новеллах: список всего сказанного за этот
## диалог (_history), можно открыть в любой момент и прочитать заново, не теряя
## текущее место в разговоре. Закрывается кликом по фону, кнопкой или ESC.
func _show_log() -> void:
	_close_log()
	_log_overlay = ColorRect.new()
	_log_overlay.name = "DialogueLog"
	_log_overlay.color = Color(0.0, 0.0, 0.0, 0.72)
	_log_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_log_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_overlay.z_index = 50
	_log_overlay.gui_input.connect(_on_log_background_input)
	add_child(_log_overlay)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 560)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-450, -280)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_overlay.add_child(panel)

	var root := VBoxContainer.new()
	root.theme_type_variation = &"VBox14"
	panel.add_child(root)

	var title := Label.new()
	title.text = Tr.t("Журнал реплик")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"Label30"
	root.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(860, 420)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	var list := VBoxContainer.new()
	list.theme_type_variation = &"VBox16"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	if _history.is_empty():
		var empty_label := Label.new()
		empty_label.text = Tr.t("Пока ничего не сказано.")
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(empty_label)
	else:
		for entry in _history:
			var entry_box := VBoxContainer.new()
			entry_box.theme_type_variation = &"VBox2"
			var speaker_l := Label.new()
			speaker_l.text = str(entry.get("speaker", ""))
			speaker_l.theme_type_variation = &"Label20"
			speaker_l.add_theme_color_override("font_color", Color(0.83, 0.72, 0.45, 1.0))
			entry_box.add_child(speaker_l)
			var text_l := RichTextLabel.new()
			text_l.bbcode_enabled = false
			text_l.fit_content = true
			text_l.scroll_active = false
			text_l.text = str(entry.get("text", ""))
			text_l.add_theme_font_size_override("normal_font_size", 18)
			entry_box.add_child(text_l)
			list.add_child(entry_box)

	var close_btn := Button.new()
	close_btn.text = Tr.t("Закрыть")
	close_btn.custom_minimum_size = Vector2(200, 50)
	close_btn.theme_type_variation = &"Button20"
	close_btn.pressed.connect(_close_log)
	root.add_child(close_btn)

	await get_tree().process_frame
	scroll.scroll_vertical = int(list.size.y)

func _on_log_background_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_close_log()

func _close_log() -> void:
	if _log_overlay != null and is_instance_valid(_log_overlay):
		_log_overlay.queue_free()
	_log_overlay = null

func _finish_dialogue() -> void:
	_close_log()
	if _root_dialogue != null and _dialogue != _root_dialogue and bool(_root_dialogue.loop_to_root_when_finished):
		start_dialogue(_root_dialogue)
		return
	var dialogue_id := _get_dialogue_id()
	emit_signal("dialogue_closed", dialogue_id)
	queue_free()

func _get_dialogue_id() -> String:
	if _dialogue == null:
		return ""
	if _dialogue.dialogue_id.strip_edges() != "":
		return _dialogue.dialogue_id
	if _dialogue.resource_path != "":
		return _dialogue.resource_path
	return _dialogue.dialogue_name


func _apply_game_cursor(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).mouse_default_cursor_shape = Control.CURSOR_ARROW
	for child in node.get_children():
		_apply_game_cursor(child)


func _on_tree_node_added(node: Node) -> void:
	if node is BaseButton and is_ancestor_of(node):
		(node as BaseButton).mouse_default_cursor_shape = Control.CURSOR_ARROW
