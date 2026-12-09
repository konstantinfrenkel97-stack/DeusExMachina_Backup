extends EnemyAI
class_name ImmortalLogic

## Бессмертный: если щит смерти уже использован — 70% восстановить его («Мой бой не окончен»).
## Иначе — случайная доступная способность.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var shield_used = false
	for eff in monster.active_effects:
		if Combatant._effect_get(eff, "effect_id", "") == "immortal_shield_used":
			shield_used = true
			break
	if shield_used and randf() < 0.70:
		var stance = find_by_marker(monster, "immortal_my_battle_not_over")
		if stance and is_usable(monster, stance):
			return {"ability": stance, "target": monster}
	return random_decision_strict(monster, heroes)


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
