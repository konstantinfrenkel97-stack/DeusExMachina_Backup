class_name EffectSource
extends RefCounted
## Источник эффекта боя — поле "source_id" в словаре эффекта.
##
## Это всегда id, а не текст: id способности/заклинания/бойца/предмета (GameRegistry) или id
## из таблицы LABELS ниже (пассивки, локации — у них нет своего ресурса). Логика сравнивает
## только id, поэтому язык игры на механику не влияет. Название для игрока — display().
##
## Производный источник: «<id>#<вариант>» (копия эффекта куклой вуду, копия Близнецов). Это
## отдельный источник для подсчёта баффов/дебаффов, а показывается как имя основы + пометка.

## id без ресурса → русский текст (ключ перевода). Пустой текст — служебный источник,
## в подсказке вместо него показывается название самого эффекта.
const LABELS := {
	&"effect.debuff": "Дебафф",
	&"mission.spell": "Заклинание",
	&"location.helheim": "Хельхейм",
	&"location.tunnels": "Тоннели",
	&"location.stars": "Звёзды",
	&"location.marsh": "Топь",
	&"location.marsh_vodyanoy": "Болотное царство (Водяной)",
	&"location.clouds": "Облака",
	&"passive.pegasus": "Пассивка Пегаса",
	&"passive.flower_fairy": "Пассивка феи лепестков",
	&"passive.tormentor": "Пассивка Мучителя",
	&"passive.dwarf_smith_allies": "Пассивка гнома-кузнеца",
	&"passive.dwarf_smith": "Пассивка",
	&"passive.stone_giant_shaman": "Пассивка",
	&"passive.tormented_soul": "Пассивка",
	&"passive.aquarius": "Пассивка",
	&"passive.morgan": "Пассивка Морганы",
	&"passive.naga_warrior": "Пассивка Нага",
	&"passive.merman_warrior": "Пассивка Русала",
	&"passive.triton": "Пассивка Тритона",
	&"passive.oboroten": "Пассивка Оборотня",
	&"passive.valkyrie": "Пассивка Валькирии",
	&"passive.orochi_death_shields": "Щиты смерти",
	&"passive.kraken": "Пассивка Кракена",
	&"passive.princess_death_curse": "Предсмертное проклятие",
	&"passive.rakshasa": "Пассивка Ракшас",
	&"passive.jester": "",
	&"passive.danu": "Пассивка Дану",
	&"passive.unicorn": "Пассивка Единорога",
	&"passive.troll": "Пассивка тролля",
	&"passive.eel": "Пассивка Угря",
	&"passive.mummy": "Аура мумии",
	&"passive.saru": "Пассивка Сару",
	&"passive.draugr": "Пассивка драугра",
	&"passive.thor": "Пассивка Тора",
	&"passive.crab_copy": "",
	&"passive.crab_steal": "",
}

## Пометки производных источников («<id>#<вариант>»).
const VARIANT_SUFFIX := {
	&"voodoo": " (кукла вуду)",
	&"gemini_copy": " (копия Близнецов)",
}


## id источника для ресурса (способность, заклинание, предмет, боец).
static func of(res: Resource) -> StringName:
	return GameRegistry.id_of(res)


## Производный источник: копия эффекта с пометкой (кукла вуду, Близнецы).
static func variant(source_id: StringName, kind: StringName) -> StringName:
	return StringName("%s#%s" % [base_of(source_id), kind])


static func base_of(source_id: StringName) -> StringName:
	var s := String(source_id)
	var i := s.find("#")
	return StringName(s.substr(0, i)) if i >= 0 else source_id


## Известен ли id (ресурс, таблица LABELS или производный от них).
static func is_known(source_id: StringName) -> bool:
	if source_id == &"":
		return true
	var s := String(source_id)
	var i := s.find("#")
	if i >= 0:
		if not VARIANT_SUFFIX.has(StringName(s.substr(i + 1))):
			return false
		source_id = StringName(s.substr(0, i))
	return LABELS.has(source_id) or GameRegistry.has(source_id)


## Название источника на текущем языке. Пусто — служебный источник.
static func display(source_id) -> String:
	var sid := StringName(str(source_id))
	if sid == &"":
		return ""
	var s := String(sid)
	var i := s.find("#")
	if i >= 0:
		var base := display(StringName(s.substr(0, i)))
		var suffix: String = VARIANT_SUFFIX.get(StringName(s.substr(i + 1)), "")
		return (base if base != "" else Tr.t("Дебафф")) + Tr.t(suffix)
	if LABELS.has(sid):
		var label: String = LABELS[sid]
		return Tr.t(label) if label != "" else ""
	return GameRegistry.display_name(sid)
