extends EnemyAI
class_name KikimoraLogic

## Кикимора: использует случайный доступный навык.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)

	if usable.is_empty():
		return AIDecision.none()

	var ability: AbilityResource = usable[randi() % usable.size()]

	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)

	if ability.target_type == TargetTypes.ALL_ENEMIES:
		var alive: Array = []
		for h in heroes:
			if h and h.current_hp > 0:
				alive.append(h)
		if not alive.is_empty():
			return AIDecision.new(ability, alive[0])
		return AIDecision.none()

	var target = random_target(heroes, ability)
	if target:
		return AIDecision.new(ability, target)

	return AIDecision.none()
