extends EnemyAI
class_name AnubisLogic

## Жрец Анубиса: если есть союзник <40% HP — 70% «Отсрочка от смерти».
## Иначе — случайная доступная способность.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var heal_ab = find_by_marker(monster, "anubis_death_delay")
	if heal_ab and usable_from(heal_ab, monster.position_index, false):
		var low_ally: Combatant = null
		for a in allies:
			if a and a.current_hp > 0 and a != monster:
				if float(a.current_hp) / float(a.max_hp) < 0.40:
					if Combatant.can_be_targeted_at(a, heal_ab):
						low_ally = a
						break
		if low_ally and randf() < 0.70:
			return AIDecision.new(heal_ab, low_ally)
	return _random_usable(monster, heroes)


static func _random_usable(monster: Combatant, heroes: Array) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		# Поддерживающие способности (Ally/All_Allies) не наводятся на врагов
		if ab.target_type == TargetTypes.ALLY or ab.target_type == TargetTypes.ALL_ALLIES:
			continue
		if usable_from(ab, monster.position_index, false):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
