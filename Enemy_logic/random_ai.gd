extends EnemyAI
class_name RandomAI
## Случайный ИИ без особых условий — вместо отдельных файлов-обёрток (Голем, Купидон,
## Матрос, Драугры…). Какой именно случайный выбор — настройка ресурса врага (policy):
## варианты различаются порядком бросков и выбором цели, поэтому сохранены все.

enum Policy {
	## Случайная доступная способность, первая подходящая цель (random_decision).
	FIRST_VALID,
	## Случайная доступная способность, случайная подходящая цель (random_ability_random_target).
	RANDOM_TARGET,
	## Одна случайная способность, случайная цель (random_pick_decision).
	RANDOM_PICK,
	## Как у бойцов Арены: союзники не рассматриваются (ArenaRandomLogic).
	ARENA,
	## Как у бойцов Арены, способности на союзников — по своей команде.
	ARENA_WITH_ALLIES,
	## Не действует (Валун).
	PASS,
}

@export var policy: Policy = Policy.FIRST_VALID


func decide(me: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	match policy:
		Policy.FIRST_VALID:
			return random_decision(me, ctx.heroes)
		Policy.RANDOM_TARGET:
			return random_ability_random_target(me, ctx.heroes)
		Policy.RANDOM_PICK:
			return random_pick_decision(me, ctx.heroes)
		Policy.ARENA:
			return arena_decision(me, ctx.heroes)
		Policy.ARENA_WITH_ALLIES:
			return arena_decision(me, ctx.heroes, ctx.allies)
	return AIDecision.none()
