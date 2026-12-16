extends Node
## Формы множественного числа и порядок подстановок (Tr.f) на настоящих строках игры и
## настоящих en.po / es.po:
##  • русский — три формы (1 ход, 2 хода, 5 ходов, 11 ходов, 21 ход), английский и
##    испанский — две; язык переключается настоящим Localization.set_language;
##  • в коде не осталось «ход(ов)»-заглушек в переводимых строках;
##  • номера подстановок в переводе (%2$s … %1$d) переставляют аргументы;
##  • созданный в коде Control не переводится движком второй раз (Localization._on_node_added).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

const STUN := "%s оглушён на %d {ход|хода|ходов}."
const CASES := {
	"ru": {1: "Тор оглушён на 1 ход.", 2: "Тор оглушён на 2 хода.", 5: "Тор оглушён на 5 ходов.",
		11: "Тор оглушён на 11 ходов.", 21: "Тор оглушён на 21 ход.", 22: "Тор оглушён на 22 хода."},
	"en": {1: "Тор is stunned for 1 turn.", 2: "Тор is stunned for 2 turns.", 5: "Тор is stunned for 5 turns."},
}

func _ready() -> void:
	var was := Localization.current_locale
	for locale in CASES:
		Localization.set_language(locale)
		for n in CASES[locale]:
			var got := Tr.f(STUN, ["Тор", n])
			print("%s %d: %s" % [locale, n, got])
			if got != CASES[locale][n]: _f("%s %d: «%s», ждали «%s»" % [locale, n, got, CASES[locale][n]])
	Localization.set_language("es")
	var es1 := Tr.f(STUN, ["Тор", 1])
	var es3 := Tr.f(STUN, ["Тор", 3])
	print("es: ", es1, " | ", es3)
	if es1 == es3.replace("3", "1") or "{" in es1 or "{" in es3: _f("es: формы не различаются: «%s» / «%s»" % [es1, es3])
	Localization.set_language(was)
	# Порядок подстановок в переводе.
	var r: Array = Tr._reorder("%2$s получает %1$d урона (%%)", [7, "Локи"])
	var moved: String = String(r[0]) % r[1]
	print("reorder: ", moved)
	if moved != "Локи получает 7 урона (%)": _f("перестановка: «%s»" % moved)
	# Заглушек «(ов)» в переводимых строках кода быть не должно.
	var re := RegEx.create_from_string('Tr\\.[tf]\\("[^"]*[А-Яа-яё]\\(ов\\)')
	var left := 0
	for f in _gd_files("res://"):
		left += re.search_all(FileAccess.get_file_as_string(f)).size()
	print("заглушек (ов): ", left)
	if left > 0: _f("в коде осталось %d строк с «(ов)»" % left)
	# Созданный в коде элемент не переводится движком второй раз; элемент из сцены — переводится.
	var lbl := Label.new()
	add_child(lbl)
	if lbl.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED: _f("у созданного в коде Label автоперевод не выключен")
	var dlg: Node = load("res://UI/Dialogs/confirm_dialog.tscn").instantiate()
	add_child(dlg)
	var scene_lbl: Label = dlg.find_children("*", "Label", true, false)[0] if not dlg.find_children("*", "Label", true, false).is_empty() else null
	if scene_lbl != null and scene_lbl.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED: _f("у надписи из сцены выключили автоперевод")
	print("PLURAL FORMS TEST FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)

func _gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for sub in DirAccess.get_directories_at(dir):
		if sub in [".godot", ".git", "build", "addons"]: continue
		out.append_array(_gd_files(dir.path_join(sub)))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"): out.append(dir.path_join(f))
	return out
