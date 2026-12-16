extends EnemyAI
class_name CannonLogic

## Пушка: всегда стреляет в строгом порядке — Заряжай → Цельсь → Пли → повтор.
## Использует meta-счётчик (надёжнее, чем active_effects, которые истекают).

const CHARGE_ID := &"cannon.charge"  # «Заряжай»
const AIM_ID := &"cannon.aim"  # «Цельсь»
const FIRE_ID := &"cannon.fire"  # «Пли»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var step = int(monster.get_meta("cannon_step", 0))
	
	var charge = find_ability(monster, CHARGE_ID)
	var aim = find_ability(monster, AIM_ID)
	var fire = find_ability(monster, FIRE_ID)
	
	match step:
		0:
			# Заряжай
			if charge:
				monster.set_meta("cannon_step", 1)
				return {"ability": charge, "target": monster}
		1:
			# Цельсь
			if aim:
				monster.set_meta("cannon_step", 2)
				return {"ability": aim, "target": monster}
		2:
			# Пли
			if fire:
				monster.set_meta("cannon_step", 0)
				var target = _get_target_for_ability(monster, heroes, fire)
				if target:
					return {"ability": fire, "target": target}
				# Нет цели — всё равно сбрасываем цикл
				monster.set_meta("cannon_step", 0)
	
	# Fallback: если способность не найдена, пробуем любую доступную
	var usable = _get_usable_abilities(monster)
	if not usable.is_empty():
		var ab = usable[0]
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		var t = _get_target_for_ability(monster, heroes, ab)
		if t:
			return {"ability": ab, "target": t}
	
	return {}


static func _get_usable_abilities(monster: Combatant) -> Array:
	var abilities: Array = usable_abilities(monster)
	return abilities

static func _get_target_for_ability(monster: Combatant, heroes: Array, ab: AbilityResource) -> Combatant:
	for h in heroes:
		if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
			return h
	return null

## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
