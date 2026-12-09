extends EnemyAI
class_name IndigoLogic

## Индиго: в туман всегда Охота, без тумана — любая доступная способность.

const HUNT = "res://Enemies/Dungeon/Helheim/Indigo/hunt.tres"  # «охота»

static func get_decision(monster: Combatant, heroes: Array, is_fog: bool) -> Dictionary:
	# В туманный раунд: всегда Охота
	if is_fog:
		var hunt = find_ability(monster, HUNT)
		if hunt:
			var target = random_target(heroes, hunt)
			if target:
				return {"ability": hunt, "target": target}
	
	# Без тумана: случайная доступная способность
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index:
			if ab.usable_from_positions[monster.position_index]:
				usable.append(ab)
	
	if usable.is_empty():
		return {}
	
	var ability: AbilityResource = usable[randi() % usable.size()]
	
	if ability.target_type == "Self":
		return {"ability": ability, "target": monster}
	
	var target = random_target(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes, ctx.is_fog_round)
