class_name ResourceIntegrity
extends RefCounted
## Проверка правила «ресурс — только шаблон»: игра никогда не меняет загруженные .tres
## богов, врагов, способностей, заклинаний, артефактов, эссенций, миссий (всё из реестра
## id, см. GameRegistry). Все изменения живут в копиях и в состоянии (GodState, Combatant…).
##
## Как пользоваться в тесте на настоящих данных:
##   var before := ResourceIntegrity.snapshot()   # в начале, до любых действий
##   ... настоящие миссии, бои, улучшения ...
##   for line in ResourceIntegrity.diff(before): _f(line)   # в конце
##
## Снимок берётся с тех самых объектов, что отдаёт load() (кэш ResourceLoader), — именно их
## получает вся игра. Записываются все хранимые и скриптовые поля и метаданные; вложенный
## ресурс из другого файла записывается ссылкой (его проверяет собственная запись), встроенный —
## целиком.

const MAX_DEPTH := 6


static func snapshot() -> Dictionary:
	var out := {}
	for id in ResourceIds.PATHS:
		var path := str(ResourceIds.PATHS[id])
		var res: Resource = load(path)
		if res != null:
			out[path] = var_to_str(_plain(res, 0, true))
	return out


## Список расхождений: «путь: поле было → стало».
static func diff(before: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var after := snapshot()
	for path in before:
		if not after.has(path):
			lines.append("%s: ресурс пропал" % path)
		elif after[path] != before[path]:
			lines.append("%s: исходный ресурс изменён во время игры (%s)" % [path, _first_change(str_to_var(before[path]), str_to_var(after[path]), "")])
	return lines


static func _plain(v: Variant, depth: int, top := false) -> Variant:
	if v is Resource:
		var r: Resource = v
		if not top and r.resource_path != "" and not r.resource_path.contains("::"):
			return "<ext %s>" % r.resource_path
		if depth > MAX_DEPTH:
			return "<deep>"
		var d := {}
		for p in r.get_property_list():
			var usage: int = p.usage
			if not (usage & (PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE)):
				continue
			var pname: String = p.name
			if pname in ["resource_path", "resource_name", "resource_local_to_scene", "resource_scene_unique_id", "script"]:
				continue
			d[pname] = _plain(r.get(pname), depth + 1)
		for m in r.get_meta_list():
			d["meta:" + String(m)] = _plain(r.get_meta(m), depth + 1)
		return d
	if v is Array:
		var a := []
		for x in v:
			a.append(_plain(x, depth + 1))
		return a
	if v is Dictionary:
		var dd := {}
		for k in v:
			dd[str(k)] = _plain(v[k], depth + 1)
		return dd
	if v is Object:
		return "<object %s>" % (v as Object).get_class()
	return v


static func _first_change(a: Variant, b: Variant, where: String) -> String:
	if typeof(a) != typeof(b):
		return "%s: %s → %s" % [where, str(a).left(60), str(b).left(60)]
	if a is Dictionary:
		for k in a:
			if not b.has(k):
				return "%s.%s удалено" % [where, k]
			if a[k] != b[k]:
				return _first_change(a[k], b[k], "%s.%s" % [where, k])
		for k in b:
			if not a.has(k):
				return "%s.%s добавлено = %s" % [where, k, str(b[k]).left(60)]
		return where
	if a is Array:
		if a.size() != b.size():
			return "%s: длина %d → %d" % [where, a.size(), b.size()]
		for i in a.size():
			if a[i] != b[i]:
				return _first_change(a[i], b[i], "%s[%d]" % [where, i])
		return where
	return "%s: %s → %s" % [where, str(a).left(60), str(b).left(60)]
