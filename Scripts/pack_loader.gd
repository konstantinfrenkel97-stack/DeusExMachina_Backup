extends Node

## Подгрузка дополнительных пакетов экспортированной игры.
##
## Экспорт для Windows разбит на несколько файлов, каждый меньше 400 МБ:
##   Godmaker.exe — движок, Godmaker.pck — игра (грузится движком сам),
##   Godmaker_sounds.pck — музыка и звуки (папка res://Sounds).
## Этот автолоад стоит ПЕРВЫМ в списке автолоадов, поэтому звуки подключаются до
## того, как к ним обратится любой другой код (MusicManager, сцены и т.д.).
## В редакторе и при запуске проекта из папки (--path) пакеты не нужны: файлы и так на диске.

const EXTRA_PACKS: Array[String] = ["Godmaker_sounds.pck"]

func _init() -> void:
	# Перенос сохранений и настроек из старой папки данных — раньше всех, кто читает user://.
	UserDirMigration.run()
	if not OS.has_feature("template"):
		return
	var dir := OS.get_executable_path().get_base_dir()
	for pack_name in EXTRA_PACKS:
		var pack_path := dir.path_join(pack_name)
		if not FileAccess.file_exists(pack_path):
			push_error("PackLoader: не найден файл %s — положите его рядом с Godmaker.exe" % pack_path)
			continue
		# replace_files = false: пакет только добавляет файлы, ничего из основного не заменяет.
		if not ProjectSettings.load_resource_pack(pack_path, false):
			push_error("PackLoader: не удалось подключить %s" % pack_path)
