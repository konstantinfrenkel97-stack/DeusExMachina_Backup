extends EnemyAI
class_name CaptainLogic

## Капитан: проверяет дебаффы меткости у союзников, применяет «Мотивация».
## «Пьяный выстрел» применяет только если на него нанесено заклинание «Ром».
## Иначе применяет другой доступный скилл.

const MOTIVATION_ID := &"captain.motivation"  # «Мотивация»
const DRUNK_SHOT_ID := &"captain.drunk_shot"  # «Пьяный выстрел»
const PARROT_ID := &"captain.parrot_torture"  # «Пытка попугаем»
const HOOK_ID := &"captain.hook_strike"  # «Удар крюком»

static func _has_ally_accuracy_debuff(allies: Array) -> bool:
	for ally in allies:
		if ally == null or ally.current_hp <= 0:
			continue
		for eff in ally.active_effects:
			var stat = eff.stat
			var val = eff.value
			if stat == Stats.ACCURACY and val < 0:
				return true
	return false

static func _has_rum_effect(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		var src = eff.source_id
		if src == GameIds.RUM_SPELL:
			return true
	return false

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	# 1. Проверяем, есть ли у союзника дебафф меткости → Мотивация
	if _has_ally_accuracy_debuff(allies):
		var motivation = find_ability(monster, MOTIVATION_ID)
		if motivation and usable_from(motivation, monster.position_index, false):
			return AIDecision.new(motivation, monster)
	
	# 2. Пьяный выстрел — только если на капитане есть эффект от «Ром»
	if _has_rum_effect(monster):
		var drunk = find_ability(monster, DRUNK_SHOT_ID)
		if drunk and usable_from(drunk, monster.position_index, false):
			var target = random_target(heroes, drunk)
			if target:
				return AIDecision.new(drunk, target)
	
	# 3. Другие доступные навыки
	var usable = usable_abilities_except(monster, [DRUNK_SHOT_ID, MOTIVATION_ID])
	if not usable.is_empty():
		for ab in usable:
			if ab.target_type == TargetTypes.SELF or ab.target_type == TargetTypes.ALL_ALLIES:
				return AIDecision.new(ab, monster)
			var t = random_target(heroes, ab)
			if t:
				return AIDecision.new(ab, t)
	
	# 4. Резерв
	var all_usable = usable_abilities(monster)
	for ab in all_usable:
		if ab.target_type == TargetTypes.SELF or ab.target_type == TargetTypes.ALL_ALLIES:
			return AIDecision.new(ab, monster)
		var t = random_target(heroes, ab)
		if t:
			return AIDecision.new(ab, t)
	
	return AIDecision.none()
