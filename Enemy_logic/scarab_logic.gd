extends EnemyAI
class_name ScarabLogic

## Золотой скарабей:
## • нет союзников кроме других Золотых скарабеев — всегда «Царапать»;
## • иначе, если союзников (любых) 2+ — 70% «На удачу», иначе «Зарыться в песок».

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	var living_allies = 0
	var non_scarab_allies = 0
	for a in allies:
		if a and a.current_hp > 0 and a != monster:
			living_allies += 1
			if a.ai_script != monster.ai_script:
				non_scarab_allies += 1
	var scratch = find_by_marker(monster, "scarab_scratch")
	var luck = find_by_marker(monster, "scarab_good_luck")
	var bury = find_by_marker(monster, "scarab_bury_in_sand")
	if non_scarab_allies == 0:
		if scratch and is_usable(monster, scratch):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, scratch):
					return {"ability": scratch, "target": h}
	if living_allies >= 2 and luck and is_usable(monster, luck) and randf() < 0.70:
		return {"ability": luck, "target": monster}
	if bury and is_usable(monster, bury):
		return {"ability": bury, "target": monster}
	return random_decision_strict(monster, heroes)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision_with_allies(monster, ctx.heroes, ctx.allies)
