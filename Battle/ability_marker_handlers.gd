extends RefCounted
class_name AbilityMarkerHandlers

## Уникальные механики способностей по ability_marker (код-ревью п.1).
##
## Раньше все они были ветками `if ability.ability_marker == "..."` внутри одной огромной
## BattleAbilities._use_ability(). Теперь у каждой механики свой метод, а _use_ability()
## в нужной точке цикла по целям вызывает dispatch(фаза, контекст) — выполняется только
## обработчик маркера этой способности (у способности ровно один маркер).
##
## Фазы (порядок внутри цикла по целям сохранён как был):
##   before_targets — один раз до цикла по целям;
##   post_hit      — сразу после урона/эффектов по цели;
##   post_majesty  — после стандартного DoT, self-эффектов и начисления величия;
##   post_stars    — после проверки «Молота молний» Тора (бывший блок «Звёзд» и далее);
##   damage_bonus / damage_pure / damage_scaling / damage_fate — модификаторы урона
##                   при попадании, в тех же местах среди пассивок, где были ветки;
##   after_damage  — сразу после нанесения урона цели.
##
## Новая механика: метод `func _мой_маркер(ctx: AbilityContext) -> void` + строка в _register().
## Состояние текущего применения — в AbilityContext (ctx.attacker, ctx.target, ctx.log_lines, ...).
## `ctx.abort = true` + return — прервать всё применение (бой закончился);
## `ctx.skip_target` / `ctx.stop_targets` — бывшие continue/break цикла по целям.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state
## Общие помощники применения (длительность эффектов, стандартный DoT и т.п.).
## Не храним ссылку на BattleAbilities: она сама держит этот объект — получился бы
## цикл ссылок RefCounted, и после выхода из боя объекты не освобождались бы.
var _ab: BattleAbilities:
	get: return _scene._abilities
var _phases: Dictionary = {}

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene
	_register()

func has_handler(phase: StringName, marker: String) -> bool:
	return marker != "" and (_phases.get(phase, {}) as Dictionary).has(marker)

func dispatch(phase: StringName, c: AbilityContext) -> void:
	c.skip_target = false
	c.stop_targets = false
	var marker: String = c.ability.ability_marker
	if marker == "":
		return
	var table: Dictionary = _phases.get(phase, {})
	var handler: Variant = table.get(marker)
	if handler != null:
		(handler as Callable).call(c)

# ═══ Посейдон: «ШТОРМ» — реверс позиций противников, независимо от попадания/промаха ═══
func _poseidon_storm(ctx: AbilityContext) -> void:
	var storm_lines = _scene._field._swap_enemy_positions(ctx.attacker)
	for sl in storm_lines:
		ctx.log_lines.append(sl)

func _register() -> void:
	_phases = {
		&"before_targets": {
			"poseidon_storm": _poseidon_storm,
		},
		&"damage_bonus": {
			"siren_to_the_bottom": _dmg_siren_to_the_bottom,
			"succubus_whip": _dmg_succubus_whip,
			"devil_punishment": _dmg_devil_punishment,
		},
		&"damage_pure": {
			"rakshasa_vicious_strike": _dmg_rakshasa_vicious_strike,
			"kirin_heaven_descent": _dmg_kirin_heaven_descent,
		},
		&"damage_scaling": {
			"koschei_disobedience": _dmg_koschei_disobedience,
			"koschei_needle_tip": _dmg_koschei_needle_tip,
			"hades_ash_to_ash": _dmg_hades_ash_to_ash,
			"hades_to_tartarus": _dmg_hades_to_tartarus,
			"oni_crush_bones": _dmg_oni_crush_bones,
			"knight_brave_strike": _dmg_knight_brave_strike,
			"titan_heavy_hit": _dmg_titan_heavy_hit,
			"immortal_eastern_blade": _dmg_immortal_eastern_blade,
			"mummy_corrupting_touch": _dmg_mummy_corrupting_touch,
			"morgan_black_lightning": _dmg_morgan_black_lightning,
		},
		&"damage_fate": {
			"shiva_trust_fate": _dmg_shiva_trust_fate,
		},
		&"after_damage": {
			"kappa_spear_strike": _dmg_kappa_spear_strike,
		},
		&"post_hit": {
			"orochi_snake_bite": _orochi_snake_bite,
			"orochi_snake_king": _orochi_snake_king,
			"osiris_scorching_light": _osiris_scorching_light,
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
			"oni_head_blow": _oni_head_blow,
			"oni_fiery_palms": _oni_fiery_palms,
			"lion_bite": _lion_bite,
			"titan_mighty_hit": _titan_mighty_hit,
			"immortal_sand_step": _immortal_sand_step,
			"anubis_scarab_wave": _anubis_scarab_wave,
			"anubis_death_delay": _anubis_death_delay,
			"mummy_ancient_curse": _mummy_ancient_curse,
			"mummy_death_aura": _mummy_death_aura,
			"sphinx_riddle": _sphinx_riddle,
			"hellhound_teeth": _hellhound_teeth,
			"dwarf_smith_forge_flame": _dwarf_smith_forge_flame,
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
			"saru_tricks": _saru_tricks,
			"naga_cobra_throw": _naga_cobra_throw,
			"naga_karma_punish": _naga_karma_punish,
			"coatl_acid_breath": _coatl_acid_breath,
			"coatl_winds": _coatl_winds,
			"asura_curse": _asura_curse,
			"asura_chaos_strike": _asura_chaos_strike,
			"asura_streak": _asura_streak,
			"scarab_good_luck": _scarab_good_luck,
			"minotaur_intimidating_roar": _minotaur_intimidating_roar,
			"mentor_punishment": _mentor_punishment,
			"nanau_flesh_tear": _nanau_flesh_tear,
			"nanau_consume": _nanau_consume,
			"seawitch_whirlpool": _seawitch_whirlpool,
			"seawitch_curse": _seawitch_curse,
			"seawitch_dark_deal": _seawitch_dark_deal,
			"eel_double_bite": _eel_double_bite,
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
			"duna_root_protection": _duna_root_protection,
			"eel_entangle": _eel_entangle,
			"knight_banish_evil": _knight_banish_evil,
			"jester_poison_dagger": _jester_poison_dagger,
			"wizard_cold_ring": _wizard_cold_ring,
			"inquisitor_auto_da_fe": _inquisitor_auto_da_fe,
			"inquisitor_confession": _inquisitor_confession,
			"inquisitor_holy_judgment": _inquisitor_holy_judgment,
			"triton_cavalry": _triton_cavalry,
			"bird_armor_shred": _bird_armor_shred,
			"bird_feather_mark": _bird_feather_mark,
			"cupid_innocence": _cupid_innocence,
			"pegasus_judgment": _pegasus_judgment,
			"griffin_dive": _griffin_dive,
			"griffin_sky_spear": _griffin_sky_spear,
		},
		&"post_majesty": {
			"kraken_ink_cloud": _kraken_ink_cloud,
			"dwarf_smith_upgrade": _dwarf_smith_upgrade,
			"golem_forward": _golem_forward,
			"shaman_stone_wall": _shaman_stone_wall,
			"scorpio_poison_sting": _scorpio_poison_sting,
			"libra_imbalance": _libra_imbalance,
		},
		&"post_stars": {
			"scorpio_cruelty": _scorpio_cruelty,
			"virgo_starfall": _virgo_starfall,
			"virgo_innocent_touch": _virgo_innocent_touch,
			"virgo_stars_decree": _virgo_stars_decree,
			"gemini_split": _gemini_split,
			"flower_unstoppable_bloom": _flower_unstoppable_bloom,
			"thorn_itching_powder": _thorn_itching_powder,
			"thorn_bush": _thorn_bush,
			"alraune_life_drain": _alraune_life_drain,
			"druid_stimulate_growth": _druid_stimulate_growth,
			"druid_natures_wrath": _druid_natures_wrath,
			"unicorn_cleansing_horn": _unicorn_cleansing_horn,
			"unicorn_blood": _unicorn_blood,
			"orochi_endless_growth": _orochi_endless_growth,
			"kraken_ocean_fury": _kraken_ocean_fury,
			"cerberus_three_headed": _cerberus_three_headed,
			"baldr_arrow_in_my_body": _baldr_arrow_in_my_body,
		},
	}


# ══════════════════════════════════════════════════════════════════════
# Фаза post_hit
# ══════════════════════════════════════════════════════════════════════

# Яматано Орочи: «Укус змеи» — цель получает периодический урон 25% атаки на 3 хода
func _orochi_snake_bite(ctx: AbilityContext) -> void:
	if not (not _ab._uses_std_hit_dot(ctx.ability) and ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _sb_dot: int = int(round(ctx.attacker.damage * 0.25 * (1.0 + ctx.attacker.get_periodic_damage_bonus_percent() / 100.0)))
	if _sb_dot > 0:
		var _sb_duration: int = _ab._compute_effect_duration(ctx.attacker, ctx.target, 3, true)
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _sb_dot, "duration": _sb_duration, "source_ability": "Укус змеи"})
		ctx.log_lines.append("  → [Укус змеи] %s получает %d периодического урона на %d хода." % [ctx.target.unit_name, _sb_dot, _sb_duration])

# Яматано Орочи: «Змеиный король» — у каждой цели немедленно срабатывает тик периодического урона
# (длительность при этом уменьшается)
func _orochi_snake_king(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _sk_hp_b: int = ctx.target.current_hp
	var _sk_total: int = ctx.target.trigger_periodic_damage_now()
	if _sk_total > 0:
		ctx.log_lines.append("  → [Змеиный король] У %s немедленно срабатывает периодический урон: %d. HP: %d → %d" % [ctx.target.unit_name, _sk_total, _sk_hp_b, ctx.target.current_hp])
		if ctx.target.current_hp <= 0:
			_scene._unit_events._on_unit_killed(ctx.target, ctx.log_lines)
			_scene._field._compact_team(_state.heroes_team if not ctx.target.is_enemy else _state.enemies_team)

# Осирис: «Опаляющий свет» — 0.3 от урона Осириса периодического урона на 3 хода
func _osiris_scorching_light(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target.current_hp > 0):
		return
	var _sl_dot = int(ctx.attacker.damage * 0.3)
	if _sl_dot > 0:
		var _sl_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 3, true)
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _sl_dot, "duration": _sl_duration, "source_ability": "Опаляющий свет"})
		ctx.log_lines.append("  → [Опаляющий свет] %s получает %d периодического урона на %d хода." % [ctx.target.unit_name, _sl_dot, _sl_duration])

# Тор: «Удар молота» — если у цели больше 50 брони, ударить ещё раз
func _thor_hammer_strike(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0 and ctx.target.armor > 50):
		return
	var hammer_repeat = CombatCalculator.calculate_ability_damage(ctx.attacker, ctx.target, ctx.ability)
	if hammer_repeat.is_hit:
		ctx.target.take_damage(hammer_repeat.final_damage)
		ctx.total_damage_dealt += hammer_repeat.final_damage
		ctx.log_lines.append("  → [Удар молота] Броня цели выше 50 — повторный удар: %d урона. HP: %d → %d" % [
			hammer_repeat.final_damage, hammer_repeat.hp_before, ctx.target.current_hp])
		if ctx.target.current_hp <= 0:
			ctx.log_lines.append("  → %s повержен!" % ctx.target.unit_name)
			_scene._unit_events._on_unit_killed(ctx.target, ctx.log_lines)
			var team_hammer = _state.heroes_team if ctx.target.is_enemy == false else _state.enemies_team
			_scene._field._compact_team(team_hammer)
			_scene._passives._apply_kappa_auras()
			if _scene._outcome._check_battle_end():
				for line in ctx.log_lines:
					_scene.events.add_log(line)
				ctx.abort = true
				return
	else:
		ctx.log_lines.append("  → [Удар молота] Броня цели выше 50 — повторный удар промахнулся.")

# Сусаноо: «Танец меча» — исцеление 12% HP за каждое убийство этой способностью
func _susanoo_sword_dance(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp <= 0):
		return
	var sd_heal = int(ctx.attacker.max_hp * 0.12)
	if sd_heal > 0:
		var hp_before_sd = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", sd_heal)
		ctx.log_lines.append("  → [Танец меча] %s исцеляется на %d HP за убийство. HP: %d → %d" % [
			ctx.attacker.unit_name, sd_heal, hp_before_sd, ctx.attacker.current_hp])

# Сет: «Разорвать» — повторить удар за каждый бафф на цели.
# Повторы идут за каждый бафф (и при промахах), но дебафф брони —
# только за ПОПАВШИЕ повторные удары (-5 брони на 3 хода за попадание).
func _set_tear_apart(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var buff_count = _scene._count_buffs_on_unit(ctx.target)
	var tear_hits := 0
	for repeat_i in range(buff_count):
		if ctx.target.current_hp <= 0:
			break
		var rep_result = CombatCalculator.calculate_fixed_damage(ctx.attacker, ctx.target, 0.3)
		if rep_result.is_hit:
			tear_hits += 1
			ctx.target.take_damage(rep_result.final_damage)
			ctx.log_lines.append("  → [Разорвать] Повтор #%d: %s получает %d урона. HP: %d → %d" % [
				repeat_i + 1, ctx.target.unit_name, rep_result.final_damage, rep_result.hp_before, ctx.target.current_hp])
			if ctx.target.current_hp <= 0:
				ctx.log_lines.append("  → %s повержен!" % ctx.target.unit_name)
				_scene._unit_events._on_unit_killed(ctx.target, ctx.log_lines)
				var team_t = _state.heroes_team if ctx.target.is_enemy == false else _state.enemies_team
				_scene._field._compact_team(team_t)
				_scene._passives._apply_kappa_auras()
				if _scene._outcome._check_battle_end():
					for line in ctx.log_lines:
						_scene.events.add_log(line)
					ctx.abort = true
					return
		else:
			ctx.log_lines.append("  → [Разорвать] Повтор #%d: промах по %s." % [repeat_i + 1, ctx.target.unit_name])
	if tear_hits > 0:
		var _ta_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 3, true)
		ctx.target.apply_stat_change("armor", -5 * tear_hits)
		ctx.target.active_effects.append({"stat": "armor", "value": -5 * tear_hits, "duration": _ta_duration, "effect_id": "set_tear_apart_armor", "source_ability": "Разорвать"})
		ctx.log_lines.append("  → [Разорвать] %s теряет %d брони на %d хода (%d попаданий из %d)." % [ctx.target.unit_name, 5 * tear_hits, _ta_duration, tear_hits, buff_count])

# Сет: «В саркофаг» — оглушить союзника + неуязвимость до следующего хода Сета
func _set_sarcophagus(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var _sc_stun_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 1, true)
	var _sc_invul_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 1, false)
	# Защита союзника, а не вражеский контроль: сопротивление оглушению не действует.
	ctx.target.apply_stun(_sc_stun_duration, "В саркофаг", "sarcophagus_stun", true)
	ctx.target.active_effects.append({"stat": "invulnerable", "value": 1, "duration": _sc_invul_duration, "effect_id": "sarcophagus_invul", "source_ability": "В саркофаг"})
	ctx.log_lines.append("  → [В саркофаг] %s оглушён и неуязвим до следующего хода Сета." % ctx.target.unit_name)

# Сет: «Узурпировать» — заменить свою ульту на ульту выбранного союзника.
func _set_usurp(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	if ctx.target.ultimate_ability and ctx.target != ctx.attacker:
		var copied_ult: AbilityResource = ctx.target.ultimate_ability
		ctx.attacker.ultimate_ability = copied_ult
		ctx.attacker.has_usurped_ultimate = true
		ctx.log_lines.append("  → [Узурпировать] %s забирает ульту «%s» у %s." % [
			ctx.attacker.unit_name, copied_ult.name, ctx.target.unit_name])
	elif ctx.target == ctx.attacker:
		ctx.log_lines.append("  → [Узурпировать] Нельзя узурпировать собственную ульту.")
	else:
		ctx.log_lines.append("  → [Узурпировать] У %s нет ульты." % ctx.target.unit_name)

# Локи: «Танец бога обмана» — +30 уклонения (2 хода), вперёд 1,
# каждый враг -10 удачи (2 хода), за каждого врага +10 удачи (2 хода).
func _loki_trickster_dance(ctx: AbilityContext) -> void:
	# +30 уклонения на 1 ход (+1, если у команды есть пассивка Одина)
	var _ltd_duration = _ab._compute_effect_duration(ctx.attacker, ctx.attacker, 1, false)
	ctx.attacker.apply_stat_change("evasion", 30)
	ctx.attacker.active_effects.append({"stat": "evasion", "value": 30, "duration": _ltd_duration, "effect_id": "loki_trickster_evasion", "source_ability": "Танец бога обмана"})
	# Двинуть себя вперёд на 1
	if not ctx.attacker.is_large:
		var _td_old = ctx.attacker.position_index
		_scene._field._apply_shift_effect(ctx.attacker, -1, _scene._is_player_hero(ctx.attacker))
		ctx.log_lines.append("  → [Танец бога обмана] %s: вперёд 1 (линия %d → %d)." % [ctx.attacker.unit_name, _td_old + 1, ctx.attacker.position_index + 1])
	# Каждый враг -10 удачи; за каждого врага +10 удачи на 2 хода
	var trick_enemies = _scene._field._get_living_team_members(_state.enemies_team if _scene._is_player_hero(ctx.attacker) else _state.heroes_team)
	var trick_count = 0
	var _ltd_debuff_duration = 2
	for trick_target in trick_enemies:
		_ltd_debuff_duration = _ab._compute_effect_duration(ctx.attacker, trick_target, 2, true)
		trick_target.apply_stat_change("crit", -10)
		trick_target.active_effects.append({"stat": "crit", "value": -10, "duration": _ltd_debuff_duration, "effect_id": "loki_trickster_debuff", "source_ability": "Танец бога обмана"})
		trick_count += 1
	if trick_count > 0:
		var _ltd_buff_duration = _ab._compute_effect_duration(ctx.attacker, ctx.attacker, 2, false)
		ctx.attacker.apply_stat_change("crit", 10 * trick_count)
		ctx.attacker.active_effects.append({"stat": "crit", "value": 10 * trick_count, "duration": _ltd_buff_duration, "effect_id": "loki_trickster_buff", "source_ability": "Танец бога обмана"})
	ctx.log_lines.append("  → [Танец бога обмана] %s: +30 уклонения (2 хода), %d враг(ов) теряют по 10 удачи, +%d удачи (2 хода)." % [ctx.attacker.unit_name, trick_count, 10 * trick_count])

# Кощей: «Чахнуть над златом» — восстановить 15 фантазии, снять дебаффы
func _koschei_hoard_gold(ctx: AbilityContext) -> void:
	_state.current_fantasy = mini(_state.max_fantasy, _state.current_fantasy + 15)
	_scene.effects._dispel_effects(ctx.attacker, "debuff")
	_scene._spells._update_spell_ui()
	ctx.log_lines.append("  → [Чахнуть над златом] %s восстанавливает 15 фантазии (итого: %d) и снимает дебаффы." % [
		ctx.attacker.unit_name, _state.current_fantasy])

# Кощей: «Назад!» — восстановить 1 заряд жизни + 20 брони
func _koschei_go_back(ctx: AbilityContext) -> void:
	if ctx.attacker.life_charges < ctx.attacker.get_max_life_charges():
		ctx.attacker.life_charges += 1
		ctx.log_lines.append("  → [Назад!] %s восстанавливает 1 заряд жизни (осталось: %d)." % [
			ctx.attacker.unit_name, ctx.attacker.life_charges])
	else:
		ctx.log_lines.append("  → [Назад!] %s уже имеет максимум зарядов жизни." % ctx.attacker.unit_name)
	var _gb_duration = _ab._compute_effect_duration(ctx.attacker, ctx.attacker, 1, false)
	ctx.attacker.apply_stat_change("armor", 20)
	ctx.attacker.active_effects.append({"stat": "armor", "value": 20, "duration": _gb_duration, "effect_id": "koschei_go_back_armor", "source_ability": "Назад!"})
	ctx.log_lines.append("  → [Назад!] %s получает +20 брони на %d ход(ов)." % [ctx.attacker.unit_name, _gb_duration])

# Аид: «Касание смерти» — продлить все дебаффы на цели на 1 ход
func _hades_death_touch(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	for eff in ctx.target.active_effects:
		if Combatant._effect_get(eff, "duration", 0) > 0:
			var eff_stat = Combatant._effect_get(eff, "stat", "")
			if eff_stat != "stun" and eff_stat != "invulnerable" and eff_stat != "regeneration":
				if Combatant._effect_get(eff, "value", 0) < 0:
					eff["duration"] = eff.get("duration", 1) + 1
	ctx.log_lines.append("  → [Касание смерти] Дебаффы на %s продлены на 1 ход." % ctx.target.unit_name)

# Аид: «Ловец душ» — потратить 15 фантазии, исцелить союзника на 15% HP
func _hades_soul_catcher(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	if _state.current_fantasy >= 15:
		_state.current_fantasy -= 15
		var sc_heal = int(ctx.target.max_hp * 0.15)
		if sc_heal > 0:
			var hp_before_sc = ctx.target.current_hp
			ctx.target.apply_stat_change("hp", sc_heal)
			ctx.log_lines.append("  → [Ловец душ] %s исцеляет %s на %d HP (%d → %d). Потрачено 15 фантазии." % [
				ctx.attacker.unit_name, ctx.target.unit_name, sc_heal, hp_before_sc, ctx.target.current_hp])
		_scene._spells._update_spell_ui()
	else:
		ctx.log_lines.append("  → [Ловец душ] Недостаточно фантазии (%d/15)." % _state.current_fantasy)

# Моргана: «Усыпление» — если 3+ дебаффа на цели, оглушить
func _morgan_sleep(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var sleep_debuffs = _scene._count_debuffs_on_unit(ctx.target)
	if sleep_debuffs >= 3 and ctx.target.current_hp > 0:
		var _sl_stun_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 1, true)
		if ctx.target.apply_stun(_sl_stun_duration, "Усыпление"):
			ctx.log_lines.append("  → [Усыпление] %s: %d дебаффов → оглушение на %d ход(ов)!" % [ctx.target.unit_name, sleep_debuffs, _sl_stun_duration])
		else:
			ctx.log_lines.append("  → [Усыпление] " + ctx.target.stun_resisted_text())
	else:
		ctx.log_lines.append("  → [Усыпление] %s: %d дебаффов (нужно 3 для оглушения)." % [ctx.target.unit_name, sleep_debuffs])

# Моргана: «Тайная магия» — разрешить дополнительное заклинание в этом раунде
func _morgan_secret_magic(ctx: AbilityContext) -> void:
	_state.max_spells_per_round += 1
	ctx.log_lines.append("  → [Тайная магия] %s может использовать ещё одно заклинание в этом раунде." % ctx.attacker.unit_name)

# Моргана: «Власть тьмы» — за каждый дебафф на цели: 3% периодического урона на 5 ходов
func _morgan_dark_dominion(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var dd_debuffs = _scene._count_debuffs_on_unit(ctx.target)
	if dd_debuffs > 0:
		var dd_dmg = int(ctx.target.max_hp * 0.03 * dd_debuffs)
		var dd_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 5, true)
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": dd_dmg, "duration": dd_duration, "source_ability": "Власть тьмы"})
		ctx.log_lines.append("  → [Власть тьмы] %s получает %d периодического урона на %d ходов (%d дебаффов)." % [
			ctx.target.unit_name, dd_dmg, dd_duration, dd_debuffs])

# ═══ Они: «По голове» — 15% шанс оглушить цель на 1 ход ═══
func _oni_head_blow(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if randf() < 0.15:
		if ctx.target.apply_stun(1, "По голове"):
			ctx.log_lines.append("  → [По голове] %s оглушён! (15%% шанс)." % ctx.target.unit_name)
		else:
			ctx.log_lines.append("  → [По голове] " + ctx.target.stun_resisted_text())

# ═══ Они: «Огненные ладони» — 0.4x периодический урон на 2 хода ═══
func _oni_fiery_palms(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target.current_hp > 0):
		return
	var _fp_dmg = int(ctx.attacker.damage * 0.4)
	if _fp_dmg > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _fp_dmg, "duration": 2, "source_ability": "Огненные ладони"})
		ctx.log_lines.append("  → [Огненные ладони] %s получает %d периодического урона на 2 хода." % [ctx.target.unit_name, _fp_dmg])

# ═══ Лев: «Львиный укус» — исцелить атакующего на половину нанесённого урона ═══
func _lion_bite(ctx: AbilityContext) -> void:
	if not (ctx.total_damage_dealt > 0):
		return
	var _lb_heal = int(ctx.total_damage_dealt / 2)
	if _lb_heal > 0:
		var _hp_before_lb = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", _lb_heal)
		ctx.log_lines.append("  → [Львиный укус] %s исцеляется на %d HP (половина урона). HP: %d → %d" % [
			ctx.attacker.unit_name, _lb_heal, _hp_before_lb, ctx.attacker.current_hp])

# ═══ Титан: «Могучий удар» — +5 урона до конца боя ═══
func _titan_mighty_hit(ctx: AbilityContext) -> void:
	ctx.attacker.apply_stat_change("damage", 5)
	ctx.log_lines.append("  → [Могучий удар] %s: +5 урона до конца боя (итого: %d)." % [ctx.attacker.unit_name, ctx.attacker.damage])

# ═══ Бессмертный: «Двигаться вместе с песком» — вперёд на 1 + уклонение ═══
func _immortal_sand_step(ctx: AbilityContext) -> void:
	if not ctx.attacker.is_large:
		var _ss_old = ctx.attacker.position_index
		_scene._field._apply_shift_effect(ctx.attacker, -1, _scene._is_player_hero(ctx.attacker))
		ctx.log_lines.append("  → [Двигаться с песком] %s продвигается вперёд: линия %d → %d." % [ctx.attacker.unit_name, _ss_old + 1, ctx.attacker.position_index + 1])
	ctx.attacker.apply_stat_change("evasion", 20)
	ctx.attacker.active_effects.append({"stat": "evasion", "value": 20, "duration": 2, "effect_id": "immortal_sand_step", "source_ability": "Двигаться вместе с песком"})
	ctx.log_lines.append("  → [Двигаться с песком] %s: +20 уклонения на 2 хода." % ctx.attacker.unit_name)

# ═══ Жрец Анубиса: «Волна скарабеев» — оттолкнуть на 2 + 10% периодического урона ═══
func _anubis_scarab_wave(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if not ctx.target.is_large:
		var _sw_old = ctx.target.position_index
		_scene._field._apply_shift_effect(ctx.target, 2, _scene._is_player_hero(ctx.target))
		ctx.log_lines.append("  → [Волна скарабеев] %s отталкивается назад: линия %d → %d." % [ctx.target.unit_name, _sw_old + 1, ctx.target.position_index + 1])
	var _sw_pdmg = int(ctx.target.max_hp * 0.10)
	if _sw_pdmg > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _sw_pdmg, "duration": 2, "source_ability": "Волна скарабеев"})
		ctx.log_lines.append("  → [Волна скарабеев] %s получает %d периодического урона на 2 хода." % [ctx.target.unit_name, _sw_pdmg])

# ═══ Жрец Анубиса: «Отсрочка от смерти» — если у цели <40% HP: +40% HP и +15 урон/точность на 3 хода ═══
func _anubis_death_delay(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if float(ctx.target.current_hp) / float(ctx.target.max_hp) < 0.40:
		var _dd_heal = int(ctx.target.max_hp * 0.40)
		var _dd_hp_before = ctx.target.current_hp
		ctx.target.apply_stat_change("hp", _dd_heal)
		ctx.target.apply_stat_change("damage", 15)
		ctx.target.active_effects.append({"stat": "damage", "value": 15, "duration": 3, "effect_id": "anubis_death_delay_dmg", "source_ability": "Отсрочка от смерти"})
		ctx.target.apply_stat_change("accuracy", 15)
		ctx.target.active_effects.append({"stat": "accuracy", "value": 15, "duration": 3, "effect_id": "anubis_death_delay_acc", "source_ability": "Отсрочка от смерти"})
		ctx.log_lines.append("  → [Отсрочка от смерти] %s: восстановление %d HP (%d → %d), +15 урона и точности на 3 хода." % [ctx.target.unit_name, _dd_heal, _dd_hp_before, ctx.target.current_hp])
	else:
		ctx.log_lines.append("  → [Отсрочка от смерти] %s: HP выше 40%% — отсрочка не требуется." % ctx.target.unit_name)

# ═══ Мумия: «Древнее проклятие» — метка на позиции: -2 урон и -2 броня до конца боя ═══
func _mummy_ancient_curse(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.apply_stat_change("damage", -2)
	ctx.target.apply_stat_change("armor", -2)
	ctx.target.active_effects.append({"stat": "damage", "value": -2, "duration": -1, "effect_id": "mummy_ancient_curse_mark", "source_ability": "Древнее проклятие"})
	ctx.target.active_effects.append({"stat": "armor", "value": -2, "duration": -1, "effect_id": "mummy_ancient_curse_mark", "source_ability": "Древнее проклятие"})
	_scene.marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 999,
		"damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "mummy_ancient_curse_mark", "effect_value": 2, "effect_duration": -1,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": [ctx.target]
	})
	ctx.log_lines.append("  → [Древнее проклятие] Метка на позиции %d: -2 урона и -2 брони до конца боя." % (ctx.target.position_index + 1))

# ═══ Мумия: «Аура смерти» — -15% удачи цели на 2 хода ═══
func _mummy_death_aura(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.apply_stat_change("crit", -15)
	ctx.target.active_effects.append({"stat": "crit", "value": -15, "duration": 2, "effect_id": "mummy_death_aura", "source_ability": "Аура смерти"})
	ctx.log_lines.append("  → [Аура смерти] %s: -15%% удачи на 2 хода." % ctx.target.unit_name)

# ═══ Сфинкс: «Загадка» — марка загадки на цели ═══
func _sphinx_riddle(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append({"stat": "riddle_mark", "value": 1, "duration": 2, "effect_id": "sphinx_riddle", "source_ability": "Загадка"})
	ctx.log_lines.append("  → [Загадка] %s под загадкой: ранит сфинкса или сдвинется — получит 90%% урона." % ctx.target.unit_name)

# ════ АД: ability_marker обработчики юнитов локации Hell ════
# Адская гончая: «Пылающие зубы» — периодический урон 0.3 на 3 хода
func _hellhound_teeth(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target.current_hp > 0):
		return
	var _ht_dot = int(ctx.attacker.damage * 0.3)
	if _ht_dot > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _ht_dot, "duration": 3, "source_ability": "Пылающие зубы"})
		_scene.effects._apply_tormentor_regen(ctx.attacker, _ht_dot, 3)
		ctx.log_lines.append("  → [Пылающие зубы] %s получает периодический урон (%d) на 3 хода." % [ctx.target.unit_name, _ht_dot])

# Дварф кузнец: «Пламя горнила» — периодический урон 0.15 от урона на 2 хода
func _dwarf_smith_forge_flame(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target.current_hp > 0):
		return
	var _df_dot = int(ctx.attacker.damage * 0.15)
	if _df_dot > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _df_dot, "duration": 2, "source_ability": "Пламя горнила"})
		_scene.effects._apply_tormentor_regen(ctx.attacker, _df_dot, 2)
		ctx.log_lines.append("  → [Пламя горнила] %s получает периодический урон (%d) на 2 хода." % [ctx.target.unit_name, _df_dot])

# Адская гончая: «Не бояться смерти» — -20 броня +20 урон на 3 хода
func _hellhound_no_fear(ctx: AbilityContext) -> void:
	ctx.attacker.apply_stat_change("armor", -20)
	ctx.attacker.apply_stat_change("damage", 20)
	ctx.attacker.active_effects.append({"stat": "damage", "value": 20, "duration": 3, "effect_id": "hellhound_no_fear", "source_ability": "Не бояться смерти"})
	ctx.attacker.active_effects.append({"stat": "armor", "value": -20, "duration": 3, "effect_id": "hellhound_no_fear", "source_ability": "Не бояться смерти"})
	ctx.log_lines.append("  → [Не бояться смерти] %s: -20 брони, +20 урона на 3 хода." % ctx.attacker.unit_name)

# Страдающая душа: «Лишь один путь» — вперёд 1 + лечение 15%
func _soul_one_path(ctx: AbilityContext) -> void:
	var _sop_heal = int(ctx.attacker.max_hp * 0.15)
	if _sop_heal > 0:
		ctx.attacker.apply_stat_change("hp", _sop_heal)
		ctx.log_lines.append("  → [Лишь один путь] %s восстанавливает %d HP (15%%)." % [ctx.attacker.unit_name, _sop_heal])

# Страдающая душа: «Услышь мой крик» — все враги +1 уровень забыванья
func _soul_hear_cry(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _shc_foes = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _shc_f in _shc_foes:
		if _shc_f != null and _shc_f.current_hp > 0:
			_shc_f.add_forget(1.0, "Услышь мой крик")
	ctx.log_lines.append("  → [Услышь мой крик] Все враги получают 1 уровень забвения.")

# Мучитель: «Зазубренный трезубец» — -10 броня 2 хода, DoT 0.3 2 хода, цель вперёд 1
func _tormentor_trident(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.apply_stat_change("armor", -10)
	ctx.target.active_effects.append({"stat": "armor", "value": -10, "duration": 2, "effect_id": "tormentor_trident", "source_ability": "Зазубренный трезубец"})
	var _trt_dot = int(ctx.attacker.damage * 0.3)
	if _trt_dot > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _trt_dot, "duration": 2, "source_ability": "Зазубренный трезубец"})
		_scene.effects._apply_tormentor_regen(ctx.attacker, _trt_dot, 2)
	if not ctx.target.is_large:
		_scene._field._apply_shift_effect(ctx.target, -1, not ctx.target.is_enemy)
	ctx.log_lines.append("  → [Зазубренный трезубец] %s: -10 брони (2), DoT (%d) (2), вперёд 1." % [ctx.target.unit_name, _trt_dot])

# Мучитель: «Лязг цепей» — DoT 0.1 4 хода, обе цели вперёд 1
func _tormentor_chains(ctx: AbilityContext) -> void:
	var _ch_dot = int(ctx.attacker.damage * 0.1)
	if _ch_dot > 0:
		if ctx.attack_landed and ctx.target.current_hp > 0:
			ctx.target.active_effects.append({"stat": "periodic_damage", "value": _ch_dot, "duration": 4, "source_ability": "Лязг цепей"})
			_scene.effects._apply_tormentor_regen(ctx.attacker, _ch_dot, 4)
		# Подтягивание — эффект атаки: только цель этой итерации и только при попадании
		# (раньше двигались все цели способности на каждой итерации, в т.ч. при промахе).
		if ctx.attack_landed and ctx.target.current_hp > 0 and not ctx.target.is_large:
			_scene._field._apply_shift_effect(ctx.target, -1, not ctx.target.is_enemy)
	ctx.log_lines.append("  → [Лязг цепей] DoT (%d) на 4 хода, цели вперёд 1." % _ch_dot)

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
			if Combatant._effect_get(_sym_e, "stat", "") == "periodic_damage" or Combatant._effect_get(_sym_e, "value", 0) < 0:
				_sym_debuffs += 1
	var _sym_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _sym_ally in _sym_team:
		if _sym_ally and _sym_ally.current_hp > 0:
			var _sym_dmg = 3 * _sym_debuffs
			var _sym_crt = 3 * _sym_debuffs
			if _sym_dmg > 0:
				_sym_ally.apply_stat_change("damage", _sym_dmg)
				_sym_ally.active_effects.append({"stat": "damage", "value": _sym_dmg, "duration": 1, "effect_id": "tormentor_symphony", "source_ability": "Симфония боли"})
			if _sym_crt > 0:
				_sym_ally.apply_stat_change("crit", _sym_crt)
				_sym_ally.active_effects.append({"stat": "crit", "value": _sym_crt, "duration": 1, "effect_id": "tormentor_symphony", "source_ability": "Симфония боли"})
	ctx.log_lines.append("  → [Симфония боли] %d дебаффов → союзники +%d урона, +%d удачи (1 ход)." % [_sym_debuffs, 3*_sym_debuffs, 3*_sym_debuffs])

# Суккуб: «Пылающий поцелуй» — -15 уклонения и -15 атаки на 4 хода
func _succubus_kiss(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.apply_stat_change("evasion", -15)
	ctx.target.apply_stat_change("damage", -15)
	ctx.target.active_effects.append({"stat": "evasion", "value": -15, "duration": 4, "effect_id": "succubus_kiss", "source_ability": "Пылающий поцелуй"})
	ctx.target.active_effects.append({"stat": "damage", "value": -15, "duration": 4, "effect_id": "succubus_kiss", "source_ability": "Пылающий поцелуй"})
	ctx.log_lines.append("  → [Пылающий поцелуй] %s: -15 уклонения, -15 атаки на 4 хода." % ctx.target.unit_name)

# Суккуб: «Я выбираю тебя» — метка провокации на 3 хода
func _succubus_choose_you(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append({"stat": "provocation_mark", "value": 1, "duration": 3, "effect_id": "provocation_mark", "source_ability": "Я выбираю тебя"})
	ctx.log_lines.append("  → [Я выбираю тебя] %s получает метку провокации на 3 хода." % ctx.target.unit_name)

# Кошмар: «Наступление ада» — вперёд 1 атакующего (доп. цель позади уже через extra_targets)
func _nightmare_hell_assault(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	if not ctx.attacker.is_large:
		_scene._field._apply_shift_effect(ctx.attacker, -1, not ctx.attacker.is_enemy)
	ctx.log_lines.append("  → [Наступление ада] %s: вперёд 1." % ctx.attacker.unit_name)

# Кошмар: «Проникнуть в сны» — все враги теряют 10 величия
func _nightmare_dreams(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _nd_foes = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _nd_f in _nd_foes:
		if _nd_f != null and _nd_f.current_hp > 0:
			_nd_f.modify_majesty(-10)
	ctx.log_lines.append("  → [Проникнуть в сны] Все враги теряют 10 величия.")

# Дьявол: «Адская гильотина» — марка once: в начале след хода дьявола сработает
func _devil_guillotine(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_scene.marks.add_position_mark({
		"caster": ctx.attacker, "team": "enemy", "position": ctx.target.position_index,
		"type": "once", "rounds_left": 1, "damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "devil_guillotine", "effect_value": 0, "effect_duration": 0,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": [], "_forget": 0.5
	})
	ctx.log_lines.append("  → [Адская гильотина] Марка на %s — сработает в начале след. хода дьявола." % ctx.target.unit_name)

# ════ ДЖУНГЛИ: ability_marker обработчики ════
# Сару: «Обезьяньи трюки» — снять баффы + сбить стойку
func _saru_tricks(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_scene.effects._dispel_effects(ctx.target, "buff")
	if ctx.target.active_stance != null:
		ctx.target.break_stance()
		ctx.log_lines.append("  → [Обезьяньи трюки] Стойка %s сбита." % ctx.target.unit_name)
	ctx.log_lines.append("  → [Обезьяньи трюки] С %s сняты все баффы." % ctx.target.unit_name)

# Нага воин: «Бросок кобры» — вперёд 1 + DoT 0.3 на 2 хода
func _naga_cobra_throw(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	if not ctx.attacker.is_large:
		_scene._field._apply_shift_effect(ctx.attacker, -1, not ctx.attacker.is_enemy)
	var _nc_dot = int(ctx.attacker.damage * 0.3)
	if ctx.attack_landed and _nc_dot > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _nc_dot, "duration": 2, "source_ability": "Бросок кобры"})
		ctx.log_lines.append("  → [Бросок кобры] %s получает периодический урон (%d) на 2 хода." % [ctx.target.unit_name, _nc_dot])

# Нага монах: «Кармическое наказание» — все противники -12 точности -5 уклонения
func _naga_karma_punish(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _kp_foes = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _kp_f in _kp_foes:
		if _kp_f != null and _kp_f.current_hp > 0:
			_kp_f.apply_stat_change("accuracy", -12)
			_kp_f.apply_stat_change("evasion", -5)
			_kp_f.active_effects.append({"stat": "accuracy", "value": -12, "duration": 1, "effect_id": "naga_karma", "source_ability": "Кармическое наказание"})
			_kp_f.active_effects.append({"stat": "evasion", "value": -5, "duration": 1, "effect_id": "naga_karma", "source_ability": "Кармическое наказание"})
	ctx.log_lines.append("  → [Кармическое наказание] Все враги: -12 точности, -5 уклонения.")

# Коатль: «Кислотное дыхание» — DoT 0.2 -10 броня на 2 хода (все цели)
func _coatl_acid_breath(ctx: AbilityContext) -> void:
	var _ab_dot = int(ctx.attacker.damage * 0.2)
	# Только цель этой итерации и только при попадании (раньше на каждой итерации
	# эффект накладывался на все цели способности, в т.ч. при промахе).
	for _ab_t in ([ctx.target] if ctx.attack_landed else []):
		if _ab_t != null and _ab_t.current_hp > 0:
			if _ab_dot > 0:
				_ab_t.active_effects.append({"stat": "periodic_damage", "value": _ab_dot, "duration": 2, "source_ability": "Кислотное дыхание"})
			_ab_t.apply_stat_change("armor", -10)
			_ab_t.active_effects.append({"stat": "armor", "value": -10, "duration": 2, "effect_id": "coatl_acid", "source_ability": "Кислотное дыхание"})
	if _ab_dot > 0:
		ctx.log_lines.append("  → [Кислотное дыхание] Цели получают периодический урон (%d) и -10 брони на 2 хода." % _ab_dot)

# Коатль: «Ветра судьбы» — вперёд 1 + метка невинности 3 хода
func _coatl_winds(ctx: AbilityContext) -> void:
	if not ctx.attacker.is_large:
		_scene._field._apply_shift_effect(ctx.attacker, -1, not ctx.attacker.is_enemy)
	ctx.attacker.active_effects.append({"stat": "trigger_marker", "value": 0, "duration": 3, "effect_id": "cupid_innocence", "source_ability": "Ветра судьбы"})
	ctx.log_lines.append("  → [Ветра судьбы] %s: вперёд 1, метка невинности на 3 хода." % ctx.attacker.unit_name)

# Асура: «Проклятие отчаяния» — +1 к числу зарядов curse_pending
func _asura_curse(ctx: AbilityContext) -> void:
	var _ac_cur = int(ctx.attacker.get_meta("asura_curse_pending", 0)) + 1
	ctx.attacker.set_meta("asura_curse_pending", _ac_cur)
	ctx.log_lines.append("  → [Проклятие отчаяния] %s: следующий «Удар хаоса» наложит DoT 0.4 на 5 ходов (зарядов: %d)." % [ctx.attacker.unit_name, _ac_cur])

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
			ctx.target.active_effects.append({"stat": "periodic_damage", "value": _ac_dot, "duration": 5, "source_ability": "Проклятие отчаяния"})
			ctx.log_lines.append("  → [Удар хаоса/Проклятие] %s получает периодический урон (%d) на 5 ходов." % [ctx.target.unit_name, _ac_dot])
		ctx.attacker.set_meta("asura_curse_pending", _ac_cur - 1)
	ctx.log_lines.append("  → [Удар хаоса] Удача %s установлена на %d%% на 1 ход." % [ctx.target.unit_name, int(_acs_new_crit * 100)])

# Асура: «Чёрная полоса» — ставит meta для ИИ
func _asura_streak(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	ctx.attacker.set_meta("asura_streak_active", true)
	ctx.log_lines.append("  → [Чёрная полоса] Марка на %s." % ctx.target.unit_name)

# ═══ Золотой скарабей: «На удачу» — все союзники +30% удачи на 1 ход ═══
func _scarab_good_luck(ctx: AbilityContext) -> void:
	var _gl_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _gl_ally in _gl_team:
		if _gl_ally and _gl_ally.current_hp > 0:
			_gl_ally.apply_stat_change("crit", 30)
			_gl_ally.active_effects.append({"stat": "crit", "value": 30, "duration": 1, "effect_id": "scarab_good_luck", "source_ability": "На удачу"})
	ctx.log_lines.append("  → [На удачу] Все союзники: +30% удачи на 1 ход.")

# ═══ Минотавр: «Устрашающий рёв» — союзники +10 урона / враги -10 урона на 3 хода ═══
func _minotaur_intimidating_roar(ctx: AbilityContext) -> void:
	var _mr_ally_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	var _mr_foe_team = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	for _mr_ally in _mr_ally_team:
		if _mr_ally and _mr_ally.current_hp > 0:
			_mr_ally.apply_stat_change("damage", 10)
			_mr_ally.active_effects.append({"stat": "damage", "value": 10, "duration": 3, "effect_id": "minotaur_roar_buff", "source_ability": "Устрашающий рёв"})
	for _mr_foe in _mr_foe_team:
		if _mr_foe and _mr_foe.current_hp > 0:
			_mr_foe.apply_stat_change("damage", -10)
			_mr_foe.active_effects.append({"stat": "damage", "value": -10, "duration": 3, "effect_id": "minotaur_roar_debuff", "source_ability": "Устрашающий рёв"})
	ctx.log_lines.append("  → [Устрашающий рёв] Союзники +10 урона, враги -10 урона на 3 хода.")

# ═══ Наставник: «Наказание» — все союзники +15 точности на 1 ход ═══
func _mentor_punishment(ctx: AbilityContext) -> void:
	var _mp_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _mp_ally in _mp_team:
		if _mp_ally and _mp_ally.current_hp > 0:
			_mp_ally.apply_stat_change("accuracy", 15)
			_mp_ally.active_effects.append({"stat": "accuracy", "value": 15, "duration": 1, "effect_id": "mentor_punishment", "source_ability": "Наказание"})
	ctx.log_lines.append("  → [Наказание] Все союзники: +15 точности на 1 ход.")

# ═══ Нанауэ: «Драть плоть» — 0.5 периодического урона на 2 хода ═══
func _nanau_flesh_tear(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target.current_hp > 0):
		return
	var _ft_dmg = int(ctx.attacker.damage * 0.5)
	if _ft_dmg > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _ft_dmg, "duration": 2, "source_ability": "Драть плоть"})
		ctx.log_lines.append("  → [Драть плоть] %s получает периодический урон (%d) на 2 хода." % [ctx.target.unit_name, _ft_dmg])

# ═══ Нанауэ: «Поглотить» — отменяет периодический урон цели и лечит Нанауэ на 30% ═══
func _nanau_consume(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _had_dot = false
	var _ci = 0
	while _ci < ctx.target.active_effects.size():
		if Combatant._effect_get(ctx.target.active_effects[_ci], "stat", "") == "periodic_damage":
			ctx.target.active_effects.remove_at(_ci)
			_had_dot = true
		else:
			_ci += 1
	if _had_dot:
		var _dev_heal = int(ctx.attacker.max_hp * 0.30)
		var _dev_hp_b = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", _dev_heal)
		ctx.log_lines.append("  → [Поглотить] Периодический урон с %s снят. %s восстанавливает %d HP (%d → %d)." % [ctx.target.unit_name, ctx.attacker.unit_name, _dev_heal, _dev_hp_b, ctx.attacker.current_hp])

# ═══ Морская ведьма: «Водоворот» — обмен позиций врагов 1↔4, 2↔3 (один раз за применение) ═══
func _seawitch_whirlpool(ctx: AbilityContext) -> void:
	if not ((ctx.targets.is_empty() or ctx.target == ctx.targets[0])):
		return
	var _wp_log = _scene._field._swap_enemy_positions(ctx.attacker)
	for _wl in _wp_log:
		ctx.log_lines.append(_wl)

# ═══ Морская ведьма: «Глубоководное проклятие» — DoT 0.3 на 5 ходов + позиционная марка на 2 хода ═══
func _seawitch_curse(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _curs_dmg = int(ctx.attacker.damage * 0.3)
	if _curs_dmg > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _curs_dmg, "duration": 5, "source_ability": "Глубоководное проклятие"})
		ctx.log_lines.append("  → [Глубоководное проклятие] %s получает периодический урон (%d) на 5 ходов." % [ctx.target.unit_name, _curs_dmg])
	# Позиционная марка (persistent, 2 хода): повторно накладывает DoT на входящего.
	var _curse_mark = {
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 2,
		"damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "seawitch_curse_dot", "effect_value": _curs_dmg, "effect_duration": 5,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	}
	_scene.marks.add_position_mark(_curse_mark)
	ctx.log_lines.append("  → [Глубоководное проклятие] Марка на позиции %d на 2 хода." % (ctx.target.position_index + 1))

# ═══ Морская ведьма: «Мрачная сделка» — +3 инициативы 2 хода + блок ульты 1 ход ═══
func _seawitch_dark_deal(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.apply_stat_change("initiative", 3)
	ctx.target.active_effects.append({"stat": "initiative", "value": 3, "duration": 2, "effect_id": "seawitch_dark_deal_init", "source_ability": "Мрачная сделка"})
	ctx.target.ultimate_blocked = true
	ctx.target.active_effects.append({"stat": "trigger_marker", "value": 0, "duration": 1, "effect_id": "ultimate_blocked", "source_ability": "Мрачная сделка"})
	ctx.log_lines.append("  → [Мрачная сделка] %s: +3 инициативы на 2 хода, ультимативная способность заблокирована на 1 ход." % ctx.target.unit_name)

# ═══ Угорь: «Двойной укус» — метка челюсти (отложенная атака в начале след. хода) ═══
func _eel_double_bite(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.attacker.jaw_mark_target = ctx.target
	ctx.attacker.active_effects.append({"stat": "trigger_marker", "value": 0, "duration": 1, "effect_id": "eel_jaw_mark", "source_ability": "Двойной укус"})
	ctx.log_lines.append("  → [Двойной укус] %s ставит метку челюсти на %s." % [ctx.attacker.unit_name, ctx.target.unit_name])

# ═══ Посейдон: «Удар трезубцем» — +5% урона за каждый бафф на себе ═══
func _poseidon_trident_strike(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed):
		return
	var buff_count = _scene._count_buffs_on_unit(ctx.attacker)
	var bonus_dmg = int(ctx.attacker.damage * 0.05 * buff_count)
	if bonus_dmg > 0 and ctx.target.current_hp > 0:
		ctx.target.take_damage(bonus_dmg)
		ctx.log_lines.append("  → [Удар трезубцем] +%d доп. урона за %d баффов. HP %s: %d." % [bonus_dmg, buff_count, ctx.target.unit_name, ctx.target.current_hp])

# ═══ Самди: «Выпей со смертью» — периодический урон себе и цели ═══
func _samdi_drink_with_death(ctx: AbilityContext) -> void:
	var dot_self = int(ctx.attacker.damage * 0.5)
	var dot_tgt = int(ctx.attacker.damage * 0.5)
	if dot_self > 0:
		var _dwd_self_duration = _ab._compute_effect_duration(ctx.attacker, ctx.attacker, 2, true)
		ctx.attacker.active_effects.append({"stat": "periodic_damage", "value": dot_self, "duration": _dwd_self_duration, "source_ability": "Выпей со смертью"})
	if ctx.attack_landed and dot_tgt > 0 and ctx.target.current_hp > 0:
		var _dwd_tgt_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 2, true)
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": dot_tgt, "duration": _dwd_tgt_duration, "source_ability": "Выпей со смертью"})
	ctx.log_lines.append("  → [Выпей со смертью] %s и %s получают периодический урон (%d) на 2 хода." % [ctx.attacker.unit_name, ctx.target.unit_name, dot_self])

# ═══ Самди: «Веселье никогда не заканчивается» — все юниты +20 удачи +20 уклонения -30 точности -15 брони ═══
func _samdi_party(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	for u in _state.heroes_team + _state.enemies_team:
		if u != null and u.current_hp > 0:
			var _sp_buff_duration = _ab._compute_effect_duration(ctx.attacker, u, 2, false)
			var _sp_debuff_duration = _ab._compute_effect_duration(ctx.attacker, u, 2, true)
			u.apply_stat_change("crit", 20); u.active_effects.append({"stat":"crit","value":20,"duration":_sp_buff_duration,"effect_id":"samdi_party","source_ability":"Веселье"})
			u.apply_stat_change("evasion", 20); u.active_effects.append({"stat":"evasion","value":20,"duration":_sp_buff_duration,"effect_id":"samdi_party","source_ability":"Веселье"})
			u.apply_stat_change("accuracy", -30); u.active_effects.append({"stat":"accuracy","value":-30,"duration":_sp_debuff_duration,"effect_id":"samdi_party","source_ability":"Веселье"})
			u.apply_stat_change("armor", -15); u.active_effects.append({"stat":"armor","value":-15,"duration":_sp_debuff_duration,"effect_id":"samdi_party","source_ability":"Веселье"})
	ctx.log_lines.append("  → [Веселье] Все юниты: +20 удачи, +20 уклонения, -30 точности, -15 брони на 2 хода.")

# ═══ Самди: «Кукла вуду» — метка НА ЮНИТЕ (не позиционная марка): связывает цель с юнитом позади ═══
func _samdi_voodoo(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	_scene.marks.apply_voodoo_mark(ctx.attacker, ctx.target, 2)
	ctx.log_lines.append("  → [Кукла вуду] Метка на %s: 50%% урона и дебаффы уходят юниту позади (2 хода)." % ctx.target.unit_name)

# ═══ Шива: «Шквал кулаков» — 3 случайным противникам ═══
func _shiva_fist_flurry(ctx: AbilityContext) -> void:
	var enemies = _scene._field._get_living_team_members(_state.enemies_team if _scene._is_player_hero(ctx.attacker) else _state.heroes_team)
	# 3 РАЗНЫХ случайных противника (если их достаточно) — без повторов, пока пул не исчерпан.
	var _ff_pool = enemies.duplicate()
	_ff_pool.shuffle()
	for _i in range(3):
		if enemies.is_empty() or _scene._outcome._check_battle_end():
			break
		if _ff_pool.is_empty():
			_ff_pool = enemies.duplicate()
			_ff_pool.shuffle()
		var t = _ff_pool.pop_back()
		if t == null or t.current_hp <= 0:
			continue
		var d = CombatCalculator.calculate_fixed_damage(ctx.attacker, t, 0.6)
		if d.is_hit:
			_scene._unit_events._deal_damage(t, d.final_damage, d.is_crit)
			ctx.log_lines.append("  → [Шквал кулаков] %s получает %d урона%s." % [t.unit_name, d.final_damage, " (крит!)" if d.is_crit else ""])
		if t.current_hp <= 0:
			ctx.log_lines.append("  → %s повержен!" % t.unit_name)
			_scene._unit_events._on_unit_killed(t, ctx.log_lines)
			var _ff_team = _state.heroes_team if not t.is_enemy else _state.enemies_team
			_scene._field._compact_team(_ff_team)
			enemies.erase(t)
	_scene.events.visuals_changed.emit()

# ═══ Шива: «Доверься судьбе» — лечение = (30 - fate)% (fate сохранён в meta при резке урона) ═══
func _shiva_trust_fate(ctx: AbilityContext) -> void:
	var _tf_pct = int(ctx.attacker.get_meta("shiva_trust_fate_pct", 0))
	ctx.attacker.remove_meta("shiva_trust_fate_pct")
	var heal_amt = int(ctx.attacker.max_hp * (30 - _tf_pct) / 100.0)
	if heal_amt > 0:
		ctx.attacker.apply_stat_change("hp", heal_amt)
		ctx.log_lines.append("  → [Доверься судьбе] %s восстанавливает %d HP (%d%%)." % [ctx.attacker.unit_name, heal_amt, 30 - _tf_pct])

# ═══ Шива: «Аватара» — вперёд 2 + 2 случайных из 6 вариантов на 3 хода ═══
func _shiva_avatar(ctx: AbilityContext) -> void:
	_scene._field._apply_shift_effect(ctx.attacker, -2, _scene._is_player_hero(ctx.attacker))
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
			var _av_duration = _ab._compute_effect_duration(ctx.attacker, ctx.attacker, 3, false)
			ctx.attacker.apply_stat_change(c["stat"], c["value"])
			ctx.attacker.active_effects.append({"stat": c["stat"], "value": c["value"], "duration": _av_duration, "effect_id": "shiva_avatar", "source_ability": "Аватара"})
		else:
			var _av_heal = int(ctx.attacker.max_hp * c["value"] / 100.0)
			if _av_heal > 0:
				ctx.attacker.apply_stat_change("hp", _av_heal)
				ctx.log_lines.append("  → [Аватара] Восстановление %d%% HP (%d)." % [c["value"], _av_heal])
	ctx.log_lines.append("  → [Аватара] %s: вперёд 2, 2 случайных эффекта на 3 хода." % ctx.attacker.unit_name)
	_scene.marks.check_on_move(ctx.attacker)
	_scene.events.visuals_changed.emit()

# ═══ Чернобог: «Я и есть боль» — -7% HP себе, +1 цель, 0.2 DoT 3 хода ═══
func _chernobog_i_am_pain(ctx: AbilityContext) -> void:
	var self_dmg = int(ctx.attacker.max_hp * 0.07)
	ctx.attacker.take_damage(self_dmg)
	var dot = int(ctx.attacker.damage * 0.2)
	var _iap_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 3, true)
	if ctx.attack_landed and dot > 0 and ctx.target.current_hp > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": dot, "duration": _iap_duration, "source_ability": "Я и есть боль"})
	# Доп. цель — ровно 1 (не вся команда).
	var extra_candidates = []
	for et_c in _scene._targeting._get_all_targets(ctx.ability, ctx.attacker):
		if et_c != null and et_c != ctx.target and et_c.current_hp > 0:
			extra_candidates.append(et_c)
	if ctx.attack_landed and extra_candidates.size() > 0:
		var et = extra_candidates[randi() % extra_candidates.size()]
		et.active_effects.append({"stat": "periodic_damage", "value": dot, "duration": _iap_duration, "source_ability": "Я и есть боль"})
		ctx.log_lines.append("  → [Я и есть боль] %s тоже получает периодический урон (%d) на %d хода." % [et.unit_name, dot, _iap_duration])
	ctx.log_lines.append("  → [Я и есть боль] %s теряет %d HP (7%%). %s получает DoT (%d) на %d хода." % [ctx.attacker.unit_name, self_dmg, ctx.target.unit_name, dot, _iap_duration])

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
	ctx.log_lines.append("  → [Торжество зла] Другие боги потеряли %d величия. Урон по противникам: %d." % [total_lost, triumph_damage])
	if triumph_damage > 0:
		for enemy in opposing_team:
			if enemy != null and enemy.current_hp > 0:
				var hp_before_triumph: int = enemy.current_hp
				enemy.take_damage(triumph_damage)
				var dealt_triumph: int = maxi(0, hp_before_triumph - enemy.current_hp)
				ctx.total_damage_dealt += dealt_triumph
				ctx.log_lines.append("  → [Торжество зла] %s получает %d урона. HP: %d → %d" % [enemy.unit_name, dealt_triumph, hp_before_triumph, enemy.current_hp])
				if enemy.current_hp <= 0:
					ctx.log_lines.append("  → %s повержен!" % enemy.unit_name)
					enemy.killed_by = ctx.attacker
					_scene._unit_events._on_unit_killed(enemy, ctx.log_lines)
		var compact_team: Array = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
		_scene._field._compact_team(compact_team)
		_scene._passives._apply_kappa_auras()
		if _scene._outcome._check_battle_end():
			for line in ctx.log_lines:
				_scene.events.add_log(line)
			ctx.abort = true
			return

# ═══ Дану: «Торжество жизни» — полное лечение цели + баффы ═══
func _duna_life_celebration(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if ctx.attacker.special_effect_type == "duna_heal_damage":
		_state.duna_turn_heal += maxi(0, ctx.target.max_hp - ctx.target.current_hp)
	ctx.target.current_hp = ctx.target.max_hp
	ctx.target.apply_stat_change("damage", 10)
	ctx.target.active_effects.append({"stat":"damage","value":10,"duration":-1,"effect_id":"duna_life","source_ability":"Торжество жизни"})
	ctx.target.apply_stat_change("crit", 10)
	ctx.target.active_effects.append({"stat":"crit","value":10,"duration":-1,"effect_id":"duna_life","source_ability":"Торжество жизни"})
	ctx.target.apply_stat_change("armor", 10)
	ctx.target.active_effects.append({"stat":"armor","value":10,"duration":-1,"effect_id":"duna_life","source_ability":"Торжество жизни"})
	ctx.log_lines.append("  → [Торжество жизни] %s: полное HP, +10 урона/удачи/брони навсегда." % ctx.target.unit_name)
	_scene.events.visuals_changed.emit()

# ═══ Дану: «Поглощение жизни» — союзник с наименьшим здоровьем (включая саму Дану)
# восстанавливает 50% от нанесённого урона ═══
func _duna_life_steal(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	var heal = int(ctx.total_damage_dealt * 0.5)
	var _ls_ally: Combatant = null
	for _ls_u in (_state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team):
		if _ls_u != null and _ls_u.current_hp > 0 and (_ls_ally == null or _ls_u.current_hp < _ls_ally.current_hp):
			_ls_ally = _ls_u
	if heal > 0 and _ls_ally != null:
		var _ls_before = _ls_ally.current_hp
		_ls_ally.apply_stat_change("hp", heal)
		if ctx.attacker.special_effect_type == "duna_heal_damage":
			_state.duna_turn_heal += maxi(0, _ls_ally.current_hp - _ls_before)
		ctx.log_lines.append("  → [Поглощение жизни] %s восстанавливает %d HP (50%% от урона)." % [_ls_ally.unit_name, heal])
		_scene.events.visuals_changed.emit()

# ═══ Один: «Последняя битва» — снять все баффы с союзников и противников; за каждый бафф +7 урона до конца боя ═══
func _odin_last_battle(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	for u in _state.heroes_team + _state.enemies_team:
		if u != null and u.current_hp > 0:
			var buff_count = 0
			for eff in u.active_effects:
				var eff_stat = eff.get("stat", "")
				var eff_val = eff.get("value", 0)
				if eff_val > 0 and eff_stat != "stun" and eff_stat != "periodic_damage":
					buff_count += 1
			_scene.effects._dispel_effects(u, "buff")
			if buff_count > 0 and u.is_enemy == false:
				u.damage_modifier_flat += buff_count * 7
				u.active_effects.append({"stat": "damage", "value": buff_count * 7, "duration": -1, "effect_id": "odin_last_battle", "source_ability": "Последняя битва"})
				ctx.log_lines.append("  → [Последняя битва] %s: снято %d баффов, +%d урона." % [u.unit_name, buff_count, buff_count * 7])
	ctx.log_lines.append("  → [Последняя битва] Все баффы сняты со всех юнитов.")
	_scene.events.visuals_changed.emit()

# ═══ Один: «Отец богов» — текущий союзник +1 инициативы и +10 брони на 2 хода (цикл по All_Allies) ═══
func _odin_father_of_gods(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _fog_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 2, false)
	_scene.effects._apply_buff_to_unit(ctx.target, "initiative", 1, _fog_duration, "odin_father_of_gods", "Отец богов", ctx.log_lines)
	_scene.effects._apply_buff_to_unit(ctx.target, "armor", 10, _fog_duration, "odin_father_of_gods", "Отец богов", ctx.log_lines)
	if ctx.target == ctx.targets[0]:
		ctx.log_lines.append("  → [Отец богов] Все союзники получают +1 инициативы и +10 брони на %d ход(ов)." % _fog_duration)

# ═══ Один: «Король Асгарда» — продлить свои баффы урона на 1 ход (бонус +5 урона — через self_buff_damage) ═══
func _odin_king_of_asgard(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.targets[0]):
		return
	var _koa_ext = 0
	for _koa_e in ctx.attacker.active_effects:
		# Исключаем бафф +5 урона, только что наложенный этим же применением способности —
		# иначе он продлевает сам себя (1 ход → 2 хода) вместо продления УЖЕ существовавших баффов.
		if Combatant._effect_get(_koa_e, "effect_id", "") == "self_buff_damage":
			continue
		if Combatant._effect_get(_koa_e, "stat", "") == "damage" and Combatant._effect_get(_koa_e, "value", 0) > 0 and Combatant._effect_get(_koa_e, "duration", 0) > 0:
			_koa_e["duration"] = Combatant._effect_get(_koa_e, "duration", 0) + 1
			_koa_ext += 1
	if _koa_ext > 0:
		ctx.log_lines.append("  → [Король Асгарда] %s: продлено %d бафф(ов) урона на 1 ход." % [ctx.attacker.unit_name, _koa_ext])

# ═══ Дану: «Растительный яд» — союзник наносит доп. DoT 20% на 4 хода (3 хода эффект) ═══
func _duna_plant_poison(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.set_meta("plant_poison_attacker_dmg", ctx.attacker.damage)
	ctx.target.active_effects.append({"stat": "trigger_marker", "value": 0, "duration": 3, "effect_id": "plant_poison_buff", "source_ability": "Растительный яд"})
	ctx.log_lines.append("  → [Растительный яд] %s теперь накладывает периодический урон при атаке (3 хода)." % ctx.target.unit_name)

# ═══ Дану: «Защита из корней» — союзник +20% брони, атакующие получают 40% урона (3 хода) ═══
# Броня и так в процентах снижения урона: «+20% брони» = +20 к броне (раньше бралось
# 20% от базовой брони цели, т.е. всего +1..+4).
func _duna_root_protection(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _rp_bonus = 20
	var _rp_cast_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 3, false)
	ctx.target.armor_modifier += _rp_bonus
	ctx.target.active_effects.append({"stat": "armor", "value": _rp_bonus, "duration": _rp_cast_duration, "effect_id": "root_protection", "source_ability": "Защита из корней"})
	ctx.target.active_effects.append({"stat": "trigger_marker", "value": 40, "duration": _rp_cast_duration, "effect_id": "root_thorns", "source_ability": "Защита из корней"})
	ctx.log_lines.append("  → [Защита из корней] %s: +%d брони, шипы 40%% (%d хода)." % [ctx.target.unit_name, _rp_bonus, _rp_cast_duration])
	_scene.events.visuals_changed.emit()

# ═══ Угорь: «Оплетание» — сбивает стойку; если стойки не было — оглушает ═══
func _eel_entangle(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if ctx.target.active_stance != null:
		ctx.target.break_stance()
		ctx.log_lines.append("  → [Оплетание] Стойка %s сбита." % ctx.target.unit_name)
	else:
		if ctx.target.apply_stun(1, "Оплетание"):
			ctx.log_lines.append("  → [Оплетание] %s оглушён (стойки не было)." % ctx.target.unit_name)
		else:
			ctx.log_lines.append("  → [Оплетание] " + ctx.target.stun_resisted_text())

# ═══ Замок — Рыцарь: «Изгнать зло» — снять все баффы; если >2 уникальных → стан ═══
func _knight_banish_evil(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _be_buffs = _scene._count_buffs_on_unit(ctx.target)
	_scene.effects._dispel_effects(ctx.target, "buff")
	ctx.log_lines.append("  → [Изгнать зло] Снято %d бафф(ов) с %s." % [_be_buffs, ctx.target.unit_name])
	if _be_buffs > 2 and not ctx.target.is_stunned:
		if ctx.target.apply_stun(1, "Изгнать зло"):
			_scene._passives._notify_stun_applied(ctx.target)
			ctx.log_lines.append("  → [Изгнать зло] Более 2 баффов снято — %s оглушён!" % ctx.target.unit_name)
		else:
			ctx.log_lines.append("  → [Изгнать зло] " + ctx.target.stun_resisted_text())

# ═══ Замок — Шут: «Ядовитый кинжал» — периодический урон 20% на 5 ходов ═══
func _jester_poison_dagger(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target.current_hp > 0):
		return
	var _pd_dmg = int(ctx.attacker.damage * 0.2)
	if _pd_dmg > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _pd_dmg, "duration": 5, "source_ability": "Ядовитый кинжал"})
		ctx.log_lines.append("  → [Ядовитый кинжал] %s получает периодический урон (%d) на 5 ходов." % [ctx.target.unit_name, _pd_dmg])

# ═══ Замок — Волшебник: «Кольцо холода» — 50% шанс оглушения ═══
func _wizard_cold_ring(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	if randf() < 0.50 and not ctx.target.is_stunned:
		if ctx.target.apply_stun(1, "Кольцо холода"):
			_scene._passives._notify_stun_applied(ctx.target)
			ctx.log_lines.append("  → [Кольцо холода] %s оглушён! (50%% шанс)." % ctx.target.unit_name)
		else:
			ctx.log_lines.append("  → [Кольцо холода] " + ctx.target.stun_resisted_text())

# ═══ Замок — Инквизитор: «Аутодафе» — периодический урон + марка на 2 раунда ═══
func _inquisitor_auto_da_fe(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _af_dmg = int(ctx.attacker.damage * 0.4)
	if _af_dmg > 0:
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _af_dmg, "duration": 3, "source_ability": "Аутодафе"})
		ctx.log_lines.append("  → [Аутодафе] %s получает периодический урон (%d) на 3 хода." % [ctx.target.unit_name, _af_dmg])
	# Позиционная марка (persistent, 2 раунда): повторно накладывает DoT
	_scene.marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 2,
		"damage_percent": 0.0, "damage_type": "Pure",
		"effect_type": "inquisitor_auto_da_fe_dot", "effect_value": _af_dmg, "effect_duration": 3,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	})
	ctx.log_lines.append("  → [Аутодафе] Марка на позиции %d на 2 раунда." % (ctx.target.position_index + 1))

# ═══ Замок — Инквизитор: «Исповедь» — снять дебаффы, +5% HP за каждый ═══
func _inquisitor_confession(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _cf_debuffs = _scene._count_debuffs_on_unit(ctx.target)
	_scene.effects._dispel_effects(ctx.target, "debuff")
	if _cf_debuffs > 0:
		var _cf_heal = int(ctx.target.max_hp * 0.05 * _cf_debuffs)
		var _cf_hp_b = ctx.target.current_hp
		ctx.target.apply_stat_change("hp", _cf_heal)
		ctx.log_lines.append("  → [Исповедь] Снято %d дебафф(ов), восстановлено %d HP (%d → %d)." % [_cf_debuffs, _cf_heal, _cf_hp_b, ctx.target.current_hp])
	else:
		ctx.log_lines.append("  → [Исповедь] У %s нет дебаффов." % ctx.target.unit_name)

# ═══ Замок — Инквизитор: «Священная кара» — +0.5 урона за погибшего союзника ═══
func _inquisitor_holy_judgment(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _dead_allies = 0
	var _hj_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _hj_unit in _hj_team:
		if _hj_unit and _hj_unit.current_hp <= 0:
			_dead_allies += 1
	if _dead_allies > 0:
		var _hj_bonus = int(ctx.attacker.damage * 0.5 * _dead_allies)
		var _hj_hp_b = ctx.target.current_hp
		ctx.target.take_damage(_hj_bonus)
		ctx.log_lines.append("  → [Священная кара] +%d урона за %d погибших союзников. HP: %d → %d" % [_hj_bonus, _dead_allies, _hj_hp_b, ctx.target.current_hp])
		if ctx.target.current_hp <= 0:
			ctx.log_lines.append("  → %s повержен!" % ctx.target.unit_name)
			ctx.target.killed_by = ctx.attacker
			_scene._unit_events._on_unit_killed(ctx.target, ctx.log_lines)
			var _hj_team2 = _state.heroes_team if not ctx.target.is_enemy else _state.enemies_team
			_scene._field._compact_team(_hj_team2)

# ═══ Тритон: «Морская кавалерия» — маркерный эффект для ИИ (+20 броня/+20 урон уже через effect_types) ═══
func _triton_cavalry(ctx: AbilityContext) -> void:
	ctx.attacker.active_effects.append({"stat": "trigger_marker", "value": 0, "duration": 3, "effect_id": "triton_cavalry", "source_ability": "Морская кавалерия"})
	ctx.log_lines.append("  → [Морская кавалерия] %s: +20 брони и +20 атаки на 3 хода." % ctx.attacker.unit_name)

# (Блоки ниже до «Пост-уроновых self-эффектов» раньше по ошибке были вложены в ветку
# «Морской кавалерии» Тритона и никогда не срабатывали.)
# ═══ Птица: «Острые крылья» — -5% брони цели на 4 хода ═══
func _bird_armor_shred(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _shred = maxi(1, int(ctx.target.armor * 0.05))
	ctx.target.apply_stat_change("armor", -_shred)
	ctx.target.active_effects.append({"stat": "armor", "value": -_shred, "duration": 4, "effect_id": "bird_armor_shred", "source_ability": "Острые крылья"})
	ctx.log_lines.append("  → [Острые крылья] %s: -%d брони (5%%) на 4 хода." % [ctx.target.unit_name, _shred])

# ═══ Птица: «Метать перья» — марка на позиции цели (0,7 урона, 2 хода) ═══
func _bird_feather_mark(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	_scene.marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "persistent", "rounds_left": 2,
		"damage_percent": 70.0, "damage_type": "Physical",
		"effect_type": "", "effect_value": 0, "effect_duration": 0,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	})
	ctx.log_lines.append("  → [Метать перья] Марка на позиции %d (0,7 урона) на 2 хода." % (ctx.target.position_index + 1))

# ═══ Купидон: «Я такой милый» — метка невинности (50% перенаправление) ═══
func _cupid_innocence(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append({"stat": "trigger_marker", "value": 0, "duration": -1, "effect_id": "cupid_innocence", "source_ability": "Я такой милый"})
	ctx.log_lines.append("  → [Я такой милый] %s получает метку невинности (50%% перенаправление)." % ctx.target.unit_name)

# ═══ Пегас: «Кара с небес» — +10 точности и +10 удачи навсегда ═══
func _pegasus_judgment(ctx: AbilityContext) -> void:
	ctx.attacker.apply_stat_change("accuracy", 10)
	ctx.attacker.apply_stat_change("crit", 10)
	ctx.attacker.active_effects.append({"stat": "accuracy", "value": 10, "duration": -1, "effect_id": "pegasus_judgment_acc", "source_ability": "Кара с небес"})
	ctx.attacker.active_effects.append({"stat": "crit", "value": 10, "duration": -1, "effect_id": "pegasus_judgment_crit", "source_ability": "Кара с небес"})
	ctx.log_lines.append("  → [Кара с небес] %s: +10 точности и +10 удачи навсегда." % ctx.attacker.unit_name)

# ═══ Грифон: «Пикировать» — марка на позиции цели (200% урона) ═══
func _griffin_dive(ctx: AbilityContext) -> void:
	if not (ctx.target.current_hp > 0):
		return
	_scene.marks.add_position_mark({
		"caster": ctx.attacker, "team": "ally", "position": ctx.target.position_index,
		"type": "once", "rounds_left": 2,
		"damage_percent": 200.0, "damage_type": "Physical",
		"effect_type": "", "effect_value": 0, "effect_duration": 0,
		"icon": ctx.ability.mark_icon,
		"triggered_units_this_round": []
	})
	ctx.log_lines.append("  → [Пикировать] Марка на позиции %d (200%% урона)." % (ctx.target.position_index + 1))

# ═══ Грифон: «Небесное копье» — бонус урон за уклонение ═══
func _griffin_sky_spear(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _ss_evasion = ctx.attacker.evasion
	var _ss_bonus = int(ctx.attacker.damage * _ss_evasion / 100.0)
	if _ss_bonus > 0:
		var _ss_hp_b = ctx.target.current_hp
		ctx.target.take_damage(_ss_bonus)
		ctx.log_lines.append("  → [Небесное копье] +%d урона (%d%% от уклонения). HP: %d → %d" % [_ss_bonus, _ss_evasion, _ss_hp_b, ctx.target.current_hp])


# ══════════════════════════════════════════════════════════════════════
# Фаза post_majesty
# ══════════════════════════════════════════════════════════════════════

# Кракен: «Облако чернил» — без живых щупалец дополнительно +30 величия.
func _kraken_ink_cloud(ctx: AbilityContext) -> void:
	if not (not ctx._kraken_ink_bonus_given and ctx.attacker.special_effect_type == "kraken_stats_per_ally" and ctx.attacker.current_hp > 0 and _scene._passives._living_tentacles(ctx.attacker).is_empty()):
		return
	ctx._kraken_ink_bonus_given = true
	ctx.attacker.modify_majesty(30)
	ctx.log_lines.append("  → [Облако чернил] Нет живых щупалец: %s получает ещё 30 величия." % ctx.attacker.unit_name)

# ═══ Туннели — Дварф-кузнец: «Улучшить снаряжение» — жетоны ковки удваивают эффект ═══
func _dwarf_smith_upgrade(ctx: AbilityContext) -> void:
	var _ds_tokens = ctx.attacker.get_meta("smith_forge_tokens", 0)
	if _ds_tokens > 0:
		var _ds_extra = 5 * (int(pow(2, _ds_tokens)) - 1)
		ctx.target.apply_stat_change("armor", _ds_extra)
		ctx.target.apply_stat_change("damage", _ds_extra)
		ctx.target.active_effects.append({"stat": "armor", "value": _ds_extra, "duration": 2, "effect_id": "dwarf_smith_upgrade", "source_ability": "Улучшить снаряжение"})
		ctx.target.active_effects.append({"stat": "damage", "value": _ds_extra, "duration": 2, "effect_id": "dwarf_smith_upgrade", "source_ability": "Улучшить снаряжение"})
		ctx.log_lines.append("  → [Улучшить снаряжение] +%d брони, +%d урона (жетоны: %d)." % [_ds_extra, _ds_extra, _ds_tokens])
	# Пассивка кузнеца: +5 брони при баффе союзника
	ctx.attacker.apply_stat_change("armor", 5)
	ctx.attacker.active_effects.append({"stat": "armor", "value": 5, "duration": 2, "effect_id": "dwarf_smith_passive", "source_ability": "Пассивка"})
	ctx.log_lines.append("  → [Кузнец] %s: +5 брони за бафф союзника." % ctx.attacker.unit_name)

# ═══ Туннели — Голем: «Вперёд» — пассивка роста сработает дважды ═══
func _golem_forward(ctx: AbilityContext) -> void:
	ctx.attacker.set_meta("golem_double_passive", true)
	ctx.log_lines.append("  → [Вперёд] %s: рост пассивки удвоен в этом ходу." % ctx.attacker.unit_name)

# ═══ Туннели — Шаман: «Каменная стена» — призыв Валуна ═══
func _shaman_stone_wall(ctx: AbilityContext) -> void:
	ctx.attacker.set_meta("shaman_used_stone_wall", true)
	_scene._passives._summon_boulder(ctx.attacker, ctx.log_lines)

# Скорпион: «Ядовитое жало» — периодический урон 0,4 на 3 хода
func _scorpio_poison_sting(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target.current_hp > 0):
		return
	var _sps_dmg = int(ctx.attacker.damage * 0.4)
	if _sps_dmg > 0:
		var _sps_duration = _ab._compute_effect_duration(ctx.attacker, ctx.target, 3, true)
		ctx.target.active_effects.append({"stat": "periodic_damage", "value": _sps_dmg, "duration": _sps_duration, "source_ability": "Ядовитое жало"})
		ctx.log_lines.append("  → [Ядовитое жало] %s получает периодический урон (%d) на %d хода." % [ctx.target.unit_name, _sps_dmg, _sps_duration])

# Весы: «Дисбаланс» — доп. чистый урон за каждый 1% недостающего HP Весов
func _libra_imbalance(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target.current_hp > 0):
		return
	var _lib_miss = float(ctx.attacker.max_hp - ctx.attacker.current_hp) / float(maxi(1, ctx.attacker.max_hp))
	var _lib_bonus = int(ctx.attacker.damage * _lib_miss)
	if _lib_bonus > 0:
		var _lib_hp_b = ctx.target.current_hp
		ctx.target.take_damage(_lib_bonus)
		ctx.log_lines.append("  → [Дисбаланс] +%d чистого урона (%d%% недостающего HP). HP: %d → %d" % [_lib_bonus, int(_lib_miss * 100), _lib_hp_b, ctx.target.current_hp])


# ══════════════════════════════════════════════════════════════════════
# Фаза post_stars
# ══════════════════════════════════════════════════════════════════════

# Скорпион: «Жестокость» — ВСЕМ юнитам +10 атаки и -10 брони на 1 ход
func _scorpio_cruelty(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	for _cr_u in (_state.enemies_team + _state.heroes_team):
		if _cr_u == null or _cr_u.current_hp <= 0:
			continue
		var _cr_buff_duration = _ab._compute_effect_duration(ctx.attacker, _cr_u, 1, false)
		var _cr_debuff_duration = _ab._compute_effect_duration(ctx.attacker, _cr_u, 1, true)
		_scene.effects._apply_buff_to_unit(_cr_u, "damage", 10, _cr_buff_duration, "scorpio_cruelty", "Жестокость")
		_cr_u.apply_stat_change("armor", -10)
		_cr_u.active_effects.append({"stat": "armor", "value": -10, "duration": _cr_debuff_duration, "effect_id": "scorpio_cruelty", "source_ability": "Жестокость"})
	ctx.log_lines.append("  → [Жестокость] Все юниты: +10 урона, -10 брони (1 ход).")

# Дева: «Звездопад» — все юниты +10 крита на 2 хода
func _virgo_starfall(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	for _sf_u in (_state.enemies_team + _state.heroes_team):
		if _sf_u == null or _sf_u.current_hp <= 0:
			continue
		var _sf_duration = _ab._compute_effect_duration(ctx.attacker, _sf_u, 2, false)
		_scene.effects._apply_buff_to_unit(_sf_u, "crit", 10, _sf_duration, "virgo_starfall", "Звездопад")
	ctx.log_lines.append("  → [Звездопад] Все юниты: +10 крита (2 хода).")

# Дева: «Невинное касание» — теряет все свои баффы, +10 урона за каждый снятый эффект
func _virgo_innocent_touch(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	var _it_count = _scene._count_buffs_on_unit(ctx.attacker)
	_scene.effects._dispel_effects(ctx.attacker, "buff")
	var _it_bonus = _it_count * 10
	if _it_bonus > 0:
		var _it_duration = _ab._compute_effect_duration(ctx.attacker, ctx.attacker, 1, false)
		_scene.effects._apply_buff_to_unit(ctx.attacker, "damage", _it_bonus, _it_duration, "virgo_innocent_touch", "Невинное касание")
	ctx.log_lines.append("  → [Невинное касание] %s теряет %d бафф(ов), +%d урона." % [ctx.attacker.unit_name, _it_count, _it_bonus])

# Дева: «Как повелели звёзды» — союзники получают эффект своей клетки как бафф на 2 хода
func _virgo_stars_decree(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	var _asd_team = _state.enemies_team if ctx.attacker.is_enemy else _state.heroes_team
	for _asd_i in range(_asd_team.size()):
		var _asd_u = _asd_team[_asd_i]
		if _asd_u == null or _asd_u.current_hp <= 0:
			continue
		_scene.locations._apply_star_cell_buff(_asd_u, _asd_i, 2)
	ctx.log_lines.append("  → [Как повелели звёзды] Союзники получают эффект своих клеток (2 хода).")

# Близнецы: «Разделиться» — лечит 50% макс. HP, -50% урона до конца боя
func _gemini_split(ctx: AbilityContext) -> void:
	if not (ctx._stars_run_once):
		return
	var _sp_heal = int(ctx.attacker.max_hp * 0.5)
	var _sp_hp_b = ctx.attacker.current_hp
	ctx.attacker.apply_stat_change("hp", _sp_heal)
	var _sp_dmg_down = maxi(1, int(ctx.attacker.base_damage * 0.5))
	ctx.attacker.damage_modifier_flat -= _sp_dmg_down
	ctx.attacker.active_effects.append({"stat": "damage", "value": -_sp_dmg_down, "duration": -1, "effect_id": "gemini_split", "source_ability": "Разделиться"})
	ctx.log_lines.append("  → [Разделиться] %s восстанавливает %d HP (%d → %d), -%d урона до конца боя." % [ctx.attacker.unit_name, _sp_heal, _sp_hp_b, ctx.attacker.current_hp, _sp_dmg_down])

# Цветочная фея: «Неудержимое цветение» — всем врагам регенерация 5% и периодический урон
func _flower_unstoppable_bloom(ctx: AbilityContext) -> void:
	var _fb_foe_team = _state.heroes_team if ctx.attacker.is_enemy else _state.enemies_team
	var _fb_pdmg = int(ctx.attacker.damage * 0.15)
	for _fb_f in _fb_foe_team:
		if _fb_f and _fb_f.current_hp > 0:
			_fb_f.active_effects.append({"stat": "regeneration", "value": 5, "duration": 2, "effect_id": "flower_unstoppable_bloom", "source_ability": "Неудержимое цветение"})
			if _fb_pdmg > 0:
				_fb_f.active_effects.append({"stat": "periodic_damage", "value": _fb_pdmg, "duration": 2, "source_ability": "Неудержимое цветение"})
	ctx.log_lines.append("  → [Неудержимое цветение] Все противники: регенерация 5%% + периодический урон (%d) на 2 хода." % _fb_pdmg)

# Фея шипов: «Чесоточный порошок» — периодический урон
func _thorn_itching_powder(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and not _ab._uses_std_hit_dot(ctx.ability) and ctx.target and ctx.target.current_hp > 0):
		return
	var _ip_pdmg = maxi(1, int(ctx.attacker.damage * 0.2))
	ctx.target.active_effects.append({"stat": "periodic_damage", "value": _ip_pdmg, "duration": 3, "source_ability": "Чесоточный порошок"})
	ctx.log_lines.append("  → [Чесоточный порошок] %s получает периодический урон (%d) на 3 хода." % [ctx.target.unit_name, _ip_pdmg])

# Фея шипов: «Колючий куст» — марка на союзника (отражение 30% урона феи)
func _thorn_bush(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp > 0):
		return
	ctx.target.active_effects.append({"stat": "thorn_bush_mark", "value": 1, "duration": 3, "effect_id": "thorn_bush_mark", "source_ability": "Колючий куст", "owner": ctx.attacker})
	ctx.log_lines.append("  → [Колючий куст] %s под защитой: атаковавший получит 30%% урона феи шипов (3 хода)." % ctx.target.unit_name)

# Альрауне: «Высасывание жизни» — лечение 30% от урона
func _alraune_life_drain(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp >= 0):
		return
	var _ld_heal = int(ctx.attacker.damage * ctx.ability.damage_modifier * 0.3)
	if _ld_heal > 0:
		var _ld_hp_b = ctx.attacker.current_hp
		ctx.attacker.apply_stat_change("hp", _ld_heal)
		ctx.log_lines.append("  → [Высасывание жизни] %s восстанавливает %d HP (%d → %d)." % [ctx.attacker.unit_name, _ld_heal, _ld_hp_b, ctx.attacker.current_hp])

# Друид: «Стимулировать рост» — союзник +4 урона навсегда
func _druid_stimulate_growth(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp > 0):
		return
	_scene.effects._apply_buff_to_unit(ctx.target, "damage", 4, -1, "druid_stimulate_growth", "Стимулировать рост")
	ctx.log_lines.append("  → [Стимулировать рост] %s: +4 урона до конца боя." % ctx.target.unit_name)

# Друид: «Гнев природы» — +1 к длительности всех дебаффов цели
func _druid_natures_wrath(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp > 0):
		return
	var _nw_cnt = 0
	for _nw_e in ctx.target.active_effects:
		var _nw_v = Combatant._effect_get(_nw_e, "value", 0)
		var _nw_d = Combatant._effect_get(_nw_e, "duration", -1)
		if _nw_v < 0 and _nw_d > 0 and Combatant._effect_get(_nw_e, "stat", "") != "stun":
			_nw_e["duration"] = _nw_d + 1
			_nw_cnt += 1
	ctx.log_lines.append("  → [Гнев природы] %s: длительность %d дебафф(ов) +1." % [ctx.target.unit_name, _nw_cnt])

# Единорог: «Очищающий рог» — +15% урона за каждый дебафф (доп. чистый урон)
func _unicorn_cleansing_horn(ctx: AbilityContext) -> void:
	if not (ctx.attack_landed and ctx.target and ctx.target.current_hp > 0):
		return
	var _ch_debuffs = ctx.target._count_active_debuffs()
	if _ch_debuffs > 0:
		var _ch_bonus = int(ctx.attacker.damage * 0.15 * _ch_debuffs)
		if _ch_bonus > 0:
			var _ch_hp_b = ctx.target.current_hp
			ctx.target.take_damage(_ch_bonus)
			ctx.log_lines.append("  → [Очищающий рог] +%d чистого урона за %d дебафф(ов). HP: %d → %d" % [_ch_bonus, _ch_debuffs, _ch_hp_b, ctx.target.current_hp])

# Единорог: «Кровь единорога» — потерять 10% HP, полностью вылечить союзника
func _unicorn_blood(ctx: AbilityContext) -> void:
	if not (ctx.target and ctx.target.current_hp > 0):
		return
	var _ub_cost = int(ctx.attacker.max_hp * 0.10)
	ctx.attacker.take_damage(_ub_cost)
	var _ub_hp_b = ctx.target.current_hp
	ctx.target.apply_stat_change("hp", ctx.target.max_hp)
	ctx.log_lines.append("  → [Кровь единорога] %s теряет %d HP, %s восстанавливает полное HP (%d → %d)." % [ctx.attacker.unit_name, _ub_cost, ctx.target.unit_name, _ub_hp_b, ctx.target.current_hp])

# ═══ Яматано Орочи: «Нескончаемый рост» — общий пул щитов смерти +1 (максимум 8) ═══
func _orochi_endless_growth(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	var _eg_before: int = _state.orochi_death_shields
	_scene._passives._set_orochi_shields(_state.orochi_death_shields + 1)
	ctx.log_lines.append("  → [Нескончаемый рост] Щитов смерти: %d → %d (максимум %d)." % [_eg_before, _state.orochi_death_shields, BattleScene.OROCHI_MAX_SHIELDS])

# ═══ Кракен: «Ярость океана» — за каждое живое щупальце случайный противник получает 150% урона;
# если все щупальца мертвы — 150% урона получает сам Кракен ═══
func _kraken_ocean_fury(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	var _of_tentacles: Array = _scene._passives._living_tentacles(ctx.attacker)
	var _of_raw: int = int(ctx.attacker.damage * 1.5)
	if _of_tentacles.is_empty():
		var _of_self_hp_b: int = ctx.attacker.current_hp
		ctx.attacker.take_damage(_of_raw)
		ctx.log_lines.append("  → [Ярость океана] Щупалец не осталось — %s получает %d урона (150%%). HP: %d → %d" % [ctx.attacker.unit_name, _of_raw, _of_self_hp_b, ctx.attacker.current_hp])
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
			ctx.log_lines.append("  → [Ярость океана] %s бьёт %s на %d урона (150%%). HP: %d → %d" % [_of_t.unit_name, _of_victim.unit_name, _of_dmg, _of_hp_b, _of_victim.current_hp])
			if _of_victim.current_hp <= 0:
				_scene._unit_events._on_unit_killed(_of_victim, ctx.log_lines)
		_scene._field._compact_team(_of_foes)

# ═══ Цербер: «Трехголовый» — в СЛЕДУЮЩИЙ свой раунд совершает действия трижды ═══
# Число ходов переключается в _start_new_round(); пока активно, величие за способности не начисляется.
func _cerberus_three_headed(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	ctx.attacker.set_meta("cerberus_three_pending", true)
	_scene.effects._remove_effect_id(ctx.attacker, "cerberus_three_headed")
	ctx.attacker.active_effects.append({"stat": "trigger_marker", "value": 3, "duration": -1, "effect_id": "cerberus_three_headed", "source_ability": ctx.ability.name})
	ctx.log_lines.append("  → [Трехголовый] %s в следующем раунде совершит три действия." % ctx.attacker.unit_name)

# ═══ Бальдр: «Стрела в моём теле» — 100% чистого урона себе, снимает свои дебаффы,
# за каждый снятый противники получают 5 урона ═══
func _baldr_arrow_in_my_body(ctx: AbilityContext) -> void:
	if not (ctx.target == ctx.attacker and ctx.attacker.current_hp > 0):
		return
	var _bal_self_dmg = int(ctx.attacker.damage)
	var _bal_hp_before = ctx.attacker.current_hp
	ctx.attacker.take_damage(_bal_self_dmg)
	ctx.log_lines.append("  → [Стрела в моём теле] %s получает %d чистого урона. HP: %d → %d" % [ctx.attacker.unit_name, _bal_self_dmg, _bal_hp_before, ctx.attacker.current_hp])
	if ctx.attacker.current_hp > 0:
		var _bal_debuff_count = _scene._count_debuffs_on_unit(ctx.attacker)
		_scene.effects._dispel_effects(ctx.attacker, "debuff")
		if _bal_debuff_count > 0:
			var _bal_dmg_each = 5 * _bal_debuff_count
			ctx.log_lines.append("  → [Стрела в моём теле] %s снимает с себя %d дебафф(ов) — противники получают по %d урона." % [ctx.attacker.unit_name, _bal_debuff_count, _bal_dmg_each])
			for _bal_h in _state.heroes_team:
				if _bal_h and _bal_h.current_hp > 0:
					var _bal_h_hp_b = _bal_h.current_hp
					_bal_h.take_damage(_bal_dmg_each)
					ctx.log_lines.append("    %s получает %d урона. HP: %d → %d" % [_bal_h.unit_name, _bal_dmg_each, _bal_h_hp_b, _bal_h.current_hp])
					if _bal_h.current_hp <= 0:
						_scene._unit_events._on_unit_killed(_bal_h, ctx.log_lines)
			_scene._field._compact_team(_state.heroes_team)
	else:
		_scene._unit_events._on_unit_killed(ctx.attacker, ctx.log_lines)
		_scene._field._compact_team(_state.enemies_team)

	# ═══ Стойка: войти в стойку после применения способности ═══


# ══════════════════════════════════════════════════════════════════════
# Модификаторы урона при попадании (фазы damage_* / after_damage)
# ══════════════════════════════════════════════════════════════════════

# Сирена: «На дно» — +0.5 множитель урона за каждый дебафф на цели
func _dmg_siren_to_the_bottom(ctx: AbilityContext) -> void:
	var debuff_count = _scene._count_debuffs_on_unit(ctx.target)
	if debuff_count > 0:
		var bonus = int(ctx.attacker.damage * 0.5 * debuff_count)
		ctx.final_damage += bonus
		ctx.log_lines.append("  → [На дно] +%d бонусного урона за %d дебафф(ов)." % [bonus, debuff_count])

# ════ АД: модификаторы урона пассивок Hell ════
# Суккуб: «Ласка кнута» — +0.1 урона за каждый дебафф на цели
func _dmg_succubus_whip(ctx: AbilityContext) -> void:
	var _sw_debuffs = _scene._count_debuffs_on_unit(ctx.target)
	if _sw_debuffs > 0:
		var _sw_bonus = int(ctx.raw_damage * 0.1 * _sw_debuffs)
		ctx.final_damage += _sw_bonus
		ctx.log_lines.append("  → [Ласка кнута] +%d урона за %d дебафф(ов)." % [_sw_bonus, _sw_debuffs])

# Дьявол: «Наказание для недостойных» — +0.8 урона, если у цели не больше 10 величия
func _dmg_devil_punishment(ctx: AbilityContext) -> void:
	if not (ctx.target.current_majesty <= DevilLogic.PUNISHMENT_BONUS_MAJESTY):
		return
	var _dp_bonus = int(ctx.raw_damage * 0.8)
	ctx.final_damage += _dp_bonus
	ctx.log_lines.append("  → [Наказание для недостойных] +%d урона (у цели %d величия)." % [_dp_bonus, ctx.target.current_majesty])

# Ракшас: «Злобный удар» — если у цели <10% удачи, урон становится чистым
func _dmg_rakshasa_vicious_strike(ctx: AbilityContext) -> void:
	if not (ctx.target.crit_chance < 0.10):
		return
	ctx.final_damage = ctx.raw_damage
	ctx.log_lines.append("  → [Злобный удар] Урон чистый (удача цели %d%% < 10%%)." % int(ctx.target.crit_chance * 100))

func _dmg_kirin_heaven_descent(ctx: AbilityContext) -> void:
	var _hd_buffs = _scene._count_buffs_on_unit(ctx.target)
	if _hd_buffs > 0:
		var _hd_bonus = int(ctx.raw_damage * 0.10 * _hd_buffs)
		ctx.final_damage += _hd_bonus
		ctx.log_lines.append("  → [Нисхождение с небес] +%d урона за %d бафф(ов) цели." % [_hd_bonus, _hd_buffs])

# ═══ Кощей: «Непослушание» — урон = base * (1 + своя броня%) ═══
func _dmg_koschei_disobedience(ctx: AbilityContext) -> void:
	var armor_bonus = int(ctx.attacker.damage * float(ctx.attacker.armor) / 100.0)
	if armor_bonus > 0:
		ctx.final_damage += armor_bonus
		ctx.log_lines.append("  → [Непослушание] +%d урона за %d%% собственной брони Кощея." % [armor_bonus, ctx.attacker.armor])

# ═══ Кощей: «Кончик иглы» — +0.6 множитель за каждый потерянный заряд жизни ═══
func _dmg_koschei_needle_tip(ctx: AbilityContext) -> void:
	var missing_charges = ctx.attacker.get_max_life_charges() - ctx.attacker.life_charges
	if missing_charges > 0:
		var needle_bonus = int(ctx.attacker.damage * 0.6 * missing_charges)
		ctx.final_damage += needle_bonus
		ctx.log_lines.append("  → [Кончик иглы] +%d урона за %d потерянных зарядов." % [needle_bonus, missing_charges])

# ═══ Аид: «Прах к праху» — +10% урона за каждый дебафф на цели ═══
func _dmg_hades_ash_to_ash(ctx: AbilityContext) -> void:
	var debuff_cnt = _scene._count_debuffs_on_unit(ctx.target)
	if debuff_cnt > 0:
		var ash_bonus = int(ctx.raw_damage * 0.10 * debuff_cnt)
		ctx.final_damage += ash_bonus
		ctx.log_lines.append("  → [Прах к праху] +%d бонусного урона за %d дебафф(ов)." % [ash_bonus, debuff_cnt])

# ═══ Аид: «В Тартар» — урон = недостающее_HP * 0.8 (заменяет обычный урон) ═══
func _dmg_hades_to_tartarus(ctx: AbilityContext) -> void:
	var missing_hp = ctx.target.max_hp - ctx.target.current_hp
	ctx.final_damage = int(missing_hp * 0.8)
	ctx.log_lines.append("  → [В Тартар] Урон = %d (80%% от недостающего HP %d/%d)." % [ctx.final_damage, missing_hp, ctx.target.max_hp])

# ═══ Они: «Крошить кости» — +20% крита, если активна ярость Они ═══
func _dmg_oni_crush_bones(ctx: AbilityContext) -> void:
	if not (not ctx.is_crit):
		return
	var _oni_rage_on = false
	for _eff in ctx.attacker.active_effects:
		if Combatant._effect_get(_eff, "effect_id", "") == "oni_rage_active":
			_oni_rage_on = true
			break
	if _oni_rage_on and randf() < 0.20:
		ctx.is_crit = true
		ctx.final_damage = int(ctx.final_damage * CombatManager.get_crit_multiplier())
		ctx.log_lines.append("  → [Крошить кости] Ярость Они! Критический удар (+20% шанс).")

# ═══ Замок — Рыцарь: «Отважный удар» — крит, если союзник погиб в этом раунде ═══
func _dmg_knight_brave_strike(ctx: AbilityContext) -> void:
	if not (not ctx.is_crit):
		return
	var _bs_ally_died = _state.enemies_died_this_round if ctx.attacker.is_enemy else _state.heroes_died_this_round
	if _bs_ally_died:
		ctx.is_crit = true
		ctx.final_damage = int(ctx.final_damage * CombatManager.get_crit_multiplier())
		ctx.log_lines.append("  → [Отважный удар] Союзник пал в этом раунде — критический удар!")

# ═══ Титан: «Тяжёлый удар» — +урон равен текущему проценту брони атакующего ═══
func _dmg_titan_heavy_hit(ctx: AbilityContext) -> void:
	var _th_bonus = int(ctx.attacker.damage * float(ctx.attacker.armor) / 100.0)
	if _th_bonus > 0:
		ctx.final_damage += _th_bonus
		ctx.log_lines.append("  → [Тяжёлый удар] +%d урона за %d%% брони." % [_th_bonus, ctx.attacker.armor])

# ═══ Бессмертный: «Клинок востока» — +20% урона, если щит смерти ещё не использован ═══
func _dmg_immortal_eastern_blade(ctx: AbilityContext) -> void:
	var _imm_shield_used = false
	for _eff in ctx.attacker.active_effects:
		if Combatant._effect_get(_eff, "effect_id", "") == "immortal_shield_used":
			_imm_shield_used = true
			break
	if not _imm_shield_used:
		var _eb_bonus = int(ctx.final_damage * 0.20)
		ctx.final_damage += _eb_bonus
		ctx.log_lines.append("  → [Клинок востока] +20%% урона (щит активен): +%d." % _eb_bonus)

# ═══ Мумия: «Пагубное касание» — +0.2 за каждый дебафф на цели ═══
func _dmg_mummy_corrupting_touch(ctx: AbilityContext) -> void:
	var _ct_debuffs = _scene._count_debuffs_on_unit(ctx.target)
	if _ct_debuffs > 0:
		var _ct_bonus = int(ctx.attacker.damage * 0.2 * _ct_debuffs)
		ctx.final_damage += _ct_bonus
		ctx.log_lines.append("  → [Пагубное касание] +%d урона за %d дебафф(ов)." % [_ct_bonus, _ct_debuffs])

# ═══ Моргана: «Чёрная молния» — чистый урон, если заклинание использовано в этом ходе ═══
func _dmg_morgan_black_lightning(ctx: AbilityContext) -> void:
	if not (_state.spells_used_this_round > 0):
		return
	ctx.final_damage = ctx.raw_damage
	ctx.log_lines.append("  → [Чёрная молния] Заклинание использовано — чистый урон!")

# ═══ Шива: «Доверься судьбе» — урон режется на случайный 0-30% ═══
func _dmg_shiva_trust_fate(ctx: AbilityContext) -> void:
	var _sf_fate = randi_range(0, 30)
	ctx.final_damage = int(ctx.final_damage * (1.0 - _sf_fate / 100.0))
	ctx.attacker.set_meta("shiva_trust_fate_pct", _sf_fate)
	ctx.log_lines.append("  → [Доверься судьбе] Урон уменьшен на %d%%." % _sf_fate)

func _dmg_kappa_spear_strike(ctx: AbilityContext) -> void:
	if not (ctx.final_damage > 0 and ctx.target.current_hp > 0):
		return
	var triggered_dot: int = 0
	for kappa_eff in ctx.target.active_effects:
		if Combatant._effect_get(kappa_eff, "stat", "") == "periodic_damage":
			triggered_dot += int(Combatant._effect_get(kappa_eff, "value", 0))
	if triggered_dot > 0:
		var kappa_hp_before: int = ctx.target.current_hp
		ctx.target.take_damage(triggered_dot)
		ctx.log_lines.append("  → [Удар копья] %s получает %d уже висящего периодического урона. HP: %d → %d" % [ctx.target.unit_name, triggered_dot, kappa_hp_before, ctx.target.current_hp])
		if ctx.target.current_hp <= 0:
			_scene._unit_events._on_unit_killed(ctx.target, ctx.log_lines)
