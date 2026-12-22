extends EnemyAI
class_name ArmoredTitanLogic

const INDESTRUCTIBLE_ID := &"armored_titan.titan_indestructible"  # «несокрушимый»

## Бронированный титан: 70% Несокрушимый если нет баффа на броню.
## Иначе случайная способность.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var indestructible = _find_indestructible(monster)
	var has_armor_buff = _has_armor_buff(monster)

	# Нет баффа брони и Несокрушимый доступен — 70% шанс
	if not has_armor_buff and indestructible != null:
		if usable_from(indestructible, monster.position_index, false):
			if randf() < 0.70:
				return AIDecision.new(indestructible, monster)

	# Иначе случайная доступная способность
	var usable = usable_abilities(monster)
	usable.shuffle()
	for ability in usable:
		var target = random_target(heroes, ability)
		if target:
			return AIDecision.new(ability, target)

	return AIDecision.none()

static func _find_indestructible(monster: Combatant) -> AbilityResource:
	for ab in monster.active_abilities:
		if ab and ab.id == INDESTRUCTIBLE_ID:
			return ab
	return null

static func _has_armor_buff(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		var stat = eff.stat
		if stat == Stats.ARMOR and eff.value > 0:
			return true
	return false
