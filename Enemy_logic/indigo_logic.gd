extends EnemyAI
class_name IndigoLogic

## Индиго: в туман всегда Охота, без тумана — любая доступная способность.

const HUNT := &"indigo.hunt"  # «охота»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var is_fog: bool = ctx.is_fog_round
	# В туманный раунд: всегда Охота
	if is_fog:
		var hunt = find_ability(monster, HUNT)
		if hunt:
			var target = random_target(heroes, hunt)
			if target:
				return AIDecision.new(hunt, target)
	
	# Без тумана: случайная доступная способность
	var usable: Array = usable_abilities(monster)
	
	if usable.is_empty():
		return AIDecision.none()
	
	var ability: AbilityResource = usable[randi() % usable.size()]
	
	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)
	
	var target = random_target(heroes, ability)
	if target:
		return AIDecision.new(ability, target)
	
	return AIDecision.none()
