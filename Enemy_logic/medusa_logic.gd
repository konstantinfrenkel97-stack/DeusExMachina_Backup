extends EnemyAI
class_name MedusaLogic

## Медуза: с вероятностью 70% — «Проклятый взгляд», иначе — «Змеиный укус».

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var gaze_ab := find_by_marker(monster, "medusa_cursed_gaze")
	var bite_ab := find_by_marker(monster, "medusa_snake_bite")

	var chosen: AbilityResource = null
	if gaze_ab != null and bite_ab != null:
		chosen = gaze_ab if randf() < 0.70 else bite_ab
	elif gaze_ab != null:
		chosen = gaze_ab
	elif bite_ab != null:
		chosen = bite_ab

	if chosen == null:
		return random_decision(monster, heroes)

	if not usable_from(chosen, monster.position_index, true):
		return random_decision(monster, heroes)

	for h in heroes:
		if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, chosen):
			return {"ability": chosen, "target": h}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
