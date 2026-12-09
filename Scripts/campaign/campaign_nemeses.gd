extends RefCounted
class_name CampaignNemeses

## Немезиды локаций (код-ревью п.6): поиск немезидов локации, побеждённые, отложенные
## баффы и эффекты для боя с немезидом. Выделено из CampaignState; доступ —
## CampaignState.nemeses. Сохраняемые данные (defeated_nemeses, pending_nemesis_buffs,
## pending_nemesis_enemy_effects) остаются полями CampaignState (SAVED_FIELDS).

var _c  # CampaignState

func _init(campaign) -> void:
	_c = campaign

## location_id (как в CombatManager.selected_location_id / battle_setup.gd::LOCATIONS)
## → папка с врагами этой локации. Нужна, чтобы найти немезидов данной локации
## (CharacterResource.is_nemesis) без обращения к battle_setup.gd (сценовый скрипт).
const LOCATION_ENEMY_DIRS := {
	"helheim": "res://Enemies/Dungeon/Helheim/",
	"hell": "res://Enemies/Dungeon/Hell/",
	"tunnels": "res://Enemies/Dungeon/Tunnels/",
	"clouds": "res://Enemies/Sky/Clouds/",
	"stars": "res://Enemies/Sky/Stars/",
	"mountains": "res://Enemies/Sky/Mountains/",
	"arena": "res://Enemies/Civilization/Arena/",
	"castle": "res://Enemies/Civilization/Castle/",
	"desert": "res://Enemies/Civilization/Desert/",
	"depths": "res://Enemies/Sea/Depths/",
	"island": "res://Enemies/Sea/Islands/",
	"ships": "res://Enemies/Sea/Ships/",
	"jungle": "res://Enemies/Forest/Jungle/",
	"garden": "res://Enemies/Forest/Garden/",
	"swamp": "res://Enemies/Forest/Marsh/",
}

## location_id → отдельная папка с немезидами этой локации (заведена отдельно от
## LOCATION_ENEMY_DIRS/Enemies — так их проще держать обособленно от обычных врагов;
## названия и написание локаций здесь могут отличаться от Enemies, папки уже расставлены
## художником). Локация без записи здесь просто не сканируется — не ошибка.
const LOCATION_NEMESIS_DIRS := {
	"helheim": "res://Nemesis/Dungeon/Helheim/",
	"castle": "res://Nemesis/Civilization/Castle/",
	"desert": "res://Nemesis/Civilization/Desert/",
	"ships": "res://Nemesis/Sea/Ships/",
	"depths": "res://Nemesis/Sea/Depths/",
	"island": "res://Nemesis/Sea/Islands/",
	"mountains": "res://Nemesis/Sky/Mountains/",
}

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
	var enemy_dir: String = str(LOCATION_ENEMY_DIRS.get(location_id, ""))
	if enemy_dir != "":
		_collect_nemesis_entries(enemy_dir, found)
	var nemesis_dir: String = str(LOCATION_NEMESIS_DIRS.get(location_id, ""))
	if nemesis_dir != "":
		_collect_nemesis_entries(nemesis_dir, found)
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
