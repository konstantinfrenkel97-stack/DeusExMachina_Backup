extends EnemyAI
class_name LavaBoarLogic

## Лавовый кабан: с вероятностью 30% и при неполном HP — «Горячее сердце».
## Иначе — любой доступный навык.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var heart_ab := find_by_marker(monster, "lava_boar_warm_heart")

	# Горячее сердце только при неполном HP и с шансом 30%.
	if heart_ab != null and usable_from(heart_ab, monster.position_index, true):
		if monster.current_hp < monster.max_hp and randf() < 0.30:
			return {"ability": heart_ab, "target": monster}

	# Иначе — любой доступный навык, кроме стойки.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if not usable_from(ab, monster.position_index, true):
			continue
		if ab.is_stance:
			continue
		usable.append(ab)
	if usable.is_empty():
		# Если не осталось ничего, кроме стойки — применим стойку.
		if heart_ab != null:
			return {"ability": heart_ab, "target": monster}
		return {}
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
