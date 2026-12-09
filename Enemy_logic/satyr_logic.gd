extends EnemyAI
class_name SatyrLogic

## Сатир: всегда использует «Чарующую песню».

const CHARMING_SONG_PATH = "res://Enemies/Forest/Garden/Satyr/charming_song.tres"  # «Чарующая песня»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.resource_path == CHARMING_SONG_PATH:
			if ab.usable_from_positions.size() > monster.position_index and ab.usable_from_positions[monster.position_index]:
				return {"ability": ab, "target": monster}
	# fallback: любой доступный
	for ab in monster.active_abilities:
		if ab and ab.usable_from_positions.size() > monster.position_index and ab.usable_from_positions[monster.position_index]:
			return {"ability": ab, "target": monster}
	return {}

## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
