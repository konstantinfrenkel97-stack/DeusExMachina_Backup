extends MarkerHandlerGroup
class_name GodMarkerHandlers

## Обработчики маркеров способностей — Боги игрока (Gods/*): Тор, Локи, Сет, Кощей, Аид, Моргана, Посейдон, Самди, Шива, Чернобог, Дану, Один, Сусаноо.
## Фазы и правила — в Battle/ability_marker_handlers.gd.

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _effects: BattleEffects:
	get: return _scene.effects
var _events: BattleEvents:
	get: return _scene.events
var _formation: BattleFormation:
	get: return _scene.formation
var _marks: BattleMarks:
	get: return _scene.marks
var _outcome: BattleOutcome:
	get: return _scene._outcome
var _passives: BattlePassives:
	get: return _scene._passives
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events

func register(phases: Dictionary) -> void:
	add(phases, &"before_targets", {
		"poseidon_storm": _poseidon_storm,
	})
	add(phases, &"damage_scaling", {
		"koschei_disobedience": _dmg_koschei_disobedience,
		"koschei_needle_tip": _dmg_koschei_needle_tip,
		"hades_ash_to_ash": _dmg_hades_ash_to_ash,
		"hades_to_tartarus": _dmg_hades_to_tartarus,
		"morgan_black_lightning": _dmg_morgan_black_lightning,
	})
	add(phases, &"damage_fate", {
		"shiva_trust_fate": _dmg_shiva_trust_fate,
	})
	add(phases, &"post_hit", {
		"thor_hammer_strike": _thor_hammer_strike,
		"susanoo_sword_dance": _susanoo_sword_dance,
		"set_tear_apart": _set_tear_apart,
		"set_sarcophagus": _set_sarcophagus,
		"set_usurp": _set_usurp,
		"loki_trickster_dance": _loki_trickster_dance,
		"koschei_hoard_gold": _koschei_hoard_gold,
		"koschei_go_back": _koschei_go_back,
		"hades_death_touch": _hades_death_touch,
		"hades_soul_catcher": _hades_soul_catcher,
		"morgan_sleep": _morgan_sleep,
		"morgan_secret_magic": _morgan_secret_magic,
		"morgan_dark_dominion": _morgan_dark_dominion,
		"poseidon_trident_strike": _poseidon_trident_strike,
		"samdi_drink_with_death": _samdi_drink_with_death,
		"samdi_party": _samdi_party,
		"samdi_voodoo": _samdi_voodoo,
		"shiva_fist_flurry": _shiva_fist_flurry,
		"shiva_trust_fate": _shiva_trust_fate,
		"shiva_avatar": _shiva_avatar,
		"chernobog_i_am_pain": _chernobog_i_am_pain,
		"chernobog_triumph_evil": _chernobog_triumph_evil,
		"duna_life_celebration": _duna_life_celebration,
		"duna_life_steal": _duna_life_steal,
		"odin_last_battle": _odin_last_battle,
		"odin_father_of_gods": _odin_father_of_gods,
		"odin_king_of_asgard": _odin_king_of_asgard,
		"duna_plant_poison": _duna_plant_poison,
	})


# Тор: «Удар молота» — если у цели больше 50 брони, ударить ещё раз
func _thor_hammer_strike(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0 and ctx.target.armor > 50):
		return
	var hammer_repeat = CombatCalculator.calculate_ability_damage(ctx.attacker, ctx.target, ctx.ability)
	if hammer_repeat.is_hit:
		ctx.target.take_damage(hammer_repeat.final_damage)
		ctx.total_damage_dealt += hammer_repeat.final_damage
		ctx.log_lines.append(Tr.f("  → [Удар молота] Броня цели выше 50 — повторный удар: %d урона. HP: %d → %d", [
			hammer_repeat.final_damage, hammer_repeat.hp_before, ctx.target.current_hp]))
		if ctx.target.current_hp <= 0:
			ctx.log_lines.append(Tr.f("  → %s повержен!", ctx.target.unit_name))
			_unit_events.on_unit_killed(ctx.target, ctx.log_lines)
			var team_hammer = _state.heroes_team if ctx.target.is_enemy == false else _state.enemies_team
			_formation.compact_team(team_hammer)
			_passives.apply_kappa_auras()
			if _outcome.check_battle_end():
				for line in ctx.log_lines:
					_events.add_log(line)
				ctx.abort = true
				return
	else:
		ctx.log_lines.append(Tr.t("  → [Удар молота] Броня цели выше 50 — повторный удар промахнулся."))

# Сусаноо: «Танец меча» — исцеление 12% HP за каждое убийство этой способностью
func _susanoo_sword_dance(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp <= 0):
		return
	var sd_heal := int(ctx.attacker.max_hp * 0.12)
	if sd_heal > 0:
		var hp_before_sd = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", sd_heal)
		ctx.log_lines.append(Tr.f("  → [Танец меча] %s исцеляется на %d HP за убийство. HP: %d → %d", [
			ctx.attacker.unit_name, sd_heal, hp_before_sd, ctx.attacker.current_hp]))

# Сет: «Разорвать» — повторить удар за каждый бафф на цели.
# Повторы идут за каждый бафф (и при промахах), но дебафф брони —
# только за ПОПАВШИЕ повторные удары (-5 брони на 3 хода за попадание).
func _set_tear_apart(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var buff_count = _state.count_buffs_on_unit(ctx.target)
	var tear_hits := 0
	for repeat_i in range(buff_count):
		if ctx.target.current_hp <= 0:
			break
		var rep_result = CombatCalculator.calculate_fixed_damage(ctx.attacker, ctx.target, 0.3)
		if rep_result.is_hit:
			tear_hits += 1
			ctx.target.take_damage(rep_result.final_damage)
			ctx.log_lines.append(Tr.f("  → [Разорвать] Повтор #%d: %s получает %d урона. HP: %d → %d", [
				repeat_i + 1, ctx.target.unit_name, rep_result.final_damage, rep_result.hp_before, ctx.target.current_hp]))
			if ctx.target.current_hp <= 0:
				ctx.log_lines.append(Tr.f("  → %s повержен!", ctx.target.unit_name))
				_unit_events.on_unit_killed(ctx.target, ctx.log_lines)
				var team_t = _state.heroes_team if ctx.target.is_enemy == false else _state.enemies_team
				_formation.compact_team(team_t)
				_passives.apply_kappa_auras()
				if _outcome.check_battle_end():
					for line in ctx.log_lines:
						_events.add_log(line)
					ctx.abort = true
					return
		else:
			ctx.log_lines.append(Tr.f("  → [Разорвать] Повтор #%d: промах по %s.", [repeat_i + 1, ctx.target.unit_name]))
	if tear_hits > 0:
		var _ta_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 3, true)
		_effects.add_debuff(ctx.target, BattleEffect.make("armor", -5 * tear_hits, _ta_duration, "set_tear_apart_armor", &"set.tear_apart"))
		ctx.log_lines.append(Tr.f("  → [Разорвать] %s теряет %d брони на %d хода (%d попаданий из %d).", [ctx.target.unit_name, 5 * tear_hits, _ta_duration, tear_hits, buff_count]))

# Сет: «В саркофаг» — оглушить союзника + неуязвимость до следующего хода Сета
func _set_sarcophagus(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var _sc_stun_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 1, true)
	var _sc_invul_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 1, false)
	# Защита союзника, а не вражеский контроль: сопротивление оглушению не действует.
	ctx.target.apply_stun(_sc_stun_duration, &"set.in_sarcophagus", "sarcophagus_stun", true)
	ctx.target.active_effects.append(BattleEffect.make("invulnerable", 1, _sc_invul_duration, "sarcophagus_invul", &"set.in_sarcophagus"))
	ctx.log_lines.append(Tr.f("  → [В саркофаг] %s оглушён и неуязвим до следующего хода Сета.", ctx.target.unit_name))

# Сет: «Узурпировать» — заменить свою ульту на ульту выбранного союзника.
func _set_usurp(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	if ctx.target.ultimate_ability and ctx.target != ctx.attacker:
		var copied_ult: AbilityResource = ctx.target.ultimate_ability
		ctx.attacker.ultimate_ability = copied_ult
		ctx.attacker.has_usurped_ultimate = true
		ctx.log_lines.append(Tr.f("  → [Узурпировать] %s забирает ульту «%s» у %s.", [
			ctx.attacker.unit_name, copied_ult.name, ctx.target.unit_name]))
	elif ctx.target == ctx.attacker:
		ctx.log_lines.append(Tr.t("  → [Узурпировать] Нельзя узурпировать собственную ульту."))
	else:
		ctx.log_lines.append(Tr.f("  → [Узурпировать] У %s нет ульты.", ctx.target.unit_name))

# Локи: «Танец бога обмана» — +30 уклонения (2 хода), вперёд 1,
# каждый враг -10 удачи (2 хода), за каждого врага +10 удачи (2 хода).
func _loki_trickster_dance(ctx: AbilityContext) -> void:
	# +30 уклонения на 1 ход (+1, если у команды есть пассивка Одина)
	var _ltd_duration = _ab.compute_effect_duration(ctx.attacker, ctx.attacker, 1, false)
	ctx.attacker.apply_stat_change("evasion", 30)
	ctx.attacker.active_effects.append(BattleEffect.make("evasion", 30, _ltd_duration, "loki_trickster_evasion", &"loki.trickster_dance"))
	# Двинуть себя вперёд на 1
	if not ctx.attacker.is_large:
		var _td_old = ctx.attacker.position_index
		_formation.apply_shift_effect(ctx.attacker, -1, _state.is_player_hero(ctx.attacker))
		ctx.log_lines.append(Tr.f("  → [Танец бога обмана] %s: вперёд 1 (линия %d → %d).", [ctx.attacker.unit_name, _td_old + 1, ctx.attacker.position_index + 1]))
	# Каждый враг -10 удачи; за каждого врага +10 удачи на 2 хода
	var trick_enemies = _formation.get_living_team_members(_state.enemies_team if _state.is_player_hero(ctx.attacker) else _state.heroes_team)
	var trick_count := 0
	var _ltd_debuff_duration = 2
	for trick_target in trick_enemies:
		_ltd_debuff_duration = _ab.compute_effect_duration(ctx.attacker, trick_target, 2, true)
		_effects.add_debuff(trick_target, BattleEffect.make("crit", -10, _ltd_debuff_duration, "loki_trickster_debuff", &"loki.trickster_dance"))
		trick_count += 1
	if trick_count > 0:
		var _ltd_buff_duration = _ab.compute_effect_duration(ctx.attacker, ctx.attacker, 2, false)
		ctx.attacker.apply_stat_change("crit", 10 * trick_count)
		ctx.attacker.active_effects.append(BattleEffect.make("crit", 10 * trick_count, _ltd_buff_duration, "loki_trickster_buff", &"loki.trickster_dance"))
	ctx.log_lines.append(Tr.f("  → [Танец бога обмана] %s: +30 уклонения (2 хода), %d {враг|врага|врагов} теряют по 10 удачи, +%d удачи (2 хода).", [ctx.attacker.unit_name, trick_count, 10 * trick_count]))

# Кощей: «Чахнуть над златом» — восстановить 15 фантазии, снять дебаффы
func _koschei_hoard_gold(ctx: AbilityContext) -> void:
	_state.current_fantasy = mini(_state.max_fantasy, _state.current_fantasy + 15)
	_effects.dispel_effects(ctx.attacker, "debuff")
	_events.fantasy_changed.emit()
	ctx.log_lines.append(Tr.f("  → [Чахнуть над златом] %s восстанавливает 15 фантазии (итого: %d) и снимает дебаффы.", [
		ctx.attacker.unit_name, _state.current_fantasy]))

# Кощей: «Назад!» — восстановить 1 заряд жизни + 20 брони
func _koschei_go_back(ctx: AbilityContext) -> void:
	if ctx.attacker.life_charges < ctx.attacker.get_max_life_charges():
		ctx.attacker.life_charges += 1
		ctx.log_lines.append(Tr.f("  → [Назад!] %s восстанавливает 1 заряд жизни (осталось: %d).", [
			ctx.attacker.unit_name, ctx.attacker.life_charges]))
	else:
		ctx.log_lines.append(Tr.f("  → [Назад!] %s уже имеет максимум зарядов жизни.", ctx.attacker.unit_name))
	var _gb_duration = _ab.compute_effect_duration(ctx.attacker, ctx.attacker, 1, false)
	ctx.attacker.apply_stat_change("armor", 20)
	ctx.attacker.active_effects.append(BattleEffect.make("armor", 20, _gb_duration, "koschei_go_back_armor", &"koschei.go_back"))
	ctx.log_lines.append(Tr.f("  → [Назад!] %s получает +20 брони на %d {ход|хода|ходов}.", [ctx.attacker.unit_name, _gb_duration]))

# Аид: «Касание смерти» — продлить все дебаффы на цели на 1 ход
func _hades_death_touch(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	for eff in ctx.target.active_effects:
		if eff.duration > 0:
			var eff_stat = eff.stat
			if eff_stat != "stun" and eff_stat != "invulnerable" and eff_stat != "regeneration":
				if eff.value < 0:
					eff.duration = eff.duration + 1
	ctx.log_lines.append(Tr.f("  → [Касание смерти] Дебаффы на %s продлены на 1 ход.", ctx.target.unit_name))

# Аид: «Ловец душ» — потратить 15 фантазии, исцелить союзника на 15% HP
func _hades_soul_catcher(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	if _state.current_fantasy >= 15:
		_state.current_fantasy -= 15
		var sc_heal := int(ctx.target.max_hp * 0.15)
		if sc_heal > 0:
			var hp_before_sc = ctx.target.current_hp
			ctx.target.apply_stat_change("hp", sc_heal)
			ctx.log_lines.append(Tr.f("  → [Ловец душ] %s исцеляет %s на %d HP (%d → %d). Потрачено 15 фантазии.", [
				ctx.attacker.unit_name, ctx.target.unit_name, sc_heal, hp_before_sc, ctx.target.current_hp]))
		_events.fantasy_changed.emit()
	else:
		ctx.log_lines.append(Tr.f("  → [Ловец душ] Недостаточно фантазии (%d/15).", _state.current_fantasy))

# Моргана: «Усыпление» — если 3+ дебаффа на цели, оглушить
func _morgan_sleep(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var sleep_debuffs = _state.count_debuffs_on_unit(ctx.target)
	if sleep_debuffs >= 3 and ctx.target.current_hp > 0:
		var _sl_stun_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 1, true)
		if ctx.target.apply_stun(_sl_stun_duration, &"morgan.sleep"):
			ctx.log_lines.append(Tr.f("  → [Усыпление] %s: %d дебаффов → оглушение на %d {ход|хода|ходов}!", [ctx.target.unit_name, sleep_debuffs, _sl_stun_duration]))
		else:
			ctx.log_lines.append(Tr.t("  → [Усыпление] ") + ctx.target.stun_resisted_text())
	else:
		ctx.log_lines.append(Tr.f("  → [Усыпление] %s: %d дебаффов (нужно 3 для оглушения).", [ctx.target.unit_name, sleep_debuffs]))

# Моргана: «Тайная магия» — разрешить дополнительное заклинание в этом раунде
func _morgan_secret_magic(ctx: AbilityContext) -> void:
	_state.max_spells_per_round += 1
	ctx.log_lines.append(Tr.f("  → [Тайная магия] %s может использовать ещё одно заклинание в этом раунде.", ctx.attacker.unit_name))

# Моргана: «Власть тьмы» — за каждый дебафф на цели: 3% периодического урона на 5 ходов
func _morgan_dark_dominion(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var dd_debuffs = _state.count_debuffs_on_unit(ctx.target)
	if dd_debuffs > 0:
		var dd_dmg := int(ctx.target.max_hp * 0.03 * dd_debuffs)
		var dd_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 5, true)
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", dd_dmg, dd_duration, "", &"morgan.dark_dominion"))
		ctx.log_lines.append(Tr.f("  → [Власть тьмы] %s получает %d периодического урона на %d ходов (%d дебаффов).", [
			ctx.target.unit_name, dd_dmg, dd_duration, dd_debuffs]))

# ═══ Посейдон: «Удар трезубцем» — +5% урона за каждый бафф на себе ═══
func _poseidon_trident_strike(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var buff_count = _state.count_buffs_on_unit(ctx.attacker)
	var bonus_dmg := int(ctx.attacker.damage * 0.05 * buff_count)
	if bonus_dmg > 0 and ctx.target.current_hp > 0:
		ctx.target.take_damage(bonus_dmg)
		ctx.log_lines.append(Tr.f("  → [Удар трезубцем] +%d доп. урона за %d баффов. HP %s: %d.", [bonus_dmg, buff_count, ctx.target.unit_name, ctx.target.current_hp]))

# ═══ Самди: «Выпей со смертью» — периодический урон себе и цели ═══
func _samdi_drink_with_death(ctx: AbilityContext) -> void:
	var dot_self := int(ctx.attacker.damage * 0.5)
	var dot_tgt := int(ctx.attacker.damage * 0.5)
	if dot_self > 0:
		var _dwd_self_duration = _ab.compute_effect_duration(ctx.attacker, ctx.attacker, 2, true)
		ctx.attacker.active_effects.append(BattleEffect.make("periodic_damage", dot_self, _dwd_self_duration, "", &"samdi.samdi_ab1"))
	if ctx.attack_landed and dot_tgt > 0 and ctx.target.current_hp > 0:
		var _dwd_tgt_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 2, true)
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", dot_tgt, _dwd_tgt_duration, "", &"samdi.samdi_ab1"))
	ctx.log_lines.append(Tr.f("  → [Выпей со смертью] %s и %s получают периодический урон (%d) на 2 хода.", [ctx.attacker.unit_name, ctx.target.unit_name, dot_self]))

# ═══ Самди: «Веселье никогда не заканчивается» — все юниты +20 удачи +20 уклонения -30 точности -15 брони ═══
func _samdi_party(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	for u in _state.heroes_team + _state.enemies_team:
		if u != null and u.current_hp > 0:
			var _sp_buff_duration = _ab.compute_effect_duration(ctx.attacker, u, 2, false)
			var _sp_debuff_duration = _ab.compute_effect_duration(ctx.attacker, u, 2, true)
			u.apply_stat_change("crit", 20); u.active_effects.append(BattleEffect.make("crit", 20, _sp_buff_duration, "samdi_party", &"samdi.samdi_ab4"))
			u.apply_stat_change("evasion", 20); u.active_effects.append(BattleEffect.make("evasion", 20, _sp_buff_duration, "samdi_party", &"samdi.samdi_ab4"))
			u.apply_stat_change("accuracy", -30); u.active_effects.append(BattleEffect.make("accuracy", -30, _sp_debuff_duration, "samdi_party", &"samdi.samdi_ab4"))
			u.apply_stat_change("armor", -15); u.active_effects.append(BattleEffect.make("armor", -15, _sp_debuff_duration, "samdi_party", &"samdi.samdi_ab4"))
	ctx.log_lines.append(Tr.t("  → [Веселье] Все юниты: +20 удачи, +20 уклонения, -30 точности, -15 брони на 2 хода."))

# ═══ Самди: «Кукла вуду» — метка НА ЮНИТЕ (не позиционная марка): связывает цель с юнитом позади ═══
func _samdi_voodoo(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_marks.apply_voodoo_mark(ctx.attacker, ctx.target, 2)
	ctx.log_lines.append(Tr.f("  → [Кукла вуду] Метка на %s: 50%% урона и дебаффы уходят юниту позади (2 хода).", ctx.target.unit_name))

# ═══ Шива: «Шквал кулаков» — 3 случайным противникам ═══
func _shiva_fist_flurry(ctx: AbilityContext) -> void:
	var enemies = _formation.get_living_team_members(_state.enemies_team if _state.is_player_hero(ctx.attacker) else _state.heroes_team)
	# 3 РАЗНЫХ случайных противника (если их достаточно) — без повторов, пока пул не исчерпан.
	var _ff_pool = enemies.duplicate()
	_ff_pool.shuffle()
	for _i in range(3):
		if enemies.is_empty() or _outcome.check_battle_end():
			break
		if _ff_pool.is_empty():
			_ff_pool = enemies.duplicate()
			_ff_pool.shuffle()
		var t = _ff_pool.pop_back()
		if t == null or t.current_hp <= 0:
			continue
		var d = CombatCalculator.calculate_fixed_damage(ctx.attacker, t, 0.6)
		if d.is_hit:
			_unit_events.deal_damage(t, d.final_damage, d.is_crit)
			ctx.log_lines.append(Tr.f("  → [Шквал кулаков] %s получает %d урона%s.", [t.unit_name, d.final_damage, Tr.t(" (крит!)") if d.is_crit else ""]))
		if t.current_hp <= 0:
			ctx.log_lines.append(Tr.f("  → %s повержен!", t.unit_name))
			_unit_events.on_unit_killed(t, ctx.log_lines)
			var _ff_team = _state.heroes_team if not t.is_enemy else _state.enemies_team
			_formation.compact_team(_ff_team)
			enemies.erase(t)
	_scene.notify_units_changed()

# ═══ Шива: «Доверься судьбе» — лечение = (30 - fate)% (fate запомнен при резке урона) ═══
func _shiva_trust_fate(ctx: AbilityContext) -> void:
	var _tf_pct := ctx.attacker.mech.shiva_trust_fate_pct
	ctx.attacker.mech.shiva_trust_fate_pct = 0
	var heal_amt := int(ctx.attacker.max_hp * (30 - _tf_pct) / 100.0)
	if heal_amt > 0:
		ctx.attacker.apply_stat_change("hp", heal_amt)
		ctx.log_lines.append(Tr.f("  → [Доверься судьбе] %s восстанавливает %d HP (%d%%).", [ctx.attacker.unit_name, heal_amt, 30 - _tf_pct]))

# ═══ Шива: «Аватара» — вперёд 2 + 2 случайных из 6 вариантов на 3 хода ═══
func _shiva_avatar(ctx: AbilityContext) -> void:
	_formation.apply_shift_effect(ctx.attacker, -2, _state.is_player_hero(ctx.attacker))
	# 6 вариантов: stat-баффы и «лечение 10% HP» как полноценный вариант
	var _av_choices = [
		{"type": "stat", "stat": "damage", "value": 10},
		{"type": "stat", "stat": "crit", "value": 10},
		{"type": "stat", "stat": "evasion", "value": 10},
		{"type": "stat", "stat": "accuracy", "value": 10},
		{"type": "stat", "stat": "armor", "value": 10},
		{"type": "heal", "value": 10}
	]
	_av_choices.shuffle()
	for j in range(mini(2, _av_choices.size())):
		var c = _av_choices[j]
		if c["type"] == "stat":
			var _av_duration = _ab.compute_effect_duration(ctx.attacker, ctx.attacker, 3, false)
			ctx.attacker.apply_stat_change(c["stat"], c["value"])
			ctx.attacker.active_effects.append(BattleEffect.make(c["stat"], c["value"], _av_duration, "shiva_avatar", &"shiva.shiva_ab3"))
		else:
			var _av_heal := int(ctx.attacker.max_hp * c["value"] / 100.0)
			if _av_heal > 0:
				ctx.attacker.apply_stat_change("hp", _av_heal)
				ctx.log_lines.append(Tr.f("  → [Аватара] Восстановление %d%% HP (%d).", [c["value"], _av_heal]))
	ctx.log_lines.append(Tr.f("  → [Аватара] %s: вперёд 2, 2 случайных эффекта на 3 хода.", ctx.attacker.unit_name))
	_marks.check_on_move(ctx.attacker)
	_scene.notify_units_changed()

# ═══ Чернобог: «Я и есть боль» — -7% HP себе, +1 цель, 0.2 DoT 3 хода ═══
func _chernobog_i_am_pain(ctx: AbilityContext) -> void:
	var self_dmg := int(ctx.attacker.max_hp * 0.07)
	ctx.attacker.take_damage(self_dmg)
	var dot := int(ctx.attacker.damage * 0.2)
	var _iap_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 3, true)
	if ctx.attack_landed and dot > 0 and ctx.target.current_hp > 0:
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", dot, _iap_duration, "", &"chernobog.chernobog_ab3"))
	# Доп. цель — ровно 1 (не вся команда).
	var extra_candidates := []
	for et_c in _formation.get_all_targets(ctx.ability, ctx.attacker):
		if et_c != null and et_c != ctx.target and et_c.current_hp > 0:
			extra_candidates.append(et_c)
	if ctx.attack_landed and extra_candidates.size() > 0:
		var et = extra_candidates[randi() % extra_candidates.size()]
		_effects.add_debuff(et, BattleEffect.make("periodic_damage", dot, _iap_duration, "", &"chernobog.chernobog_ab3"))
		ctx.log_lines.append(Tr.f("  → [Я и есть боль] %s тоже получает периодический урон (%d) на %d хода.", [et.unit_name, dot, _iap_duration]))
	ctx.log_lines.append(Tr.f("  → [Я и есть боль] %s теряет %d HP (7%%). %s получает DoT (%d) на %d хода.", [ctx.attacker.unit_name, self_dmg, ctx.target.unit_name, dot, _iap_duration]))

# ═══ Чернобог: «Торжество зла» — стирает величие других богов и бьёт врагов от стёртого величия ═══
func _chernobog_triumph_evil(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var total_lost: int = 0
	var allied_team: Array = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	var opposing_team: Array = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for u in allied_team:
		if u != null and u != ctx.attacker and u.current_majesty > 0:
			var lost: int = u.current_majesty
			u.current_majesty = 0
			total_lost += lost
	var triumph_damage: int = int(ctx.attacker.damage * float(total_lost) / 100.0)
	ctx.log_lines.append(Tr.f("  → [Торжество зла] Другие боги потеряли %d величия. Урон по противникам: %d.", [total_lost, triumph_damage]))
	if triumph_damage > 0:
		for enemy in opposing_team:
			if enemy != null and enemy.current_hp > 0:
				var hp_before_triumph: int = enemy.current_hp
				enemy.take_damage(triumph_damage)
				var dealt_triumph: int = maxi(0, hp_before_triumph - enemy.current_hp)
				ctx.total_damage_dealt += dealt_triumph
				ctx.log_lines.append(Tr.f("  → [Торжество зла] %s получает %d урона. HP: %d → %d", [enemy.unit_name, dealt_triumph, hp_before_triumph, enemy.current_hp]))
				if enemy.current_hp <= 0:
					ctx.log_lines.append(Tr.f("  → %s повержен!", enemy.unit_name))
					enemy.killed_by = ctx.attacker
					_unit_events.on_unit_killed(enemy, ctx.log_lines)
		var compact_team: Array = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
		_formation.compact_team(compact_team)
		_passives.apply_kappa_auras()
		if _outcome.check_battle_end():
			for line in ctx.log_lines:
				_events.add_log(line)
			ctx.abort = true
			return

# ═══ Дану: «Торжество жизни» — полное лечение цели + баффы ═══
func _duna_life_celebration(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if ctx.attacker.special_effect_type == Mechanics.DUNA_HEAL_DAMAGE:
		_state.duna_turn_heal += maxi(0, ctx.target.max_hp - ctx.target.current_hp)
	ctx.target.current_hp = ctx.target.max_hp
	ctx.target.apply_stat_change("damage", 10)
	ctx.target.active_effects.append(BattleEffect.make("damage", 10, -1, "duna_life", &"danu.duna_ab5"))
	ctx.target.apply_stat_change("crit", 10)
	ctx.target.active_effects.append(BattleEffect.make("crit", 10, -1, "duna_life", &"danu.duna_ab5"))
	ctx.target.apply_stat_change("armor", 10)
	ctx.target.active_effects.append(BattleEffect.make("armor", 10, -1, "duna_life", &"danu.duna_ab5"))
	ctx.log_lines.append(Tr.f("  → [Торжество жизни] %s: полное HP, +10 урона/удачи/брони навсегда.", ctx.target.unit_name))
	_scene.notify_units_changed()

# ═══ Дану: «Поглощение жизни» — союзник с наименьшим здоровьем (включая саму Дану)
# восстанавливает 50% от нанесённого урона ═══
func _duna_life_steal(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	var heal := int(ctx.total_damage_dealt * 0.5)
	var _ls_ally: Combatant = null
	for _ls_u in (_state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team):
		if _ls_u != null and _ls_u.current_hp > 0 and (_ls_ally == null or _ls_u.current_hp < _ls_ally.current_hp):
			_ls_ally = _ls_u
	if heal > 0 and _ls_ally != null:
		var _ls_before = _ls_ally.current_hp
		_ls_ally.apply_stat_change("hp", heal)
		if ctx.attacker.special_effect_type == Mechanics.DUNA_HEAL_DAMAGE:
			_state.duna_turn_heal += maxi(0, _ls_ally.current_hp - _ls_before)
		ctx.log_lines.append(Tr.f("  → [Поглощение жизни] %s восстанавливает %d HP (50%% от урона).", [_ls_ally.unit_name, heal]))
		_scene.notify_units_changed()

# ═══ Один: «Последняя битва» — снять все баффы с союзников и противников; за каждый бафф +7 урона до конца боя ═══
func _odin_last_battle(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	for u in _state.heroes_team + _state.enemies_team:
		if u != null and u.current_hp > 0:
			var buff_count := 0
			for eff in u.active_effects:
				var eff_stat = eff.stat
				var eff_val = eff.value
				if eff_val > 0 and eff_stat != "stun" and eff_stat != "periodic_damage":
					buff_count += 1
			_effects.dispel_effects(u, "buff")
			if buff_count > 0 and u.is_enemy == false:
				u.damage_modifier_flat += buff_count * 7
				u.active_effects.append(BattleEffect.make("damage", buff_count * 7, -1, "odin_last_battle", &"odin.last_battle"))
				ctx.log_lines.append(Tr.f("  → [Последняя битва] %s: снято %d баффов, +%d урона.", [u.unit_name, buff_count, buff_count * 7]))
	ctx.log_lines.append(Tr.t("  → [Последняя битва] Все баффы сняты со всех юнитов."))
	_scene.notify_units_changed()

# ═══ Один: «Отец богов» — текущий союзник +1 инициативы и +10 брони на 2 хода (цикл по All_Allies) ═══
func _odin_father_of_gods(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _fog_duration = _ab.compute_effect_duration(ctx.attacker, ctx.target, 2, false)
	_effects.apply_buff_to_unit(ctx.target, "initiative", 1, _fog_duration, "odin_father_of_gods", &"odin.father_of_gods", ctx.log_lines)
	_effects.apply_buff_to_unit(ctx.target, "armor", 10, _fog_duration, "odin_father_of_gods", &"odin.father_of_gods", ctx.log_lines)
	if ctx.target == ctx.targets[0]:
		ctx.log_lines.append(Tr.f("  → [Отец богов] Все союзники получают +1 инициативы и +10 брони на %d {ход|хода|ходов}.", _fog_duration))

# ═══ Один: «Король Асгарда» — продлить свои баффы урона на 1 ход (бонус +5 урона — через self_buff_damage) ═══
func _odin_king_of_asgard(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _koa_ext := 0
	for _koa_e in ctx.attacker.active_effects:
		# Исключаем бафф +5 урона, только что наложенный этим же применением способности —
		# иначе он продлевает сам себя (1 ход → 2 хода) вместо продления УЖЕ существовавших баффов.
		if _koa_e.effect_id == "self_buff_damage":
			continue
		if _koa_e.stat == Stats.DAMAGE and _koa_e.value > 0 and _koa_e.duration > 0:
			_koa_e.duration = _koa_e.duration + 1
			_koa_ext += 1
	if _koa_ext > 0:
		ctx.log_lines.append(Tr.f("  → [Король Асгарда] %s: продлено %d {бафф|баффа|баффов} урона на 1 ход.", [ctx.attacker.unit_name, _koa_ext]))

# ═══ Дану: «Растительный яд» — союзник наносит доп. DoT 20% на 4 хода (3 хода эффект) ═══
func _duna_plant_poison(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.mech.plant_poison_source_damage = ctx.attacker.damage
	ctx.target.active_effects.append(BattleEffect.make("trigger_marker", 0, 3, "plant_poison_buff", &"danu.duna_ab3"))
	ctx.log_lines.append(Tr.f("  → [Растительный яд] %s теперь накладывает периодический урон при атаке (3 хода).", ctx.target.unit_name))

# ═══ Кощей: «Непослушание» — урон = base * (1 + своя броня%) ═══
func _dmg_koschei_disobedience(ctx: AbilityContext) -> void:
	var armor_bonus := int(ctx.attacker.damage * float(ctx.attacker.armor) / 100.0)
	if armor_bonus > 0:
		ctx.final_damage += armor_bonus
		ctx.log_lines.append(Tr.f("  → [Непослушание] +%d урона за %d%% собственной брони Кощея.", [armor_bonus, ctx.attacker.armor]))

# ═══ Кощей: «Кончик иглы» — +0.6 множитель за каждый потерянный заряд жизни ═══
func _dmg_koschei_needle_tip(ctx: AbilityContext) -> void:
	var missing_charges = ctx.attacker.get_max_life_charges() - ctx.attacker.life_charges
	if missing_charges > 0:
		var needle_bonus := int(ctx.attacker.damage * 0.6 * missing_charges)
		ctx.final_damage += needle_bonus
		ctx.log_lines.append(Tr.f("  → [Кончик иглы] +%d урона за %d потерянных зарядов.", [needle_bonus, missing_charges]))

# ═══ Аид: «Прах к праху» — +10% урона за каждый дебафф на цели ═══
func _dmg_hades_ash_to_ash(ctx: AbilityContext) -> void:
	var debuff_cnt = _state.count_debuffs_on_unit(ctx.target)
	if debuff_cnt > 0:
		var ash_bonus := int(ctx.raw_damage * 0.10 * debuff_cnt)
		ctx.final_damage += ash_bonus
		ctx.log_lines.append(Tr.f("  → [Прах к праху] +%d бонусного урона за %d {дебафф|дебаффа|дебаффов}.", [ash_bonus, debuff_cnt]))

# ═══ Аид: «В Тартар» — урон = недостающее_HP * 0.8 (заменяет обычный урон) ═══
func _dmg_hades_to_tartarus(ctx: AbilityContext) -> void:
	var missing_hp = ctx.target.max_hp - ctx.target.current_hp
	ctx.final_damage = int(missing_hp * 0.8)
	ctx.log_lines.append(Tr.f("  → [В Тартар] Урон = %d (80%% от недостающего HP %d/%d).", [ctx.final_damage, missing_hp, ctx.target.max_hp]))

# ═══ Моргана: «Чёрная молния» — чистый урон, если заклинание использовано в этом ходе ═══
func _dmg_morgan_black_lightning(ctx: AbilityContext) -> void:
	if not (_state.spells_used_this_round > 0):
		return
	ctx.final_damage = ctx.raw_damage
	ctx.log_lines.append(Tr.t("  → [Чёрная молния] Заклинание использовано — чистый урон!"))

# ═══ Шива: «Доверься судьбе» — урон режется на случайный 0-30% ═══
func _dmg_shiva_trust_fate(ctx: AbilityContext) -> void:
	var _sf_fate := randi_range(0, 30)
	ctx.final_damage = int(ctx.final_damage * (1.0 - _sf_fate / 100.0))
	ctx.attacker.mech.shiva_trust_fate_pct = _sf_fate
	ctx.log_lines.append(Tr.f("  → [Доверься судьбе] Урон уменьшен на %d%%.", _sf_fate))

# ═══ Посейдон: «ШТОРМ» — реверс позиций противников, независимо от попадания/промаха ═══
func _poseidon_storm(ctx: AbilityContext) -> void:
	var storm_lines = _formation.swap_enemy_positions(ctx.attacker)
	for sl in storm_lines:
		ctx.log_lines.append(sl)
