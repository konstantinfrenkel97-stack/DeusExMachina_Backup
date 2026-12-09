extends EnemyAI
class_name BansheeLogic

## Банши: на позиции 1 — всегда «Не смотри!», на других — 70% «Крик боли», 30% «Обречённый стон».

const DONT_LOOK = "res://Enemies/Dungeon/Helheim/Banshee/dont_look.tres"  # «не смотри!»
const CRY_OF_PAIN = "res://Enemies/Dungeon/Helheim/Banshee/cry_of_pain.tres"  # «крик боли»
const DOOMED_GROAN = "res://Enemies/Dungeon/Helheim/Banshee/doomed_groan.tres"  # «обречённый стон»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	# На позиции 0 (передняя): всегда «Не смотри!»
	if monster.position_index == 0:
		var ab = find_ability(monster, DONT_LOOK)
		if ab:
			var target = random_target(heroes, ab)
			if target:
				return {"ability": ab, "target": target}
	
	# На других позициях: 70% Крик боли, 30% Обречённый стон
	if randf() < 0.70:
		var cry = find_ability(monster, CRY_OF_PAIN)
		if cry:
			# All_Enemies — цель не важна, но нужен любой живой героль
			return {"ability": cry, "target": first_alive(heroes)}
	else:
		var groan = find_ability(monster, DOOMED_GROAN)
		if groan:
			var target = random_target(heroes, groan)
			if target:
				return {"ability": groan, "target": target}
	
	# Запасной вариант: любая доступная способность
	return _fallback(monster, heroes)


static func _fallback(monster: Combatant, heroes: Array) -> Dictionary:
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		if ab.target_type == "All_Enemies":
			var t = first_alive(heroes)
			if t:
				return {"ability": ab, "target": t}
		var target = random_target(heroes, ab)
		if target:
			return {"ability": ab, "target": target}
	return {}

## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
