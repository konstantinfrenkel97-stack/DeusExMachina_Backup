extends EnemyAI
class_name HellRandomLogic

## ИИ: выбирает случайную доступную способность (для Страдающей души).

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return AIDecision.new(ab, monster)
		if ab.target_type == "All_Enemies" or ab.target_type == "All_Allies":
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
