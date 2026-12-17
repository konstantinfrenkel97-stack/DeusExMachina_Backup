extends EnemyAI
class_name AquariusLogic

## Водолей: всегда использует Нескончаемый поток (атака по врагу с отбросом).

const ENDLESS_FLOW_ID := &"aquarius.endless_flow"  # «Нескончаемый поток»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var flow_ab := find_ability(monster, ENDLESS_FLOW_ID)
	if flow_ab != null and usable_from(flow_ab, monster.position_index, true):
		var t = first_valid_hero(heroes, flow_ab)
		if t:
			return AIDecision.new(flow_ab, t)

	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	var ability: AbilityResource = usable.pick_random()
	var t2 = first_valid_hero(heroes, ability)
	if t2:
		return AIDecision.new(ability, t2)
	return AIDecision.none()
