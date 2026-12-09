extends EnemyAI
class_name DwarfShieldLogic

## ИИ Гнома-щитовика: случайный выбор способности.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	return ArenaRandomLogic.get_decision(monster, heroes)

## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
