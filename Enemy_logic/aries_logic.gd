extends EnemyAI
class_name AriesLogic

## Овен: использует любую доступную способность (Боднуть / Отскочить) из текущей позиции.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)

	if usable.is_empty():
		return AIDecision.none()

	var ability: AbilityResource = usable.pick_random()

	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)

	var target = first_valid_hero(heroes, ability)
	if target:
		return AIDecision.new(ability, target)
	return AIDecision.none()
