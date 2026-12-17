extends EnemyAI
class_name GriffinLogic

## Грифон: 40% «Пикировать», 60% «Небесное копьё».

const DIVE_ID := &"griffin.dive"  # «Пикировать»
const SKY_SPEAR_ID := &"griffin.sky_spear"  # «Небесное копье»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var dive_ab := find_ability(monster, DIVE_ID)
	var spear_ab := find_ability(monster, SKY_SPEAR_ID)
	if randf() < 0.40 and dive_ab != null and usable_from(dive_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, dive_ab):
				return AIDecision.new(dive_ab, h)
	if spear_ab != null and usable_from(spear_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, spear_ab):
				return AIDecision.new(spear_ab, h)
	# Fallback: любая доступная
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
					return AIDecision.new(ab, h)
	return AIDecision.none()
