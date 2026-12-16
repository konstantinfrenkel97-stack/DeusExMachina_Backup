extends EnemyAI
class_name CaptainLogic

## Капитан: проверяет дебаффы меткости у союзников, применяет «Мотивация».
## «Пьяный выстрел» применяет только если на него нанесено заклинание «Ром».
## Иначе применяет другой доступный скилл.

const MOTIVATION_ID := &"captain.motivation"  # «Мотивация»
const DRUNK_SHOT_ID := &"captain.drunk_shot"  # «Пьяный выстрел»
const PARROT_ID := &"captain.parrot_torture"  # «Пытка попугаем»
const HOOK_ID := &"captain.hook_strike"  # «Удар крюком»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var allies: Array = _get_allies(monster)
	
	# 1. Проверяем, есть ли у союзника дебафф меткости → Мотивация
	if _has_ally_accuracy_debuff(allies):
		var motivation = find_ability(monster, MOTIVATION_ID)
		if motivation and usable_from(motivation, monster.position_index, false):
			return {"ability": motivation, "target": monster}
	
	# 2. Пьяный выстрел — только если на капитане есть эффект от «Ром»
	if _has_rum_effect(monster):
		var drunk = find_ability(monster, DRUNK_SHOT_ID)
		if drunk and usable_from(drunk, monster.position_index, false):
			var target = random_target(heroes, drunk)
			if target:
				return {"ability": drunk, "target": target}
	
	# 3. Другие доступные навыки (кроме Пьяного выстрела и Мотивации)
	var usable = usable_abilities_except(monster, [DRUNK_SHOT_ID, MOTIVATION_ID])
	if not usable.is_empty():
		for ab in usable:
			if ab.target_type == "Self" or ab.target_type == "All_Allies":
				return {"ability": ab, "target": monster}
			var t = random_target(heroes, ab)
			if t:
				return {"ability": ab, "target": t}
	
	# 4. Резерв — любой доступный навык
	var all_usable = usable_abilities(monster)
	for ab in all_usable:
		if ab.target_type == "Self" or ab.target_type == "All_Allies":
			return {"ability": ab, "target": monster}
		var t = random_target(heroes, ab)
		if t:
			return {"ability": ab, "target": t}
	
	return {}

static func _has_ally_accuracy_debuff(allies: Array) -> bool:
	for ally in allies:
		if ally == null or ally.current_hp <= 0:
			continue
		for eff in ally.active_effects:
			var stat = eff.stat
			var val = eff.value
			if stat == "accuracy" and val < 0:
				return true
	return false

static func _has_rum_effect(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		var src = eff.source_id
		if src == GameIds.RUM_SPELL:
			return true
	return false

static func _get_allies(monster: Combatant) -> Array:
	# Возвращает «союзников» — здесь мы просто возвращаем пустой массив,
	# реальный список союзников передаётся через battle_scene.
	# Капитан проверяет только себя для Ром-эффекта.
	# Для проверки дебаффов союзников ИИ нужен доступ к команде.
	# Это обрабатывается через расширенную сигнатуру get_decision.
	return []

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	# 1. Проверяем, есть ли у союзника дебафф меткости → Мотивация
	if _has_ally_accuracy_debuff(allies):
		var motivation = find_ability(monster, MOTIVATION_ID)
		if motivation and usable_from(motivation, monster.position_index, false):
			return {"ability": motivation, "target": monster}
	
	# 2. Пьяный выстрел — только если на капитане есть эффект от «Ром»
	if _has_rum_effect(monster):
		var drunk = find_ability(monster, DRUNK_SHOT_ID)
		if drunk and usable_from(drunk, monster.position_index, false):
			var target = random_target(heroes, drunk)
			if target:
				return {"ability": drunk, "target": target}
	
	# 3. Другие доступные навыки
	var usable = usable_abilities_except(monster, [DRUNK_SHOT_ID, MOTIVATION_ID])
	if not usable.is_empty():
		for ab in usable:
			if ab.target_type == "Self" or ab.target_type == "All_Allies":
				return {"ability": ab, "target": monster}
			var t = random_target(heroes, ab)
			if t:
				return {"ability": ab, "target": t}
	
	# 4. Резерв
	var all_usable = usable_abilities(monster)
	for ab in all_usable:
		if ab.target_type == "Self" or ab.target_type == "All_Allies":
			return {"ability": ab, "target": monster}
		var t = random_target(heroes, ab)
		if t:
			return {"ability": ab, "target": t}
	
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision_with_allies(monster, ctx.heroes, ctx.allies))
