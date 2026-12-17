extends EnemyAI
class_name SatyrLogic

## Сатир: всегда использует «Чарующую песню».

const CHARMING_SONG_ID := &"satyr.charming_song"  # «Чарующая песня»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.id == CHARMING_SONG_ID:
			if usable_from(ab, monster.position_index, false):
				return AIDecision.new(ab, monster)
	# fallback: любой доступный
	for ab in monster.active_abilities:
		if ab and usable_from(ab, monster.position_index, false):
			return AIDecision.new(ab, monster)
	return AIDecision.none()
