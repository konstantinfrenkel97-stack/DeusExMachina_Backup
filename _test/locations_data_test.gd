extends Node
## Локации — один источник правды (код-ревью «Состояние между экранами»): ресурсы
## Locations/<id>.tres. Быстрая проверка данных и кода (без запуска сцен):
##  - у каждой локации есть все файлы, на которые она ссылается (фоны, двери, музыка, папки
##    врагов), бог-хозяин и миссии существуют, и миссии указывают обратно на эту локацию;
##  - у всех миссий задана локация;
##  - двери на экране Ворот и места в списке выбора боя не повторяются;
##  - в коде игры id локации не пишется строкой ("garden") — только Locations.GARDEN.

const IDS := ["helheim", "hell", "tunnels", "clouds", "stars", "mountains", "arena", "castle",
	"desert", "depths", "island", "ships", "jungle", "garden", "swamp", "book"]

var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready() -> void:
	_check_resources()
	_check_missions()
	_check_code()
	_check_creation()
	print("LOCATIONS DATA TEST FAILS=", fails)
	get_tree().quit(0)

func _check_resources() -> void:
	var all := Locations.all()
	if all.size() != IDS.size(): _f("локаций %d, ожидалось %d" % [all.size(), IDS.size()])
	var doors := {}
	var orders := {}
	for loc in all:
		var id := String(loc.id)
		if not IDS.has(id): _f("неизвестная локация " + id)
		if loc.resource_path != "res://Locations/%s.tres" % id: _f("%s: файл %s" % [id, loc.resource_path])
		for field in ["background_path", "fog_background_path", "mission_choice_background_path", "door_path",
				"door_open_path", "battle_music_path", "non_battle_music_path"]:
			var p: String = loc.get(field)
			if p != "" and not ResourceLoader.exists(p): _f("%s.%s: нет файла %s" % [id, field, p])
		for field in ["enemy_dir", "nemesis_dir"]:
			var d: String = loc.get(field)
			if d != "" and not DirAccess.dir_exists_absolute(d): _f("%s.%s: нет папки %s" % [id, field, d])
		if loc.battle_list_order >= 0:
			if loc.background_path == "" or loc.enemy_dir == "": _f(id + ": нет фона или папки врагов")
			if orders.has(loc.battle_list_order): _f("%s: место в списке боя занято %s" % [id, orders[loc.battle_list_order]])
			orders[loc.battle_list_order] = id
		if loc.door_order >= 0:
			if loc.door_path == "" or loc.door_open_path == "": _f(id + ": нет картинки двери")
			if doors.has(loc.door_order): _f("%s: место двери занято %s" % [id, doors[loc.door_order]])
			doors[loc.door_order] = id
			if loc.host_god_id == &"" or not GameRegistry.has(loc.host_god_id): _f(id + ": нет бога-хозяина")
		for mid in loc.mission_ids:
			var m := GameRegistry.get_resource(mid) as MissionResource
			if m == null: _f("%s: миссии %s нет" % [id, mid]); continue
			if m.location != loc: _f("%s: миссия %s указывает на локацию %s" % [id, mid, m.get_location_id()])
		if Locations.find(loc.id) != loc: _f(id + ": find() вернул другой объект")
		if loc.get_display_name() == "": _f(id + ": пустое название")
	if doors.size() != 15: _f("дверей %d, ожидалось 15" % doors.size())

func _check_missions() -> void:
	for id in GameRegistry.ids_of_kind(&"mission"):
		var m := GameRegistry.get_resource(id) as MissionResource
		if m != null and m.location == null: _f("миссия %s без локации" % id)

## Сад творения: 5 эссенций, у каждого из 15 богов свой рецепт, пары не повторяются.
func _check_creation() -> void:
	var ess := Essences.creation_list()
	if ess.size() != 5: _f("эссенций творения %d, ожидалось 5" % ess.size())
	var gods := {}
	for a in ess.size():
		for b in range(a, ess.size()):
			var g := Essences.creation_result(ess[a].resource_path, ess[b].resource_path)
			if g == "": _f("нет бога для %s + %s" % [ess[a].short_name, ess[b].short_name]); continue
			if gods.has(g): _f("%s творится двумя рецептами" % g)
			gods[g] = true
			if Essences.creation_result(ess[b].resource_path, ess[a].resource_path) != g: _f("рецепт зависит от порядка: " + g)
	if gods.size() != 15: _f("богов из рецептов %d, ожидалось 15" % gods.size())

func _check_code() -> void:
	var re := RegEx.create_from_string('"(' + "|".join(IDS) + ')"')
	var files: Array[String] = []
	_walk("res://", files)
	var scanned := 0
	for f in files:
		if f.begins_with("res://_test/") or f.begins_with("res://Tools/") or f == "res://Scripts/locations.gd" \
				or f == "res://Scripts/resource_ids.gd":
			continue
		scanned += 1
		var lines := FileAccess.get_file_as_string(f).split("\n")
		for i in lines.size():
			var code: String = lines[i].split("#")[0]
			if re.search(code):
				_f("%s:%d: id локации строкой — нужна константа Locations.*: %s" % [f.trim_prefix("res://"), i + 1, lines[i].strip_edges()])
	print("файлов кода проверено: %d" % scanned)

func _walk(dir: String, out: Array[String]) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or d in ["Trailer_Editable", "Trailer_RU"]: continue
		_walk(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"): out.append(dir.path_join(f))
