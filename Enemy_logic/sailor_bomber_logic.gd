extends EnemyAI
class_name SailorBomberLogic

## Матрос с бомбой: применяет доступный навык.
## Пассивка (sailor_bomber_low_hp) обрабатывается в battle_scene.gd:
## если HP < 20% → толкает вперёд на 2 и заставляет использовать Самоподрыв.

const SELF_DESTRUCT_ID := &"sailor_with_barrel.self_destruct"  # «Самоподрыв»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	# Проверяем пассивку: если HP < 20% → обязательно Самоподрыв
	if float(monster.current_hp) / float(monster.max_hp) < 0.2:
		var self_destruct = find_ability(monster, SELF_DESTRUCT_ID)
		if self_destruct:
			var any_alive = first_alive(heroes)
			if any_alive:
				return {"ability": self_destruct, "target": any_alive}
	
	var usable: Array = usable_abilities(monster)
	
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


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
