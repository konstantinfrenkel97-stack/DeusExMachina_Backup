extends RefCounted
class_name UserDirMigration
## Своя папка данных игры (сохранения, настройки): project.godot —
## application/config/use_custom_user_dir = true, custom_user_dir_name = "Godmaker".
## Windows: %APPDATA%\Godmaker. Путь больше не зависит от названия проекта (config/name).
##
## Раньше данные лежали в стандартной папке Godot: %APPDATA%\Godot\app_userdata\Godmaker.
## При первом запуске новой версии всё оттуда копируется в новую папку (логи — нет).
## Старая папка не удаляется. Повторно не копирует: метка MARKER в новой папке.
## Вызывается из PackLoader._init (первый автолоад) — до того, как кто-то прочитает user://.

## Папка Godot по умолчанию: «Godot» на Windows и macOS, «godot» на Linux.
const OLD_APP_SUBDIR := "app_userdata/Godmaker"
const MARKER := "user://.migrated_from_godot_app_userdata"
const SKIP := ["logs", "test_logs", "shader_cache", "vulkan", "objectdb_snapshots", ".godot"]

static func run() -> void:
	if not ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		return
	if FileAccess.file_exists(MARKER):
		return
	var godot_dir := "godot" if OS.get_name() in ["Linux", "FreeBSD", "NetBSD", "OpenBSD", "BSD"] else "Godot"
	var old_dir := OS.get_data_dir().path_join(godot_dir).path_join(OLD_APP_SUBDIR)
	var new_dir := OS.get_user_data_dir()
	var copied := 0
	if old_dir != new_dir and DirAccess.dir_exists_absolute(old_dir):
		copied = _copy_tree(old_dir, new_dir, true)
		print("[UserDirMigration] перенесено файлов: %d (%s → %s)" % [copied, old_dir, new_dir])
	var f := FileAccess.open(MARKER, FileAccess.WRITE)
	if f != null:
		f.store_line("from=%s copied=%d" % [old_dir, copied])

## Копирует дерево; существующие в новой папке файлы не перезаписывает.
static func _copy_tree(src: String, dst: String, top: bool) -> int:
	var n := 0
	DirAccess.make_dir_recursive_absolute(dst)
	for sub in DirAccess.get_directories_at(src):
		if top and SKIP.has(sub):
			continue
		n += _copy_tree(src.path_join(sub), dst.path_join(sub), false)
	for file in DirAccess.get_files_at(src):
		var to := dst.path_join(file)
		if FileAccess.file_exists(to):
			continue
		if DirAccess.copy_absolute(src.path_join(file), to) == OK:
			n += 1
	return n
