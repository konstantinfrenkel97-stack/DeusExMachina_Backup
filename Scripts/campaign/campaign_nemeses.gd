extends RefCounted
class_name CampaignNemeses

## Немезиды локаций (код-ревью п.6): поиск немезидов локации, побеждённые, отложенные
## баффы и эффекты для боя с немезидом. Выделено из CampaignState; доступ —
## CampaignState.nemeses. Сохраняемые данные (defeated_nemeses, pending_nemesis_buffs,
## pending_nemesis_enemy_effects) остаются полями CampaignState (SAVED_FIELDS).

var _c: Campaign  # CampaignState (автозагрузка)

func _init(campaign: Campaign) -> void:
	_c = campaign

func is_nemesis_defeated(path: String) -> bool:
	return _c.defeated_nemeses.has(path.strip_edges())

## Отмечает немезида побеждённым (не повторяется, если уже отмечен).
func mark_nemesis_defeated(path: String) -> void:
	var clean := path.strip_edges()
	if clean != "" and not _c.defeated_nemeses.has(clean):
		_c.defeated_nemeses.append(clean)

## Пути ко всем немезидам локации, отсортированные по nemesis_order (по возрастанию).
func get_location_nemesis_paths(location_id: String) -> Array[String]:
	var out: Array[String] = []
	var found: Array = []
	var loc := Locations.find(StringName(location_id))
	if loc == null:
		return out
	if loc.enemy_dir != "":
		_collect_nemesis_entries(loc.enemy_dir, found)
	if loc.nemesis_dir != "":
		_collect_nemesis_entries(loc.nemesis_dir, found)
	found.sort_custom(func(a, b): return int(a["order"]) < int(b["order"]))
	for entry in found:
		out.append(str(entry["path"]))
	return out

func _collect_nemesis_entries(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not file_name.begins_with("."):
			var child_path := dir_path.path_join(file_name)
			if dir.current_is_dir():
				_collect_nemesis_entries(child_path, out)
			elif file_name.get_extension().to_lower() == "tres":
				var res = load(child_path)
				if res is CharacterResource and res.is_nemesis:
					out.append({"path": child_path, "order": res.nemesis_order})
		file_name = dir.get_next()
	dir.list_dir_end()

## Путь к ближайшему непобеждённому немезиду локации ("" если все побеждены или их нет).
func get_next_nemesis_path(location_id: String) -> String:
	for path in get_location_nemesis_paths(location_id):
		if not is_nemesis_defeated(path):
			return path
	return ""

## Регистрирует отложенный бафф (величие и/или характеристика по BuffEntry.Stat) для
## бога god_path на бой с ближайшим непобеждённым немезидом локации location_id
## (см. pending_nemesis_buffs). buff_stat = -1, если баффа характеристики нет.
func add_pending_nemesis_buff(location_id: String, god_path: String, majesty_delta: int, buff_stat: int = -1, buff_value: int = 0, buff_duration: int = -1) -> void:
	if location_id.strip_edges() == "" or god_path.strip_edges() == "":
		return
	if majesty_delta == 0 and buff_stat < 0:
		return
	_c.pending_nemesis_buffs.append({
		"location_id": location_id.strip_edges(),
		"god_path": god_path.strip_edges(),
		"majesty_delta": majesty_delta,
		"buff_stat": buff_stat,
		"buff_value": buff_value,
		"buff_duration": buff_duration,
	})

func add_pending_nemesis_enemy_effect(location_id: String, kind: String, value: float = 0.0, extra: Dictionary = {}) -> void:
	if location_id.strip_edges() == "" or kind == "":
		return
	var entry := {
		"location_id": location_id.strip_edges(),
		"kind": kind,
		"value": value,
	}
	entry.merge(extra)
	_c.pending_nemesis_enemy_effects.append(entry)
