extends EnemyAI
class_name BoulderLogic

## ИИ Валуна: всегда пропускает ход (провокационная метка обрабатывается в коде боя).

static func get_decision(_monster: Combatant, _heroes: Array) -> Dictionary:
	return {}

## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
