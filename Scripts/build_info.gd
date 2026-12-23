extends RefCounted
class_name BuildInfo

## Версия сборки: мелкий текст в углу главного меню (main_menu.gd) и строка в логе при старте —
## чтобы по exe было видно, из какого коммита он собран.
## Данные вписывает сам экспорт (addons/build_info: res://build_info.cfg — коммит git,
## «*» при незакоммиченных изменениях, дата сборки). Руками ничего обновлять не нужно.
## При запуске из редактора файла нет — показывается «dev».

const BUILD_FILE := "res://build_info.cfg"

static var _cache: Dictionary = {}

static func info() -> Dictionary:
	if _cache.is_empty():
		_cache = {"commit": "dev", "dirty": false, "date": "", "version": ""}
		var cfg := ConfigFile.new()
		if FileAccess.file_exists(BUILD_FILE) and cfg.load(BUILD_FILE) == OK:
			for key in _cache.keys():
				_cache[key] = cfg.get_value("build", key, _cache[key])
	return _cache

static func label_text() -> String:
	var i := info()
	var parts: Array[String] = ["Godmaker"]
	if str(i["version"]) != "":
		parts.append(str(i["version"]))
	var commit := str(i["commit"]) if str(i["commit"]) != "" else "?"
	parts.append(commit + ("*" if i["dirty"] else ""))
	if str(i["date"]) != "":
		parts.append(str(i["date"]))
	return " · ".join(parts)
