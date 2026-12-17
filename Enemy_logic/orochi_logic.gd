extends EnemyAI
class_name OrochiLogic

## Яматано Орочи (немезис Островов). ИИ в описании не задан, поэтому — случайная доступная
## способность (как у Кракена), но ульта «Нескончаемый рост» берётся в выбор только когда
## общий пул щитов смерти неполный: иначе она ничего бы не дала.

const MAX_SHIELDS := 8


func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var pool: Array = []
	for ab in monster.active_abilities:
		if ab != null:
			pool.append(ab)
	var ultimate: AbilityResource = monster.ultimate_ability
	var shields: int = monster.mech.orochi_shields
	if ultimate != null and monster.current_majesty >= ultimate.majesty_cost and shields < MAX_SHIELDS:
		pool.append(ultimate)
	pool.shuffle()
	for ab in pool:
		var decision: AIDecision = NemesisRandomLogic.decision_for(monster, heroes, ab)
		if not decision.is_empty():
			return decision
	return AIDecision.none()
