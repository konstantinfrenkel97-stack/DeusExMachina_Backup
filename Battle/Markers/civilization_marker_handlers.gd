extends MarkerHandlerGroup
class_name CivilizationMarkerHandlers

## Обработчики маркеров способностей — Враги Цивилизации (Enemies/Civilization): Замок, Пустыня, Арена.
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
	add(phases, &"damage_scaling", {
		"knight_brave_strike": _dmg_knight_brave_strike,
		"immortal_eastern_blade": _dmg_immortal_eastern_blade,
		"mummy_corrupting_touch": _dmg_mummy_corrupting_touch,
	})
	add(phases, &"post_hit", {
		"immortal_sand_step": _immortal_sand_step,
		"anubis_scarab_wave": _anubis_scarab_wave,
		"anubis_death_delay": _anubis_death_delay,
		"mummy_ancient_curse": _mummy_ancient_curse,
		"mummy_death_aura": _mummy_death_aura,
		"sphinx_riddle": _sphinx_riddle,
		"scarab_good_luck": _scarab_good_luck,
		"minotaur_intimidating_roar": _minotaur_intimidating_roar,
		"mentor_punishment": _mentor_punishment,
		"knight_banish_evil": _knight_banish_evil,
		"wizard_cold_ring": _wizard_cold_ring,
		"inquisitor_auto_da_fe": _inquisitor_auto_da_fe,
		"inquisitor_confession": _inquisitor_confession,
		"inquisitor_holy_judgment": _inquisitor_holy_judgment,
	})


# ═══ Бессмертный: «Двигаться вместе с песком» — вперёд на 1 + уклонение ═══
func _immortal_sand_step(ctx: AbilityContext) -> void:
	if not ctx.attacker.is_large:
		var _ss_old = ctx.attacker.position_index
		_formation.apply_shift_effect(ctx.attacker, -1, _state.is_player_hero(ctx.attacker))
		ctx.log_lines.append(Tr.f("  → [Двигаться с песком] %s продвигается вперёд: линия %d → %d.", [ctx.attacker.unit_name, _ss_old + 1, ctx.attacker.position_index + 1]))
	ctx.attacker.apply_stat_change("evasion", 20)
	ctx.attacker.active_effects.append(BattleEffect.make("evasion", 20, 2, "immortal_sand_step", &"immortal.sand_step"))
	ctx.log_lines.append(Tr.f("  → [Двигаться с песком] %s: +20 уклонения на 2 хода.", ctx.attacker.unit_name))

# ═══ Жрец Анубиса: «Волна скарабеев» — оттолкнуть на 2 + 10% периодического урона ═══
func _anubis_scarab_wave(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if not ctx.target.is_large:
		var _sw_old = ctx.target.position_index
		_formation.apply_shift_effect(ctx.target, 2, _state.is_player_hero(ctx.target))
		ctx.log_lines.append(Tr.f("  → [Волна скарабеев] %s отталкивается назад: линия %d → %d.", [ctx.target.unit_name, _sw_old + 1, ctx.target.position_index + 1]))
	var _sw_pdmg := int(ctx.target.max_hp * 0.10)
	if _sw_pdmg > 0:
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", _sw_pdmg, 2, "", &"anubis_priest.scarab_wave"))
		ctx.log_lines.append(Tr.f("  → [Волна скарабеев] %s получает %d периодического урона на 2 хода.", [ctx.target.unit_name, _sw_pdmg]))

# ═══ Жрец Анубиса: «Отсрочка от смерти» — если у цели <40% HP: +40% HP и +15 урон/точность на 3 хода ═══
func _anubis_death_delay(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if float(ctx.target.current_hp) / float(ctx.target.max_hp) < 0.40:
		var _dd_heal := int(ctx.target.max_hp * 0.40)
		var _dd_hp_before = ctx.target.current_hp
		ctx.target.apply_stat_change("hp", _dd_heal)
		ctx.target.apply_stat_change("damage", 15)
		ctx.target.active_effects.append(BattleEffect.make("damage", 15, 3, "anubis_death_delay_dmg", &"anubis_priest.death_delay"))
		ctx.target.apply_stat_change("accuracy", 15)
		ctx.target.active_effects.append(BattleEffect.make("accuracy", 15, 3, "anubis_death_delay_acc", &"anubis_priest.death_delay"))
		ctx.log_lines.append(Tr.f("  → [Отсрочка от смерти] %s: восстановление %d HP (%d → %d), +15 урона и точности на 3 хода.", [ctx.target.unit_name, _dd_heal, _dd_hp_before, ctx.target.current_hp]))
	else:
		ctx.log_lines.append(Tr.f("  → [Отсрочка от смерти] %s: HP выше 40%% — отсрочка не требуется.", ctx.target.unit_name))

# ═══ Мумия: «Древнее проклятие» — метка на позиции: -2 урон и -2 броня до конца боя ═══
func _mummy_ancient_curse(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_effects.add_debuff(ctx.target, BattleEffect.make("damage", -2, -1, "mummy_ancient_curse_mark", &"mummy.ancient_curse"))
	_effects.add_debuff(ctx.target, BattleEffect.make("armor", -2, -1, "mummy_ancient_curse_mark", &"mummy.ancient_curse"))
	_marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 999,
		"damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "mummy_ancient_curse_mark", "effect_value": 2, "effect_duration": -1,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": [ctx.target]
	})
	ctx.log_lines.append(Tr.f("  → [Древнее проклятие] Метка на позиции %d: -2 урона и -2 брони до конца боя.", (ctx.target.position_index + 1)))

# ═══ Мумия: «Аура смерти» — -15% удачи цели на 2 хода ═══
func _mummy_death_aura(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_effects.add_debuff(ctx.target, BattleEffect.make("crit", -15, 2, "mummy_death_aura", &"mummy.death_aura"))
	ctx.log_lines.append(Tr.f("  → [Аура смерти] %s: -15%% удачи на 2 хода.", ctx.target.unit_name))

# ═══ Сфинкс: «Загадка» — марка загадки на цели ═══
func _sphinx_riddle(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append(BattleEffect.make("riddle_mark", 1, 2, "sphinx_riddle", &"sphinx.riddle"))
	ctx.log_lines.append(Tr.f("  → [Загадка] %s под загадкой: ранит сфинкса или сдвинется — получит 90%% урона.", ctx.target.unit_name))

# ═══ Золотой скарабей: «На удачу» — все союзники +30% удачи на 1 ход ═══
func _scarab_good_luck(ctx: AbilityContext) -> void:
	var _gl_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _gl_ally in _gl_team:
		if _gl_ally and _gl_ally.current_hp > 0:
			_gl_ally.apply_stat_change("crit", 30)
			_gl_ally.active_effects.append(BattleEffect.make("crit", 30, 1, "scarab_good_luck", &"golden_scarab.good_luck"))
	ctx.log_lines.append(Tr.t("  → [На удачу] Все союзники: +30% удачи на 1 ход."))

# ═══ Минотавр: «Устрашающий рёв» — союзники +10 урона / враги -10 урона на 3 хода ═══
func _minotaur_intimidating_roar(ctx: AbilityContext) -> void:
	var _mr_ally_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	var _mr_foe_team = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _mr_ally in _mr_ally_team:
		if _mr_ally and _mr_ally.current_hp > 0:
			_mr_ally.apply_stat_change("damage", 10)
			_mr_ally.active_effects.append(BattleEffect.make("damage", 10, 3, "minotaur_roar_buff", &"minotaur.intimidating_roar"))
	for _mr_foe in _mr_foe_team:
		if _mr_foe and _mr_foe.current_hp > 0:
			_effects.add_debuff(_mr_foe, BattleEffect.make("damage", -10, 3, "minotaur_roar_debuff", &"minotaur.intimidating_roar"))
	ctx.log_lines.append(Tr.t("  → [Устрашающий рёв] Союзники +10 урона, враги -10 урона на 3 хода."))

# ═══ Наставник: «Наказание» — все союзники +15 точности на 1 ход ═══
func _mentor_punishment(ctx: AbilityContext) -> void:
	var _mp_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _mp_ally in _mp_team:
		if _mp_ally and _mp_ally.current_hp > 0:
			_mp_ally.apply_stat_change("accuracy", 15)
			_mp_ally.active_effects.append(BattleEffect.make("accuracy", 15, 1, "mentor_punishment", &"mentor.punishment"))
	ctx.log_lines.append(Tr.t("  → [Наказание] Все союзники: +15 точности на 1 ход."))

# ═══ Замок — Рыцарь: «Изгнать зло» — снять все баффы; если >2 уникальных → стан ═══
func _knight_banish_evil(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _be_buffs = _state.count_buffs_on_unit(ctx.target)
	_effects.dispel_effects(ctx.target, "buff")
	ctx.log_lines.append(Tr.f("  → [Изгнать зло] Снято %d {бафф|баффа|баффов} с %s.", [_be_buffs, ctx.target.unit_name]))
	if _be_buffs > 2 and not ctx.target.is_stunned:
		if ctx.target.apply_stun(1, &"knight.banish_evil"):
			_passives.notify_stun_applied(ctx.target)
			ctx.log_lines.append(Tr.f("  → [Изгнать зло] Более 2 баффов снято — %s оглушён!", ctx.target.unit_name))
		else:
			ctx.log_lines.append(Tr.t("  → [Изгнать зло] ") + ctx.target.stun_resisted_text())

# ═══ Замок — Волшебник: «Кольцо холода» — 50% шанс оглушения ═══
func _wizard_cold_ring(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if randf() < 0.50 and not ctx.target.is_stunned:
		if ctx.target.apply_stun(1, &"wizard.cold_ring"):
			_passives.notify_stun_applied(ctx.target)
			ctx.log_lines.append(Tr.f("  → [Кольцо холода] %s оглушён! (50%% шанс).", ctx.target.unit_name))
		else:
			ctx.log_lines.append(Tr.t("  → [Кольцо холода] ") + ctx.target.stun_resisted_text())

# ═══ Замок — Инквизитор: «Аутодафе» — периодический урон + марка на 2 раунда ═══
func _inquisitor_auto_da_fe(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _af_dmg := int(ctx.attacker.damage * 0.4)
	if _af_dmg > 0:
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", _af_dmg, 3, "", &"inquisitor.auto_da_fe"))
		ctx.log_lines.append(Tr.f("  → [Аутодафе] %s получает периодический урон (%d) на 3 хода.", [ctx.target.unit_name, _af_dmg]))
	# Позиционная марка (persistent, 2 раунда): повторно накладывает DoT
	_marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 2,
		"damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "inquisitor_auto_da_fe_dot", "effect_value": _af_dmg, "effect_duration": 3,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	})
	ctx.log_lines.append(Tr.f("  → [Аутодафе] Марка на позиции %d на 2 раунда.", (ctx.target.position_index + 1)))

# ═══ Замок — Инквизитор: «Исповедь» — снять дебаффы, +5% HP за каждый ═══
func _inquisitor_confession(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _cf_debuffs = _state.count_debuffs_on_unit(ctx.target)
	_effects.dispel_effects(ctx.target, "debuff")
	if _cf_debuffs > 0:
		var _cf_heal := int(ctx.target.max_hp * 0.05 * _cf_debuffs)
		var _cf_hp_b = ctx.target.current_hp
		ctx.target.apply_stat_change("hp", _cf_heal)
		ctx.log_lines.append(Tr.f("  → [Исповедь] Снято %d {дебафф|дебаффа|дебаффов}, восстановлено %d HP (%d → %d).", [_cf_debuffs, _cf_heal, _cf_hp_b, ctx.target.current_hp]))
	else:
		ctx.log_lines.append(Tr.f("  → [Исповедь] У %s нет дебаффов.", ctx.target.unit_name))

# ═══ Замок — Инквизитор: «Священная кара» — +0.5 урона за погибшего союзника ═══
func _inquisitor_holy_judgment(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _dead_allies := 0
	var _hj_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _hj_unit in _hj_team:
		if _hj_unit and _hj_unit.current_hp <= 0:
			_dead_allies += 1
	if _dead_allies > 0:
		var _hj_bonus := int(ctx.attacker.damage * 0.5 * _dead_allies)
		var _hj_hp_b = ctx.target.current_hp
		ctx.target.take_damage(_hj_bonus)
		ctx.log_lines.append(Tr.f("  → [Священная кара] +%d урона за %d погибших союзников. HP: %d → %d", [_hj_bonus, _dead_allies, _hj_hp_b, ctx.target.current_hp]))
		if ctx.target.current_hp <= 0:
			ctx.log_lines.append(Tr.f("  → %s повержен!", ctx.target.unit_name))
			ctx.target.killed_by = ctx.attacker
			_unit_events.on_unit_killed(ctx.target, ctx.log_lines)
			var _hj_team2 = _state.heroes_team if not ctx.target.is_enemy else _state.enemies_team
			_formation.compact_team(_hj_team2)

# ═══ Замок — Рыцарь: «Отважный удар» — крит, если союзник погиб в этом раунде ═══
func _dmg_knight_brave_strike(ctx: AbilityContext) -> void:
	if not (not ctx.is_crit):
		return
	var _bs_ally_died = _state.enemies_died_this_round if ctx.attacker.is_enemy else _state.heroes_died_this_round
	if _bs_ally_died:
		ctx.is_crit = true
		ctx.final_damage = int(ctx.final_damage * CombatManager.get_crit_multiplier())
		ctx.log_lines.append(Tr.t("  → [Отважный удар] Союзник пал в этом раунде — критический удар!"))

# ═══ Бессмертный: «Клинок востока» — +20% урона, если щит смерти ещё не использован ═══
func _dmg_immortal_eastern_blade(ctx: AbilityContext) -> void:
	var _imm_shield_used := false
	for _eff in ctx.attacker.active_effects:
		if _eff.effect_id == "immortal_shield_used":
			_imm_shield_used = true
			break
	if not _imm_shield_used:
		var _eb_bonus := int(ctx.final_damage * 0.20)
		ctx.final_damage += _eb_bonus
		ctx.log_lines.append(Tr.f("  → [Клинок востока] +20%% урона (щит активен): +%d.", _eb_bonus))

# ═══ Мумия: «Пагубное касание» — +0.2 за каждый дебафф на цели ═══
func _dmg_mummy_corrupting_touch(ctx: AbilityContext) -> void:
	var _ct_debuffs = _state.count_debuffs_on_unit(ctx.target)
	if _ct_debuffs > 0:
		var _ct_bonus := int(ctx.attacker.damage * 0.2 * _ct_debuffs)
		ctx.final_damage += _ct_bonus
		ctx.log_lines.append(Tr.f("  → [Пагубное касание] +%d урона за %d {дебафф|дебаффа|дебаффов}.", [_ct_bonus, _ct_debuffs]))
