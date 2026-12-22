class_name GameRegistry
extends RefCounted
## Ссылки на ресурсы игры по неизменяемому id (поле `id` в AbilityResource, SpellResource,
## CharacterResource, ItemResource, EssenceResource, MissionResource, ThoughtsResource).
##
## Правило проекта: логика, сохранения и сравнения работают только с id. Текст (name,
## unit_name, spell_name…) — только для показа игроку и переводится в момент показа.
## Поэтому выбранный язык никак не влияет на механику.
##
## id выдаёт Tools/ids/assign_ids.py; он же пишет индекс id → файл (Scripts/resource_ids.gd).

static var _cache: Dictionary = {}


static func has(id: StringName) -> bool:
	return ResourceIds.PATHS.has(id)


static func kind_of(id: StringName) -> StringName:
	return ResourceIds.KINDS.get(id, &"")


static func path_of(id: StringName) -> String:
	return str(ResourceIds.PATHS.get(id, ""))


static var _id_by_path: Dictionary = {}

## Сбросить кэши (ресурсы и обратный индекс путей) — после переимпорта ресурсов в редакторе
## или в тестах, которым нужен «холодный» реестр. Следующие обращения загрузят всё заново.
static func clear() -> void:
	_cache.clear()
	_id_by_path.clear()

## id ресурса по пути к файлу; &"" — если по этому пути нет ресурса из реестра.
static func id_of_path(path: String) -> StringName:
	if _id_by_path.is_empty():
		for id in ResourceIds.PATHS:
			_id_by_path[ResourceIds.PATHS[id]] = id
	return _id_by_path.get(path, &"")


## Исходный ресурс по id (общий для всех, не менять!). Пусто — если id неизвестен.
static func get_resource(id: StringName) -> Resource:
	if id == &"":
		return null
	if _cache.has(id):
		return _cache[id]
	var path := path_of(id)
	var res: Resource = load(path) if path != "" else null
	_cache[id] = res
	return res


## id ресурса (или его копии: duplicate() сохраняет поле id).
static func id_of(res: Resource) -> StringName:
	if res == null:
		return &""
	var v: Variant = res.get("id")
	return StringName(v) if v != null else &""


## Имя для показа на текущем языке. Пусто — если id не ресурс.
static func display_name(id: StringName) -> String:
	var res := get_resource(id)
	if res == null:
		return ""
	if res.has_method("get_display_name"):
		return str(res.call("get_display_name"))
	var n: Variant = res.get("name")
	return Tr.t(str(n)) if n != null else ""


## Все id нужного вида (ability, spell, character, item, essence).
static func ids_of_kind(kind: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for k in ResourceIds.KINDS:
		if ResourceIds.KINDS[k] == kind:
			out.append(k)
	return out
