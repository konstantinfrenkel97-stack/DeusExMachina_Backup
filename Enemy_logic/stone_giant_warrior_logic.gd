extends EnemyAI
class_name StoneGiantWarriorLogic

## ИИ Каменного великана-воина.
## «Сила от земли» используется только если HP < 60% и позиция 4 (index 3).
## В остальных случаях — случайный выбор.

const POWER_FROM_EARTH = "res://Enemies/Dungeon/Tunnels/Stone_giant_warrior/power_from_earth.tres"  # «сила от земли»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var power := find_ability(monster, POWER_FROM_EARTH)

	# Проверка условия для «Сила от земли»
	if power and monster.position_index == 3:
		var hp_ratio = float(monster.current_hp) / float(monster.max_hp)
		if hp_ratio < 0.6 and is_usable_from_position(power, monster.position_index):
			return {"ability": power, "target": monster}

	# В остальных случаях — случайный выбор, но не «Сила от земли» вне условия
	return ArenaRandomLogic.get_decision(monster, heroes, [], [power] if power else [])


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
