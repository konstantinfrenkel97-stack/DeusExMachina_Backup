extends EnemyAI
class_name BaldrLogic

## Бальдр (друг немезида Хельхейма): применяет доступную способность. Если может
## применить ульту (хватает величия и позиция позволяет) — применяет её.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var ultimate: AbilityResource = monster.ultimate_ability
	if ultimate != null and ultimate.majesty_cost > 0 and monster.current_majesty >= ultimate.majesty_cost:
		if usable_from(ultimate, monster.position_index, false):
			return {"ability": ultimate, "target": monster}

	var usable: Array = usable_abilities(monster)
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


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
