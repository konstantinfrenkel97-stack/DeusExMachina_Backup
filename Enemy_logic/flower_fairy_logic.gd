extends EnemyAI
class_name FlowerFairyLogic

## Фея лепестков: 30% шанс применить «Неудержимое цветение», если доступно. Иначе другой навык.

const UNSTOPPABLE_BLOOM_ID := &"flower_fairy.unstoppable_bloom"  # «Неудержимое цветение»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = usable_abilities(monster)
	var bloom: AbilityResource = null
	for ab in usable:
		if ab.id == UNSTOPPABLE_BLOOM_ID:
			bloom = ab
	if usable.is_empty():
		return {}
	# 30% — Неудержимое цветение (если доступно с текущей позиции)
	if bloom and randf() < 0.3:
		return {"ability": bloom, "target": monster}
	# Иначе случайный доступный навык, кроме цветения
	var others = usable.duplicate()
	others.erase(bloom)
	if others.is_empty():
		var picked = usable.pick_random()
		if picked.target_type == "Self" or picked.target_type == "All_Enemies":
			return {"ability": picked, "target": monster}
		return {"ability": picked, "target": first_valid_hero(heroes, picked)}
	var ability: AbilityResource = others.pick_random()
	if ability.target_type == "Self" or ability.target_type == "All_Enemies":
		return {"ability": ability, "target": monster}
	var target = first_valid_hero(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
