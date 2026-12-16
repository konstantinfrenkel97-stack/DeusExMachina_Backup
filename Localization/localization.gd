extends Node
## Язык игры. Переводы — встроенный механизм Godot: Localization/en.po, es.po (подключены в
## project.godot → locale/translations), ключ перевода — русский текст. Перевод строк из
## кода — Tr.t(); из ресурсов — text_from(). Логика игры от языка не зависит: она ссылается
## на ресурсы по id (GameRegistry), текст только показывается.
##
## Как пополнять перевод — Tools/localization/README.md.

signal language_changed(locale: String)

const DEFAULT_LOCALE: String = "ru"
const SUPPORTED_LOCALES: Array[String] = ["ru", "en", "es"]

var current_locale: String = DEFAULT_LOCALE

func _ready() -> void:
	# Язык выбирает GameSettings (сохранённая настройка, по умолчанию русский).
	TranslationServer.set_locale(current_locale)
	get_tree().node_added.connect(_on_node_added)


## Элементы интерфейса, собранные в коде, получают уже переведённый текст (Tr.t / Tr.f /
## text_from). Автоперевод Control (auto_translate_mode) переводил бы его второй раз: текст
## перевода, совпавший с чьим-то русским ключом, подменялся бы, а при смене языка такие
## элементы вели себя иначе, чем остальные. Поэтому у созданных в коде элементов автоперевод
## выключен. Надписи, заданные в сценах .tscn (у узла есть owner), переводятся движком, как и
## раньше.
func _on_node_added(n: Node) -> void:
	if n is Control and n.owner == null and n.scene_file_path == "":
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

func set_language(locale: String) -> void:
	var normalized: String = _normalize_locale(locale)
	if current_locale == normalized:
		return
	current_locale = normalized
	TranslationServer.set_locale(current_locale)
	language_changed.emit(current_locale)

## Языки, для которых есть перевод: русский — всегда (это исходный текст игры), остальные —
## если зарегистрирован .po-файл перевода.
func get_available_locales() -> Array[String]:
	var out: Array[String] = [DEFAULT_LOCALE]
	var loaded = TranslationServer.get_loaded_locales()
	for locale: String in SUPPORTED_LOCALES:
		if locale == DEFAULT_LOCALE:
			continue
		for l in loaded:
			if str(l).to_lower().begins_with(locale):
				out.append(locale)
				break
	return out

## Текст поля ресурса на текущем языке (text_property — поле с русским текстом).
func text_from(resource: Object, text_property: String, default_text: String = "") -> String:
	if resource == null:
		return default_text
	var raw: Variant = resource.get(text_property)
	return Tr.t(str(raw) if raw != null else default_text)

func _normalize_locale(locale: String) -> String:
	var normalized: String = locale.strip_edges().to_lower()
	if normalized.begins_with("en"):
		return "en"
	if normalized.begins_with("es"):
		return "es"
	return DEFAULT_LOCALE
