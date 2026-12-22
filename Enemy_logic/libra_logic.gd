extends EnemyAI
class_name LibraLogic

## Весы: если есть хотя бы один живой союзник — использует Равновесие (стойка),
## иначе — Дисбаланс (атака по одиночной цели).

const BALANCE_ID := &"libra.balance"  # «Равновесие»
const IMBALANCE_ID := &"libra.imbalance"  # «Дисбаланс»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var alive_allies := 0
	for a in allies:
		if a != null and a.current_hp > 0 and a != monster:
			alive_allies += 1

	# Равновесие: стойка (target_type = Self) — приоритет, если есть союзники.
	if alive_allies > 0:
		var balance_ab := find_ability(monster, BALANCE_ID)
		if balance_ab != null and usable_from(balance_ab, monster.position_index, true):
			return AIDecision.new(balance_ab, monster)

	# Иначе — Дисбаланс (атака по врагу).
	var imbalance_ab := find_ability(monster, IMBALANCE_ID)
	if imbalance_ab != null and usable_from(imbalance_ab, monster.position_index, true):
		var t = first_valid_hero(heroes, imbalance_ab)
		if t:
			return AIDecision.new(imbalance_ab, t)

	# Fallback: любой доступный навык.
	return _random_usable(monster, heroes)


static func _random_usable(monster: Combatant, heroes: Array) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	var ability: AbilityResource = usable.pick_random()
	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)
	var t = first_valid_hero(heroes, ability)
	if t:
		return AIDecision.new(ability, t)
	return AIDecision.none()
