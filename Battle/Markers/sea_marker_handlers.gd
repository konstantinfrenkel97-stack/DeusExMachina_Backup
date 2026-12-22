extends MarkerHandlerGroup
class_name SeaMarkerHandlers

## Обработчики маркеров способностей — Враги Моря (Enemies/Sea, Nemesis/Sea): Корабли, Глубины, Острова.
## Фазы и правила — в Battle/ability_marker_handlers.gd.

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _effects: BattleEffects:
	get: return _scene.effects
var _formation: BattleFormation:
	get: return _scene.formation
var _marks: BattleMarks:
	get: return _scene.marks
var _passives: BattlePassives:
	get: return _scene._passives
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events

func register(phases: Dictionary) -> void:
	add(phases, &"damage_bonus", {
		"siren_to_the_bottom": _dmg_siren_to_the_bottom,
	})
	add(phases, &"damage_pure", {
		"kirin_heaven_descent": _dmg_kirin_heaven_descent,
	})
	add(phases, &"after_damage", {
		"kappa_spear_strike": _dmg_kappa_spear_strike,
	})
	add(phases, &"post_hit", {
		"orochi_snake_king": _orochi_snake_king,
		"nanau_consume": _nanau_consume,
		"seawitch_whirlpool": _seawitch_whirlpool,
		"seawitch_curse": _seawitch_curse,
		"seawitch_dark_deal": _seawitch_dark_deal,
		"eel_double_bite": _eel_double_bite,
		"eel_entangle": _eel_entangle,
		"triton_cavalry": _triton_cavalry,
	})
	add(phases, &"post_majesty", {
		"kraken_ink_cloud": _kraken_ink_cloud,
	})
	add(phases, &"post_stars", {
		"orochi_endless_growth": _orochi_endless_growth,
		"kraken_ocean_fury": _kraken_ocean_fury,
	})


# Яматано Орочи: «Змеиный король» — у каждой цели немедленно срабатывает тик периодического урона
# (длительность при этом уменьшается)
func _orochi_snake_king(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _sk_hp_b: int = ctx.target.current_hp
	var _sk_total: int = ctx.target.trigger_periodic_damage_now()
	if _sk_total > 0:
		ctx.log_lines.append(Tr.f("  → [Змеиный король] У %s немедленно срабатывает периодический урон: %d. HP: %d → %d", [ctx.target.unit_name, _sk_total, _sk_hp_b, ctx.target.current_hp]))
		if ctx.target.current_hp <= 0:
			_unit_events.on_unit_killed(ctx.target, ctx.log_lines)
			_formation.compact_team(_state.heroes_team if not ctx.target.is_enemy else _state.enemies_team)

# ═══ Нанауэ: «Поглотить» — отменяет периодический урон цели и лечит Нанауэ на 30% ═══
func _nanau_consume(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _had_dot := false
	var _ci := 0
	while _ci < ctx.target.active_effects.size():
		if ctx.target.active_effects[_ci].stat == Stats.PERIODIC_DAMAGE:
			ctx.target.active_effects.remove_at(_ci)
			_had_dot = true
		else:
			_ci += 1
	if _had_dot:
		var _dev_heal := int(ctx.attacker.max_hp * 0.30)
		var _dev_hp_b = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", _dev_heal)
		ctx.log_lines.append(Tr.f("  → [Поглотить] Периодический урон с %s снят. %s восстанавливает %d HP (%d → %d).", [ctx.target.unit_name, ctx.attacker.unit_name, _dev_heal, _dev_hp_b, ctx.attacker.current_hp]))

# ═══ Морская ведьма: «Водоворот» — обмен позиций врагов 1↔4, 2↔3 (один раз за применение) ═══
func _seawitch_whirlpool(ctx: AbilityContext) -> void:
	if not ((ctx.targets.is_empty() or ctx.target == ctx.targets[0])):
		return
	var _wp_log = _formation.swap_enemy_positions(ctx.attacker)
	for _wl in _wp_log:
		ctx.log_lines.append(_wl)

# ═══ Морская ведьма: «Глубоководное проклятие» — DoT 0.3 на 5 ходов + позиционная марка на 2 хода ═══
func _seawitch_curse(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _curs_dmg := int(ctx.attacker.damage * 0.3)
	if _curs_dmg > 0:
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", _curs_dmg, 5, "", &"sea_witch.abyssal_curse"))
		ctx.log_lines.append(Tr.f("  → [Глубоководное проклятие] %s получает периодический урон (%d) на 5 ходов.", [ctx.target.unit_name, _curs_dmg]))
	# Позиционная марка (persistent, 2 хода): повторно накладывает DoT на входящего.
	var _curse_mark = {
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 2,
		"damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "seawitch_curse_dot", "effect_value": _curs_dmg, "effect_duration": 5,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	}
	_marks.add_position_mark(_curse_mark)
	ctx.log_lines.append(Tr.f("  → [Глубоководное проклятие] Марка на позиции %d на 2 хода.", (ctx.target.position_index + 1)))

# ═══ Морская ведьма: «Мрачная сделка» — +3 инициативы 2 хода + блок ульты 1 ход ═══
func _seawitch_dark_deal(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.apply_stat_change("initiative", 3)
	ctx.target.active_effects.append(BattleEffect.make("initiative", 3, 2, "seawitch_dark_deal_init", &"sea_witch.dark_deal"))
	ctx.target.ultimate_blocked = true
	ctx.target.active_effects.append(BattleEffect.make("trigger_marker", 0, 1, "ultimate_blocked", &"sea_witch.dark_deal"))
	ctx.log_lines.append(Tr.f("  → [Мрачная сделка] %s: +3 инициативы на 2 хода, ультимативная способность заблокирована на 1 ход.", ctx.target.unit_name))

# ═══ Угорь: «Двойной укус» — метка челюсти (отложенная атака в начале след. хода) ═══
func _eel_double_bite(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.attacker.jaw_mark_target = ctx.target
	ctx.attacker.active_effects.append(BattleEffect.make("trigger_marker", 0, 1, "eel_jaw_mark", &"eel.double_bite"))
	ctx.log_lines.append(Tr.f("  → [Двойной укус] %s ставит метку челюсти на %s.", [ctx.attacker.unit_name, ctx.target.unit_name]))

# ═══ Угорь: «Оплетание» — сбивает стойку; если стойки не было — оглушает ═══
func _eel_entangle(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if ctx.target.active_stance != null:
		ctx.target.break_stance()
		ctx.log_lines.append(Tr.f("  → [Оплетание] Стойка %s сбита.", ctx.target.unit_name))
	else:
		if ctx.target.apply_stun(1, &"eel.entangle"):
			ctx.log_lines.append(Tr.f("  → [Оплетание] %s оглушён (стойки не было).", ctx.target.unit_name))
		else:
			ctx.log_lines.append(Tr.t("  → [Оплетание] ") + ctx.target.stun_resisted_text())

# ═══ Тритон: «Морская кавалерия» — маркерный эффект для ИИ (+20 броня/+20 урон уже через effect_types) ═══
func _triton_cavalry(ctx: AbilityContext) -> void:
	ctx.attacker.active_effects.append(BattleEffect.make("trigger_marker", 0, 3, "triton_cavalry", &"triton.sea_cavalry"))
	ctx.log_lines.append(Tr.f("  → [Морская кавалерия] %s: +20 брони и +20 атаки на 3 хода.", ctx.attacker.unit_name))

# Кракен: «Облако чернил» — без живых щупалец дополнительно +30 величия.
func _kraken_ink_cloud(ctx: AbilityContext) -> void:
	if not (not ctx._kraken_ink_bonus_given and ctx.attacker.special_effect_type == Mechanics.KRAKEN_STATS_PER_ALLY and ctx.attacker.current_hp > 0 and _passives.living_tentacles(ctx.attacker).is_empty()):
		return
	ctx._kraken_ink_bonus_given = true
	ctx.attacker.modify_majesty(30)
	ctx.log_lines.append(Tr.f("  → [Облако чернил] Нет живых щупалец: %s получает ещё 30 величия.", ctx.attacker.unit_name))

# ═══ Яматано Орочи: «Нескончаемый рост» — общий пул щитов смерти +1 (максимум 8) ═══
func _orochi_endless_growth(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	var _eg_before: int = _state.orochi_death_shields
	_passives.set_orochi_shields(_state.orochi_death_shields + 1)
	ctx.log_lines.append(Tr.f("  → [Нескончаемый рост] Щитов смерти: %d → %d (максимум %d).", [_eg_before, _state.orochi_death_shields, UnitMechanics.OROCHI_MAX_SHIELDS]))

# ═══ Кракен: «Ярость океана» — за каждое живое щупальце случайный противник получает 150% урона;
# если все щупальца мертвы — 150% урона получает сам Кракен ═══
func _kraken_ocean_fury(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	var _of_tentacles: Array = _passives.living_tentacles(ctx.attacker)
	var _of_raw: int = int(ctx.attacker.damage * 1.5)
	if _of_tentacles.is_empty():
		var _of_self_hp_b: int = ctx.attacker.current_hp
		ctx.attacker.take_damage(_of_raw)
		ctx.log_lines.append(Tr.f("  → [Ярость океана] Щупалец не осталось — %s получает %d урона (150%%). HP: %d → %d", [ctx.attacker.unit_name, _of_raw, _of_self_hp_b, ctx.attacker.current_hp]))
	else:
		var _of_foes: Array = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
		for _of_t in _of_tentacles:
			var _of_alive: Array = []
			for _of_f in _of_foes:
				if _of_f != null and _of_f.current_hp > 0 and not _of_alive.has(_of_f):
					_of_alive.append(_of_f)
			if _of_alive.is_empty():
				break
			var _of_victim: Combatant = _of_alive.pick_random()
			var _of_dmg: int = CombatCalculator.apply_armor(_of_raw, _of_victim.armor)
			var _of_hp_b: int = _of_victim.current_hp
			_of_victim.take_damage(_of_dmg)
			ctx.log_lines.append(Tr.f("  → [Ярость океана] %s бьёт %s на %d урона (150%%). HP: %d → %d", [_of_t.unit_name, _of_victim.unit_name, _of_dmg, _of_hp_b, _of_victim.current_hp]))
			if _of_victim.current_hp <= 0:
				_unit_events.on_unit_killed(_of_victim, ctx.log_lines)
		_formation.compact_team(_of_foes)

# Сирена: «На дно» — +0.5 множитель урона за каждый дебафф на цели
func _dmg_siren_to_the_bottom(ctx: AbilityContext) -> void:
	var debuff_count = _state.count_debuffs_on_unit(ctx.target)
	if debuff_count > 0:
		var bonus := int(ctx.attacker.damage * 0.5 * debuff_count)
		ctx.final_damage += bonus
		ctx.log_lines.append(Tr.f("  → [На дно] +%d бонусного урона за %d {дебафф|дебаффа|дебаффов}.", [bonus, debuff_count]))

func _dmg_kirin_heaven_descent(ctx: AbilityContext) -> void:
	var _hd_buffs = _state.count_buffs_on_unit(ctx.target)
	if _hd_buffs > 0:
		var _hd_bonus := int(ctx.raw_damage * 0.10 * _hd_buffs)
		ctx.final_damage += _hd_bonus
		ctx.log_lines.append(Tr.f("  → [Нисхождение с небес] +%d урона за %d {бафф|баффа|баффов} цели.", [_hd_bonus, _hd_buffs]))

func _dmg_kappa_spear_strike(ctx: AbilityContext) -> void:
	if not (ctx.final_damage > 0 and ctx.target.current_hp > 0):
		return
	var triggered_dot: int = 0
	for kappa_eff in ctx.target.active_effects:
		if kappa_eff.stat == Stats.PERIODIC_DAMAGE:
			triggered_dot += int(kappa_eff.value)
	if triggered_dot > 0:
		var kappa_hp_before: int = ctx.target.current_hp
		ctx.target.take_damage(triggered_dot)
		ctx.log_lines.append(Tr.f("  → [Удар копья] %s получает %d уже висящего периодического урона. HP: %d → %d", [ctx.target.unit_name, triggered_dot, kappa_hp_before, ctx.target.current_hp]))
		if ctx.target.current_hp <= 0:
			_unit_events.on_unit_killed(ctx.target, ctx.log_lines)
