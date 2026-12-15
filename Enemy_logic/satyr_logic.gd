extends EnemyAI
class_name SatyrLogic

## Сатир: всегда использует «Чарующую песню».

const CHARMING_SONG_ID := &"satyr.charming_song"  # «Чарующая песня»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.id == CHARMING_SONG_ID:
			if is_usable(monster, ab):
				return {"ability": ab, "target": monster}
	# fallback: любой доступный
	for ab in monster.active_abilities:
		if ab and is_usable(monster, ab):
			return {"ability": ab, "target": monster}
	return {}

## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
