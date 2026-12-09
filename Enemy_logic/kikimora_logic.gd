extends EnemyAI
class_name KikimoraLogic

## Кикимора: использует случайный доступный навык.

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

	var ability: AbilityResource = usable[randi() % usable.size()]

	if ability.target_type == "Self":
		return {"ability": ability, "target": monster}

	if ability.target_type == "All_Enemies":
		var alive: Array = []
		for h in heroes:
			if h and h.current_hp > 0:
				alive.append(h)
		if not alive.is_empty():
			return {"ability": ability, "target": alive[0]}
		return {}

	var target = random_target(heroes, ability)
	if target:
		return {"ability": ability, "target": target}

	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
