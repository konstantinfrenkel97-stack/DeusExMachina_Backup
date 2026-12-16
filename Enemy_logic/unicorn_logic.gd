extends EnemyAI
class_name UnicornLogic

## Единорог:
## — если есть союзник < 40%% HP — «Кровь единорога»;
## — иначе 70%% «Очищающий рог», 30%% «Грациозная осанка».

const CLEANSING_HORN_ID := &"unicorn.cleansing_horn"  # «Очищающий рог»
const UNICORN_BLOOD_ID := &"unicorn.unicorn_blood"  # «Кровь единорога»
const GRACEFUL_POSTURE_ID := &"unicorn.graceful_posture"  # «Грациозная осанка»

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	var usable: Array = usable_abilities(monster)
	var horn: AbilityResource = null
	var blood: AbilityResource = null
	var grace: AbilityResource = null
	for ab in usable:
		match ab.id:
			CLEANSING_HORN_ID: horn = ab
			UNICORN_BLOOD_ID: blood = ab
			GRACEFUL_POSTURE_ID: grace = ab
	if usable.is_empty():
		return {}

	# Союзник < 40%% HP → Кровь единорога
	if blood:
		for ally in allies:
			if ally and ally.current_hp > 0 and float(ally.current_hp) / float(maxi(1, ally.max_hp)) < 0.4:
				return {"ability": blood, "target": ally}

	# 70%% Очищающий рог, 30%% Грациозная осанка
	var ability: AbilityResource
	if randf() < 0.7:
		ability = horn if horn else usable.pick_random()
	else:
		ability = grace if grace else usable.pick_random()
	if ability.target_type == "Self":
		return {"ability": ability, "target": monster}
	var target = first_valid_hero(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	# fallback
	var fb = usable.pick_random()
	if fb.target_type == "Self":
		return {"ability": fb, "target": monster}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision_with_allies(monster, ctx.heroes, ctx.allies))
