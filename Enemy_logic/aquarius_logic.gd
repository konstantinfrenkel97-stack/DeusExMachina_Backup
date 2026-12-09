extends EnemyAI
class_name AquariusLogic

## Водолей: всегда использует Нескончаемый поток (атака по врагу с отбросом).

const ENDLESS_FLOW_PATH = "res://Enemies/Sky/Stars/Aquarius/endless_flow.tres"  # «Нескончаемый поток»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var flow_ab := find_ability(monster, ENDLESS_FLOW_PATH)
	if flow_ab != null and is_usable_from_position(flow_ab, monster.position_index):
		var t = first_valid_hero(heroes, flow_ab)
		if t:
			return {"ability": flow_ab, "target": t}

	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if is_usable_from_position(ab, monster.position_index):
			usable.append(ab)
	if usable.is_empty():
		return {}
	var ability: AbilityResource = usable.pick_random()
	var t2 = first_valid_hero(heroes, ability)
	if t2:
		return {"ability": ability, "target": t2}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
