extends EnemyAI
class_name MinotaurLogic

## Минотавр: если ни у одного союзника нет эффекта «Устрашающего рёва» —
## с шансом 70% использует рёв. Иначе — случайная доступная способность.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var roar_ab := find_by_marker(monster, "minotaur_intimidating_roar")
	var gore_ab := find_by_marker(monster, "minotaur_gore")
	var pummel_ab := find_by_marker(monster, "minotaur_pummel")

	# 1. Рёв, если ни у одного союзника нет эффекта рёва.
	if roar_ab != null and usable_from(roar_ab, monster.position_index, true):
		if not _any_ally_has_roar(allies):
			if randf() < 0.70:
				return AIDecision.new(roar_ab, monster)

	# 2. «Боднуть» — атака по передним позициям врага.
	if gore_ab != null and usable_from(gore_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, gore_ab):
				return AIDecision.new(gore_ab, h)

	# 3. «Колошматить» — атака по передним позициям врага.
	if pummel_ab != null and usable_from(pummel_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, pummel_ab):
				return AIDecision.new(pummel_ab, h)

	# 4. Рёв как fallback (если доступен).
	if roar_ab != null and usable_from(roar_ab, monster.position_index, true):
		return AIDecision.new(roar_ab, monster)

	# 5. Любая доступная способность.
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


static func _any_ally_has_roar(allies: Array) -> bool:
	for a in allies:
		if a == null or a.current_hp <= 0:
			continue
		for e in a.active_effects:
			var eid = e.effect_id
			if eid == "minotaur_roar_buff":
				return true
	return false
