class_name WeightedAI
extends EnemyAI
## Шаблон ИИ врага, заданный данными (CharacterResource.ai), а не отдельным скриптом:
## «особая способность на себя с шансом chance, если выполнено условие; иначе — случайная
## доступная способность». Шанс, способность и условие правятся в инспекторе бойца.
##
## Порядок проверок и бросков случайных чисел — тот же, что был в заменённых скриптах
## (проверено эталоном ИИ, _test/ai_golden_test), поэтому поведение врагов не изменилось.
## Враги с особой логикой — свой наследник EnemyAI (Enemy_logic/*_logic.gd).

## Как проверять, доступна ли способность с позиции бойца.
enum UsableCheck {
	LENIENT,  ## позиция не отмечена в usable_from_positions — доступна
	STRICT,   ## не отмечена — недоступна
}
enum Condition {
	NONE,               ## без условия
	SELF_LACKS_EFFECT,  ## на бойце нет эффекта condition_effect_id (напр. стойка ещё не принята)
	SELF_HAS_EFFECT,    ## на бойце есть эффект condition_effect_id
	SELF_HP_BELOW,      ## здоровье бойца ниже condition_hp_fraction от максимума
}
enum Fallback {
	RANDOM,                 ## любая доступная (EnemyAI.random_decision)
	RANDOM_EXCEPT_SPECIAL,  ## любая доступная, кроме особой
	RANDOM_STRICT,          ## любая доступная, строгая проверка позиции (EnemyAI.random_decision_strict)
}

## id особой способности (AbilityResource.id). Применяется на самого бойца.
@export var special_ability_id: StringName = &""
## Шанс применить особую способность, когда она доступна и условие выполнено.
@export_range(0.0, 1.0, 0.01) var chance: float = 0.7
@export var usable_check: UsableCheck = UsableCheck.LENIENT
@export var condition: Condition = Condition.NONE
## Эффект для условий SELF_*_EFFECT: effect_id эффекта (напр. "warrior_of_day_stance")
## ИЛИ id способности-источника (source_id, напр. "jester.sure_hit") — для обычных баффов,
## у которых своего effect_id нет.
@export var condition_effect_id: String = ""
@export_range(0.0, 1.0, 0.01) var condition_hp_fraction: float = 0.5
## Порядок «условие → бросок → поиск способности» (иначе «способность → условие → бросок»).
## Влияет только на последовательность случайных чисел.
@export var roll_before_lookup: bool = false
@export var fallback: Fallback = Fallback.RANDOM


func decide(me: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(_decide(me, ctx))

func _decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	var heroes: Array = ctx.heroes
	var special: AbilityResource = null
	if roll_before_lookup:
		if _condition_ok(monster) and randf() < chance:
			special = EnemyAI.find_ability(monster, special_ability_id)
			if special != null and _usable(monster, special):
				return {"ability": special, "target": monster}
	else:
		special = EnemyAI.find_ability(monster, special_ability_id)
		if special != null and _usable(monster, special) and _condition_ok(monster):
			if randf() < chance:
				return {"ability": special, "target": monster}
	match fallback:
		Fallback.RANDOM_STRICT:
			return EnemyAI.random_decision_strict(monster, heroes)
		Fallback.RANDOM_EXCEPT_SPECIAL:
			return EnemyAI.random_decision(monster, heroes, special)
		_:
			return EnemyAI.random_decision(monster, heroes)


func _usable(monster: Combatant, ab: AbilityResource) -> bool:
	if usable_check == UsableCheck.STRICT:
		return usable_from(ab, monster.position_index, false)
	return usable_from(ab, monster.position_index, true)


func _condition_ok(monster: Combatant) -> bool:
	match condition:
		Condition.SELF_LACKS_EFFECT:
			return not _has_condition_effect(monster)
		Condition.SELF_HAS_EFFECT:
			return _has_condition_effect(monster)
		Condition.SELF_HP_BELOW:
			return float(monster.current_hp) / float(monster.max_hp) < condition_hp_fraction
	return true


func _has_condition_effect(monster: Combatant) -> bool:
	if EnemyAI.has_effect(monster, condition_effect_id):
		return true
	var source := StringName(condition_effect_id)
	for e in monster.active_effects:
		if e.source_id == source:
			return true
	return false
