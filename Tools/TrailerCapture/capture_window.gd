extends RefCounted
## Capture size for the trailer scenes. GameSettings restores the player's saved window
## (1280x720 windowed) on startup, which overrides Godot's --resolution, so the capture
## scenes call apply() first. Usage:
##   Godot --write-movie out/frame.png res://Tools/TrailerCapture/battle_capture.tscn -- --capture-size=3840x2160
## The project stretches with canvas_items, so a bigger window renders the same layout
## natively at that resolution instead of upscaling a 720p frame.


static func apply() -> void:
	var size := _requested_size()
	if size == Vector2i.ZERO:
		return
	if DisplayServer.screen_get_size() == size:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(size)
	print("Trailer capture window: requested %s, screen %s, window %s" % [
		size, DisplayServer.screen_get_size(), DisplayServer.window_get_size()])


static func _requested_size() -> Vector2i:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-size="):
			var parts := arg.trim_prefix("--capture-size=").split("x")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				return Vector2i(int(parts[0]), int(parts[1]))
	return Vector2i.ZERO
