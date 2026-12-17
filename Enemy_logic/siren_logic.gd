extends EnemyAI
class_name SirenLogic

## Сирена: если на враге 3+ разных дебаффа → «На дно».
## Иначе 70% «Ласковый зов», 30% «Нежная песня».

const GENTLE_CALL_ID := &"siren.gentle_call"  # «Ласковый зов»
const TENDER_SONG_ID := &"siren.tender_song"  # «Нежная песня»
const TO_THE_BOTTOM_ID := &"siren.to_the_bottom"  # «На дно»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	# 1. Проверяем, есть ли враг с 3+ дебаффами → «На дно»
	var bottom = find_ability(monster, TO_THE_BOTTOM_ID)
	if bottom and usable_from(bottom, monster.position_index, false):
		var best_target = _get_target_with_most_debuffs(heroes, bottom)
		if best_target and _count_debuffs(best_target) >= 3:
			return AIDecision.new(bottom, best_target)
	
	# 2. 70% «Ласковый зов», 30% «Нежная песня»
	if randf() < 0.70:
		var call = find_ability(monster, GENTLE_CALL_ID)
		if call and usable_from(call, monster.position_index, false):
			var target = random_target(heroes, call)
			if target:
				return AIDecision.new(call, target)
	
	var song = find_ability(monster, TENDER_SONG_ID)
	if song and usable_from(song, monster.position_index, false):
		# All_Enemies — цель не важна, берём первого живого
		var any_alive = first_alive(heroes)
		if any_alive:
			return AIDecision.new(song, any_alive)
	
	# Резерв — любая доступная
	var call = find_ability(monster, GENTLE_CALL_ID)
	if call and usable_from(call, monster.position_index, false):
		var target = random_target(heroes, call)
		if target:
			return AIDecision.new(call, target)
	
	return AIDecision.none()

static func _count_debuffs(unit: Combatant) -> int:
	var debuff_sources := {}
	for eff in unit.active_effects:
		var val = eff.value
		if val < 0:
			var src = eff.source_id
			var eid = eff.effect_id
			var key = src if src != "" else eid
			if key != "":
				debuff_sources[key] = true
			else:
				debuff_sources[eff.stat] = true
	return debuff_sources.size()

static func _get_target_with_most_debuffs(heroes: Array, ability: AbilityResource) -> Combatant:
	var best: Combatant = null
	var best_count: int = 0
	for h in heroes:
		if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ability):
			var count = _count_debuffs(h)
			if count > best_count:
				best_count = count
				best = h
	return best
