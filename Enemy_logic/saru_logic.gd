extends EnemyAI
class_name SaruLogic

## ИИ Сару: 2+ союзника и можно «Играться» → она; нет 2 союзников и можно «Обезьяньи трюки» → они; иначе «Напрыгнуть».

const PLAY_ID := &"saru.play"  # «Играться»
const LEAP_ID := &"saru.leap"  # «Напрыгнуть»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var allies: Array = ctx.allies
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
				return AIDecision.new(play_ab, h)
	if ally_count < 2 and tricks_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, tricks_ab):
				return AIDecision.new(tricks_ab, h)
	if leap_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, leap_ab):
				return AIDecision.new(leap_ab, h)
	# Fallback на любой
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()
