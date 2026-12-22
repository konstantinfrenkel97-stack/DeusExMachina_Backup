extends EnemyAI
class_name SailorBomberLogic

## Матрос с бомбой: применяет доступный навык.
## Пассивка (sailor_bomber_low_hp) обрабатывается в battle_scene.gd:
## если HP < 20% → толкает вперёд на 2 и заставляет использовать Самоподрыв.

const SELF_DESTRUCT_ID := &"sailor_with_barrel.self_destruct"  # «Самоподрыв»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	# Проверяем пассивку: если HP < 20% → обязательно Самоподрыв
	if float(monster.current_hp) / float(monster.max_hp) < 0.2:
		var self_destruct = find_ability(monster, SELF_DESTRUCT_ID)
		if self_destruct:
			var any_alive = first_alive(heroes)
			if any_alive:
				return AIDecision.new(self_destruct, any_alive)
	
	var usable: Array = usable_abilities(monster)
	
	if usable.is_empty():
		return AIDecision.none()
	
	var ability: AbilityResource = usable[randi() % usable.size()]
	
	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)
	
	if ability.target_type == TargetTypes.ALL_ENEMIES:
		var any_alive = first_alive(heroes)
		if any_alive:
			return AIDecision.new(ability, any_alive)
		return AIDecision.none()
	
	var target = random_target(heroes, ability)
	if target:
		return AIDecision.new(ability, target)
	
	return AIDecision.none()
