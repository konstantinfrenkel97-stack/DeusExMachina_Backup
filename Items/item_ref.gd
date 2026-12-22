class_name ItemRef
## Ссылка на конкретный артефакт игрока — строка в CampaignState.treasury и в слотах
## экипировки богов (GodState.equipment_paths).
##
## Обычный артефакт — путь шаблона: "res://Items/Weapons/Common/Attack_item1.tres".
## Улучшенный на Весах — путь шаблона + редкость: "res://Items/.../Attack_item1.tres#rare".
## Сам шаблон .tres никогда не перезаписывается: улучшенная копия собирается в памяти
## (duplicate() + своя редкость), так же как улучшенные заклинания (SpellResource.origin_path).
## Ссылки — обычные строки, поэтому сохранение, подсчёт копий и «кто надел» работают со строками.

const SEPARATOR := "#"
const RARITY_TAGS := {
	ItemResource.Rarity.COMMON: "common",
	ItemResource.Rarity.RARE: "rare",
	ItemResource.Rarity.LEGENDARY: "legendary",
	ItemResource.Rarity.UNIQUE: "unique",
	ItemResource.Rarity.EPIC: "epic",
}

## Собранные копии: одна и та же ссылка — один и тот же объект (как load() для шаблона).
static var _copies: Dictionary = {}

## Путь шаблона .tres для ссылки (для шаблона — он сам).
static func template_path(ref: String) -> String:
	ref = ref.strip_edges()
	var i := ref.find(SEPARATOR)
	return ref if i < 0 else ref.substr(0, i)

## Редкость, заданная ссылкой; -1 — ссылка на сам шаблон (редкость из .tres).
static func rarity_override(ref: String) -> int:
	ref = ref.strip_edges()
	var i := ref.find(SEPARATOR)
	if i < 0:
		return -1
	var tag := ref.substr(i + SEPARATOR.length())
	for rarity in RARITY_TAGS:
		if RARITY_TAGS[rarity] == tag:
			return int(rarity)
	return -1

## Ссылка на копию шаблона с заданной редкостью.
static func make(template: String, rarity: int) -> String:
	return template_path(template) + SEPARATOR + str(RARITY_TAGS.get(rarity, "common"))

## Есть ли шаблон, на который указывает ссылка.
static func exists(ref: String) -> bool:
	var path := template_path(ref)
	return path != "" and ResourceLoader.exists(path)

## Загружает артефакт по ссылке: шаблон — как есть, улучшенную копию — собирает в памяти.
static func load_item(ref: String) -> ItemResource:
	ref = ref.strip_edges()
	if not exists(ref):
		return null
	var path := template_path(ref)
	if path == ref:
		return load(path) as ItemResource
	if _copies.has(ref):
		return _copies[ref]
	var template := load(path) as ItemResource
	if template == null:
		return null
	var copy := template.duplicate() as ItemResource
	copy.origin_path = path
	var rarity := rarity_override(ref)
	if rarity >= 0:
		copy.rarity = rarity
	_copies[ref] = copy
	return copy
