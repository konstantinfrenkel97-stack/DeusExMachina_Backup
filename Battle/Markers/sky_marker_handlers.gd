extends MarkerHandlerGroup
class_name SkyMarkerHandlers

## Обработчики маркеров способностей — Враги Неба (Enemies/Sky): Облака, Звёзды, Горы.
## Фазы и правила — в Battle/ability_marker_handlers.gd.

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _effects: BattleEffects:
	get: return _scene.effects
var _locations: BattleLocations:
	get: return _scene.locations
var _marks: BattleMarks:
	get: return _scene.marks

func register(phases: Dictionary) -> void:
	add(phases, &"damage_scaling", {
		"oni_crush_bones": _dmg_oni_crush_bones,
		"titan_heavy_hit": _dmg_titan_heavy_hit,
	})
	add(phases, &"post_hit", {
		"oni_head_blow": _oni_head_blow,
		"lion_bite": _lion_bite,
		"titan_mighty_hit": _titan_mighty_hit,
		"bird_armor_shred": _bird_armor_shred,
		"bird_feather_mark": _bird_feather_mark,
		"cupid_innocence": _cupid_innocence,
		"pegasus_judgment": _pegasus_judgment,
		"griffin_dive": _griffin_dive,
		"griffin_sky_spear": _griffin_sky_spear,
	})
	add(phases, &"post_majesty", {
		"libra_imbalance": _libra_imbalance,
	})
	add(phases, &"post_stars", {
		"scorpio_cruelty": _scorpio_cruelty,
		"virgo_starfall": _virgo_starfall,
		"virgo_innocent_touch": _virgo_innocent_touch,
		"virgo_stars_decree": _virgo_stars_decree,
		"gemini_split": _gemini_split,
	})


# ═══ Они: «По голове» — 15% шанс оглушить цель на 1 ход ═══
func _oni_head_blow(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if randf() < 0.15:
		if ctx.target.apply_stun(1, &"oni_warrior.oni_head_blow"):
			ctx.log_lines.append(Tr.t("  → [По голове] %s оглушён! (15%% шанс).") % ctx.target.unit_name)
		else:
			ctx.log_lines.append(Tr.t("  → [По голове] ") + ctx.target.stun_resisted_text())

# ═══ Лев: «Львиный укус» — исцелить атакующего на половину нанесённого урона ═══
func _lion_bite(ctx: AbilityContext) -> void:
	if not (ctx.total_damage_dealt > 0):
		return
	var _lb_heal := int(ctx.total_damage_dealt / 2)
	if _lb_heal > 0:
		var _hp_before_lb = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", _lb_heal)
		ctx.log_lines.append(Tr.t("  → [Львиный укус] %s исцеляется на %d HP (половина урона). HP: %d → %d") % [
			ctx.attacker.unit_name, _lb_heal, _hp_before_lb, ctx.attacker.current_hp])

# ═══ Титан: «Могучий удар» — +5 урона до конца боя ═══
func _titan_mighty_hit(ctx: AbilityContext) -> void:
	ctx.attacker.apply_stat_change("damage", 5)
	ctx.log_lines.append(Tr.t("  → [Могучий удар] %s: +5 урона до конца боя (итого: %d).") % [ctx.attacker.unit_name, ctx.attacker.damage])

# (Блоки ниже до «Пост-уроновых self-эффектов» раньше по ошибке были вложены в ветку
# «Морской кавалерии» Тритона и никогда не срабатывали.)
# ═══ Птица: «Острые крылья» — -5% брони цели на 4 хода ═══
func _bird_armor_shred(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _shred := maxi(1, int(ctx.target.armor * 0.05))
	_effects.add_debuff(ctx.target, BattleEffect.make("armor", -_shred, 4, "bird_armor_shred", &"bird_knife_wings.sharp_wings"))
	ctx.log_lines.append(Tr.t("  → [Острые крылья] %s: -%d брони (5%%) на 4 хода.") % [ctx.target.unit_name, _shred])

# ═══ Птица: «Метать перья» — марка на позиции цели (0,7 урона, 2 хода) ═══
func _bird_feather_mark(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	_marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 2,
		"damage_percent": 70.0, "damage_type": "Physical",
		"effect_type": "", "effect_value": 0, "effect_duration": 0,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	})
	ctx.log_lines.append(Tr.t("  → [Метать перья] Марка на позиции %d (0,7 урона) на 2 хода.") % (ctx.target.position_index + 1))

# ═══ Купидон: «Я такой милый» — метка невинности (50% перенаправление) ═══
func _cupid_innocence(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append(BattleEffect.make("trigger_marker", 0, -1, "cupid_innocence", &"cupid.im_so_cute"))
	ctx.log_lines.append(Tr.t("  → [Я такой милый] %s получает метку невинности (50%% перенаправление).") % ctx.target.unit_name)

# ═══ Пегас: «Кара с небес» — +10 точности и +10 удачи навсегда ═══
func _pegasus_judgment(ctx: AbilityContext) -> void:
	ctx.attacker.apply_stat_change("accuracy", 10)
	ctx.attacker.apply_stat_change("crit", 10)
	ctx.attacker.active_effects.append(BattleEffect.make("accuracy", 10, -1, "pegasus_judgment_acc", &"pegasus.judgment_from_sky"))
	ctx.attacker.active_effects.append(BattleEffect.make("crit", 10, -1, "pegasus_judgment_crit", &"pegasus.judgment_from_sky"))
	ctx.log_lines.append(Tr.t("  → [Кара с небес] %s: +10 точности и +10 удачи навсегда.") % ctx.attacker.unit_name)

# ═══ Грифон: «Пикировать» — марка на позиции цели (200% урона) ═══
func _griffin_dive(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	_marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "once", "rounds_left": 2,
		"damage_percent": 200.0, "damage_type": "Physical",
		"effect_type": "", "effect_value": 0, "effect_duration": 0,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	})
	ctx.log_lines.append(Tr.t("  → [Пикировать] Марка на позиции %d (200%% урона).") % (ctx.target.position_index + 1))

# ═══ Грифон: «Небесное копье» — бонус урон за уклонение ═══
func _griffin_sky_spear(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _ss_evasion = ctx.attacker.evasion
	var _ss_bonus := int(ctx.attacker.damage * _ss_evasion / 100.0)
	if _ss_bonus > 0:
		var _ss_hp_b = ctx.target.current_hp
		ctx.target.take_damage(_ss_bonus)
		ctx.log_lines.append(Tr.t("  → [Небесное копье] +%d урона (%d%% от уклонения). HP: %d → %d") % [_ss_bonus, _ss_evasion, _ss_hp_b, ctx.target.current_hp])

# Весы: «Дисбаланс» — доп. чистый урон за каждый 1% недостающего HP Весов
func _libra_imbalance(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _lib_miss := float(ctx.attacker.max_hp - ctx.attacker.current_hp) / float(maxi(1, ctx.attacker.max_hp))
	var _lib_bonus := int(ctx.attacker.damage * _lib_miss)
	if _lib_bonus > 0:
		var _lib_hp_b = ctx.target.current_hp
		ctx.target.take_damage(_lib_bonus)
		ctx.log_lines.append(Tr.t("  → [Дисбаланс] +%d чистого урона (%d%% недостающего HP). HP: %d → %d") % [_lib_bonus, int(_lib_miss * 100), _lib_hp_b, ctx.target.current_hp])

# Скорпион: «Жестокость» — ВСЕМ юнитам +10 атаки и -10 брони на 1 ход
func _scorpio_cruelty(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	for _cr_u in (_state.enemies_team + _state.heroes_team):
		if _cr_u == null or _cr_u.current_hp <= 0:
			continue
		var _cr_buff_duration = _ab.compute_effect_duration(ctx.attacker, _cr_u, 1, false)
		var _cr_debuff_duration = _ab.compute_effect_duration(ctx.attacker, _cr_u, 1, true)
		_effects.apply_buff_to_unit(_cr_u, "damage", 10, _cr_buff_duration, "scorpio_cruelty", &"scorpio.cruelty")
		_effects.add_debuff(_cr_u, BattleEffect.make("armor", -10, _cr_debuff_duration, "scorpio_cruelty", &"scorpio.cruelty"))
	ctx.log_lines.append(Tr.t("  → [Жестокость] Все юниты: +10 урона, -10 брони (1 ход)."))

# Дева: «Звездопад» — все юниты +10 крита на 2 хода
func _virgo_starfall(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	for _sf_u in (_state.enemies_team + _state.heroes_team):
		if _sf_u == null or _sf_u.current_hp <= 0:
			continue
		var _sf_duration = _ab.compute_effect_duration(ctx.attacker, _sf_u, 2, false)
		_effects.apply_buff_to_unit(_sf_u, "crit", 10, _sf_duration, "virgo_starfall", &"virgo.starfall")
	ctx.log_lines.append(Tr.t("  → [Звездопад] Все юниты: +10 крита (2 хода)."))

# Дева: «Невинное касание» — теряет все свои баффы, +10 урона за каждый снятый эффект
func _virgo_innocent_touch(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	var _it_count = _state.count_buffs_on_unit(ctx.attacker)
	_effects.dispel_effects(ctx.attacker, "buff")
	var _it_bonus = _it_count * 10
	if _it_bonus > 0:
		var _it_duration = _ab.compute_effect_duration(ctx.attacker, ctx.attacker, 1, false)
		_effects.apply_buff_to_unit(ctx.attacker, "damage", _it_bonus, _it_duration, "virgo_innocent_touch", &"virgo.innocent_touch")
	ctx.log_lines.append(Tr.t("  → [Невинное касание] %s теряет %d бафф(ов), +%d урона.") % [ctx.attacker.unit_name, _it_count, _it_bonus])

# Дева: «Как повелели звёзды» — союзники получают эффект своей клетки как бафф на 2 хода
func _virgo_stars_decree(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	var _asd_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _asd_i in range(_asd_team.size()):
		var _asd_u = _asd_team[_asd_i]
		if _asd_u == null or _asd_u.current_hp <= 0:
			continue
		_locations.apply_star_cell_buff(_asd_u, _asd_i, 2)
	ctx.log_lines.append(Tr.t("  → [Как повелели звёзды] Союзники получают эффект своих клеток (2 хода)."))

# Близнецы: «Разделиться» — лечит 50% макс. HP, -50% урона до конца боя
func _gemini_split(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	var _sp_heal := int(ctx.attacker.max_hp * 0.5)
	var _sp_hp_b = ctx.attacker.current_hp
	ctx.attacker.apply_stat_change("hp", _sp_heal)
	var _sp_dmg_down := maxi(1, int(ctx.attacker.base_damage * 0.5))
	ctx.attacker.damage_modifier_flat -= _sp_dmg_down
	ctx.attacker.active_effects.append(BattleEffect.make("damage", -_sp_dmg_down, -1, "gemini_split", &"gemini.split"))
	ctx.log_lines.append(Tr.t("  → [Разделиться] %s восстанавливает %d HP (%d → %d), -%d урона до конца боя.") % [ctx.attacker.unit_name, _sp_heal, _sp_hp_b, ctx.attacker.current_hp, _sp_dmg_down])

# ═══ Они: «Крошить кости» — +20% крита, если активна ярость Они ═══
func _dmg_oni_crush_bones(ctx: AbilityContext) -> void:
	if not (not ctx.is_crit):
		return
	var _oni_rage_on := false
	for _eff in ctx.attacker.active_effects:
		if _eff.effect_id == "oni_rage_active":
			_oni_rage_on = true
			break
	if _oni_rage_on and randf() < 0.20:
		ctx.is_crit = true
		ctx.final_damage = int(ctx.final_damage * CombatManager.get_crit_multiplier())
		ctx.log_lines.append(Tr.t("  → [Крошить кости] Ярость Они! Критический удар (+20% шанс)."))

# ═══ Титан: «Тяжёлый удар» — +урон равен текущему проценту брони атакующего ═══
func _dmg_titan_heavy_hit(ctx: AbilityContext) -> void:
	var _th_bonus := int(ctx.attacker.damage * float(ctx.attacker.armor) / 100.0)
	if _th_bonus > 0:
		ctx.final_damage += _th_bonus
		ctx.log_lines.append(Tr.t("  → [Тяжёлый удар] +%d урона за %d%% брони.") % [_th_bonus, ctx.attacker.armor])
