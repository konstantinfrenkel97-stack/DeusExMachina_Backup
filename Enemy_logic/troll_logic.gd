extends EnemyAI
class_name TrollLogic

## Тролль: если HP < 50% и нет активной регенерации — применяет "Тролли не умирают".
## Иначе применяет другой доступный навык.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)
	var heal_ability: AbilityResource = null
	for ab in usable:
		if ab.ability_marker == "trolli_ne_umirayut":
			heal_ability = ab

	if usable.is_empty():
		return AIDecision.none()

	# Проверяем активна ли регенерация от "Тролли не умирают"
	var regen_active := false
	for e in monster.active_effects:
		if e.source_id == &"troll.trolli_ne_umirayut":
			regen_active = true
			break

	# Если HP < 50% и нет регенерации — лечимся
	var hp_pct = float(monster.current_hp) / float(monster.max_hp) if monster.max_hp > 0 else 1.0
	if hp_pct < 0.5 and not regen_active and heal_ability:
		return AIDecision.new(heal_ability, monster)

	# Иначе — случайный другой навык
	var other: Array = []
	for ab in usable:
		if ab != heal_ability:
			other.append(ab)
	if other.is_empty() and heal_ability:
		other = [heal_ability]
	if other.is_empty():
		return AIDecision.none()

	var ability: AbilityResource = other[randi() % other.size()]
	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)

	var target = random_target(heroes, ability)
	if target:
		return AIDecision.new(ability, target)

	return AIDecision.none()
