extends EnemyAI
class_name MerwarriorLogic

## Русал воин: при «Бурных потоках» (is_raging=true) использует «Поймать в сеть»,
## при «Спокойных водах» (is_raging=false) — «Пронзить трезубцем».

const CATCH_IN_NET_ID := &"merman_warrior.catch_in_net"  # «Поймать в сеть»
const PIERCE_WITH_TRIDENT_ID := &"merman_warrior.pierce_with_trident"  # «Пронзить трезубцем»

static func get_decision_depths(monster: Combatant, heroes: Array, is_raging: bool) -> Dictionary:
	var net_ab := find_ability(monster, CATCH_IN_NET_ID)
	var trident_ab := find_ability(monster, PIERCE_WITH_TRIDENT_ID)
	var chosen := trident_ab if not is_raging else net_ab
	if chosen != null and usable_from(chosen, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, chosen):
				return {"ability": chosen, "target": h}
	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision_depths(monster, ctx.heroes, ctx.is_raging))
