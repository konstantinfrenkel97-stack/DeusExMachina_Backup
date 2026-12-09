extends EnemyAI
class_name SphinxLogic

## Сфинкс: при HP <50% — 50% шанс «Облик статуи».
## Иначе — случайная доступная способность.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	if float(monster.current_hp) / float(monster.max_hp) < 0.50:
		if randf() < 0.50:
			var statue = find_by_marker(monster, "sphinx_statue_form")
			if statue and is_usable(monster, statue):
				return {"ability": statue, "target": monster}
	return random_decision_strict(monster, heroes)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
