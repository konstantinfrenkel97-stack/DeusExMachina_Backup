extends EnemyAI
class_name SatyrLogic

## Сатир: всегда использует «Чарующую песню».

const CHARMING_SONG_ID := &"satyr.charming_song"  # «Чарующая песня»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.id == CHARMING_SONG_ID:
			if usable_from(ab, monster.position_index, false):
				return {"ability": ab, "target": monster}
	# fallback: любой доступный
	for ab in monster.active_abilities:
		if ab and usable_from(ab, monster.position_index, false):
			return {"ability": ab, "target": monster}
	return {}

## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
