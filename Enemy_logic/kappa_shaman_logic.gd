extends EnemyAI
class_name KappaShamanLogic

## Каппа шаман: поддерживает хотя бы один эффект — Прилив (бафф союзников) или Отлив (дебафф врагов).
## Если оба отсутствуют — случайный из них. Иначе — Злые волны (приоритет на врага в стойке).

static func get_decision_with_allies(monster: Combatant, heroes: Array, allies: Array) -> Dictionary:
	var flow_ab := find_by_marker(monster, "kappa_flow")
	var ebb_ab := find_by_marker(monster, "kappa_ebb")
	var waves_ab := find_by_marker(monster, "kappa_angry_waves")

	var has_flow = _team_has_buff_effect(allies, monster, "target_buff_damage") or _team_has_buff_effect(allies, monster, "target_buff_initiative")
	var has_ebb = _team_has_debuff_effect(heroes, "target_debuff_damage") or _team_has_debuff_effect(heroes, "target_debuff_evasion")

	# Если нет эффекта ни Прилива, ни Отлива — случайный из доступных.
	if not has_flow and not has_ebb:
		var choices: Array = []
		if flow_ab != null and usable_from(flow_ab, monster.position_index, true):
			choices.append(flow_ab)
		if ebb_ab != null and usable_from(ebb_ab, monster.position_index, true):
			choices.append(ebb_ab)
		if choices.size() > 0:
			var chosen = choices.pick_random()
			if chosen == flow_ab:
				return {"ability": flow_ab, "target": monster}
			else:
				return {"ability": ebb_ab, "target": first_valid_hero(heroes, ebb_ab)}

	# Если нет Прилива — применить Прилив.
	if not has_flow and flow_ab != null and usable_from(flow_ab, monster.position_index, true):
		return {"ability": flow_ab, "target": monster}

	# Если нет Отлива — применить Отлив.
	if not has_ebb and ebb_ab != null and usable_from(ebb_ab, monster.position_index, true):
		var t = first_valid_hero(heroes, ebb_ab)
		if t:
			return {"ability": ebb_ab, "target": t}

	# Иначе — Злые волны (приоритет: враг в стойке).
	if waves_ab != null and usable_from(waves_ab, monster.position_index, true):
		var stance_target = _first_stanced_hero(heroes, waves_ab)
		if stance_target:
			return {"ability": waves_ab, "target": stance_target}
		var any_target = first_valid_hero(heroes, waves_ab)
		if any_target:
			return {"ability": waves_ab, "target": any_target}

	# Fallback: любой доступный навык.
	return random_decision(monster, heroes)


static func _team_has_buff_effect(team: Array, monster: Combatant, effect_id: String) -> bool:
	for u in team:
		if u == null or u.current_hp <= 0:
			continue
		for eff in u.active_effects:
			if eff.effect_id == effect_id:
				return true
	return false


static func _team_has_debuff_effect(team: Array, effect_id: String) -> bool:
	for u in team:
		if u == null or u.current_hp <= 0:
			continue
		for eff in u.active_effects:
			if eff.effect_id == effect_id:
				return true
	return false


static func _first_stanced_hero(heroes: Array, ab: AbilityResource) -> Combatant:
	for h in heroes:
		if h and h.current_hp > 0 and h.active_stance != null and Combatant.can_be_targeted_at(h, ab):
			return h
	return null


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision_with_allies(monster, ctx.heroes, ctx.allies))
