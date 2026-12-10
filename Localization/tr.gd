class_name Tr
extends RefCounted
## Перевод текстов, собранных в коде. Ключ — сам русский текст (msgid в en.po/es.po),
## поэтому на русском всё остаётся ровно как было. Работает и в static-функциях.

static func t(text: String) -> String:
	if text == "":
		return text
	return String(TranslationServer.translate(text))
