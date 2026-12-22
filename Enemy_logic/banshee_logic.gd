extends EnemyAI
class_name BansheeLogic

## Банши: на позиции 1 — всегда «Не смотри!», на других — 70% «Крик боли», 30% «Обречённый стон».

const DONT_LOOK := &"banshee.dont_look"  # «не смотри!»
const CRY_OF_PAIN := &"banshee.cry_of_pain"  # «крик боли»
const DOOMED_GROAN := &"banshee.doomed_groan"  # «обречённый стон»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	# На позиции 0 (передняя): всегда «Не смотри!»
	if monster.position_index == 0:
		var ab = find_ability(monster, DONT_LOOK)
		if ab:
			var target = random_target(heroes, ab)
			if target:
				return AIDecision.new(ab, target)
	
	# На других позициях: 70% Крик боли, 30% Обречённый стон
	if randf() < 0.70:
		var cry = find_ability(monster, CRY_OF_PAIN)
		if cry:
			# All_Enemies — цель не важна, но нужен любой живой героль
			return AIDecision.new(cry, first_alive(heroes))
	else:
		var groan = find_ability(monster, DOOMED_GROAN)
		if groan:
			var target = random_target(heroes, groan)
			if target:
				return AIDecision.new(groan, target)
	
	# Запасной вариант: любая доступная способность
	return _fallback(monster, heroes)


static func _fallback(monster: Combatant, heroes: Array) -> AIDecision:
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		if ab.target_type == TargetTypes.ALL_ENEMIES:
			var t = first_alive(heroes)
			if t:
				return AIDecision.new(ab, t)
		var target = random_target(heroes, ab)
		if target:
			return AIDecision.new(ab, target)
	return AIDecision.none()
