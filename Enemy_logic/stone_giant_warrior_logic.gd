extends EnemyAI
class_name StoneGiantWarriorLogic

## ИИ Каменного великана-воина.
## «Сила от земли» используется только если HP < 60% и позиция 4 (index 3).
## В остальных случаях — случайный выбор.

const POWER_FROM_EARTH := &"stone_giant_warrior.power_from_earth"  # «сила от земли»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var power := find_ability(monster, POWER_FROM_EARTH)

	# Проверка условия для «Сила от земли»
	if power and monster.position_index == 3:
		var hp_ratio := float(monster.current_hp) / float(monster.max_hp)
		if hp_ratio < 0.6 and usable_from(power, monster.position_index, true):
			return {"ability": power, "target": monster}

	# В остальных случаях — случайный выбор, но не «Сила от земли» вне условия
	return ArenaRandomLogic.get_decision(monster, heroes, [], [power] if power else [])


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
