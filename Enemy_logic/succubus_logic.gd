extends EnemyAI
class_name SuccubusLogic

## ИИ Суккуба: если нет противника с меткой провокации, с шансом 70% — «Я выбираю тебя».
## Иначе — другой навык.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)
	var choose_ab = null
	for ab in usable:
		if ab.ability_marker == "succubus_choose_you":
			choose_ab = ab
	if usable.is_empty():
		return AIDecision.none()
	# Есть ли уже противник с меткой провокации?
	var has_prov := false
	for h in heroes:
		if h == null or h.current_hp <= 0:
			continue
		for eff in h.active_effects:
			if eff.stat == Stats.PROVOCATION_MARK:
				has_prov = true
				break
		if has_prov:
			break
	if choose_ab != null and not has_prov and randf() < 0.70:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, choose_ab):
				return AIDecision.new(choose_ab, h)
	# Иначе другой навык
	var others = usable.duplicate()
	if choose_ab != null:
		others.erase(choose_ab)
	others.shuffle()
	for ab in others:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
