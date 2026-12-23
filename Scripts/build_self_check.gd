extends RefCounted
class_name BuildSelfCheck
## Проверка собранной игры: Godmaker.exe -- --self-check (или --headless -- --self-check).
## Загружает КАЖДЫЙ ресурс из реестра id (боги, враги, способности, предметы, миссии,
## локации, заклинания, эссенции) и все сцены и диалоги миссий — так, как это делает игра
## в собранном виде (из .pck, через .remap). Ресурс, которому не хватает файла (например,
## звука, не попавшего в пакет), Godot не загружает — это и ловится.
## Отдельно печатает, сколько находит поиск файлов по папкам кодом игры (немезиды, предметы).
## Итог — строка «SELF-CHECK FAILS=N», код выхода 1 при ошибках.

const KINDS: Array[StringName] = [&"character", &"ability", &"item", &"mission", &"location", &"spell", &"essence", &"currency"]
const DIRS: Array[String] = ["res://Scenes", "res://Dialogues", "res://Missions"]

static func requested() -> bool:
	return OS.get_cmdline_user_args().has("--self-check")

static func run(tree: SceneTree) -> void:
	print("SELF-CHECK ", BuildInfo.label_text(), " template=", OS.has_feature("template"))
	var fails: Array[String] = []
	var total := 0
	for kind in KINDS:
		var ok := 0
		for id in GameRegistry.ids_of_kind(kind):
			total += 1
			var path := GameRegistry.path_of(id)
			var res: Resource = load(path) if ResourceLoader.exists(path) else null
			if res == null:
				fails.append("%s %s (%s)" % [kind, id, path])
			else:
				ok += 1
		print("  %-10s загружено %d" % [kind, ok])
	for dir in DIRS:
		var n := 0
		for path in _list_resources(dir):
			total += 1
			if load(path) == null:
				fails.append("file %s" % path)
			else:
				n += 1
		print("  %-16s загружено файлов %d" % [dir, n])
	# Поиск файлов по папкам — как это делает сама игра.
	var nemeses := 0
	for loc in [Locations.HELHEIM, Locations.HELL, Locations.TUNNELS, Locations.CLOUDS, Locations.STARS, Locations.MOUNTAINS, Locations.ARENA, Locations.CASTLE, Locations.DESERT, Locations.DEPTHS, Locations.ISLAND, Locations.SHIPS, Locations.JUNGLE, Locations.GARDEN, Locations.SWAMP]:
		nemeses += CampaignState.nemeses.get_location_nemesis_paths(String(loc)).size()
	var items: Array[String] = []
	Reward.new()._collect_item_paths("res://Items", items)
	print("  поиск кодом игры: немезид %d, предметов для наград %d" % [nemeses, items.size()])
	# Папка данных и сохранения игрока: загружаются ли тем же SaveSystem.load_game, что и в меню.
	print("  папка данных: ", OS.get_user_data_dir(), "  перенос из старой: ", FileAccess.file_exists(UserDirMigration.MARKER))
	for slot in SaveSystem.get_save_slots():
		var slot_name := str(slot.get("slot", slot)) if slot is Dictionary else str(slot)
		var loaded := SaveSystem.load_game(slot_name)
		print("  сохранение «%s»: %s, богов %d" % [slot_name, "загружено" if loaded else "НЕ ЗАГРУЗИЛОСЬ", CampaignState.available_gods.size()])
		if not loaded:
			fails.append("save %s" % slot_name)
	for f in fails:
		print("  FAIL ", f)
	print("SELF-CHECK проверено %d, FAILS=%d" % [total, fails.size()])
	tree.quit(1 if not fails.is_empty() else 0)

## Все .tres/.res в папке и подпапках; в собранной игре — по .remap (ResourceLoader.list_directory).
static func _list_resources(dir: String) -> Array[String]:
	var out: Array[String] = []
	for entry in ResourceLoader.list_directory(dir):
		var path := dir.path_join(entry.trim_suffix("/"))
		if entry.ends_with("/"):
			out.append_array(_list_resources(path))
		elif entry.ends_with(".tres") or entry.ends_with(".res"):
			out.append(path)
	return out
