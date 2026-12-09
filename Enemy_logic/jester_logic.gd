extends EnemyAI
class_name JesterLogic

## Мистический шут: если нет баффа «Бить наверняка» — 50% применить его. Иначе случайный навык.

const SURE_HIT_PATH = "res://Enemies/Civilization/Castle/Jester/sure_hit.tres"  # «Бить наверняка»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var sure_ab := find_ability(monster, SURE_HIT_PATH)
	if sure_ab != null and is_usable_from_position(sure_ab, monster.position_index):
		if not has_effect(monster, "jester_sure_hit"):
			if randf() < 0.50:
				return {"ability": sure_ab, "target": monster}
	return random_decision(monster, heroes, sure_ab)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
