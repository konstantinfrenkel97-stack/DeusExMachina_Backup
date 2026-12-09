extends EnemyAI
class_name VirgoLogic

## Дева: использует любую доступную способность из текущей позиции.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index:
			if ab.usable_from_positions[monster.position_index]:
				usable.append(ab)

	if usable.is_empty():
		return {}

	var ability: AbilityResource = usable.pick_random()

	if ability.target_type == "Self" or ability.target_type == "All_Allies":
		return {"ability": ability, "target": monster}

	var target = first_valid_hero(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
