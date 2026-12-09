extends EnemyAI
class_name TritonLogic

## Тритон: если на нём не активен бафф «Морская кавалерия» —
## с шансом 70% применяет его. Иначе — другой доступный навык.

const SEA_CAVALRY_PATH = "res://Enemies/Sea/Depths/Triton/sea_cavalry.tres"  # «Морская кавалерия»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var cavalry_ab := find_ability(monster, SEA_CAVALRY_PATH)
	if cavalry_ab != null and is_usable_from_position(cavalry_ab, monster.position_index):
		if not _has_cavalry_buff(monster):
			if randf() < 0.70:
				return {"ability": cavalry_ab, "target": monster}

	# Иначе — случайная доступная способность.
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


static func _has_cavalry_buff(unit: Combatant) -> bool:
	for e in unit.active_effects:
		if Combatant._effect_get(e, "effect_id", "") == "triton_cavalry":
			return true
	return false


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
