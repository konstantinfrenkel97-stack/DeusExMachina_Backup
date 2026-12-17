extends Node
## Полнота перевода: у каждой русской строки, которую видит игрок, есть перевод в en.po и es.po.
## Источники строк — настоящие файлы проекта:
##  - литералы Tr.t("…") и Tr.f("…", …) в коде;
##  - текстовые поля всех ресурсов (.tres), включая вложенные (реплики диалогов, выборы и
##    исходы сцен миссий);
##  - таблицы текстов, переводимых при показе (EffectSource.LABELS, CampaignMap.SECTION_LABELS).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

const TEXT_FIELDS := ["name", "description", "extra_effect_description", "unit_name", "spell_name", "item_name",
	"unit_name_ru", "name_ru", "item_name_ru", "spell_name_ru",
	"location_name", "mission_name", "scene_title", "body_text", "choice_text", "result_text", "speaker_name",
	"text", "dialogue_name", "title"]
const SKIP_DIRS := [".godot", ".git", "Trailer_Editable", "Trailer_RU", "_test", "Tools"]
var _cyr := RegEx.create_from_string("[А-Яа-яЁё]")

func _ready():
	get_tree().current_scene = null
	var strings := {}  # текст → где встретился
	_collect_code(strings)
	var n_code := strings.size()
	_collect_resources(strings)
	for v in EffectSource.LABELS.values(): if v != "": strings[v] = "EffectSource.LABELS"
	for v in EffectSource.VARIANT_SUFFIX.values(): strings[v] = "EffectSource.VARIANT_SUFFIX"
	for v in CampaignMap.SECTION_LABELS.values(): strings[v] = "CampaignMap.SECTION_LABELS"
	print("строк с кириллицей: %d (из кода %d)" % [strings.size(), n_code])
	for locale in ["en", "es"]:
		var tr_obj := TranslationServer.get_translation_object(locale)
		if tr_obj == null: _f("нет перевода %s" % locale); continue
		var missing := []
		for s in strings:
			var m := String(tr_obj.get_message(s))
			if m == "" or m == s:
				missing.append(s)
		print("%s: без перевода %d" % [locale, missing.size()])
		for s in missing.slice(0, 15):
			_f("%s: нет перевода «%s» (%s)" % [locale, String(s).left(70).replace("\n", "⏎"), strings[s]])
		if missing.size() > 15: _f("%s: … и ещё %d строк без перевода" % [locale, missing.size() - 15])
	print("TRANSLATION COVERAGE TEST FAILS=", fails)
	get_tree().quit(0)


func _collect_code(out: Dictionary) -> void:
	var files: Array = []
	_walk("res://", ".gd", files)
	var re := RegEx.create_from_string('Tr\\.[tf]\\("((?:[^"\\\\]|\\\\.)*)"[,)]')
	for f in files:
		var src := FileAccess.get_file_as_string(f)
		for m in re.search_all(src):
			var s := _unescape(m.get_string(1))
			if _cyr.search(s): out[s] = f.trim_prefix("res://")


func _collect_resources(out: Dictionary) -> void:
	var files: Array = []
	_walk("res://", ".tres", files)
	var seen := {}
	for f in files:
		var res := load(f)
		if res != null: _visit(res, f.trim_prefix("res://"), out, seen, 0)


func _visit(obj: Object, where: String, out: Dictionary, seen: Dictionary, depth: int) -> void:
	if obj == null or depth > 6 or seen.has(obj.get_instance_id()): return
	seen[obj.get_instance_id()] = true
	for p in obj.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE): continue
		var v = obj.get(p.name)
		if v is String and TEXT_FIELDS.has(p.name):
			if _cyr.search(v): out[v] = where
		elif v is Resource and not (v is Texture) and not (v is AudioStream) and not (v is Script) and (v as Resource).resource_path.get_file().get_extension() != "tres":
			_visit(v, where, out, seen, depth + 1)  # вложенный ресурс (не отдельный файл)
		elif v is Array:
			for item in v:
				if item is Resource and not (item is Texture) and (item as Resource).resource_path.get_extension() != "tres":
					_visit(item, where, out, seen, depth + 1)


func _unescape(s: String) -> String:
	return s.replace("\\n", "\n").replace("\\t", "\t").replace("\\\"", "\"").replace("\\\\", "\\")


func _walk(dir: String, ext: String, out: Array) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub.begins_with(".") or SKIP_DIRS.has(sub): continue
		_walk(dir.path_join(sub), ext, out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext): out.append(dir.path_join(f))
