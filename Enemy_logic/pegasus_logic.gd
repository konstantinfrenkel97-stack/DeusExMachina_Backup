extends EnemyAI
class_name PegasusLogic

## Пегас: 30% применить «Кара с небес», иначе случайный навык.

const JUDGMENT_FROM_SKY_PATH = "res://Enemies/Sky/Clouds/Pegasus/judgment_from_sky.tres"  # «Кара с небес»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var judgment_ab := find_ability(monster, JUDGMENT_FROM_SKY_PATH)
	if judgment_ab != null and is_usable_from_position(judgment_ab, monster.position_index):
		if randf() < 0.30:
			return {"ability": judgment_ab, "target": monster}
	return random_decision(monster, heroes)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
