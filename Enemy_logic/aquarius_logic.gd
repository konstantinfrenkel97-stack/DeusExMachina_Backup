extends EnemyAI
class_name AquariusLogic

## Водолей: всегда использует Нескончаемый поток (атака по врагу с отбросом).

const ENDLESS_FLOW_ID := &"aquarius.endless_flow"  # «Нескончаемый поток»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var flow_ab := find_ability(monster, ENDLESS_FLOW_ID)
	if flow_ab != null and usable_from(flow_ab, monster.position_index, true):
		var t = first_valid_hero(heroes, flow_ab)
		if t:
			return {"ability": flow_ab, "target": t}

	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	if usable.is_empty():
		return {}
	var ability: AbilityResource = usable.pick_random()
	var t2 = first_valid_hero(heroes, ability)
	if t2:
		return {"ability": ability, "target": t2}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
