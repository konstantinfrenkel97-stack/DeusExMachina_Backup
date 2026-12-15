extends EnemyAI
class_name ArmoredTitanLogic

const INDESTRUCTIBLE_ID := &"armored_titan.titan_indestructible"  # «несокрушимый»

## Бронированный титан: 70% Несокрушимый если нет баффа на броню.
## Иначе случайная способность.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var indestructible = _find_indestructible(monster)
	var has_armor_buff = _has_armor_buff(monster)

	# Нет баффа брони и Несокрушимый доступен — 70% шанс
	if not has_armor_buff and indestructible != null:
		if is_usable(monster, indestructible):
			if randf() < 0.70:
				return {"ability": indestructible, "target": monster}

	# Иначе случайная доступная способность
	var usable = usable_abilities(monster)
	usable.shuffle()
	for ability in usable:
		var target = random_target(heroes, ability)
		if target:
			return {"ability": ability, "target": target}

	return {}

static func _find_indestructible(monster: Combatant) -> AbilityResource:
	for ab in monster.active_abilities:
		if ab and ab.id == INDESTRUCTIBLE_ID:
			return ab
	return null

static func _has_armor_buff(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		var stat = Combatant._effect_get(eff, "stat", "")
		if stat == "armor" and Combatant._effect_get(eff, "value", 0) > 0:
			return true
	return false


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
