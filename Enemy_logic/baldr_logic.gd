extends EnemyAI
class_name BaldrLogic

## Бальдр (друг немезида Хельхейма): применяет доступную способность. Если может
## применить ульту (хватает величия и позиция позволяет) — применяет её.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var ultimate: AbilityResource = monster.ultimate_ability
	if ultimate != null and ultimate.majesty_cost > 0 and monster.current_majesty >= ultimate.majesty_cost:
		if usable_from(ultimate, monster.position_index, false):
			return AIDecision.new(ultimate, monster)

	var usable: Array = usable_abilities(monster)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF or ab.target_type == TargetTypes.ALL_ENEMIES:
			return AIDecision.new(ab, monster)
		var target = first_valid_hero(heroes, ab)
		if target:
			return AIDecision.new(ab, target)
	return AIDecision.none()
