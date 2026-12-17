extends EnemyAI
class_name RaLogic

## Жрец Ра: если «Испепеление» может опустить цель ниже 50% HP — бить её.
## Иначе — «Слава солнцу».

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var incin = find_by_marker(monster, "ra_incineration")
	var sun = find_by_marker(monster, "ra_sun_glory")
	if incin and usable_from(incin, monster.position_index, false):
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, incin):
				var threshold = float(h.max_hp) * 0.5
				if float(h.current_hp) > threshold:
					# Ожидаемый урон испепеления: множитель способности + позиция + броня
					# (без случайности crit/hit, чтобы ИИ предсказуемо оценивал «добивание»).
					var est_raw := int(monster.damage * incin.damage_modifier * monster.get_damage_modifier(h.position_index))
					var est := est_raw
					if incin.damage_type == "Physical":
						est = CombatCalculator.apply_armor(est_raw, h.armor)
					# Применяем, только если урон опустит HP цели ниже 50%.
					if float(h.current_hp - est) < threshold:
						return AIDecision.new(incin, h)
	if sun and usable_from(sun, monster.position_index, false):
		return AIDecision.new(sun, monster)
	return random_decision_strict(monster, heroes)
