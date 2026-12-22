extends EnemyAI
class_name ScorpioLogic

## Скорпион: с шансом 30% использует Жестокость (бафф/дебафф на всех),
## иначе — случайную другую доступную способность.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var cruelty_ab := find_by_marker(monster, "scorpio_cruelty")

	if cruelty_ab != null and usable_from(cruelty_ab, monster.position_index, true):
		if randf() < 0.30:
			return AIDecision.new(cruelty_ab, monster)

	# Иначе — любая другая доступная способность.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab == cruelty_ab:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)

	if usable.is_empty():
		# Если ничего не осталось — используем Жестокость, если доступна.
		if cruelty_ab != null and usable_from(cruelty_ab, monster.position_index, true):
			return AIDecision.new(cruelty_ab, monster)
		return AIDecision.none()

	var ability: AbilityResource = usable.pick_random()

	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)

	var target = first_valid_hero(heroes, ability)
	if target:
		return AIDecision.new(ability, target)
	return AIDecision.none()
