extends EnemyAI
class_name ScorpioLogic

## Скорпион: с шансом 30% использует Жестокость (бафф/дебафф на всех),
## иначе — случайную другую доступную способность.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var cruelty_ab := find_by_marker(monster, "scorpio_cruelty")

	if cruelty_ab != null and is_usable_from_position(cruelty_ab, monster.position_index):
		if randf() < 0.30:
			return {"ability": cruelty_ab, "target": monster}

	# Иначе — любая другая доступная способность.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab == cruelty_ab:
			continue
		if is_usable_from_position(ab, monster.position_index):
			usable.append(ab)

	if usable.is_empty():
		# Если ничего не осталось — используем Жестокость, если доступна.
		if cruelty_ab != null and is_usable_from_position(cruelty_ab, monster.position_index):
			return {"ability": cruelty_ab, "target": monster}
		return {}

	var ability: AbilityResource = usable.pick_random()

	if ability.target_type == "Self":
		return {"ability": ability, "target": monster}

	var target = first_valid_hero(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
