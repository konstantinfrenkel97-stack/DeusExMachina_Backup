extends EnemyAI
class_name NanahueLogic

## Нанауэ: если есть цель с периодическим уроном — с шансом 70% применяет «Поглотить».
## Иначе — случайная доступная способность.

const DEVOUR_ID := &"nanahue.devour"  # «Поглотить»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var devour_ab := find_ability(monster, DEVOUR_ID)
	if devour_ab != null and usable_from(devour_ab, monster.position_index, true):
		# Ищем цель с периодическим уроном, по которой можно применить Поглотить.
		if randf() < 0.70:
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, devour_ab) and _has_periodic(h):
					return AIDecision.new(devour_ab, h)
	# Иначе — случайная доступная способность.
	return random_decision(monster, heroes)


static func _has_periodic(unit: Combatant) -> bool:
	for e in unit.active_effects:
		if e.stat == Stats.PERIODIC_DAMAGE:
			return true
	return false
