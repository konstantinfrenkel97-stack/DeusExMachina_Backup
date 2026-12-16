extends Node
## Не тест — утилита для снимков; раннер её не запускает.
static func test_cases(_full: bool, _jobs: int) -> Array: return []
## Скриншоты настоящих реплик: DialogueManager.show_dialogue_path(путь, фон), листание
## настоящим _advance() до нужных индексов. Аргументы: --dialogue=res://... --bg=res://...
## --at=3,4,19 --out=/tmp/dlg
var dialogue := ""
var bg := ""
var at: Array = []
var out := "/tmp/dlg"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dialogue="): dialogue = a.trim_prefix("--dialogue=")
		if a.begins_with("--bg="): bg = a.trim_prefix("--bg=")
		if a.begins_with("--at="): at = Array(a.trim_prefix("--at=").split(",")).map(func(x): return int(x))
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	call_deferred("_run")

func _run() -> void:
	DialogueManager.show_dialogue_path(dialogue, bg)
	for i in 5: await get_tree().process_frame
	var p = DialogueManager._player
	var maxi_at: int = at.max() if not at.is_empty() else 0
	while DialogueManager.is_active() and p._current_index <= maxi_at:
		if at.has(p._current_index):
			for i in 3: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var path := "%s_%02d.png" % [out, p._current_index]
			get_viewport().get_texture().get_image().save_png(path)
			print("SHOT ", path, " speaker=", p.speaker_label.text, " text=", p.body_label.text.left(40))
		var idx: int = p._current_index
		p._advance()
		for i in 2: await get_tree().process_frame
		if not DialogueManager.is_active() or p._current_index == idx: break
	get_tree().quit(0)
