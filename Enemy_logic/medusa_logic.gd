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

	if not is_usable_from_position(chosen, monster.position_index):
		return random_decision(monster, heroes)

	for h in heroes:
		if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, chosen):
			return {"ability": chosen, "target": h}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
