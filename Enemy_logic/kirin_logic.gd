extends EnemyAI
class_name KirinLogic

## Кирин: если у цели есть 2+ баффов и доступно «Нисхождение с небес» — применяет его.
## Иначе — «Укус кирина». С вероятностью 30% — стойка «Быстрый как молния».

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var lightning_ab := find_by_marker(monster, "kirin_lightning_fast")
	var bite_ab := find_by_marker(monster, "kirin_bite")
	var heaven_ab := find_by_marker(monster, "kirin_heaven_descent")

	# 30% — стойка «Быстрый как молния» (если доступна).
	if lightning_ab != null and usable_from(lightning_ab, monster.position_index, true):
		if randf() < 0.30:
			return AIDecision.new(lightning_ab, monster)

	# «Нисхождение с небес», если у какой-то цели 2+ баффов.
	if heaven_ab != null and usable_from(heaven_ab, monster.position_index, true):
		for h in heroes:
			if h == null or h.current_hp <= 0:
				continue
			if not Combatant.can_be_targeted_at(h, heaven_ab):
				continue
			if count_buffs(h) >= 2:
				return AIDecision.new(heaven_ab, h)

	# Иначе — «Укус кирина».
	if bite_ab != null and usable_from(bite_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, bite_ab):
				return AIDecision.new(bite_ab, h)

	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
