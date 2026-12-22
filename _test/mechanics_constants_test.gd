extends Node
## Типы механик — константы, а не строки в коде (третье ревью: «строки → типы»).
##  • Код игры не сравнивает target_type, stat и special_effect_type со строковыми
##    литералами — только с константами TargetTypes / Stats / Mechanics (опечатка в имени
##    константы — ошибка компиляции, а не молча не сработавшая механика).
##  • У каждого значения special_effect_type и target_type в настоящих данных (.tres) есть
##    константа — данные не могут сослаться на механику, которой код не знает.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
const FIELDS := ["target_type", "stat", "special_effect_type"]
const SKIP_DIRS := ["_test", "Tools", "addons", "build", ".godot", ".git"]

func _ready() -> void:
	var files: Array[String] = []
	_walk("res://", ".gd", files)
	var literal := 0
	for f in files:
		var lines := FileAccess.get_file_as_string(f).split("\n")
		var match_field := ""
		var match_indent := -1
		for i in lines.size():
			var line := lines[i]
			var code := line.get_slice("#", 0) if not line.strip_edges().begins_with("##") else ""
			for field in FIELDS:
				var cmp := RegEx.create_from_string("\\b%s\\s*(==|!=)\\s*\"|\"[^\"]*\"\\s*(==|!=)\\s*[\\w.]*\\b%s\\b|\\b%s\\s+(not\\s+)?in\\s+\\[[^\\]]*\"" % [field, field, field])
				if cmp.search(code) != null:
					literal += 1
					_f("%s:%d: сравнение %s со строкой: %s" % [f.trim_prefix("res://"), i + 1, field, code.strip_edges().left(90)])
			# ветви match по этим полям
			var mm := RegEx.create_from_string("^(\\t*)match [\\w.]*\\b(target_type|stat|special_effect_type):\\s*$").search(code)
			if mm != null:
				match_field = mm.get_string(2); match_indent = mm.get_string(1).length(); continue
			if match_field != "" and code.strip_edges() != "":
				var ind := code.length() - code.lstrip("\t").length()
				if ind <= match_indent:
					match_field = ""
				elif ind == match_indent + 1 and _arm_pattern(code).contains("\""):
					literal += 1
					_f("%s:%d: ветвь match по %s — строка: %s" % [f.trim_prefix("res://"), i + 1, match_field, code.strip_edges().left(60)])
	print("сравнений со строками: %d (файлов %d)" % [literal, files.size()])
	_check_data("special_effect_type", Mechanics)
	_check_data("target_type", TargetTypes)
	print("MECHANICS CONSTANTS TEST FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)

## Образец ветви match — текст до первого «:» вне кавычек.
static func _arm_pattern(line: String) -> String:
	var q := false
	for i in line.length():
		if line[i] == "\"": q = not q
		elif line[i] == ":" and not q: return line.substr(0, i)
	return line

func _check_data(field: String, cls: GDScript) -> void:
	var known: Array = cls.get_script_constant_map().values()
	var files: Array[String] = []
	_walk("res://", ".tres", files)
	var re := RegEx.create_from_string("(?m)^%s = \"([^\"]*)\"" % field)
	var seen := {}
	for f in files:
		for m in re.search_all(FileAccess.get_file_as_string(f)):
			var v := m.get_string(1)
			seen[v] = true
			if not known.has(v): _f("%s: %s = «%s» — нет константы в %s" % [f.trim_prefix("res://"), field, v, cls.resource_path.get_file()])
	print("%s: значений в данных %d, констант %d" % [field, seen.size(), known.size()])

func _walk(dir: String, ext: String, out: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub in SKIP_DIRS: continue
		_walk(dir.path_join(sub), ext, out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext): out.append(dir.path_join(f))
