extends EnemyAI
class_name GeminiLogic

## Близнецы: один раз за бой, когда HP ниже 50%, использует Разделиться.
## В остальных случаях — Танец двоих (или другая атака).

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	var split_ab := find_by_marker(monster, "gemini_split")

	# Разделиться — один раз за бой при HP < 50%.
	if split_ab != null and is_usable_from_position(split_ab, monster.position_index):
		var already_split = monster.has_meta("gemini_split_used") and monster.get_meta("gemini_split_used", false)
		if not already_split and monster.current_hp < int(monster.max_hp * 0.5):
			monster.set_meta("gemini_split_used", true)
			return {"ability": split_ab, "target": monster}

	# Иначе — любая другая доступная атака.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab == split_ab:
			continue
		if is_usable_from_position(ab, monster.position_index):
			usable.append(ab)

	if usable.is_empty():
		if split_ab != null and is_usable_from_position(split_ab, monster.position_index):
			return {"ability": split_ab, "target": monster}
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
	return get_decision_with_allies(monster, ctx.heroes, ctx.allies)
