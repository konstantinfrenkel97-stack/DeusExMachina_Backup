extends EnemyAI
class_name GoldenValkyrieLogic

## Золотая валькирия: если нет баффа «Воин дня» — 50% применить его. Иначе случайный навык.

const WARRIOR_OF_DAY_PATH = "res://Enemies/Sky/Clouds/Golden_Valkerie/warrior_of_day.tres"  # «Воин дня»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var day_ab := find_ability(monster, WARRIOR_OF_DAY_PATH)
	if day_ab != null and is_usable_from_position(day_ab, monster.position_index):
		if not has_effect(monster, "warrior_of_day_stance"):
			if randf() < 0.50:
				return {"ability": day_ab, "target": monster}
	return random_decision(monster, heroes)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
