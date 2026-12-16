extends EnemyAI
class_name KirinLogic

## Кирин: если у цели есть 2+ баффов и доступно «Нисхождение с небес» — применяет его.
## Иначе — «Укус кирина». С вероятностью 30% — стойка «Быстрый как молния».

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var lightning_ab := find_by_marker(monster, "kirin_lightning_fast")
	var bite_ab := find_by_marker(monster, "kirin_bite")
	var heaven_ab := find_by_marker(monster, "kirin_heaven_descent")

	# 30% — стойка «Быстрый как молния» (если доступна).
	if lightning_ab != null and usable_from(lightning_ab, monster.position_index, true):
		if randf() < 0.30:
			return {"ability": lightning_ab, "target": monster}

	# «Нисхождение с небес», если у какой-то цели 2+ баффов.
	if heaven_ab != null and usable_from(heaven_ab, monster.position_index, true):
		for h in heroes:
			if h == null or h.current_hp <= 0:
				continue
			if not Combatant.can_be_targeted_at(h, heaven_ab):
				continue
			if count_buffs(h) >= 2:
				return {"ability": heaven_ab, "target": h}

	# Иначе — «Укус кирина».
	if bite_ab != null and usable_from(bite_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, bite_ab):
				return {"ability": bite_ab, "target": h}

	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
