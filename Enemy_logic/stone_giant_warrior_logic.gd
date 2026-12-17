extends EnemyAI
class_name StoneGiantWarriorLogic

## ИИ Каменного великана-воина.
## «Сила от земли» используется только если HP < 60% и позиция 4 (index 3).
## В остальных случаях — случайный выбор.

const POWER_FROM_EARTH := &"stone_giant_warrior.power_from_earth"  # «сила от земли»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var power := find_ability(monster, POWER_FROM_EARTH)

	# Проверка условия для «Сила от земли»
	if power and monster.position_index == 3:
		var hp_ratio := float(monster.current_hp) / float(monster.max_hp)
		if hp_ratio < 0.6 and usable_from(power, monster.position_index, true):
			return AIDecision.new(power, monster)

	# В остальных случаях — случайный выбор, но не «Сила от земли» вне условия
	return arena_decision(monster, heroes, [], [power] if power else [])
