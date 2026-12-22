extends EnemyAI
class_name MermaidSorceressLogic

## Русалка волшебница: если живых союзников ≤ 1 — всегда «Гнев океана».
## Иначе — случайный доступный навык.

const OCEAN_WRATH_ID := &"mermaid_sorceress.ocean_wrath"  # «Гнев океана»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var living_allies := 0
	for a in allies:
		if a and a.current_hp > 0:
			living_allies += 1
	var wrath_ab := find_ability(monster, OCEAN_WRATH_ID)
	if living_allies <= 1 and wrath_ab != null and usable_from(wrath_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, wrath_ab):
				return AIDecision.new(wrath_ab, h)
	# Иначе — случайная доступная способность (включая баффы/стойку на союзников).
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
		if ab.target_type == TargetTypes.ALLY or ab.target_type == TargetTypes.ALL_ALLIES:
			for a in allies:
				if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, ab):
					return AIDecision.new(ab, a)
		else:
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
					return AIDecision.new(ab, h)
	return AIDecision.none()
