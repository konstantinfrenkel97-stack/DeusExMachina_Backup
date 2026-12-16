extends MarkerHandlerGroup
class_name DungeonMarkerHandlers

## Обработчики маркеров способностей — Враги Подземелья (Enemies/Dungeon, Nemesis/Dungeon): Ад, Туннели, Хельхейм.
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
		"succubus_whip": _dmg_succubus_whip,
		"devil_punishment": _dmg_devil_punishment,
	})
	add(phases, &"post_hit", {
		"hellhound_no_fear": _hellhound_no_fear,
		"soul_one_path": _soul_one_path,
		"soul_hear_cry": _soul_hear_cry,
		"tormentor_trident": _tormentor_trident,
		"tormentor_chains": _tormentor_chains,
		"tormentor_symphony": _tormentor_symphony,
		"succubus_kiss": _succubus_kiss,
		"succubus_choose_you": _succubus_choose_you,
		"nightmare_hell_assault": _nightmare_hell_assault,
		"nightmare_dreams": _nightmare_dreams,
		"devil_guillotine": _devil_guillotine,
	})
	add(phases, &"post_majesty", {
		"dwarf_smith_upgrade": _dwarf_smith_upgrade,
		"golem_forward": _golem_forward,
		"shaman_stone_wall": _shaman_stone_wall,
	})
	add(phases, &"post_stars", {
		"cerberus_three_headed": _cerberus_three_headed,
		"baldr_arrow_in_my_body": _baldr_arrow_in_my_body,
	})


# ════ АД: ability_marker обработчики юнитов локации Hell ════
# Адская гончая: «Не бояться смерти» — -20 броня +20 урон на 3 хода
func _hellhound_no_fear(ctx: AbilityContext) -> void:
	ctx.attacker.apply_stat_change("armor", -20)
	ctx.attacker.apply_stat_change("damage", 20)
	ctx.attacker.active_effects.append(BattleEffect.make("damage", 20, 3, "hellhound_no_fear", &"hellhound.no_fear"))
	ctx.attacker.active_effects.append(BattleEffect.make("armor", -20, 3, "hellhound_no_fear", &"hellhound.no_fear"))
	ctx.log_lines.append(Tr.t("  → [Не бояться смерти] %s: -20 брони, +20 урона на 3 хода.") % ctx.attacker.unit_name)

# Страдающая душа: «Лишь один путь» — вперёд 1 + лечение 15%
func _soul_one_path(ctx: AbilityContext) -> void:
	var _sop_heal = int(ctx.attacker.max_hp * 0.15)
	if _sop_heal > 0:
		ctx.attacker.apply_stat_change("hp", _sop_heal)
		ctx.log_lines.append(Tr.t("  → [Лишь один путь] %s восстанавливает %d HP (15%%).") % [ctx.attacker.unit_name, _sop_heal])

# Страдающая душа: «Услышь мой крик» — все враги +1 уровень забыванья
func _soul_hear_cry(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _shc_foes = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _shc_f in _shc_foes:
		if _shc_f != null and _shc_f.current_hp > 0:
			_shc_f.add_forget(1.0, &"tormented_soul.hear_cry")
	ctx.log_lines.append(Tr.t("  → [Услышь мой крик] Все враги получают 1 уровень забвения."))

# Мучитель: «Зазубренный трезубец» — -10 броня 2 хода, DoT 0.3 2 хода, цель вперёд 1
func _tormentor_trident(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_effects.add_debuff(ctx.target, BattleEffect.make("armor", -10, 2, "tormentor_trident", &"tormentor.trident"))
	var _trt_dot = int(ctx.attacker.damage * 0.3)
	if _trt_dot > 0:
		_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", _trt_dot, 2, "", &"tormentor.trident"))
		_effects.apply_tormentor_regen(ctx.attacker, _trt_dot, 2)
	if not ctx.target.is_large:
		_formation.apply_shift_effect(ctx.target, -1, not ctx.target.is_enemy)
	ctx.log_lines.append(Tr.t("  → [Зазубренный трезубец] %s: -10 брони (2), DoT (%d) (2), вперёд 1.") % [ctx.target.unit_name, _trt_dot])

# Мучитель: «Лязг цепей» — DoT 0.1 4 хода, обе цели вперёд 1
func _tormentor_chains(ctx: AbilityContext) -> void:
	var _ch_dot = int(ctx.attacker.damage * 0.1)
	if _ch_dot > 0:
		if ctx.attack_landed and ctx.target.current_hp > 0:
			_effects.add_debuff(ctx.target, BattleEffect.make("periodic_damage", _ch_dot, 4, "", &"tormentor.chains"))
			_effects.apply_tormentor_regen(ctx.attacker, _ch_dot, 4)
		# Подтягивание — эффект атаки: только цель этой итерации и только при попадании
		# (раньше двигались все цели способности на каждой итерации, в т.ч. при промахе).
		if ctx.attack_landed and ctx.target.current_hp > 0 and not ctx.target.is_large:
			_formation.apply_shift_effect(ctx.target, -1, not ctx.target.is_enemy)
	ctx.log_lines.append(Tr.t("  → [Лязг цепей] DoT (%d) на 4 хода, цели вперёд 1.") % _ch_dot)

# Мучитель: «Симфония боли» — союзники +3 атаки и +3 удачи за каждый дебафф на врагах
func _tormentor_symphony(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _sym_foes = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	var _sym_debuffs = 0
	for _sym_f in _sym_foes:
		if _sym_f == null or _sym_f.current_hp <= 0:
			continue
		for _sym_e in _sym_f.active_effects:
			if _sym_e.stat == "periodic_damage" or _sym_e.value < 0:
				_sym_debuffs += 1
	var _sym_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _sym_ally in _sym_team:
		if _sym_ally and _sym_ally.current_hp > 0:
			var _sym_dmg = 3 * _sym_debuffs
			var _sym_crt = 3 * _sym_debuffs
			if _sym_dmg > 0:
				_sym_ally.apply_stat_change("damage", _sym_dmg)
				_sym_ally.active_effects.append(BattleEffect.make("damage", _sym_dmg, 1, "tormentor_symphony", &"tormentor.symphony"))
			if _sym_crt > 0:
				_sym_ally.apply_stat_change("crit", _sym_crt)
				_sym_ally.active_effects.append(BattleEffect.make("crit", _sym_crt, 1, "tormentor_symphony", &"tormentor.symphony"))
	ctx.log_lines.append(Tr.t("  → [Симфония боли] %d дебаффов → союзники +%d урона, +%d удачи (1 ход).") % [_sym_debuffs, 3*_sym_debuffs, 3*_sym_debuffs])

# Суккуб: «Пылающий поцелуй» — -15 уклонения и -15 атаки на 4 хода
func _succubus_kiss(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_effects.add_debuff(ctx.target, BattleEffect.make("evasion", -15, 4, "succubus_kiss", &"succubus.kiss"))
	_effects.add_debuff(ctx.target, BattleEffect.make("damage", -15, 4, "succubus_kiss", &"succubus.kiss"))
	ctx.log_lines.append(Tr.t("  → [Пылающий поцелуй] %s: -15 уклонения, -15 атаки на 4 хода.") % ctx.target.unit_name)

# Суккуб: «Я выбираю тебя» — метка провокации на 3 хода
func _succubus_choose_you(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append(BattleEffect.make("provocation_mark", 1, 3, "provocation_mark", &"succubus.choose_you"))
	ctx.log_lines.append(Tr.t("  → [Я выбираю тебя] %s получает метку провокации на 3 хода.") % ctx.target.unit_name)

# Кошмар: «Наступление ада» — вперёд 1 атакующего (доп. цель позади уже через extra_targets)
func _nightmare_hell_assault(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	if not ctx.attacker.is_large:
		_formation.apply_shift_effect(ctx.attacker, -1, not ctx.attacker.is_enemy)
	ctx.log_lines.append(Tr.t("  → [Наступление ада] %s: вперёд 1.") % ctx.attacker.unit_name)

# Кошмар: «Проникнуть в сны» — все враги теряют 10 величия
func _nightmare_dreams(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _nd_foes = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _nd_f in _nd_foes:
		if _nd_f != null and _nd_f.current_hp > 0:
			_nd_f.modify_majesty(-10)
	ctx.log_lines.append(Tr.t("  → [Проникнуть в сны] Все враги теряют 10 величия."))

# Дьявол: «Адская гильотина» — марка once: в начале след хода дьявола сработает
func _devil_guillotine(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_marks.add_position_mark({
		"caster": ctx.attacker, "team": "enemy", "position": ctx.target.position_index,
		"type": "once", "rounds_left": 1, "damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "devil_guillotine", "effect_value": 0, "effect_duration": 0,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": [], "_forget": 0.5
	})
	ctx.log_lines.append(Tr.t("  → [Адская гильотина] Марка на %s — сработает в начале след. хода дьявола.") % ctx.target.unit_name)

# ═══ Туннели — Дварф-кузнец: «Улучшить снаряжение» — жетоны ковки удваивают эффект ═══
func _dwarf_smith_upgrade(ctx: AbilityContext) -> void:
	var _ds_tokens = ctx.attacker.get_meta("smith_forge_tokens", 0)
	if _ds_tokens > 0:
		var _ds_extra = 5 * (int(pow(2, _ds_tokens)) - 1)
		ctx.target.apply_stat_change("armor", _ds_extra)
		ctx.target.apply_stat_change("damage", _ds_extra)
		ctx.target.active_effects.append(BattleEffect.make("armor", _ds_extra, 2, "dwarf_smith_upgrade", &"dwarf_smith.upgrade"))
		ctx.target.active_effects.append(BattleEffect.make("damage", _ds_extra, 2, "dwarf_smith_upgrade", &"dwarf_smith.upgrade"))
		ctx.log_lines.append(Tr.t("  → [Улучшить снаряжение] +%d брони, +%d урона (жетоны: %d).") % [_ds_extra, _ds_extra, _ds_tokens])
	# Пассивка кузнеца: +5 брони при баффе союзника
	ctx.attacker.apply_stat_change("armor", 5)
	ctx.attacker.active_effects.append(BattleEffect.make("armor", 5, 2, "dwarf_smith_passive", &"passive.dwarf_smith"))
	ctx.log_lines.append(Tr.t("  → [Кузнец] %s: +5 брони за бафф союзника.") % ctx.attacker.unit_name)

# ═══ Туннели — Голем: «Вперёд» — пассивка роста сработает дважды ═══
func _golem_forward(ctx: AbilityContext) -> void:
	ctx.attacker.set_meta("golem_double_passive", true)
	ctx.log_lines.append(Tr.t("  → [Вперёд] %s: рост пассивки удвоен в этом ходу.") % ctx.attacker.unit_name)

# ═══ Туннели — Шаман: «Каменная стена» — призыв Валуна ═══
func _shaman_stone_wall(ctx: AbilityContext) -> void:
	ctx.attacker.set_meta("shaman_used_stone_wall", true)
	_passives.summon_boulder(ctx.attacker, ctx.log_lines)

# ═══ Цербер: «Трехголовый» — в СЛЕДУЮЩИЙ свой раунд совершает действия трижды ═══
# Число ходов переключается в _start_new_round(); пока активно, величие за способности не начисляется.
func _cerberus_three_headed(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	ctx.attacker.set_meta("cerberus_three_pending", true)
	_effects.remove_effect_id(ctx.attacker, "cerberus_three_headed")
	ctx.attacker.active_effects.append(BattleEffect.make("trigger_marker", 3, -1).with_id("cerberus_three_headed").with_source(ctx.ability.id))
	ctx.log_lines.append(Tr.t("  → [Трехголовый] %s в следующем раунде совершит три действия.") % ctx.attacker.unit_name)

# ═══ Бальдр: «Стрела в моём теле» — 100% чистого урона себе, снимает свои дебаффы,
# за каждый снятый противники получают 5 урона ═══
func _baldr_arrow_in_my_body(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	var _bal_self_dmg = int(ctx.attacker.damage)
	var _bal_hp_before = ctx.attacker.current_hp
	ctx.attacker.take_damage(_bal_self_dmg)
	ctx.log_lines.append(Tr.t("  → [Стрела в моём теле] %s получает %d чистого урона. HP: %d → %d") % [ctx.attacker.unit_name, _bal_self_dmg, _bal_hp_before, ctx.attacker.current_hp])
	if ctx.attacker.current_hp > 0:
		var _bal_debuff_count = _state.count_debuffs_on_unit(ctx.attacker)
		_effects.dispel_effects(ctx.attacker, "debuff")
		if _bal_debuff_count > 0:
			var _bal_dmg_each = 5 * _bal_debuff_count
			ctx.log_lines.append(Tr.t("  → [Стрела в моём теле] %s снимает с себя %d дебафф(ов) — противники получают по %d урона.") % [ctx.attacker.unit_name, _bal_debuff_count, _bal_dmg_each])
			for _bal_h in _state.heroes_team:
				if _bal_h and _bal_h.current_hp > 0:
					var _bal_h_hp_b = _bal_h.current_hp
					_bal_h.take_damage(_bal_dmg_each)
					ctx.log_lines.append(Tr.t("    %s получает %d урона. HP: %d → %d") % [_bal_h.unit_name, _bal_dmg_each, _bal_h_hp_b, _bal_h.current_hp])
					if _bal_h.current_hp <= 0:
						_unit_events.on_unit_killed(_bal_h, ctx.log_lines)
			_formation.compact_team(_state.heroes_team)
	else:
		_unit_events.on_unit_killed(ctx.attacker, ctx.log_lines)
		_formation.compact_team(_state.enemies_team)

	# ═══ Стойка: войти в стойку после применения способности ═══

# ════ АД: модификаторы урона пассивок Hell ════
# Суккуб: «Ласка кнута» — +0.1 урона за каждый дебафф на цели
func _dmg_succubus_whip(ctx: AbilityContext) -> void:
	var _sw_debuffs = _state.count_debuffs_on_unit(ctx.target)
	if _sw_debuffs > 0:
		var _sw_bonus = int(ctx.raw_damage * 0.1 * _sw_debuffs)
		ctx.final_damage += _sw_bonus
		ctx.log_lines.append(Tr.t("  → [Ласка кнута] +%d урона за %d дебафф(ов).") % [_sw_bonus, _sw_debuffs])

# Дьявол: «Наказание для недостойных» — +0.8 урона, если у цели не больше 10 величия
func _dmg_devil_punishment(ctx: AbilityContext) -> void:
	if not (ctx.target.current_majesty <= DevilLogic.PUNISHMENT_BONUS_MAJESTY):
		return
	var _dp_bonus = int(ctx.raw_damage * 0.8)
	ctx.final_damage += _dp_bonus
	ctx.log_lines.append(Tr.t("  → [Наказание для недостойных] +%d урона (у цели %d величия).") % [_dp_bonus, ctx.target.current_majesty])
