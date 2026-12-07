extends Control

const FIRST_DIALOGUE_PATH := "res://Dialogues/Introduction/First_dialogue.tres"
const SECOND_DIALOGUE_PATH := "res://Dialogues/Introduction/Second_intro_dialogue.tres"
const THIRD_DIALOGUE_PATH := "res://Dialogues/Introduction/Third_intro_dialogue.tres"
const FIND_GARDEN_DIALOGUE_PATH := "res://Dialogues/Instructions/Find_garden_of_creation.tres"
const CAMPAIGN_SCREEN_PATH := "res://Campaign/campaign_screen.tscn"
const BG_WORLD := "res://Background/World.png"
const BG_CAMPAIGN := "res://Background/Campaign_Background.png"
const BG_LIBRARY := "res://Background/Library.png"
const BG_LIBRARY_INSIDE := "res://Background/Library_inside.png"
# Заставка «Новой игры»: Library держится INTRO_HOLD, за INTRO_FADE плавно сменяется
# на Library_inside, ещё через INTRO_AFTER_FADE начинается стартовый диалог (на том же фоне).
const INTRO_HOLD := 1.5
const INTRO_FADE := 1.0
const INTRO_AFTER_FADE := 1.0
## Заставка между первым и вторым стартовыми диалогами: затемнение до чёрного (музыка
## меню затихает), из темноты медленно проявляется лого, пауза, лого гаснет — и сразу
## второй диалог (вместе с ним начинается «Danger»).
const LOGO_PATH := "res://Godmaker_Logo.png"
const LOGO_TO_BLACK := 1.5
const LOGO_FADE_IN := 3.0
const LOGO_HOLD := 1.5
const LOGO_FADE_OUT := 1.5
const LOGO_WIDTH_RATIO := 0.55
const MENU_BG_COLOR := Color(0.0, 0.0, 0.0, 1.0)
const MENU_BTN_HOVER_COLOR := Color(0.02, 0.017, 0.012, 1.0)
const MENU_BTN_PRESSED_COLOR := Color(0.045, 0.034, 0.018, 1.0)

const SettingsPanel := preload("res://Settings/settings_panel.gd")

var _dialog_overlay: Control
var _settings_panel: Control
var _intro_playing := false

func _ready() -> void:
	# «Danger» (MusicManager) в главном меню не звучит — например, после выхода сюда из кампании.
	MusicManager.stop_danger()
	# Музыка меню идёт по шине "Music" (её создаёт GameSettings), чтобы ползунок музыки работал.
	$MusicPlayer.bus = "Music"
	$MusicPlayer.finished.connect(func(): $MusicPlayer.play())
	var menu = $Center/VBoxContainer
	for btn in menu.get_children():
		btn.custom_minimum_size = Vector2(254, 58)
		btn.add_theme_font_size_override("font_size", 32)
		btn.add_theme_stylebox_override("normal", _make_menu_btn_style(MENU_BG_COLOR))
		btn.add_theme_stylebox_override("hover", _make_menu_btn_style(MENU_BTN_HOVER_COLOR))
		btn.add_theme_stylebox_override("pressed", _make_menu_btn_style(MENU_BTN_PRESSED_COLOR))
		btn.add_theme_stylebox_override("focus", _make_menu_btn_style(MENU_BG_COLOR))
		btn.add_theme_color_override("font_color", Color(0.94, 0.91, 0.84, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.78, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.86, 0.55, 1.0))
		btn.add_theme_color_override("font_focus_color", Color(0.94, 0.91, 0.84, 1.0))
	menu.add_theme_constant_override("separation", 1)
	_add_build_info_label()
	menu.get_node("NewGameButton").pressed.connect(_on_new_game_pressed)
	menu.get_node("LoadButton").pressed.connect(_on_load_pressed)
	menu.get_node("BattleButton").pressed.connect(_on_battle_button_pressed)
	menu.get_node("SettingsButton").pressed.connect(_on_settings_button_pressed)
	menu.get_node("ExitButton").pressed.connect(_on_exit_button_pressed)

## Мелкая надпись версии/коммита в правом нижнем углу (см. Scripts/build_info.gd) —
## чтобы по одному только .exe можно было понять, из какого коммита он собран,
## и не путать раздаваемую сборку с текущим состоянием исходников.
func _add_build_info_label() -> void:
	var label := Label.new()
	label.text = BuildInfo.label_text()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.55))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("outline_size", 3)
	label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.position -= Vector2(10, 8)
	add_child(label)


func _make_menu_btn_style(bg: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.corner_radius_top_left = 0
	style.corner_radius_top_right = 0
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_color = Color(0.62, 0.49, 0.28, 1.0)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style

func _on_new_game_pressed() -> void:
	if DialogueManager.is_active() or _intro_playing:
		return
	CampaignState.reset_all()
	if ResourceLoader.exists(FIRST_DIALOGUE_PATH):
		_play_new_game_intro()
		return
	_open_campaign_screen()

func _play_new_game_intro() -> void:
	_intro_playing = true
	# Слой чуть ниже диалогового (DialogueManager.DIALOGUE_CANVAS_LAYER), поверх меню;
	# чёрная подложка с MOUSE_FILTER_STOP не даёт нажать кнопки меню во время заставки.
	var layer := CanvasLayer.new()
	layer.name = "NewGameIntro"
	layer.layer = DialogueManager.DIALOGUE_CANVAS_LAYER - 1
	add_child(layer)
	var blocker := ColorRect.new()
	blocker.color = Color.BLACK
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(blocker)
	layer.add_child(_make_intro_background(BG_LIBRARY))
	var inside := _make_intro_background(BG_LIBRARY_INSIDE)
	inside.modulate.a = 0.0
	layer.add_child(inside)
	var tween := create_tween()
	tween.tween_interval(INTRO_HOLD)
	tween.tween_property(inside, "modulate:a", 1.0, INTRO_FADE)
	tween.tween_interval(INTRO_AFTER_FADE)
	tween.tween_callback(_start_first_dialogue.bind(layer))

## Растягивается так же, как фон диалога (DialogueManager._set_background), чтобы
## переход от заставки к стартовому диалогу был без скачка картинки.
func _make_intro_background(path: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(path):
		rect.texture = load(path) as Texture2D
	return rect

func _start_first_dialogue(intro_layer: CanvasLayer) -> void:
	if DialogueManager.dialogue_finished.is_connected(_on_first_dialogue_finished):
		DialogueManager.dialogue_finished.disconnect(_on_first_dialogue_finished)
	DialogueManager.dialogue_finished.connect(_on_first_dialogue_finished, CONNECT_ONE_SHOT)
	DialogueManager.show_dialogue_path(FIRST_DIALOGUE_PATH, BG_LIBRARY_INSIDE)
	if is_instance_valid(intro_layer):
		intro_layer.queue_free()
	_intro_playing = false

func _on_first_dialogue_finished(_dialogue_id: String) -> void:
	_play_logo_interlude()

func _play_logo_interlude() -> void:
	_intro_playing = true
	var layer := CanvasLayer.new()
	layer.name = "LogoInterlude"
	layer.layer = DialogueManager.DIALOGUE_CANVAS_LAYER - 1
	add_child(layer)
	# Та же картинка, что была фоном первого диалога, — затемнение идёт от неё, без скачка.
	layer.add_child(_make_intro_background(BG_LIBRARY_INSIDE))
	var black := ColorRect.new()
	black.color = Color(0.0, 0.0, 0.0, 0.0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(black)
	var logo := TextureRect.new()
	logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side_margin: float = get_viewport().get_visible_rect().size.x * (1.0 - LOGO_WIDTH_RATIO) * 0.5
	logo.offset_left = side_margin
	logo.offset_right = -side_margin
	if ResourceLoader.exists(LOGO_PATH):
		logo.texture = load(LOGO_PATH) as Texture2D
	logo.modulate.a = 0.0
	layer.add_child(logo)
	var music: AudioStreamPlayer = $MusicPlayer
	var start_db: float = music.volume_db
	var tween := create_tween()
	tween.tween_property(black, "color:a", 1.0, LOGO_TO_BLACK)
	tween.parallel().tween_property(music, "volume_db", -40.0, LOGO_TO_BLACK)
	tween.tween_callback(func():
		music.stop()
		music.volume_db = start_db
	)
	tween.tween_property(logo, "modulate:a", 1.0, LOGO_FADE_IN)
	tween.tween_interval(LOGO_HOLD)
	tween.tween_property(logo, "modulate:a", 0.0, LOGO_FADE_OUT)
	tween.tween_callback(_on_logo_interlude_finished.bind(layer))

func _on_logo_interlude_finished(layer: CanvasLayer) -> void:
	# «Danger» начинается вместе со вторым диалогом; чёрный слой убираем уже после того,
	# как диалог (со своим фоном) появился поверх — без кадра с главным меню.
	MusicManager.play_danger()
	_play_second_dialogue()
	_intro_playing = false
	if is_instance_valid(layer):
		layer.queue_free.call_deferred()

func _play_second_dialogue() -> void:
	if ResourceLoader.exists(SECOND_DIALOGUE_PATH):
		if DialogueManager.dialogue_finished.is_connected(_on_second_dialogue_finished):
			DialogueManager.dialogue_finished.disconnect(_on_second_dialogue_finished)
		DialogueManager.dialogue_finished.connect(_on_second_dialogue_finished, CONNECT_ONE_SHOT)
		DialogueManager.show_dialogue_path(SECOND_DIALOGUE_PATH, BG_WORLD)
		return
	call_deferred("_play_third_dialogue")

func _on_second_dialogue_finished(_dialogue_id: String) -> void:
	call_deferred("_play_third_dialogue")

func _play_third_dialogue() -> void:
	if ResourceLoader.exists(THIRD_DIALOGUE_PATH):
		if DialogueManager.dialogue_finished.is_connected(_on_third_dialogue_finished):
			DialogueManager.dialogue_finished.disconnect(_on_third_dialogue_finished)
		DialogueManager.dialogue_finished.connect(_on_third_dialogue_finished, CONNECT_ONE_SHOT)
		DialogueManager.show_dialogue_path(THIRD_DIALOGUE_PATH, BG_CAMPAIGN)
		return
	call_deferred("_open_campaign_screen")

func _on_third_dialogue_finished(_dialogue_id: String) -> void:
	call_deferred("_play_find_garden_dialogue")

func _play_find_garden_dialogue() -> void:
	if ResourceLoader.exists(FIND_GARDEN_DIALOGUE_PATH):
		if DialogueManager.dialogue_finished.is_connected(_on_find_garden_dialogue_finished):
			DialogueManager.dialogue_finished.disconnect(_on_find_garden_dialogue_finished)
		DialogueManager.dialogue_finished.connect(_on_find_garden_dialogue_finished, CONNECT_ONE_SHOT)
		DialogueManager.show_dialogue_path(FIND_GARDEN_DIALOGUE_PATH, BG_CAMPAIGN)
		return
	call_deferred("_open_campaign_screen")

func _on_find_garden_dialogue_finished(_dialogue_id: String) -> void:
	call_deferred("_open_campaign_screen")

func _open_campaign_screen() -> void:
	get_tree().change_scene_to_file(CAMPAIGN_SCREEN_PATH)

func _on_load_pressed() -> void:
	_show_load_dialog()

func _on_battle_button_pressed() -> void:
	get_tree().change_scene_to_file("res://battle_setup.tscn")

func _on_settings_button_pressed() -> void:
	if _settings_panel != null and is_instance_valid(_settings_panel):
		return
	_close_dialog()
	_settings_panel = SettingsPanel.new()
	_settings_panel.close_requested.connect(_close_settings)
	add_child(_settings_panel)

func _close_settings() -> void:
	if _settings_panel != null and is_instance_valid(_settings_panel):
		_settings_panel.queue_free()
	_settings_panel = null

func _on_exit_button_pressed() -> void:
	get_tree().quit()

func _show_load_dialog() -> void:
	_close_dialog()
	_dialog_overlay = Control.new()
	_dialog_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog_overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0, 0, 0, 0.6)
	_dialog_overlay.add_child(bg)

	var wrapper := CenterContainer.new()
	wrapper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog_overlay.add_child(wrapper)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500, 400)
	wrapper.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(vb)

	var title := Label.new()
	title.text = "Загрузить кампанию"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	vb.add_child(title)

	vb.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(460, 260)
	vb.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	var slots := SaveSystem.get_save_slots()
	if slots.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Нет сохранений"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 20)
		list.add_child(empty_lbl)
	else:
		for slot_info in slots:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)

			var info_btn := Button.new()
			info_btn.text = "«%s»\n%s | Богов: %d" % [slot_info["slot"], slot_info["timestamp"], slot_info["gods_count"]]
			info_btn.add_theme_font_size_override("font_size", 16)
			info_btn.custom_minimum_size = Vector2(320, 50)
			info_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT

			var load_btn := Button.new()
			load_btn.text = "Загрузить"
			load_btn.custom_minimum_size = Vector2(110, 50)
			load_btn.add_theme_font_size_override("font_size", 16)

			row.add_child(info_btn)
			row.add_child(load_btn)
			list.add_child(row)

			var slot_name: String = slot_info["slot"]
			var do_load := func():
				var ok := SaveSystem.load_game(slot_name)
				if ok:
					_close_dialog()
					get_tree().change_scene_to_file(CAMPAIGN_SCREEN_PATH)
				else:
					push_warning("Не удалось загрузить: " + slot_name)
			load_btn.pressed.connect(do_load)
			info_btn.pressed.connect(load_btn.pressed.emit)

	var cancel_btn := Button.new()
	cancel_btn.text = "Отмена"
	cancel_btn.custom_minimum_size = Vector2(140, 44)
	cancel_btn.add_theme_font_size_override("font_size", 18)
	cancel_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel_btn.pressed.connect(_close_dialog)
	vb.add_child(cancel_btn)

	add_child(_dialog_overlay)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if _settings_panel != null and is_instance_valid(_settings_panel):
			_close_settings()
			get_viewport().set_input_as_handled()
			return
		if _dialog_overlay != null and is_instance_valid(_dialog_overlay):
			_close_dialog()
			var viewport := get_viewport()
			if viewport != null:
				viewport.set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_close_dialog()

func _close_dialog() -> void:
	if _dialog_overlay != null and is_instance_valid(_dialog_overlay):
		_dialog_overlay.queue_free()
		_dialog_overlay = null
