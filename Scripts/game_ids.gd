class_name GameIds
## Ресурсы, на которые код ссылается как на конкретные объекты, — по неизменяемому id
## (см. GameRegistry). Имя можно переименовать или перевести, файл — перенести: id остаётся.
## Все id проверяются при запуске (validate(), отладочная сборка) и тестом _test/game_ids_test.

## Заклинание «Ром» (Корабли): особые правила целей, порядок в списке, лечение Моряка.
## Им же подписаны эффекты заклинания (source_id).
const RUM_SPELL := &"spell.rum"
## Сет — спрайт поднят на 10% (как у Осириса), см. combatant_visual.gd.
const SET_GOD := &"set"
## Индиго: «Охота»/«Разорвать» снимают стаки «Взять след».
const INDIGO_HUNT := &"indigo.hunt"
const INDIGO_TEAR := &"indigo.tear"
## Леший: «Ни шагу» — запасной выбор ИИ.
const LESHY_NI_SHAGU := &"leshy.ni_shagu"

## Суккуб: пассивка «-30% урона от богов» не действует на Дану, Моргану и Чернобога.
const DANU_GOD := &"danu"
const MORGAN_GOD := &"morgan"
const CHERNOBOG_GOD := &"chernobog"
const SUCCUBUS_RESIST_IGNORED_BY: Array[StringName] = [DANU_GOD, MORGAN_GOD, CHERNOBOG_GOD]
## Комбинация «Штормовое предупреждение»: Тор начинает бой с меткой Громового молота,
## Зевс — с метками Нескончаемого шторма (GodCombo.thor_hammer_start_turns / zeus_storm_start_marks).
const THOR_GOD := &"thor"
const ZEUS_GOD := &"zeus"

## id → ожидаемый класс ресурса (для проверки при запуске).
const EXPECTED := {
	RUM_SPELL: "SpellResource",
	SET_GOD: "CharacterResource",
	INDIGO_HUNT: "AbilityResource",
	INDIGO_TEAR: "AbilityResource",
	LESHY_NI_SHAGU: "AbilityResource",
	DANU_GOD: "CharacterResource",
	MORGAN_GOD: "CharacterResource",
	CHERNOBOG_GOD: "CharacterResource",
	THOR_GOD: "CharacterResource",
	ZEUS_GOD: "CharacterResource",
}

## Это именно это заклинание? Копия с улучшениями (duplicate) сохраняет id.
static func is_spell(spell: SpellResource, id: StringName) -> bool:
	return spell != null and spell.id == id

static func is_ability(ability: AbilityResource, id: StringName) -> bool:
	return ability != null and ability.id == id

## Список проблем: путь не найден или ресурс не того класса. Пусто — всё в порядке.
static func problems() -> Array[String]:
	var out: Array[String] = []
	for id in EXPECTED:
		if not GameRegistry.has(id) or not ResourceLoader.exists(GameRegistry.path_of(id)):
			out.append("%s: ресурс с таким id не найден" % id)
			continue
		var res := GameRegistry.get_resource(id)
		var path := GameRegistry.path_of(id)
		var script: Script = res.get_script() if res != null else null
		var cls: String = script.get_global_name() if script != null else ""
		if cls != EXPECTED[id]:
			out.append("%s (%s): ожидался %s, а это %s" % [id, path, EXPECTED[id], cls])
	return out

## Проверка при запуске игры (только отладочная сборка): ошибки — в консоль редактора.
static func validate() -> void:
	for p in problems():
		push_error("GameIds: " + p)
