extends EnemyAI
class_name CrabCollectorLogic

## Краб-коллектор: если у противника есть баффы которые можно развеять — Украсть.
## Иначе — любой доступный навык.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var steal_ab := find_by_marker(monster, "crab_steal")

	if steal_ab != null and usable_from(steal_ab, monster.position_index, true):
		for h in heroes:
			if h == null or h.current_hp <= 0:
				continue
			if not Combatant.can_be_targeted_at(h, steal_ab):
				continue
			if count_buffs(h) > 0:
				return AIDecision.new(steal_ab, h)

	# Иначе — случайный доступный навык (но не «Искать сокровища», если есть атакующие).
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
	# Если остались только Self-способности (например, Искать сокровища) — применяем.
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
	return AIDecision.none()
