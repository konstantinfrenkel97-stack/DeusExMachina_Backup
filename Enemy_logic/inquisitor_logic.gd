extends EnemyAI
class_name InquisitorLogic

## Инквизитор:
## • если ни на ком нет эффекта «Аутодафе» — применить его;
## • иначе случайный навык; если случайно выпала «Исповедь» — выбрать союзника
##   с наибольшим числом дебаффов (если такого нет, «Исповедь» пропускается).

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var auto_ab := find_by_marker(monster, "inquisitor_auto_da_fe")
	var confession_ab := find_by_marker(monster, "inquisitor_confession")

	# Проверить, нет ли уже эффекта Аутодафе на врагах
	if auto_ab != null and usable_from(auto_ab, monster.position_index, true):
		var has_auto := false
		for h in heroes:
			if h and h.current_hp > 0 and _has_effect_source(h, &"inquisitor.auto_da_fe"):
				has_auto = true
				break
		if not has_auto:
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, auto_ab):
					return AIDecision.new(auto_ab, h)

	return _random_decision(monster, heroes, allies, confession_ab)


static func _find_best_debuffed_ally(monster: Combatant, allies: Array, confession_ab: AbilityResource) -> Combatant:
	var best_ally: Combatant = null
	var best_debuffs = 0
	for a in allies:
		if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, confession_ab):
			var dc = _count_debuffs(a)
			if dc > best_debuffs:
				best_debuffs = dc
				best_ally = a
	return best_ally


static func _has_effect_source(unit: Combatant, source: StringName) -> bool:
	for e in unit.active_effects:
		if e.source_id == source:
			return true
	return false


static func _count_debuffs(unit: Combatant) -> int:
	var cnt := 0
	for e in unit.active_effects:
		var v = e.value
		var s = e.stat
		if v < 0 or s == "stun" or s == "periodic_damage":
			cnt += 1
	return cnt


static func _random_decision(monster: Combatant, heroes: Array, allies: Array, confession_ab: AbilityResource) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab == confession_ab:
			# «Исповедь»: цель — союзник с наибольшим числом дебаффов.
			# Нет подходящей цели — пропускаем и пробуем следующий навык.
			var best_ally := _find_best_debuffed_ally(monster, allies, confession_ab)
			if best_ally != null:
				return AIDecision.new(confession_ab, best_ally)
			continue
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		if ab.target_type == TargetTypes.ALLY:
			for a in allies:
				if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, ab):
					return AIDecision.new(ab, a)
			continue
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
