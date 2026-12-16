extends EnemyAI
class_name SaruLogic

## ИИ Сару: 2+ союзника и можно «Играться» → она; нет 2 союзников и можно «Обезьяньи трюки» → они; иначе «Напрыгнуть».

const PLAY_ID := &"saru.play"  # «Играться»
const LEAP_ID := &"saru.leap"  # «Напрыгнуть»

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	var play_ab = null
	var tricks_ab = null
	var leap_ab = null
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if not (usable_from(ab, monster.position_index, false)):
			continue
		match ab.ability_marker:
			"saru_tricks": tricks_ab = ab
			_: 
				if ab.id == PLAY_ID: play_ab = ab
				elif ab.id == LEAP_ID: leap_ab = ab
	# Живые союзники кроме себя
	var ally_count := 0
	for a in allies:
		if a != null and a.current_hp > 0 and a != monster:
			ally_count += 1
	if ally_count >= 2 and play_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, play_ab):
				return {"ability": play_ab, "target": h}
	if ally_count < 2 and tricks_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, tricks_ab):
				return {"ability": tricks_ab, "target": h}
	if leap_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, leap_ab):
				return {"ability": leap_ab, "target": h}
	# Fallback на любой
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}

## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision_with_allies(monster, ctx.heroes, ctx.allies))
