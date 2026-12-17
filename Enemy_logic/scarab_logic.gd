extends EnemyAI
class_name ScarabLogic

## Золотой скарабей:
## • нет союзников кроме других Золотых скарабеев — всегда «Царапать»;
## • иначе, если союзников (любых) 2+ — 70% «На удачу», иначе «Зарыться в песок».

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var living_allies := 0
	var non_scarab_allies := 0
	for a in allies:
		if a and a.current_hp > 0 and a != monster:
			living_allies += 1
			if not (a.ai is ScarabLogic):
				non_scarab_allies += 1
	var scratch = find_by_marker(monster, "scarab_scratch")
	var luck = find_by_marker(monster, "scarab_good_luck")
	var bury = find_by_marker(monster, "scarab_bury_in_sand")
	if non_scarab_allies == 0:
		if scratch and usable_from(scratch, monster.position_index, false):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, scratch):
					return AIDecision.new(scratch, h)
	if living_allies >= 2 and luck and usable_from(luck, monster.position_index, false) and randf() < 0.70:
		return AIDecision.new(luck, monster)
	if bury and usable_from(bury, monster.position_index, false):
		return AIDecision.new(bury, monster)
	return random_decision_strict(monster, heroes)
