extends EnemyAI
class_name HellRandomLogic

## ИИ: выбирает случайную доступную способность (для Страдающей души).

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = usable_abilities(monster)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		if ab.target_type == "All_Enemies" or ab.target_type == "All_Allies":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}

## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
