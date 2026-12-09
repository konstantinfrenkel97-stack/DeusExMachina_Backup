extends EnemyAI
class_name BaldrLogic

## Бальдр (друг немезида Хельхейма): применяет доступную способность. Если может
## применить ульту (хватает величия и позиция позволяет) — применяет её.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var ultimate: AbilityResource = monster.ultimate_ability
	if ultimate != null and ultimate.majesty_cost > 0 and monster.current_majesty >= ultimate.majesty_cost:
		if ultimate.usable_from_positions.size() > monster.position_index and ultimate.usable_from_positions[monster.position_index]:
			return {"ability": ultimate, "target": monster}

	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index and ab.usable_from_positions[monster.position_index]:
			usable.append(ab)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self" or ab.target_type == "All_Enemies":
			return {"ability": ab, "target": monster}
		var target = first_valid_hero(heroes, ab)
		if target:
			return {"ability": ab, "target": target}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
