class_name SaveRefs
extends RefCounted
## Ссылки на ресурсы в файле сохранения («Храните id или uid»).
##
## Внутри игры ресурсы по-прежнему адресуются путём (res://…), но в файл сохранения пути не
## попадают: перед записью каждый путь заменяется постоянной ссылкой, при загрузке — обратно
## текущим путём. Перенос или переименование файла больше не ломает сохранения и не требует
## новой миграции (как было с таблицей _moved_path_prefixes).
##
##   "id:odin"                     — ресурс из реестра id (боги, враги, способности, предметы,
##                                   эссенции, заклинания, миссии, мысли), см. GameRegistry;
##   "uid://b3x…"                  — прочие ресурсы, у которых есть uid Godot;
##   "id:item.sword#rare"          — хвост после «#» (улучшение артефакта, ItemRef) сохраняется.
##
## Заменяются и значения, и ключи словарей, на любой глубине. Строка без «res://» не трогается.

const ID_PREFIX := "id:"
const UID_PREFIX := "uid://"
const RES_PREFIX := "res://"
const SUFFIX_SEPARATOR := "#"


## Путь → постоянная ссылка (для записи в файл).
static func encode(v: Variant) -> Variant:
	return _walk(v, _encode_string)


## Результат decode(): данные с текущими путями и ссылки, которые разрешить не удалось
## (ресурс удалён из игры). Неразрешённый ключ словаря выброшен вместе с записью (состояние
## удалённого бога и т.п.); значение — "" и в одиночном поле, и в массиве: массив может быть
## позиционным (отряд по линиям, слоты снаряжения), и только модуль знает, список это или
## слоты, — списки выбрасывают "" сами (CampaignState._set_saved_field, MissionRun).
class Decoded:
	var data: Variant
	var unresolved: Array[String] = []


## Постоянная ссылка → текущий путь (после чтения файла).
static func decode(v: Variant) -> Decoded:
	var result := Decoded.new()
	result.data = _walk_decode(v, result.unresolved)
	if result.data == null:
		result.data = ""
	return result


static func _encode_string(s: String) -> String:
	if not s.begins_with(RES_PREFIX):
		return s
	var path := s
	var suffix := ""
	var i := s.find(SUFFIX_SEPARATOR)
	if i >= 0:
		path = s.substr(0, i)
		suffix = s.substr(i)
	var id := GameRegistry.id_of_path(path)
	if id != &"":
		return ID_PREFIX + String(id) + suffix
	var uid := ResourceLoader.get_resource_uid(path)
	if uid != ResourceUID.INVALID_ID:
		return ResourceUID.id_to_text(uid) + suffix
	return s


## null — ссылка не разрешилась (записана в unresolved).
static func _decode_string(s: String, unresolved: Array[String]) -> Variant:
	var is_id := s.begins_with(ID_PREFIX)
	if not is_id and not s.begins_with(UID_PREFIX):
		return s
	var ref := s
	var suffix := ""
	var i := s.find(SUFFIX_SEPARATOR)
	if i >= 0:
		ref = s.substr(0, i)
		suffix = s.substr(i)
	var path := ""
	if is_id:
		path = GameRegistry.path_of(StringName(ref.substr(ID_PREFIX.length())))
	else:
		var uid := ResourceUID.text_to_id(ref)
		if uid != ResourceUID.INVALID_ID and ResourceUID.has_id(uid):
			path = ResourceUID.get_id_path(uid)
	if path == "":
		if not unresolved.has(s):
			unresolved.append(s)
		push_warning("SaveRefs: ресурс из сохранения больше не существует: " + s)
		return null
	return path + suffix


static func _walk_decode(v: Variant, unresolved: Array[String]) -> Variant:
	if v is String or v is StringName:
		return _decode_string(String(v), unresolved)
	if v is Array:
		var out: Array = []
		for item in v:
			var d: Variant = _walk_decode(item, unresolved)
			out.append("" if d == null else d)
		return out
	if v is Dictionary:
		var out: Dictionary = {}
		for key in v:
			var k: Variant = key
			if key is String or key is StringName:
				k = _decode_string(String(key), unresolved)
				if k == null:
					continue  # удалённый ресурс — запись словаря целиком
			var d: Variant = _walk_decode(v[key], unresolved)
			out[k] = "" if d == null else d
		return out
	return v


static func _walk(v: Variant, f: Callable) -> Variant:
	if v is String:
		return f.call(v)
	if v is StringName:
		return f.call(String(v))
	if v is Array:
		var out: Array = []
		for item in v:
			out.append(_walk(item, f))
		return out
	if v is Dictionary:
		var out: Dictionary = {}
		for key in v:
			out[_walk(key, f) if (key is String or key is StringName) else key] = _walk(v[key], f)
		return out
	return v
