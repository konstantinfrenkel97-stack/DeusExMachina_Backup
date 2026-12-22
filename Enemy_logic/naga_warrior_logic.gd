extends EnemyAI
class_name NagaWarriorLogic

## ИИ Нага воин: если есть бафф точности — не применяет «Танец джунглей». Иначе случайный навык.

const JUNGLE_DANCE_ID := &"naga_warrior.jungle_dance"  # «Танец джунглей»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var has_acc_buff := false
	for eff in monster.active_effects:
		if eff.stat == Stats.ACCURACY and eff.value > 0:
			has_acc_buff = true
			break
	var usable: Array = usable_abilities(monster)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if has_acc_buff and ab.id == JUNGLE_DANCE_ID:
			continue
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	# Fallback (даже танец)
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
