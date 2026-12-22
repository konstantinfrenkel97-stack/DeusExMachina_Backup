extends EnemyAI
class_name NagaMonkLogic

## ИИ Нага монах: 2+ союзника → «Часть вселенной» 70%; иначе «Наставление» на другого союзника.
## Если союзников < 2 → «Кармическое наказание», иначе «Наставление».

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var universe_ab = null
	var guidance_ab = null
	var karma_ab = null
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.is_stance and ab.stance_effect_type == "naga_universe":
			universe_ab = ab
		elif ab.ability_marker == "naga_karma_punish":
			karma_ab = ab
		elif ab.target_type == TargetTypes.ALLY:
			guidance_ab = ab
	var ally_count := 0
	for a in allies:
		if a != null and a.current_hp > 0 and a != monster:
			ally_count += 1
	# 2+ союзника → Часть вселенной 70%
	if ally_count >= 2 and universe_ab != null and randf() < 0.70:
		if usable_from(universe_ab, monster.position_index, false):
			return AIDecision.new(universe_ab, monster)
	# Иначе Наставление на другого союзника
	if ally_count >= 2 and guidance_ab != null:
		for a in allies:
			if a != null and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, guidance_ab):
				return AIDecision.new(guidance_ab, a)
	# < 2 союзников → Кармическое наказание, иначе Наставление
	if karma_ab != null and (usable_from(karma_ab, monster.position_index, false)):
		return AIDecision.new(karma_ab, monster)
	if guidance_ab != null:
		for a in allies:
			if a != null and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, guidance_ab):
				return AIDecision.new(guidance_ab, a)
	return AIDecision.none()
