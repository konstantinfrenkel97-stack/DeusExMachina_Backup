extends EnemyAI
class_name LibraLogic

## Весы: если есть хотя бы один живой союзник — использует Равновесие (стойка),
## иначе — Дисбаланс (атака по одиночной цели).

const BALANCE_PATH = "res://Enemies/Sky/Stars/Libra/balance.tres"  # «Равновесие»
const IMBALANCE_PATH = "res://Enemies/Sky/Stars/Libra/imbalance.tres"  # «Дисбаланс»

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	var alive_allies := 0
	for a in allies:
		if a != null and a.current_hp > 0 and a != monster:
			alive_allies += 1

	# Равновесие: стойка (target_type = Self) — приоритет, если есть союзники.
	if alive_allies > 0:
		var balance_ab := find_ability(monster, BALANCE_PATH)
		if balance_ab != null and is_usable_from_position(balance_ab, monster.position_index):
			return {"ability": balance_ab, "target": monster}

	# Иначе — Дисбаланс (атака по врагу).
	var imbalance_ab := find_ability(monster, IMBALANCE_PATH)
	if imbalance_ab != null and is_usable_from_position(imbalance_ab, monster.position_index):
		var t = first_valid_hero(heroes, imbalance_ab)
		if t:
			return {"ability": imbalance_ab, "target": t}

	# Fallback: любой доступный навык.
	return _random_usable(monster, heroes)


static func _random_usable(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if is_usable_from_position(ab, monster.position_index):
			usable.append(ab)
	if usable.is_empty():
		return {}
	var ability: AbilityResource = usable.pick_random()
	if ability.target_type == "Self":
		return {"ability": ability, "target": monster}
	var t = first_valid_hero(heroes, ability)
	if t:
		return {"ability": ability, "target": t}
	return {}

## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision_with_allies(monster, ctx.heroes, ctx.allies)
