extends EnemyAI
class_name SilverValkyrieLogic

## Серебрянная валькирия: если нет баффа «Воин ночи» — 50% применить его. Иначе случайный навык.

const WARRIOR_OF_NIGHT_PATH = "res://Enemies/Sky/Clouds/Silver_Valkerie/warrior_of_night.tres"  # «Воин ночи»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var night_ab := find_ability(monster, WARRIOR_OF_NIGHT_PATH)
	if night_ab != null and is_usable_from_position(night_ab, monster.position_index):
		if not has_effect(monster, "warrior_of_night_stance"):
			if randf() < 0.50:
				return {"ability": night_ab, "target": monster}
	return random_decision(monster, heroes)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
