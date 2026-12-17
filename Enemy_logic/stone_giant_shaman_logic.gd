extends EnemyAI
class_name StoneGiantShamanLogic

## ИИ Каменного великана-шамана.
## «Каменная стена» (призыв Валуна) — приоритет, если ещё не использована в этом бою.
## В остальных случаях — случайный выбор.

const STONE_WALL := &"stone_giant_shaman.stone_wall"  # «каменная стена»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var wall := find_ability(monster, STONE_WALL)

	# Приоритет: «Каменная стена» если ещё не использована в этом бою
	if wall and not monster.mech.shaman_used_stone_wall:
		if usable_from(wall, monster.position_index, true):
			return AIDecision.new(wall, monster)

	# В остальных случаях — случайный выбор, но не повторная «Каменная стена»
	return arena_decision(monster, heroes, [], [wall] if wall else [])
