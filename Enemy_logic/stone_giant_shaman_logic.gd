extends EnemyAI
class_name StoneGiantShamanLogic

## ИИ Каменного великана-шамана.
## «Каменная стена» (призыв Валуна) — приоритет, если ещё не использована в этом бою.
## В остальных случаях — случайный выбор.

const STONE_WALL = "res://Enemies/Dungeon/Tunnels/Stone_giant_shaman/stone_wall.tres"  # «каменная стена»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var wall := find_ability(monster, STONE_WALL)

	# Приоритет: «Каменная стена» если ещё не использована в этом бою
	if wall and not monster.get_meta("shaman_used_stone_wall", false):
		if is_usable_from_position(wall, monster.position_index):
			return {"ability": wall, "target": monster}

	# В остальных случаях — случайный выбор, но не повторная «Каменная стена»
	return ArenaRandomLogic.get_decision(monster, heroes, [], [wall] if wall else [])


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
