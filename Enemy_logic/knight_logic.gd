extends EnemyAI
class_name KnightLogic

## Рыцарь: если у цели есть бафф — 50% «Изгнать зло», иначе случайный навык.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var banish := find_by_marker(monster, "knight_banish_evil")
	if banish != null and usable_from(banish, monster.position_index, true):
		# Собрать всех героев с баффами и сделать один общий бросок на решение,
		# а не по броску на каждого (иначе шанс растёт с числом баффнутых целей).
		var buffed_targets: Array = []
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, banish) and _has_buffs(h):
				buffed_targets.append(h)
		if not buffed_targets.is_empty() and randf() < 0.50:
			return {"ability": banish, "target": buffed_targets.pick_random()}
	return random_decision(monster, heroes, banish)


static func _has_buffs(unit: Combatant) -> bool:
	for e in unit.active_effects:
		var v = e.value
		var s = e.stat
		if v > 0 and s != "stun" and s != "periodic_damage":
			return true
	return false


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
