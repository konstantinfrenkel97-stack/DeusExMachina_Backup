extends MarkerHandlerGroup
class_name ForestMarkerHandlers

## Обработчики маркеров способностей — Враги Леса (Enemies/Forest): Джунгли, Сад, Топь.
## Фазы и правила — в Battle/ability_marker_handlers.gd.

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _effects: BattleEffects:
	get: return _scene.effects
var _formation: BattleFormation:
	get: return _scene.formation

func register(phases: Dictionary) -> void:
	add(phases, &"damage_pure", {
		"rakshasa_vicious_strike": _dmg_rakshasa_vicious_strike,
	})
	add(phases, &"after_damage", {
		"unicorn_cleansing_horn": _unicorn_cleansing_horn,
	})
	add(phases, &"post_hit", {
		"saru_tricks": _saru_tricks,
		"naga_cobra_throw": _naga_cobra_throw,
		"naga_karma_punish": _naga_karma_punish,
		"coatl_acid_breath": _coatl_acid_breath,
		"coatl_winds": _coatl_winds,
		"asura_curse": _asura_curse,
		"asura_chaos_strike": _asura_chaos_strike,
		"asura_streak": _asura_streak,
	})
	add(phases, &"post_stars", {
		"flower_unstoppable_bloom": _flower_unstoppable_bloom,
		"thorn_bush": _thorn_bush,
		"alraune_life_drain": _alraune_life_drain,
		"druid_stimulate_growth": _druid_stimulate_growth,
		"druid_natures_wrath": _druid_natures_wrath,
		"unicorn_blood": _unicorn_blood,
	})


# ════ ДЖУНГЛИ: ability_marker обработчики ════
# Сару: «Обезьяньи трюки» — снять баффы + сбить стойку
func _saru_tricks(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_effects.dispel_effects(ctx.target, "buff")
	if ctx.target.active_stance != null:
		ctx.target.break_stance()
		ctx.log_lines.append(Tr.t("  → [Обезьяньи трюки] Стойка %s сбита.") % ctx.target.unit_name)
	ctx.log_lines.append(Tr.t("  → [Обезьяньи трюки] С %s сняты все баффы.") % ctx.target.unit_name)

# Нага воин: «Бросок кобры» — вперёд 1 + DoT 0.3 на 2 хода
func _naga_cobra_throw(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	if not ctx.attacker.is_large:
		_formation.apply_shift_effect(ctx.attacker, -1, not ctx.attacker.is_enemy)
	var _nc_dot = int(ctx.attacker.damage * 0.3)
	if ctx.attack_landed and _nc_dot > 0:
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", _nc_dot, 2, "", &"naga_warrior.cobra_throw"))
		ctx.log_lines.append(Tr.t("  → [Бросок кобры] %s получает периодический урон (%d) на 2 хода.") % [ctx.target.unit_name, _nc_dot])

# Нага монах: «Кармическое наказание» — все противники -12 точности -5 уклонения
func _naga_karma_punish(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _kp_foes = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _kp_f in _kp_foes:
		if _kp_f != null and _kp_f.current_hp > 0:
			_effects.add_debuff(_kp_f, BattleEffect.make("accuracy", -12, 1, "naga_karma", &"naga_monk.karma_punish"))
			_effects.add_debuff(_kp_f, BattleEffect.make("evasion", -5, 1, "naga_karma", &"naga_monk.karma_punish"))
	ctx.log_lines.append(Tr.t("  → [Кармическое наказание] Все враги: -12 точности, -5 уклонения."))

# Коатль: «Кислотное дыхание» — DoT 0.2 -10 броня на 2 хода (все цели)
func _coatl_acid_breath(ctx: AbilityContext) -> void:
	var _ab_dot = int(ctx.attacker.damage * 0.2)
	# Только цель этой итерации и только при попадании (раньше на каждой итерации
	# эффект накладывался на все цели способности, в т.ч. при промахе).
	for _ab_t in ([ctx.target] if ctx.attack_landed else []):
		if _ab_t != null and _ab_t.current_hp > 0:
			if _ab_dot > 0:
				_effects.add_debuff(_ab_t, BattleEffect.make("periodic_damage", _ab_dot, 2, "", &"coatl.acid_breath"))
			_effects.add_debuff(_ab_t, BattleEffect.make("armor", -10, 2, "coatl_acid", &"coatl.acid_breath"))
	if _ab_dot > 0:
		ctx.log_lines.append(Tr.t("  → [Кислотное дыхание] Цели получают периодический урон (%d) и -10 брони на 2 хода.") % _ab_dot)

# Коатль: «Ветра судьбы» — вперёд 1 + метка невинности 3 хода
func _coatl_winds(ctx: AbilityContext) -> void:
	if not ctx.attacker.is_large:
		_formation.apply_shift_effect(ctx.attacker, -1, not ctx.attacker.is_enemy)
	ctx.attacker.active_effects.append(BattleEffect.make("trigger_marker", 0, 3, "cupid_innocence", &"coatl.winds"))
	ctx.log_lines.append(Tr.t("  → [Ветра судьбы] %s: вперёд 1, метка невинности на 3 хода.") % ctx.attacker.unit_name)

# Асура: «Проклятие отчаяния» — +1 к числу зарядов curse_pending
func _asura_curse(ctx: AbilityContext) -> void:
	var _ac_cur = int(ctx.attacker.get_meta("asura_curse_pending", 0)) + 1
	ctx.attacker.set_meta("asura_curse_pending", _ac_cur)
	ctx.log_lines.append(Tr.t("  → [Проклятие отчаяния] %s: следующий «Удар хаоса» наложит DoT 0.4 на 5 ходов (зарядов: %d).") % [ctx.attacker.unit_name, _ac_cur])

# Асура: «Удар хаоса» — меняет базовую удачу цели на 0-10 на 1 ход; если есть curse → DoT 0.4 на 5 ходов
func _asura_chaos_strike(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _acs_new_crit = randf() * 0.10
	ctx.target.set_meta("asura_chaos_crit_override", _acs_new_crit)
	ctx.target.set_meta("asura_chaos_crit_turns", 1)
	var _ac_cur = int(ctx.attacker.get_meta("asura_curse_pending", 0))
	if _ac_cur > 0:
		var _ac_dot = int(ctx.attacker.damage * 0.4)
		if _ac_dot > 0:
			_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", _ac_dot, 5, "", &"asura.curse"))
			ctx.log_lines.append(Tr.t("  → [Удар хаоса/Проклятие] %s получает периодический урон (%d) на 5 ходов.") % [ctx.target.unit_name, _ac_dot])
		ctx.attacker.set_meta("asura_curse_pending", _ac_cur - 1)
	ctx.log_lines.append(Tr.t("  → [Удар хаоса] Удача %s установлена на %d%% на 1 ход.") % [ctx.target.unit_name, int(_acs_new_crit * 100)])

# Асура: «Чёрная полоса» — ставит meta для ИИ
func _asura_streak(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	ctx.attacker.set_meta("asura_streak_active", true)
	ctx.log_lines.append(Tr.t("  → [Чёрная полоса] Марка на %s.") % ctx.target.unit_name)

# Цветочная фея: «Неудержимое цветение» — всем врагам регенерация 5% и периодический урон
func _flower_unstoppable_bloom(ctx: AbilityContext) -> void:
	var _fb_foe_team = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	var _fb_pdmg = int(ctx.attacker.damage * 0.15)
	for _fb_f in _fb_foe_team:
		if _fb_f and _fb_f.current_hp > 0:
			_fb_f.active_effects.append(BattleEffect.make("regeneration", 5, 2, "flower_unstoppable_bloom", &"flower_fairy.unstoppable_bloom"))
			if _fb_pdmg > 0:
				_effects.add_debuff(_fb_f, BattleEffect.make("periodic_damage", _fb_pdmg, 2, "", &"flower_fairy.unstoppable_bloom"))
	ctx.log_lines.append(Tr.t("  → [Неудержимое цветение] Все противники: регенерация 5%% + периодический урон (%d) на 2 хода.") % _fb_pdmg)

# Фея шипов: «Колючий куст» — марка на союзника (отражение 30% урона феи)
func _thorn_bush(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append(BattleEffect.make("thorn_bush_mark", 1, 3, "thorn_bush_mark", &"thorn_fairy.thorn_bush").with_owner(ctx.attacker))
	ctx.log_lines.append(Tr.t("  → [Колючий куст] %s под защитой: атаковавший получит 30%% урона феи шипов (3 хода).") % ctx.target.unit_name)

# Альрауне: «Высасывание жизни» — лечение 30% от урона
func _alraune_life_drain(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp >= 0):
		return
	var _ld_heal = int(ctx.attacker.damage * ctx.ability.damage_modifier * 0.3)
	if _ld_heal > 0:
		var _ld_hp_b = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", _ld_heal)
		ctx.log_lines.append(Tr.t("  → [Высасывание жизни] %s восстанавливает %d HP (%d → %d).") % [ctx.attacker.unit_name, _ld_heal, _ld_hp_b, ctx.attacker.current_hp])

# Друид: «Стимулировать рост» — союзник +4 урона навсегда
func _druid_stimulate_growth(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp > 0):
		return
	_effects.apply_buff_to_unit(ctx.target, "damage", 4, -1, "druid_stimulate_growth", &"druid.stimulate_growth")
	ctx.log_lines.append(Tr.t("  → [Стимулировать рост] %s: +4 урона до конца боя.") % ctx.target.unit_name)

# Друид: «Гнев природы» — +1 к длительности всех дебаффов цели
func _druid_natures_wrath(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp > 0):
		return
	var _nw_cnt = 0
	for _nw_e in ctx.target.active_effects:
		var _nw_v = _nw_e.value
		var _nw_d = _nw_e.duration
		if _nw_v < 0 and _nw_d > 0 and _nw_e.stat != "stun":
			_nw_e.duration = _nw_d + 1
			_nw_cnt += 1
	ctx.log_lines.append(Tr.t("  → [Гнев природы] %s: длительность %d дебафф(ов) +1.") % [ctx.target.unit_name, _nw_cnt])

# Единорог: «Очищающий рог» — +15% урона за каждый дебафф (доп. чистый урон)
func _unicorn_cleansing_horn(ctx: AbilityContext) -> void:
	# Фаза after_damage: удар уже нанесён, дебаффы цели ещё не сняты.
	if not (ctx.final_damage > 0 and ctx.target and ctx.target.current_hp > 0):
		return
	var _ch_debuffs = ctx.target._count_active_debuffs()
	if _ch_debuffs > 0:
		var _ch_bonus = int(ctx.attacker.damage * 0.15 * _ch_debuffs)
		if _ch_bonus > 0:
			var _ch_hp_b = ctx.target.current_hp
			ctx.target.take_damage(_ch_bonus)
			ctx.log_lines.append(Tr.t("  → [Очищающий рог] +%d чистого урона за %d дебафф(ов). HP: %d → %d") % [_ch_bonus, _ch_debuffs, _ch_hp_b, ctx.target.current_hp])

# Единорог: «Кровь единорога» — потерять 10% HP, полностью вылечить союзника
func _unicorn_blood(ctx: AbilityContext) -> void:
	if not (ctx.target and ctx.target.current_hp > 0):
		return
	var _ub_cost = int(ctx.attacker.max_hp * 0.10)
	ctx.attacker.take_damage(_ub_cost)
	var _ub_hp_b = ctx.target.current_hp
	ctx.target.apply_stat_change("hp", ctx.target.max_hp)
	ctx.log_lines.append(Tr.t("  → [Кровь единорога] %s теряет %d HP, %s восстанавливает полное HP (%d → %d).") % [ctx.attacker.unit_name, _ub_cost, ctx.target.unit_name, _ub_hp_b, ctx.target.current_hp])

# Ракшас: «Злобный удар» — если у цели <10% удачи, урон становится чистым
func _dmg_rakshasa_vicious_strike(ctx: AbilityContext) -> void:
	if not (ctx.target.crit_chance < 0.10):
		return
	ctx.final_damage = ctx.raw_damage
	ctx.log_lines.append(Tr.t("  → [Злобный удар] Урон чистый (удача цели %d%% < 10%%).") % int(ctx.target.crit_chance * 100))
