extends Node
## Данные способностей не должны содержать «мёртвых» значений: опечатка в маркере или типе
## эффекта молча ничего не делала. Проверяет все .tres проекта:
##  - ability_marker, special_effect_type, stance_effect_type, mark_effect_type — значение
##    встречается в коде игры (обработчик есть);
##  - effect_types — либо особый тип, который код знает по имени, либо типовой
##    «<кому>_buff|debuff_<характеристика>» с известной характеристикой.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

const NAMED_FIELDS := ["ability_marker", "special_effect_type", "stance_effect_type", "mark_effect_type"]
const TARGET_PREFIXES := ["All_Enemies_", "All_Allies_", "all_allies_", "all_enemies_", "self_", "target_", "enemy_", "ally_"]
## Характеристики, которые понимает Combatant.apply_stat_change.
const STATS := ["hp", "max_hp", "accuracy", "damage", "damage_percent", "armor", "evasion", "crit", "initiative"]
const SKIP_DIRS := [".godot", ".git", "Trailer_Editable", "Trailer_RU", "_test", "Tools"]

func _ready():
	get_tree().current_scene = null
	var literals := _code_literals()
	var files: Array = []
	_walk("res://", ".tres", files)
	var counts := {}
	var field_re := RegEx.create_from_string('(?m)^(%s) = "([^"]+)"' % "|".join(NAMED_FIELDS))
	var types_re := RegEx.create_from_string('(?m)^effect_types = (?:Array\\[String\\]\\()?\\[([^\\]]*)\\]')
	var str_re := RegEx.create_from_string('"([^"]+)"')
	for f in files:
		var text := FileAccess.get_file_as_string(f)
		var short: String = f.trim_prefix("res://")
		for m in field_re.search_all(text):
			counts[m.get_string(1)] = int(counts.get(m.get_string(1), 0)) + 1
			if not literals.has(m.get_string(2)):
				_f("%s: %s = «%s» — в коде нет такого значения (опечатка или мёртвые данные)" % [short, m.get_string(1), m.get_string(2)])
		for m in types_re.search_all(text):
			for s in str_re.search_all(m.get_string(1)):
				var e := s.get_string(1)
				counts["effect_types"] = int(counts.get("effect_types", 0)) + 1
				if literals.has(e): continue
				if not _is_standard_effect(e):
					_f("%s: effect_types «%s» — код такого типа не знает" % [short, e])
	print("проверено: ", counts)
	if int(counts.get("ability_marker", 0)) < 100: _f("слишком мало маркеров найдено — регулярное выражение устарело?")
	print("DATA KNOWN TO CODE TEST FAILS=", fails)
	get_tree().quit(0)


func _is_standard_effect(e: String) -> bool:
	for p in TARGET_PREFIXES:
		if e.begins_with(p):
			var rest := e.substr(p.length())
			for kind in ["buff_", "debuff_"]:
				if rest.begins_with(kind):
					return STATS.has(rest.substr(kind.length()))
			return false
	return false


func _code_literals() -> Dictionary:
	var out := {}
	var files: Array = []
	_walk("res://", ".gd", files)
	var re := RegEx.create_from_string('"([A-Za-z0-9_]+)"')
	for f in files:
		for m in re.search_all(FileAccess.get_file_as_string(f)):
			out[m.get_string(1)] = true
	return out


func _walk(dir: String, ext: String, out: Array) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub.begins_with(".") or SKIP_DIRS.has(sub): continue
		_walk(dir.path_join(sub), ext, out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext): out.append(dir.path_join(f))
