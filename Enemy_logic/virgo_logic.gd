extends EnemyAI
class_name VirgoLogic

## Дева: использует любую доступную способность из текущей позиции.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = usable_abilities(monster)

	if usable.is_empty():
		return {}

	var ability: AbilityResource = usable.pick_random()

	if ability.target_type == "Self" or ability.target_type == "All_Allies":
		return {"ability": ability, "target": monster}

	var target = first_valid_hero(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
