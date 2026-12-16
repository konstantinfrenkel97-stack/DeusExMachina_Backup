class_name Tr
extends RefCounted
## Перевод текстов, собранных в коде. Ключ — сам русский текст (msgid в en.po/es.po),
## поэтому на русском всё остаётся ровно как было. Работает и в static-функциях.

static func t(text: String) -> String:
	if text == "":
		return text
	return String(TranslationServer.translate(text))


## Перевод с контекстом (msgctxt в .po): одно и то же русское слово в разных значениях —
## Tr.tc("Атака", "характеристика") и Tr.tc("Атака", "действие") — переводится по-разному.
## В рабочих файлах перевода (Localization/work) у такой строки поле "ctx".
static func tc(text: String, context: String) -> String:
	if text == "":
		return text
	return String(TranslationServer.translate(text, context))


## Перевод с подстановкой и формами множественного числа (пример: «на %d {ход|хода|ходов}»).
## Группа {…|…} после числа — формы слова для этого числа (ближайшего целого слева):
## русский — три формы (1 ход, 2 хода, 5 ходов), английский и испанский — две
## (1 turn, 2 turns). Переводчик пишет в msgstr группу своего языка: «for %d {turn|turns}».
##
## Порядок подстановок можно менять в переводе: %2$s, %1$d — номер аргумента (с 1).
## Без номеров — как обычный оператор % (по порядку).
static func f(text: String, args: Variant) -> String:
	var s := t(text)
	if s.contains("$"):
		var r := _reorder(s, args)
		s = r[0]
		args = r[1]
	return plurals(s % args)


static var _re_positional := RegEx.create_from_string("%(?:(%)|(\\d+)\\$([-+ 0#]*\\d*(?:\\.\\d+)?[a-zA-Z]))")

## «%2$s … %1$d» → «%s … %d» и аргументы в порядке появления в строке.
static func _reorder(s: String, args: Variant) -> Array:
	var list: Array = args if args is Array else [args]
	var out := ""
	var new_args: Array = []
	var pos := 0
	var any := false
	for m in _re_positional.search_all(s):
		if m.get_string(1) != "":
			continue
		any = true
		out += s.substr(pos, m.get_start() - pos) + "%" + m.get_string(3)
		new_args.append(list[int(m.get_string(2)) - 1])
		pos = m.get_end()
	if not any:
		return [s, args]
	return [out + s.substr(pos), new_args]


static var _re_group := RegEx.create_from_string("\\{([^{}|]*(?:\\|[^{}|]*)+)\\}")
static var _re_number := RegEx.create_from_string("-?\\d+")

## Заменяет группы {форма|форма|…} формой для ближайшего числа слева.
static func plurals(s: String) -> String:
	var out := ""
	var pos := 0
	for m in _re_group.search_all(s):
		var before := s.substr(0, m.get_start())
		var n := 0
		var nums := _re_number.search_all(before)
		if not nums.is_empty():
			n = absi(int(nums[-1].get_string()))
		out += s.substr(pos, m.get_start() - pos) + _pick(m.get_string(1).split("|"), n)
		pos = m.get_end()
	return out + s.substr(pos)


static func _pick(forms: PackedStringArray, n: int) -> String:
	var idx := plural_index(n, TranslationServer.get_locale(), forms.size())
	return forms[mini(idx, forms.size() - 1)]


## Номер формы множественного числа для языка (правила Plural-Forms из gettext).
static func plural_index(n: int, locale: String, form_count: int) -> int:
	if locale.begins_with("ru") and form_count >= 3:
		if n % 10 == 1 and n % 100 != 11:
			return 0
		if n % 10 >= 2 and n % 10 <= 4 and (n % 100 < 10 or n % 100 >= 20):
			return 1
		return 2
	return 0 if n == 1 else 1
