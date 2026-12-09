extends EnemyAI
class_name GriffinLogic

## Грифон: 40% «Пикировать», 60% «Небесное копьё».

const DIVE_PATH = "res://Enemies/Sky/Clouds/Griffin/dive.tres"  # «Пикировать»
const SKY_SPEAR_PATH = "res://Enemies/Sky/Clouds/Griffin/sky_spear.tres"  # «Небесное копье»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var dive_ab := find_ability(monster, DIVE_PATH)
	var spear_ab := find_ability(monster, SKY_SPEAR_PATH)
	if randf() < 0.40 and dive_ab != null and is_usable_from_position(dive_ab, monster.position_index):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, dive_ab):
				return {"ability": dive_ab, "target": h}
	if spear_ab != null and is_usable_from_position(spear_ab, monster.position_index):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, spear_ab):
				return {"ability": spear_ab, "target": h}
	# Fallback: любая доступная
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if is_usable_from_position(ab, monster.position_index):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
					return {"ability": ab, "target": h}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
