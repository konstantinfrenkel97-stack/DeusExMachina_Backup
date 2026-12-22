extends EnemyAI
class_name NemesisRandomLogic

## «Использует доступную способность» (Кракен и щупальца кракена): случайная из способностей,
## доступных с текущей позиции и имеющих цель; ульта входит в выбор, когда хватает величия.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var pool: Array = []
	for ab in monster.active_abilities:
		if ab != null:
			pool.append(ab)
	var ultimate: AbilityResource = monster.ultimate_ability
	if ultimate != null and monster.current_majesty >= ultimate.majesty_cost:
		pool.append(ultimate)
	pool.shuffle()
	for ab in pool:
		var decision: AIDecision = decision_for(monster, heroes, ab)
		if not decision.is_empty():
			return decision
	return AIDecision.none()


## Решение (AIDecision) для способности, если её можно применить с текущей позиции и есть цель.
static func decision_for(monster: Combatant, heroes: Array, ability: AbilityResource) -> AIDecision:
	if ability == null or not monster.can_use_ability_from_position(ability):
		return AIDecision.none()
	if ability.target_type == TargetTypes.SELF or ability.target_type == TargetTypes.ALL_ENEMIES:
		return AIDecision.new(ability, monster)
	var valid: Array = []
	for h in heroes:
		if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ability):
			valid.append(h)
	if valid.is_empty():
		return AIDecision.none()
	return AIDecision.new(ability, valid.pick_random())
