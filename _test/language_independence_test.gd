extends Node
## Игра не должна зависеть от выбранного языка: логика ссылается на ресурсы только по
## неизменяемому id (GameRegistry), текст переводится только при показе.
##
## Проверяет на настоящих файлах проекта:
##  1. у каждой способности, заклинания, бойца, предмета и эссенции есть id, он уникален,
##     и индекс Scripts/resource_ids.gd совпадает с файлами (иначе — запустить
##     Tools/ids/assign_ids.py);
##  2. источники эффектов (EffectSource) — id, а не текст;
##  3. в коде логики нет сравнений с переведённым текстом и отображаемыми именами.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

const KIND_CLASS := {
	&"ability": "AbilityResource", &"spell": "SpellResource", &"character": "CharacterResource",
	&"item": "ItemResource", &"essence": "EssenceResource",
	&"mission": "MissionResource", &"currency": "ThoughtsResource", &"location": "LocationResource",
}
const SKIP_DIRS := [".godot", ".git", "Trailer_Editable", "Trailer_RU", "_test", "Tools"]

func _ready():
	get_tree().current_scene = null
	_check_index()
	_check_files_have_ids()
	_check_effect_labels()
	_check_code()
	print("LANGUAGE INDEPENDENCE TEST FAILS=", fails)
	get_tree().quit(0)


func _check_index() -> void:
	var n := 0
	for id in ResourceIds.PATHS:
		n += 1
		var path: String = ResourceIds.PATHS[id]
		if not ResourceLoader.exists(path):
			_f("индекс: %s → %s — файла нет" % [id, path]); continue
		var res := load(path)
		if res == null or StringName(str(res.get("id"))) != id:
			_f("индекс: %s → %s, а в файле id = %s" % [id, path, res.get("id") if res else "?"]); continue
		var cls: String = res.get_script().get_global_name() if res.get_script() else ""
		if cls != KIND_CLASS.get(ResourceIds.KINDS[id], ""):
			_f("индекс: %s — вид %s, а класс %s" % [id, ResourceIds.KINDS[id], cls])
	print("ресурсов с id: %d" % n)
	if n < 500: _f("слишком мало ресурсов в индексе (%d)" % n)


## Каждый .tres этих классов есть в индексе (новый файл без id → ошибка).
func _check_files_have_ids() -> void:
	var indexed := {}
	for id in ResourceIds.PATHS:
		indexed[ResourceIds.PATHS[id]] = true
	var files: Array = []
	_walk("res://", ".tres", files)
	var missing := 0
	for f in files:
		var text := FileAccess.get_file_as_string(f)
		var body := text.get_slice("[resource]", 1)
		var m := RegEx.create_from_string('(?m)^script = ExtResource\\("([^"]+)"\\)').search(body)
		if m == null: continue
		var script_path := ""
		for e in RegEx.create_from_string('\\[ext_resource[^\\]]*\\]').search_all(text):
			var s := e.get_string()
			if s.contains('id="%s"' % m.get_string(1)):
				var p := RegEx.create_from_string('path="([^"]+)"').search(s)
				if p: script_path = p.get_string(1)
		if script_path in ["res://ability_resource.gd", "res://spell_resource.gd", "res://character_resource.gd",
				"res://Items/item_resource.gd", "res://essence_resource.gd"] and not indexed.has(f):
			missing += 1
			_f("нет id/нет в индексе: %s — запустите Tools/ids/assign_ids.py" % f)
	print("файлов .tres проверено: %d, без id: %d" % [files.size(), missing])


func _check_effect_labels() -> void:
	for id in EffectSource.LABELS:
		if GameRegistry.has(id): _f("id источника %s совпадает с id ресурса" % id)
		if not String(id).contains("."): _f("id источника %s без пространства имён (passive./location.…)" % id)


## Статическая проверка кода логики.
func _check_code() -> void:
	var files: Array = []
	_walk("res://", ".gd", files)
	# Тесты тоже: они проверяют игру через источники эффектов и должны сравнивать id.
	_walk("res://_test", ".gd", files)
	var src_value := RegEx.create_from_string('"source_id"\\s*:\\s*(Tr\\.[tf]\\(|"[^"]*"|&"([^"]*)")')
	var src_call := RegEx.create_from_string('(?:apply_stun\\([^,()]+(?:\\([^()]*\\))?|_strip_effects_by_source\\(|_has_effect_source\\([^,]+|add_forget\\([^,]+|apply_buff_to_unit\\((?:[^()]|\\([^()]*\\))*?)\\s*,?\\s*(Tr\\.[tf]\\(|"[^"]*"\\)|&"([^"]*)")')
	# Эффект боя (BattleEffect): пятый аргумент make(), with_source(), forget().
	var arg := '(?:[^(),]|\\([^()]*\\))*'
	var src_make := RegEx.create_from_string('BattleEffect\\.make\\(' + arg + ',' + arg + ',' + arg + ',' + arg + ',\\s*(Tr\\.[tf]\\(|"[^"]*"|&"([^"]*)")')
	var src_with := RegEx.create_from_string('(?:\\.with_source\\(|BattleEffect\\.forget\\(' + arg + ',)\\s*(Tr\\.[tf]\\(|"[^"]*"|&"([^"]*)")')
	var tr_compare := RegEx.create_from_string('(==|!=)\\s*Tr\\.[tf]\\(|Tr\\.[tf]\\([^)]*\\)\\s*(==|!=)')
	# Сравнение источника эффекта со строкой: ae.get("source_id", ...) == "…" / ae["source_id"] != "…".
	var src_compare := RegEx.create_from_string('(?:"source_id"(?:\\s*,[^)]*\\))?\\]?\\)?|\\.source_id)\\s*(?:==|!=)\\s*&?"([^"]*)"')
	var name_compare := RegEx.create_from_string('\\.(unit_name|spell_name|item_name)\\s*(==|!=|in\\s)|\\b(ab|ability|spell)\\.name\\s*(==|!=)')
	var checked := 0
	for f in files:
		if f in ["res://Battle/effect_source.gd", "res://save_system.gd"]:
			continue  # таблица текстов источников; миграция старых сохранений по имени
		var lines := FileAccess.get_file_as_string(f).split("\n")
		for i in lines.size():
			var line: String = lines[i]
			if line.strip_edges().begins_with("#"): continue
			var where := "%s:%d" % [f.trim_prefix("res://"), i + 1]
			for re: RegEx in [src_value, src_call, src_make, src_with]:
				for m in re.search_all(line):
					checked += 1
					var lit: String = m.get_string(1)
					if lit.begins_with("Tr.t(") or lit.begins_with("Tr.f(") or lit.begins_with("\""):
						_f("%s: источник эффекта — текст, а не id: %s" % [where, line.strip_edges()])
					elif m.get_string(2) != "" and not EffectSource.is_known(StringName(m.get_string(2))):
						_f("%s: неизвестный id источника %s" % [where, m.get_string(2)])
			for m in src_compare.search_all(line):
				if not EffectSource.is_known(StringName(m.get_string(1))):
					_f("%s: источник сравнивается не с id: %s" % [where, line.strip_edges()])
			if tr_compare.search(line):
				_f("%s: сравнение с переведённым текстом: %s" % [where, line.strip_edges()])
			var nm := name_compare.search(line)
			if nm and not RegEx.create_from_string('(==|!=)\\s*""').search(line.substr(nm.get_start())):
				_f("%s: сравнение по отображаемому имени: %s" % [where, line.strip_edges()])
	print("мест с источниками эффектов проверено: %d" % checked)
	if checked < 150: _f("слишком мало найдено источников (%d) — регулярные выражения устарели?" % checked)


func _walk(dir: String, ext: String, out: Array) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub.begins_with(".") or SKIP_DIRS.has(sub): continue
		_walk(dir.path_join(sub), ext, out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext): out.append(dir.path_join(f))
