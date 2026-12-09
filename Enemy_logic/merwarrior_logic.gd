extends EnemyAI
class_name MerwarriorLogic

## Русал воин: при «Бурных потоках» (is_raging=true) использует «Поймать в сеть»,
## при «Спокойных водах» (is_raging=false) — «Пронзить трезубцем».

const CATCH_IN_NET_PATH = "res://Enemies/Sea/Depths/Merman_Warrior/catch_in_net.tres"  # «Поймать в сеть»
const PIERCE_WITH_TRIDENT_PATH = "res://Enemies/Sea/Depths/Merman_Warrior/pierce_with_trident.tres"  # «Пронзить трезубцем»

static func get_decision_depths(monster: Combatant, heroes: Array, is_raging: bool) -> Dictionary:
	var net_ab := find_ability(monster, CATCH_IN_NET_PATH)
	var trident_ab := find_ability(monster, PIERCE_WITH_TRIDENT_PATH)
	var chosen := trident_ab if not is_raging else net_ab
	if chosen != null and is_usable_from_position(chosen, monster.position_index):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, chosen):
				return {"ability": chosen, "target": h}
	# Fallback: любой доступный навык.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if is_usable_from_position(ab, monster.position_index):
			usable.append(ab)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision_depths(monster, ctx.heroes, ctx.is_raging)
