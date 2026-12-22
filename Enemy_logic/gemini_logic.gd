extends EnemyAI
class_name GeminiLogic

## Близнецы: один раз за бой, когда HP ниже 50%, использует Разделиться.
## В остальных случаях — Танец двоих (или другая атака).

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
	var split_ab := find_by_marker(monster, "gemini_split")

	# Разделиться — один раз за бой при HP < 50%.
	if split_ab != null and usable_from(split_ab, monster.position_index, true):
		var already_split := monster.mech.gemini_split_used
		if not already_split and monster.current_hp < int(monster.max_hp * 0.5):
			monster.mech.gemini_split_used = true
			return AIDecision.new(split_ab, monster)

	# Иначе — любая другая доступная атака.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab == split_ab:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)

	if usable.is_empty():
		if split_ab != null and usable_from(split_ab, monster.position_index, true):
			return AIDecision.new(split_ab, monster)
		return AIDecision.none()

	var ability: AbilityResource = usable.pick_random()

	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)

	var target = first_valid_hero(heroes, ability)
	if target:
		return AIDecision.new(ability, target)
	return AIDecision.none()
