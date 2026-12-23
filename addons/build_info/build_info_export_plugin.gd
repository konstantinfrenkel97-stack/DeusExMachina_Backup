@tool
extends EditorExportPlugin
## При экспорте добавляет в пакет res://build_info.cfg: коммит git (со «*», если есть
## незакоммиченные изменения), дату сборки и версию файла из пресета. Файла нет в исходниках —
## при запуске из редактора BuildInfo показывает «dev».

func _get_name() -> String:
	return "GodmakerBuildInfo"

func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("build", "commit", _git(["rev-parse", "--short", "HEAD"]))
	cfg.set_value("build", "dirty", _git(["status", "--porcelain", "--untracked-files=no"]) != "")
	cfg.set_value("build", "date", Time.get_date_string_from_system())
	cfg.set_value("build", "version", str(ProjectSettings.get_setting("application/config/version", "")))
	add_file("res://build_info.cfg", cfg.encode_to_text().to_utf8_buffer(), false)

func _git(args: Array) -> String:
	var out: Array = []
	var code := OS.execute("git", PackedStringArray(["-C", ProjectSettings.globalize_path("res://")] + args), out, true)
	if code != 0 or out.is_empty():
		return ""
	return str(out[0]).strip_edges()
