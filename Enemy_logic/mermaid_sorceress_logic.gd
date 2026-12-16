extends EnemyAI
class_name MermaidSorceressLogic

## Русалка волшебница: если живых союзников ≤ 1 — всегда «Гнев океана».
## Иначе — случайный доступный навык.

const OCEAN_WRATH_ID := &"mermaid_sorceress.ocean_wrath"  # «Гнев океана»

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	var living_allies := 0
	for a in allies:
		if a and a.current_hp > 0:
			living_allies += 1
	var wrath_ab := find_ability(monster, OCEAN_WRATH_ID)
	if living_allies <= 1 and wrath_ab != null and usable_from(wrath_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, wrath_ab):
				return {"ability": wrath_ab, "target": h}
	# Иначе — случайная доступная способность (включая баффы/стойку на союзников).
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		if ab.target_type == "Ally" or ab.target_type == "All_Allies":
			for a in allies:
				if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, ab):
					return {"ability": ab, "target": a}
		else:
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
					return {"ability": ab, "target": h}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision_with_allies(monster, ctx.heroes, ctx.allies))
