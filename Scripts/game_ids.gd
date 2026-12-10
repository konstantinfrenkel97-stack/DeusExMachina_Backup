class_name GameIds
## Код-ревью п.12: ресурсы, на которые код ссылается как на конкретные объекты (раньше —
## сравнением отображаемого имени: spell_name == "Ром", ab.name == "Ни шагу", unit_name ==
## "Сет"). Имя можно переименовать или перевести — путь к ресурсу остаётся. Все пути
## проверяются при запуске (validate(), отладочная сборка) и тестом _test/game_ids_test.

## Заклинание «Ром» (Корабли): особые правила целей, порядок в списке, лечение Моряка.
const RUM_SPELL := "res://Spells/rum.tres"
## Сет — спрайт поднят на 10% (как у Осириса), см. combatant_visual.gd.
const SET_GOD := "res://Gods/Set/Set.tres"
## Индиго: «Охота»/«Разорвать» снимают стаки «Взять след».
const INDIGO_HUNT := "res://Enemies/Dungeon/Helheim/Indigo/hunt.tres"
const INDIGO_TEAR := "res://Enemies/Dungeon/Helheim/Indigo/tear.tres"
## Леший: «Ни шагу» — запасной выбор ИИ.
const LESHY_NI_SHAGU := "res://Enemies/Forest/Marsh/Leshy/ni_shagu.tres"

## Суккуб: пассивка «-30% урона от богов» не действует на Дану, Моргану и Чернобога
## (раньше — сравнением unit_name, код-ревью п.14).
const DANU_GOD := "res://Gods/Danu/Danu.tres"
const MORGAN_GOD := "res://Gods/Morgan/Morgan.tres"
const CHERNOBOG_GOD := "res://Gods/Chernobog/Chernobog.tres"
const SUCCUBUS_RESIST_IGNORED_BY: Array[String] = [DANU_GOD, MORGAN_GOD, CHERNOBOG_GOD]

## Путь → ожидаемый класс ресурса (для проверки при запуске).
const EXPECTED := {
	RUM_SPELL: "SpellResource",
	SET_GOD: "CharacterResource",
	INDIGO_HUNT: "AbilityResource",
	INDIGO_TEAR: "AbilityResource",
	LESHY_NI_SHAGU: "AbilityResource",
	DANU_GOD: "CharacterResource",
	MORGAN_GOD: "CharacterResource",
	CHERNOBOG_GOD: "CharacterResource",
}

## Ресурс заклинания — тот же, что path (учитывает копии с улучшениями, см. SpellResource.origin_path).
static func is_spell(spell: SpellResource, path: String) -> bool:
	return spell != null and spell.get_source_path() == path

static func is_ability(ability: AbilityResource, path: String) -> bool:
	return ability != null and ability.resource_path == path

static var _rum_name := ""
## Отображаемое имя «Рома» — им подписаны эффекты заклинания (source_ability).
static func rum_spell_name() -> String:
	if _rum_name == "":
		var spell := load(RUM_SPELL) as SpellResource
		_rum_name = spell.spell_name if spell != null else ""
	return _rum_name

## Список проблем: путь не найден или ресурс не того класса. Пусто — всё в порядке.
static func problems() -> Array[String]:
	var out: Array[String] = []
	for path in EXPECTED:
		if not ResourceLoader.exists(path):
			out.append(Tr.t("%s: файл не найден") % path)
			continue
		var res := load(path)
		var script: Script = res.get_script() if res != null else null
		var cls: String = script.get_global_name() if script != null else ""
		if cls != EXPECTED[path]:
			out.append(Tr.t("%s: ожидался %s, а это %s") % [path, EXPECTED[path], cls])
	return out

## Проверка при запуске игры (только отладочная сборка): ошибки — в консоль редактора.
static func validate() -> void:
	for p in problems():
		push_error("GameIds: " + p)
