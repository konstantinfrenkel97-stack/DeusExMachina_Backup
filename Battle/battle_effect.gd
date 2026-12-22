class_name BattleEffect
extends RefCounted
## Один активный эффект бойца (Combatant.active_effects): бафф, дебафф, метка, оглушение,
## периодический урон. Раньше — словарь {"stat", "value", ...}, где опечатка в ключе молча
## давала значение по умолчанию; теперь поля с типами проверяет компилятор.
##
## Создание:  BattleEffect.make("armor", -5, 2, "unicorn_counter_accuracy", &"passive.unicorn")
## Дополнительно (цепочкой): .not_dispellable(), .for_display(), .with_owner(caster),
##                            .with_linked(unit), .as_voodoo_copy()

## Характеристика или вид эффекта: "armor", "damage", "periodic_damage", "stun", "rooted",
## а также метки ("provocation_mark", "voodoo_marked"…).
var stat: String = ""
## Величина: изменение характеристики, урон за ход для periodic_damage, сила метки.
var value: int = 0
## Сколько ходов осталось; -1 — до конца боя.
var duration: int = 0
## Постоянный id вида эффекта ("rooted", "thor_berserk_aura_damage"…), "" — обычный эффект.
var effect_id: String = ""
## Откуда эффект (см. EffectSource): способность, пассивка, заклинание, локация.
var source_id: StringName = &""
## Снимается развеиванием (dispel). Ауры пассивок — нет.
var dispellable: bool = true
## Только для показа (иконка/подсказка): характеристику уже учитывает пассивка.
var display_only: bool = false
## Кто наложил (метки, которые срабатывают от владельца: «Колючий куст», «Стая воронов»).
var owner: Combatant = null
## Связанный боец («Кукла вуду»: кому передаются урон и дебаффы меченого).
var linked: Combatant = null
## Копия дебаффа, переданная «Куклой вуду» (дальше не передаётся).
var voodoo_copy: bool = false
## «Топь» (Болото): накопленные стеки и сколько характеристик снято — чтобы вернуть их,
## когда герой уходит с первой позиции.
var stacks: int = 0
var init_loss: int = 0
var armor_loss: int = 0
var evasion_loss: int = 0
## «Забвение» (stat "forget"): уровни бывают дробными (Гильотина Дьявола — 0,5), поэтому
## не в целом value, а здесь.
var forget_levels: float = 0.0

## Какие поля заданы явно — для to_dict() (журналы, эталонные тесты): та же запись, что
## давал прежний словарь, без полей по умолчанию, которых в нём не было.
var _given: PackedStringArray = []

const _BASE := ["stat", "value", "duration"]


static func make(p_stat: String, p_value: int, p_duration: int, p_effect_id: String = "", p_source_id: StringName = &"") -> BattleEffect:
	var e := BattleEffect.new()
	e.stat = p_stat
	e.value = p_value
	e.duration = p_duration
	e._given = PackedStringArray(_BASE)
	if p_effect_id != "":
		e.effect_id = p_effect_id
		e._given.append("effect_id")
	if p_source_id != &"":
		e.source_id = p_source_id
		e._given.append("source_id")
	return e


## Уровни забвения (каждый — -10% удачи) до конца боя.
## value — только знак (1), как было в словаре с дробным значением: общий код, который
## делит эффекты на баффы и дебаффы по знаку value, видит забвение так же, как раньше.
static func forget(levels: float, p_source_id: StringName) -> BattleEffect:
	var e := make("forget", 1 if levels > 0.0 else 0, -1, "forget", p_source_id)
	e.forget_levels = levels
	return e


func not_dispellable() -> BattleEffect:
	dispellable = false
	_mark("dispellable")
	return self

func for_display() -> BattleEffect:
	display_only = true
	_mark("display_only")
	return self

func with_owner(unit: Combatant) -> BattleEffect:
	owner = unit
	_mark("owner")
	return self

func with_linked(unit: Combatant) -> BattleEffect:
	linked = unit
	_mark("linked")
	return self

func as_voodoo_copy() -> BattleEffect:
	voodoo_copy = true
	_mark("voodoo_copy")
	return self

func with_swamp_stacks() -> BattleEffect:
	for key in ["stacks", "init_loss", "armor_loss", "evasion_loss"]:
		_mark(key)
	return self

func without_linked() -> BattleEffect:
	linked = null
	var i := _given.find("linked")
	if i >= 0:
		_given.remove_at(i)
	return self

func with_id(p_effect_id: String) -> BattleEffect:
	effect_id = p_effect_id
	_mark("effect_id")
	return self

func with_source(p_source_id: StringName) -> BattleEffect:
	source_id = p_source_id
	_mark("source_id")
	return self


## Независимая копия (те же поля; owner/linked — ссылки на тех же бойцов).
func copy() -> BattleEffect:
	var e := BattleEffect.new()
	e.stat = stat
	e.value = value
	e.duration = duration
	e.effect_id = effect_id
	e.source_id = source_id
	e.dispellable = dispellable
	e.display_only = display_only
	e.owner = owner
	e.linked = linked
	e.voodoo_copy = voodoo_copy
	e.stacks = stacks
	e.init_loss = init_loss
	e.armor_loss = armor_loss
	e.evasion_loss = evasion_loss
	e.forget_levels = forget_levels
	e._given = _given.duplicate()
	return e


## Запись как прежний словарь — для журнала боя и эталонных тестов (их хэши записаны на
## словарях и не должны меняться оттого, что запись стала объектом).
func to_dict() -> Dictionary:
	var d := {}
	for key in _given:
		d[key] = get(key)
	if stat == Stats.FORGET:
		d["value"] = forget_levels
	return d


func _to_string() -> String:
	return str(to_dict())


func _mark(key: String) -> void:
	if not _given.has(key):
		_given.append(key)
