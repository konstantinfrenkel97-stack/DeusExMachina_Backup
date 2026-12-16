extends EnemyAI
class_name MummyLogic

## Мумия: если ни на одном враге нет «Древнего проклятия» — наложить его.
## Иначе — случайная доступная способность.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var curse_ab = find_by_marker(monster, "mummy_ancient_curse")
	if curse_ab and usable_from(curse_ab, monster.position_index, false):
		var any_cursed := false
		for h in heroes:
			if h and h.current_hp > 0:
				for eff in h.active_effects:
					if eff.effect_id == "mummy_ancient_curse_mark":
						any_cursed = true
						break
				if any_cursed:
					break
		if not any_cursed:
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, curse_ab):
					return {"ability": curse_ab, "target": h}
	return random_decision_strict(monster, heroes)


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
