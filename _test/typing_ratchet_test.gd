extends Node
## Типизация не откатывается назад (код-ревью: «включить untyped_declaration»).
## Предупреждения untyped_declaration и unsafe_property_access включены в project.godot
## (видны в редакторе); этот тест — «храповик» для первого из них в коде игры:
##   • в файле не больше объявлений без типа, чем записано в эталоне
##     (_test/data/typing_baseline.json): var без типа и без :=, параметр без типа,
##     функция без возвращаемого типа;
##   • новый файл (нет в эталоне) — без единого такого объявления.
## Стало меньше — запишите эталон заново: --record.
## Счёт — тот же, что у предупреждения редактора, по строкам исходника (тесты, Tools и
## addons не учитываются — для них предупреждения выключены правилами каталогов).
const BASELINE := "res://_test/data/typing_baseline.json"
const SKIP_DIRS := ["_test", "Tools", "addons", "build", ".godot", ".git"]
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready() -> void:
	var counts := {}
	_scan("res://", counts)
	var total := 0
	for k in counts: total += counts[k]
	print("TYPING: объявлений без типа %d в %d файлах (из %d)" % [total, counts.keys().filter(func(k): return counts[k] > 0).size(), counts.size()])
	if "--record" in OS.get_cmdline_user_args():
		var fh := FileAccess.open(BASELINE, FileAccess.WRITE)
		fh.store_string(JSON.stringify(counts, "\t", true))
		print("TYPING: эталон записан")
	else:
		var ref = JSON.parse_string(FileAccess.get_file_as_string(BASELINE))
		if not (ref is Dictionary): _f("нет эталона " + BASELINE)
		else:
			for k in counts:
				var was: int = int(ref.get(k, 0))
				if counts[k] > was:
					_f("%s: объявлений без типа %d, было %d%s" % [k, counts[k], was, "" if ref.has(k) else " (новый файл должен быть типизирован полностью)"])
	print("TYPING RATCHET TEST FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)

func _scan(dir: String, out: Dictionary) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub in SKIP_DIRS: continue
		_scan(dir.path_join(sub), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			var p := dir.path_join(f)
			out[p.trim_prefix("res://")] = _count(FileAccess.get_file_as_string(p))

static var _re_var := RegEx.create_from_string("^\\s*(?:static\\s+)?var\\s+\\w+\\s*(?:=|$)")
static var _re_func := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+\\w+\\((.*)\\)\\s*(->)?")

static func _count(src: String) -> int:
	var n := 0
	for line in src.split("\n"):
		if _re_var.search(line) != null:
			n += 1
		var m := _re_func.search(line)
		if m != null:
			for p in _split_params(m.get_string(1)):
				if not ":" in p.get_slice("=", 0): n += 1
			if m.get_string(2) == "": n += 1
	return n

## Параметры через запятую, не разрезая типы вида Array[int] и значения по умолчанию со скобками.
static func _split_params(s: String) -> Array[String]:
	var out: Array[String] = []
	var depth := 0
	var cur := ""
	for ch in s:
		if ch in "([{": depth += 1
		elif ch in ")]}": depth -= 1
		if ch == "," and depth == 0:
			if cur.strip_edges() != "": out.append(cur.strip_edges())
			cur = ""
		else:
			cur += ch
	if cur.strip_edges() != "": out.append(cur.strip_edges())
	return out
