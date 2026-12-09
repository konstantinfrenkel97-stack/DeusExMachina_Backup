extends EnemyAI
class_name OniWarriorLogic

## Синий Они: использует случайную доступную способность.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	return random_ability_random_target(monster, heroes)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
