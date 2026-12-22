extends EnemyAI
class_name FlowerFairyLogic

## Фея лепестков: 30% шанс применить «Неудержимое цветение», если доступно. Иначе другой навык.

const UNSTOPPABLE_BLOOM_ID := &"flower_fairy.unstoppable_bloom"  # «Неудержимое цветение»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)
	var bloom: AbilityResource = null
	for ab in usable:
		if ab.id == UNSTOPPABLE_BLOOM_ID:
			bloom = ab
	if usable.is_empty():
		return AIDecision.none()
	# 30% — Неудержимое цветение (если доступно с текущей позиции)
	if bloom and randf() < 0.3:
		return AIDecision.new(bloom, monster)
	# Иначе случайный доступный навык, кроме цветения
	var others = usable.duplicate()
	others.erase(bloom)
	if others.is_empty():
		var picked = usable.pick_random()
		if picked.target_type == TargetTypes.SELF or picked.target_type == TargetTypes.ALL_ENEMIES:
			return AIDecision.new(picked, monster)
		return AIDecision.new(picked, first_valid_hero(heroes, picked))
	var ability: AbilityResource = others.pick_random()
	if ability.target_type == TargetTypes.SELF or ability.target_type == TargetTypes.ALL_ENEMIES:
		return AIDecision.new(ability, monster)
	var target = first_valid_hero(heroes, ability)
	if target:
		return AIDecision.new(ability, target)
	return AIDecision.none()
