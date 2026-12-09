extends EnemyAI
class_name NanahueLogic

## Нанауэ: если есть цель с периодическим уроном — с шансом 70% применяет «Поглотить».
## Иначе — случайная доступная способность.

const DEVOUR_PATH = "res://Enemies/Sea/Depths/Nanahue/devour.tres"  # «Поглотить»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var devour_ab := find_ability(monster, DEVOUR_PATH)
	if devour_ab != null and is_usable_from_position(devour_ab, monster.position_index):
		# Ищем цель с периодическим уроном, по которой можно применить Поглотить.
		if randf() < 0.70:
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, devour_ab) and _has_periodic(h):
					return {"ability": devour_ab, "target": h}
	# Иначе — случайная доступная способность.
	return random_decision(monster, heroes)


static func _has_periodic(unit: Combatant) -> bool:
	for e in unit.active_effects:
		if Combatant._effect_get(e, "stat", "") == "periodic_damage":
			return true
	return false


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
