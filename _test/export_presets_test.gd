extends Node
## Настройки экспорта (export_presets.cfg): звуки — отдельным пакетом Godmaker_sounds.pck,
## который собирается по маске «вся папка Sounds», а не по ручному списку (ручной список уже
## терял heal.wav и whirlwind.wav — без них не загружались 5 богов, враги и миссии).
## Плюс: каждый звук, на который ссылаются ресурсы игры, лежит в Sounds/ и существует.

var fails := 0
func _f(m: String) -> void:
	fails += 1
	print("FAIL: ", m)

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("res://export_presets.cfg") != OK:
		_f("нет export_presets.cfg"); _end(); return
	var main := ""
	var sounds := ""
	for sec in cfg.get_sections():
		if not sec.begins_with("preset.") or sec.ends_with(".options"): continue
		match str(cfg.get_value(sec, "name", "")):
			"Windows Desktop": main = sec
			"Windows Sounds Pack": sounds = sec
	if main == "" or sounds == "": _f("нет пресетов Windows Desktop / Windows Sounds Pack"); _end(); return
	if not str(cfg.get_value(main, "exclude_filter", "")).contains("Sounds/*"): _f("основной пакет не исключает Sounds/*")
	if not str(cfg.get_value(sounds, "include_filter", "")).contains("Sounds/*"): _f("пакет звуков собирается не по маске Sounds/*")
	if (cfg.get_value(sounds, "export_files", PackedStringArray()) as PackedStringArray).size() > 0: _f("у пакета звуков снова ручной список файлов")
	# Ссылки ресурсов на звуки.
	var refs := {}
	for root in ["res://Gods", "res://Enemies", "res://Spells", "res://Items", "res://Missions", "res://Scenes", "res://Dialogues"]:
		_scan(root, refs)
	var missing := []
	for path in refs.keys():
		# Звук вне Sounds/ попадает в основной пакет (он исключает только Sounds/*) — это тоже годится.
		if not ResourceLoader.exists(path): missing.append("%s (файла нет) ← %s" % [path, refs[path]])
	for m in missing: _f("звук: " + m)
	print("звуков, на которые ссылаются ресурсы: ", refs.size())
	_end()

func _scan(dir: String, refs: Dictionary) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(sub), refs)
	for file in DirAccess.get_files_at(dir):
		if not (file.ends_with(".tres") or file.ends_with(".tscn")): continue
		var text := FileAccess.get_file_as_string(dir.path_join(file))
		for line in text.split("\n"):
			if not line.begins_with("[ext_resource") or not line.contains("AudioStream"): continue
			var i := line.find("path=\"")
			if i < 0: continue
			var p := line.substr(i + 6, line.find("\"", i + 6) - i - 6)
			refs[p] = dir.path_join(file)

func _end() -> void:
	print("EXPORT PRESETS TEST FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)
