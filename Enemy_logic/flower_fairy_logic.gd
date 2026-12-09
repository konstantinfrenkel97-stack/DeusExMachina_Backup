extends EnemyAI
class_name FlowerFairyLogic

## Фея лепестков: 30% шанс применить «Неудержимое цветение», если доступно. Иначе другой навык.

const UNSTOPPABLE_BLOOM_PATH = "res://Enemies/Forest/Garden/Flower_fairy/unstoppable_bloom.tres"  # «Неудержимое цветение»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = []
	var bloom: AbilityResource = null
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index and ab.usable_from_positions[monster.position_index]:
			usable.append(ab)
			if ab.resource_path == UNSTOPPABLE_BLOOM_PATH:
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


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
