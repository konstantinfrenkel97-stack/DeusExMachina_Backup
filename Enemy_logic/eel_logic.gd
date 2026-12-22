extends EnemyAI
class_name EelLogic

## Угорь:
## - Спокойные воды (is_raging=false) → с шансом 70% «Оплетание» (приоритет по цели в стойке).
## - Бурные потоки (is_raging=true) → с шансом 70% «Двойной укус».
## - Иначе — другой доступный навык.

const ENTANGLE_ID := &"eel.entangle"  # «Оплетание»
const DOUBLE_BITE_ID := &"eel.double_bite"  # «Двойной укус»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var is_raging: bool = ctx.is_raging
	var entangle_ab := find_ability(monster, ENTANGLE_ID)
	var bite_ab := find_ability(monster, DOUBLE_BITE_ID)

	if not is_raging and entangle_ab != null and usable_from(entangle_ab, monster.position_index, true):
		if randf() < 0.70:
			# Приоритет — цель в стойке.
			for h in heroes:
				if h and h.current_hp > 0 and h.active_stance != null and Combatant.can_be_targeted_at(h, entangle_ab):
					return AIDecision.new(entangle_ab, h)
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, entangle_ab):
					return AIDecision.new(entangle_ab, h)

	if is_raging and bite_ab != null and usable_from(bite_ab, monster.position_index, true):
		if randf() < 0.70:
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, bite_ab):
					return AIDecision.new(bite_ab, h)

	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
