extends EnemyAI
class_name SailorBomberLogic

## Матрос с бомбой: применяет доступный навык.
## Пассивка (sailor_bomber_low_hp) обрабатывается в battle_scene.gd:
## если HP < 20% → толкает вперёд на 2 и заставляет использовать Самоподрыв.

const SELF_DESTRUCT_PATH = "res://Enemies/Sea/Ships/Sailor_with_barrel/self_destruct.tres"  # «Самоподрыв»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	# Проверяем пассивку: если HP < 20% → обязательно Самоподрыв
	if float(monster.current_hp) / float(monster.max_hp) < 0.2:
		var self_destruct = find_ability(monster, SELF_DESTRUCT_PATH)
		if self_destruct:
			var any_alive = first_alive(heroes)
			if any_alive:
				return {"ability": self_destruct, "target": any_alive}
	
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
	
	if ability.target_type == "All_Enemies":
		var any_alive = first_alive(heroes)
		if any_alive:
			return {"ability": ability, "target": any_alive}
		return {}
	
	var target = random_target(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
