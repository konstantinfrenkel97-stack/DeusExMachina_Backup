extends EnemyAI
class_name AsuraLogic

## ИИ Асура: если не активна «Чёрная полоса» (марка) — применяет её. Иначе другой навык.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var streak_ab = null
	var chaos_ab = null
	var curse_ab = null
	for ab in monster.active_abilities:
		if ab == null:
			continue
		match ab.ability_marker:
			"asura_streak": streak_ab = ab
			"asura_chaos_strike": chaos_ab = ab
			"asura_curse": curse_ab = ab
	# Активна ли Чёрная полоса? (флаг ставится при размещении марки)
	var streak_active := monster.mech.asura_streak_active
	var usable: Array = usable_abilities(monster)
	if usable.is_empty():
		return AIDecision.none()
	if not streak_active and streak_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, streak_ab):
				return AIDecision.new(streak_ab, h)
	# Иначе другой навык (предпочтение curse → chaos)
	if curse_ab != null and usable.has(curse_ab):
		return AIDecision.new(curse_ab, monster)
	if chaos_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, chaos_ab):
				return AIDecision.new(chaos_ab, h)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
