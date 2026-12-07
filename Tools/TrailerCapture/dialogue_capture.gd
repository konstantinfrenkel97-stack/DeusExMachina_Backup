extends Node

var player: DialoguePlayer
var dialogue: DialogueResource

func _ready() -> void:
	preload("res://Tools/TrailerCapture/capture_window.gd").apply()
	Localization.set_language("ru")
	# The campaign art is transparent below ~89% of its height; in the game the black
	# campaign bottom bar shows there (campaign_map.gd), not Godot's grey clear colour.
	var bottom_bar := ColorRect.new()
	bottom_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bottom_bar.color = Color.BLACK
	add_child(bottom_bar)
	var background := TextureRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture = load("res://Background/Campaign_Background.png")
	add_child(background)

	player = preload("res://Dialogues/dialogue_player.tscn").instantiate()
	add_child(player)
	# No size or font overrides: the dialogue looks exactly like in the game, and
	# capture_window.gd renders that same layout natively at the capture size.
	# The real mouse must not hover the choice buttons while the window is recorded.
	get_viewport().gui_disable_input = true
	dialogue = load("res://Dialogues/Gods_dialogue/Zeus_dialogue_1.tres")
	player.start_dialogue(dialogue)

	# Three authentic UI states: Zeus' introduction, Lena's answer, then the choice menu.
	await get_tree().create_timer(1.35).timeout
	player._current_index = dialogue.find_line_index("open_door_1")
	player._show_current_line()
	await get_tree().create_timer(1.35).timeout
	player._current_index = dialogue.find_line_index("Zeus_choices_1")
	player._show_current_line()
	await get_tree().create_timer(1.35).timeout
	get_tree().quit()
