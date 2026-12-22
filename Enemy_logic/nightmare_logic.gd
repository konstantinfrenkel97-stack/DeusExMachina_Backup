extends EnemyAI
class_name NightmareLogic

## ИИ Кошмара: если нет щита от смерти, с шансом 70% — «Незабываемый».
## Иначе случайный навык.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)
	var unforg_ab = null
	for ab in usable:
		if ab.ability_marker == "nightmare_unforgettable" or ab.stance_effect_type == "nightmare_unforgettable":
			unforg_ab = ab
	if usable.is_empty():
		return AIDecision.none()
	# Есть ли уже активный щит от смерти?
	var has_shield = (monster.special_effect_type == Mechanics.IMMORTAL_DEATH_SHIELD)
	for eff in monster.active_effects:
		if eff.effect_id == "nightmare_death_shield":
			has_shield = true
			break
	if unforg_ab != null and not has_shield and randf() < 0.70:
		return AIDecision.new(unforg_ab, monster)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		if ab.target_type == TargetTypes.ALL_ENEMIES:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
