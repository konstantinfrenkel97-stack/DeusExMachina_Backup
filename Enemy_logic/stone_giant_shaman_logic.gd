extends EnemyAI
class_name StoneGiantShamanLogic

## ИИ Каменного великана-шамана.
## «Каменная стена» (призыв Валуна) — приоритет, если ещё не использована в этом бою.
## В остальных случаях — случайный выбор.

const STONE_WALL := &"stone_giant_shaman.stone_wall"  # «каменная стена»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var wall := find_ability(monster, STONE_WALL)

	# Приоритет: «Каменная стена» если ещё не использована в этом бою
	if wall and not monster.get_meta("shaman_used_stone_wall", false):
		if usable_from(wall, monster.position_index, true):
			return {"ability": wall, "target": monster}

	# В остальных случаях — случайный выбор, но не повторная «Каменная стена»
	return ArenaRandomLogic.get_decision(monster, heroes, [], [wall] if wall else [])


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
