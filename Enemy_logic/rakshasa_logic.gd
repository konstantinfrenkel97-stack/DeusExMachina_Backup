extends EnemyAI
class_name RakshasaLogic

## ИИ Ракшас: на позициях 1-2 (index 0-1) — 70% «Злобный удар» / 30% «Подсечка». Иначе «Дисгармония».

const SWEEP_ID := &"rakshasa.sweep"  # «Подсечка»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var vicious_ab = null
	var sweep_ab = null
	var dish_ab = null
	for ab in monster.active_abilities:
		if ab == null:
			continue
		match ab.ability_marker:
			"rakshasa_vicious_strike": vicious_ab = ab
		if ab.id == SWEEP_ID:
			sweep_ab = ab
		elif ab.is_stance and ab.stance_effect_type == "rakshasa_disharmony":
			dish_ab = ab
	var usable_from = func(ab) -> bool:
		return ab != null and usable_from(ab, monster.position_index, false)
	if monster.position_index <= 1:
		var roll := randf()
		if roll < 0.70 and usable_from.call(vicious_ab):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, vicious_ab):
					return AIDecision.new(vicious_ab, h)
		if usable_from.call(sweep_ab):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, sweep_ab):
					return AIDecision.new(sweep_ab, h)
	if dish_ab != null and usable_from.call(dish_ab):
		return AIDecision.new(dish_ab, monster)
	# Fallback
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
