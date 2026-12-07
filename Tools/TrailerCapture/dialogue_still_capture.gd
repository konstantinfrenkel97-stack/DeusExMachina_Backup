extends Node
## One dialogue frame for the trailer: Lena and a god (not Zeus) on screen together.
## Same look as dialogue_capture.gd (game-native sizes, black campaign bottom bar).
## The lines are shown in order so the god's portrait stays on screen beside Lena:
##   ... dialogue_still_capture.tscn -- --capture-size=3840x2160
##       --dialogue=res://Dialogues/Gods_dialogue/Thor_dialogue_1.tres --lines=intro_action,open_door_5

var player: DialoguePlayer
var dialogue: DialogueResource


func _ready() -> void:
	preload("res://Tools/TrailerCapture/capture_window.gd").apply()
	Localization.set_language("ru")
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
	get_viewport().gui_disable_input = true
	dialogue = load(_arg("--dialogue=", "res://Dialogues/Gods_dialogue/Thor_dialogue_1.tres"))
	player.start_dialogue(dialogue)

	for line_id in _arg("--lines=", "intro_action,open_door_5").split(","):
		await get_tree().create_timer(0.4).timeout
		player._current_index = dialogue.find_line_index(line_id)
		player._show_current_line()
	# Let the last line finish appearing before the frame that goes into the trailer.
	await get_tree().create_timer(1.5).timeout
	get_tree().quit()


func _arg(prefix: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback
