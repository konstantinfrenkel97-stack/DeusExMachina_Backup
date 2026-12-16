extends EnemyAI
class_name NagaWarriorLogic

## ИИ Нага воин: если есть бафф точности — не применяет «Танец джунглей». Иначе случайный навык.

const JUNGLE_DANCE_ID := &"naga_warrior.jungle_dance"  # «Танец джунглей»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var has_acc_buff := false
	for eff in monster.active_effects:
		if eff.stat == "accuracy" and eff.value > 0:
			has_acc_buff = true
			break
	var usable: Array = usable_abilities(monster)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ab in usable:
		if has_acc_buff and ab.id == JUNGLE_DANCE_ID:
			continue
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	# Fallback (даже танец)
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
