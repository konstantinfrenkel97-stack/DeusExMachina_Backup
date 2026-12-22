extends RefCounted
class_name BattleTurns

## Порядок ходов: новый раунд, очередь инициативы, передача хода, завершение хода, ход врага.
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _abilities: BattleAbilities:
	get: return _scene._abilities
var _ai: BattleAI:
	get: return _scene._ai
var _effects: BattleEffects:
	get: return _scene.effects
var _events: BattleEvents:
	get: return _scene.events
var _formation: BattleFormation:
	get: return _scene.formation
var _hud: BattleHud:
	get: return _scene._hud
var _info: BattleUnitInfo:
	get: return _scene._info
var _locations: BattleLocations:
	get: return _scene.locations
var _marks: BattleMarks:
	get: return _scene.marks
var _outcome: BattleOutcome:
	get: return _scene._outcome
var _passives: BattlePassives:
	get: return _scene._passives
var _targeting: BattleTargeting:
	get: return _scene._targeting
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

## Начало раунда. Порядок фаз важен (пассивки до регенерации, тик марок до аур и т.д.) —
## он тот же, что был в одной функции на 240 строк.
func start_new_round():
	if _outcome.check_battle_end():
		return

	_round_start_unit_passives()

	_round_start_regeneration()

	_round_start_combo_enemy_damage()

	_round_start_beautiful_stone()

	for unit in _state.heroes_team + _state.enemies_team:
		if unit and unit.current_hp > 0:
			unit.start_new_round()

	_round_start_cerberus()

	_round_start_tick_marks()
	
	_round_start_luck_and_auras()
	
	_round_start_reset_counters()
	
	_state.wait_counter = 0
	_state.current_round += 1
	# Новичок: благословлённый (метка Арены) превращается на 1 ход раньше обычного.
	if _state.current_round == 2:
		_passives.apply_novice_transformation("novice_transformation_blessed")
	# Новичок: на 3-м раунде превращается в Гладиатора/Гоплита
	if _state.current_round == 3:
		_passives.apply_novice_transformation()
		_passives.apply_oboroten_round3_power()
	_build_turn_order()
	
	if _state.turn_order.is_empty():
		return
	
	_events.add_log(Tr.f("--- Раунд %d ---", _state.current_round))
	
	# ═══ ЭФФЕКТЫ ЛОКАЦИЙ (начало раунда) ═══
	_locations.location_helheim()
	_locations.location_hell()
	_locations.location_tunnels()
	_locations.location_desert()
	_locations.location_stars()
	_locations.location_depths_label()
	_locations.location_island()
	_locations.location_swamp()
	_scene.notify_units_changed()
	
	if _outcome.check_battle_end():
		return
	
	_next_turn.call_deferred()


## Начало раунда: пассивки бойцов — Шаман, Водолей, Альрауне, Друид, Сатир.
func _round_start_unit_passives() -> void:
	# ═══ Туннели — Шаман: +20 брони, если не перемещался в прошлом раунде ═══
	for unit in _state.heroes_team + _state.enemies_team:
		if unit and unit.current_hp > 0 and unit.special_effect_type == Mechanics.SHAMAN_NO_MOVE_ARMOR:
			if _state.current_round > 0 and not unit.moved_this_round:
				unit.apply_stat_change("armor", 20)
				unit.active_effects.append(BattleEffect.make("armor", 20, 1, "shaman_no_move_armor", &"passive.stone_giant_shaman"))
				_events.add_log(Tr.f("🛡️ [Каменная кожа] %s: +20 брони за отсутствие перемещений.", unit.unit_name))
	
	# ═══ Звёзды — Водолей: если не перемещался в прошлом раунде — +15 урона (навсегда) ═══
	for unit_aq in _state.heroes_team + _state.enemies_team:
		if unit_aq and unit_aq.current_hp > 0 and unit_aq.special_effect_type == Mechanics.AQUARIUS_NO_MOVE_ATTACK:
			if _state.current_round > 0 and not unit_aq.moved_this_round:
				_effects.apply_buff_to_unit(unit_aq, "damage", 15, -1, "aquarius_no_move_attack", &"passive.aquarius")
				_events.add_log(Tr.f("💧 [Водолей] %s: +15 урона за отсутствие перемещений (навсегда).", unit_aq.unit_name))

	# ═══ Сад — Альрауне: каждый ход восстанавливает 30% здоровья; периодический урон отключает пассивку ═══
	for unit_ar in _state.heroes_team + _state.enemies_team:
		if unit_ar and unit_ar.current_hp > 0 and unit_ar.special_effect_type == Mechanics.ALRAUNE_REGEN:
			var _ar_poisoned := false
			for _ar_e in unit_ar.active_effects:
				if _ar_e.stat == Stats.PERIODIC_DAMAGE:
					_ar_poisoned = true
					break
			if _ar_poisoned:
				continue
			var _ar_heal := int(unit_ar.max_hp * 0.30)
			if _ar_heal > 0:
				var _ar_hp_b = unit_ar.current_hp
				unit_ar.apply_stat_change("hp", _ar_heal)
				_events.add_log(Tr.f("🌿 [Альрауне] %s восстанавливает %d HP (%d → %d).", [unit_ar.unit_name, _ar_heal, _ar_hp_b, unit_ar.current_hp]))

	# ═══ Сад — Друид: в начале раунда все союзники восстанавливают 5% здоровья ═══
	for unit_dr in _state.heroes_team + _state.enemies_team:
		if unit_dr and unit_dr.current_hp > 0 and unit_dr.special_effect_type == Mechanics.DRUID_REGEN_AURA:
			var _dr_team = _state.enemies_team if unit_dr.is_enemy else _state.heroes_team
			for _dr_ally in _dr_team:
				if _dr_ally and _dr_ally.current_hp > 0:
					var _dr_heal := int(_dr_ally.max_hp * 0.05)
					if _dr_heal > 0:
						_dr_ally.apply_stat_change("hp", _dr_heal)
			_events.add_log(Tr.f("🌻 [Друид] %s: все союзники восстанавливают 5%% HP.", unit_dr.unit_name))

	# ═══ Сад — Сатир: «Чарующая песня» — в начале раунда эффект дебаффа растёт на 4 ═══
	for unit_st in _state.heroes_team + _state.enemies_team:
		if unit_st and unit_st.current_hp > 0 and unit_st.active_stance and unit_st.active_stance.stance_effect_type == "satyr_charm":
			unit_st.mech.satyr_charm_stacks += 4
			var _st_stacks: int = unit_st.mech.satyr_charm_stacks
			var _st_foe_team = _state.heroes_team if unit_st.is_enemy else _state.enemies_team
			for _st_foe in _st_foe_team:
				if _st_foe and _st_foe.current_hp > 0:
					_effects.add_debuff(_st_foe, BattleEffect.make("damage", -4, -1, "satyr_charm", &"satyr.charming_song"))
					# Локация «Сад»: при дебаффе на героя — +15 чистого урона (как у обычных дебаффов).
					if CombatManager.selected_location_id == Locations.GARDEN and not _st_foe.is_enemy:
						var _st_g_hp = _st_foe.current_hp
						_st_foe.take_damage(15)
						_events.add_log(Tr.f("  → [Сад] %s получает 15 чистого урона за дебафф песни. HP: %d → %d", [_st_foe.unit_name, _st_g_hp, _st_foe.current_hp]))
				_events.add_log(Tr.f("🎵 [Чарующая песня] %s: враги теряют ещё 4 атаки (всего -%d).", [unit_st.unit_name, _st_stacks]))

## Начало раунда: регенерация фантазии, величия и HP от предметов и сюжетных бонусов.
func _round_start_regeneration() -> void:
	# ═══ Предметы: пассивная регенерация фантазии в начале раунда ═══
	var _item_fantasy_regen: int = 0
	for hero_it in _state.heroes_team:
		if hero_it and hero_it.current_hp > 0:
			for item_it in hero_it.get_equipped_items():
				_item_fantasy_regen += item_it.fantasy_regen_per_turn
	# Сюжетный бонус до конца миссии (см. MissionOutcome.mission_fantasy_regen_per_turn_bonus).
	_item_fantasy_regen += MissionState.run.fantasy_regen_per_turn
	if _item_fantasy_regen != 0:
		var _fantasy_before: int = _state.current_fantasy
		_state.current_fantasy = clampi(_state.current_fantasy + _item_fantasy_regen, 0, _state.max_fantasy)
		if _state.current_fantasy != _fantasy_before:
			_events.add_log(Tr.f("✨ [Артефакты] Восстановление фантазии: %+d (%d → %d).", [_item_fantasy_regen, _fantasy_before, _state.current_fantasy]))

	# ═══ Предметы: пассивная регенерация величия и HP в начале раунда ═══
	for hero_reg in _state.heroes_team:
		if hero_reg == null or hero_reg.current_hp <= 0:
			continue
		var _item_majesty_regen: int = 0
		var _item_hp_regen_pct: float = 0.0
		for item_reg in hero_reg.get_equipped_items():
			_item_majesty_regen += item_reg.majesty_regen_per_turn
			_item_hp_regen_pct += item_reg.hp_regen_percent
		# Комбинации («Вечный цикл», «Живущие под солнцем»): HP в начале раунда.
		if hero_reg.combo_hp_per_round > 0 and hero_reg.current_hp < hero_reg.max_hp:
			var _ch_before: int = hero_reg.current_hp
			hero_reg.apply_stat_change("hp", hero_reg.combo_hp_per_round)
			_events.add_log(Tr.f("✦ [Комбинация] %s восстанавливает %d HP (%d → %d).", [hero_reg.unit_name, hero_reg.current_hp - _ch_before, _ch_before, hero_reg.current_hp]))
		# Баффы миссии «величие за ход» (BuffEntry.Stat.MAJESTY_PER_TURN, напр. бонус Осириса против немезиса).
		for _mr_eff in hero_reg.active_effects:
			if str(_mr_eff.stat) == "majesty_regen":
				_item_majesty_regen += int(_mr_eff.value)
		if _item_majesty_regen != 0:
			var _majesty_before: int = hero_reg.current_majesty
			hero_reg.modify_majesty(_item_majesty_regen)
			if hero_reg.current_majesty != _majesty_before:
				_events.add_log(Tr.f("✨ [Артефакт] %s: величие %+d (%d → %d).", [hero_reg.unit_name, _item_majesty_regen, _majesty_before, hero_reg.current_majesty]))
		if _item_hp_regen_pct != 0.0:
			var _hp_regen_amount := int(hero_reg.max_hp * _item_hp_regen_pct / 100.0)
			if _hp_regen_amount > 0:
				var _hp_before_reg = hero_reg.current_hp
				hero_reg.apply_stat_change("hp", _hp_regen_amount)
				if hero_reg.current_hp != _hp_before_reg:
					_events.add_log(Tr.f("✨ [Артефакт] %s восстанавливает %d HP (%d → %d).", [hero_reg.unit_name, _hp_regen_amount, _hp_before_reg, hero_reg.current_hp]))

## Артефакт «Красивый камень»: свободное место в отряде — призыв Булыжника.
## Комбинация «Живущие под солнцем»: чистый урон всем живым врагам в начале раунда.
func _round_start_combo_enemy_damage() -> void:
	var dmg: int = _state.combo_enemy_damage_per_round
	if dmg <= 0:
		return
	for enemy in _state.enemies_team.duplicate():
		if enemy == null or enemy.current_hp <= 0:
			continue
		var hp_before: int = enemy.current_hp
		enemy.take_damage(dmg)
		_events.add_log(Tr.f("✦ [Комбинация] %s получает %d чистого урона. HP: %d → %d", [enemy.unit_name, hp_before - enemy.current_hp, hp_before, enemy.current_hp]))
		if enemy.current_hp <= 0:
			_events.add_log(Tr.f("  → %s повержен!", enemy.unit_name))
			_unit_events.on_unit_killed(enemy)
			_formation.compact_team(_state.enemies_team)

func _round_start_beautiful_stone() -> void:
	# ═══ Артефакт «Красивый камень»: свободное место в отряде героев — призыв Булыжника ═══
	for hero_bs in _state.heroes_team:
		if hero_bs and hero_bs.current_hp > 0 and hero_bs.has_item_effect("beautiful_stone_summon_boulder"):
			_passives.summon_beautiful_stone_boulder()
			break

## Цербер «Трехголовый»: переключение числа ходов между раундами.
func _round_start_cerberus() -> void:
	# ═══ Цербер: «Трехголовый» — переключение числа ходов между раундами ═══
	# Ульта, применённая в прошлом раунде, даёт ТРИ хода в этом; после него число ходов возвращается.
	var _cb_seen: Dictionary = {}
	for unit_cb in _state.heroes_team + _state.enemies_team:
		# Большой юнит (Цербер) стоит в команде в двух клетках — обрабатываем один раз.
		if unit_cb == null or unit_cb.current_hp <= 0 or _cb_seen.has(unit_cb):
			continue
		_cb_seen[unit_cb] = true
		if unit_cb.mech.cerberus_three_active:
			unit_cb.actions_per_round = unit_cb.mech.cerberus_base_actions
			unit_cb.mech.cerberus_three_active = false
			_effects.remove_effect_id(unit_cb, "cerberus_three_headed")
		if unit_cb.mech.cerberus_three_pending:
			unit_cb.mech.cerberus_three_pending = false
			unit_cb.mech.cerberus_base_actions = unit_cb.actions_per_round
			unit_cb.actions_per_round = 3
			unit_cb.mech.cerberus_three_active = true
			_events.add_log(Tr.f("🐕 [Трехголовый] %s совершает три действия в этом раунде (величия за них не получает).", unit_cb.unit_name))

## Тик марок: сброс triggered_units, уменьшение rounds_left.
func _round_start_tick_marks() -> void:
	# Тик марок: сбрасываем triggered_units, уменьшаем rounds_left
	_marks.tick()
	_passives.apply_kappa_auras()
	_passives.apply_siren_evasion_auras()
	_passives.apply_mentor_accuracy_auras()

## Начало раунда: удача Шивы, Страдающая душа, ауры Ракшаса, сброс «Удара хаоса» Асуры, Мистический шут.
func _round_start_luck_and_auras() -> void:
	# Шива: в начале раунда базовая удача принимает случайное значение от 0 до 30%
	# (Дамару поднимает верхнюю границу до 50%)
	for unit in _state.heroes_team + _state.enemies_team:
		if unit and unit.current_hp > 0 and unit.special_effect_type == Mechanics.SHIVA_RANDOM_LUCK:
			var _shiva_cap = 0.50 if unit.has_item_effect("shiva_damaru_luck_cap_50") else 0.30
			unit.base_crit_chance = randf() * _shiva_cap
			_events.add_log(Tr.f("🎲 [Шива] %s: удача установлена на %d%%", [unit.unit_name, int(unit.base_crit_chance * 100)]))
	
	# ═══ АД — Страдающая душа: на позиции 1 получает +4 инициативы и +20 уклонения ═══
	for unit in _state.heroes_team + _state.enemies_team:
		if unit and unit.current_hp > 0 and unit.special_effect_type == Mechanics.SOUL_POSITION_BUFF:
			if unit.position_index == 0:
				unit.apply_stat_change("initiative", 4)
				unit.apply_stat_change("evasion", 20)
				unit.active_effects.append(BattleEffect.make("initiative", 4, 1, "soul_position", &"passive.tormented_soul"))
				unit.active_effects.append(BattleEffect.make("evasion", 20, 1, "soul_position", &"passive.tormented_soul"))
				_events.add_log(Tr.f("👻 [Страдающая душа] %s на позиции 1: +4 инициативы, +20 уклонения.", unit.unit_name))
	
	# ═══ ДЖУНГЛИ — Ракшас: пока жив, все противники теряют 10 удачи (aura) ═══
	for unit in _state.heroes_team + _state.enemies_team:
		if unit and unit.current_hp > 0 and unit.special_effect_type == Mechanics.RAKSHASA_CRIT_AURA:
			var _ra_foes = _state.heroes_team if unit.is_enemy else _state.enemies_team
			for _ra_f in _ra_foes:
				if _ra_f != null and _ra_f.current_hp > 0:
					_effects.add_debuff(_ra_f, BattleEffect.make("crit", -10, 1, "rakshasa_aura", &"passive.rakshasa"))
	# ═══ ДЖУНГЛИ — Ракшас: «Дисгармония» стойка — противники -10 удачи -10 точности пока активна ═══
	for unit in _state.heroes_team + _state.enemies_team:
		if unit and unit.current_hp > 0 and unit.active_stance != null and unit.active_stance.stance_effect_type == "rakshasa_disharmony":
			var _dh_foes = _state.heroes_team if unit.is_enemy else _state.enemies_team
			for _dh_f in _dh_foes:
				if _dh_f != null and _dh_f.current_hp > 0:
					_effects.add_debuff(_dh_f, BattleEffect.make("crit", -10, 1, "rakshasa_disharmony", &"rakshasa.disharmony"))
					_effects.add_debuff(_dh_f, BattleEffect.make("accuracy", -10, 1, "rakshasa_disharmony", &"rakshasa.disharmony"))
	# ═══ Асура: сброс временного переопределения удачи (asura_chaos) по истечении ═══
	for unit in _state.heroes_team + _state.enemies_team:
		if unit != null and unit.mech.chaos_crit_turns > 0:
			unit.mech.chaos_crit_turns -= 1

	# ═══ Замок — Мистический шут: +1% удачи за каждую недостающую единицу фантазии ═══
	for unit in _state.heroes_team + _state.enemies_team:
		if unit and unit.current_hp > 0 and unit.special_effect_type == Mechanics.JESTER_FANTASY_LUCK:
			# Удалить старый бонус удачи
			for _ji in range(unit.active_effects.size() - 1, -1, -1):
				if unit.active_effects[_ji].effect_id == "jester_fantasy_luck":
					var _old_val = unit.active_effects[_ji].value
					unit.crit_modifier -= float(_old_val) / 100.0
					unit.active_effects.remove_at(_ji)
			var _missing_fantasy := maxi(0, _state.max_fantasy - _state.current_fantasy)
			if _missing_fantasy > 0:
				unit.apply_stat_change("crit", _missing_fantasy)
				unit.active_effects.append(BattleEffect.make("crit", _missing_fantasy, -1, "jester_fantasy_luck", &"passive.jester"))
				_events.add_log(Tr.f("🃏 [Шут] %s: +%d%% удачи за %d недостающей фантазии.", [unit.unit_name, _missing_fantasy, _missing_fantasy]))

## Сброс счётчиков раунда: смерти (Рыцарь «Отважный удар»), заклинания.
func _round_start_reset_counters() -> void:
	# Сброс отслеживания смертей (Замок: Рыцарь «Отважный удар»)
	_state.heroes_died_this_round = false
	_state.enemies_died_this_round = false
	# Сброс заклинаний
	_state.spells_used_this_round = 0
	_state.max_spells_per_round = 2 if CombatManager.can_cast_two_spells() else 1

## Строит очередь ходов раунда. Юнит с несколькими ходами (actions_per_round > 1) стоит в
## очереди столько раз, сколько ходов ему осталось, — все копии подряд по одной инициативе.
## Юнит, чей ход идёт прямо сейчас (turn_open), уже вынут из очереди — его текущий ход
## не считается, чтобы пересборка очереди посреди хода (призыв и т.п.) не добавила лишний.
func _build_turn_order():
	_state.turn_order.clear()
	var _queue_units: Array = []
	var _queue_index: Dictionary = {}
	for u in _state.heroes_team + _state.enemies_team:
		# Большой юнит (is_large) стоит в команде сразу в двух клетках — в очередь он попадает один раз.
		if u and u.current_hp > 0 and not _queue_index.has(u):
			_queue_index[u] = _queue_units.size()
			_queue_units.append(u)
	# При равной инициативе — порядок команд; заодно копии одного юнита всегда идут подряд.
	_queue_units.sort_custom(func(a, b):
		if a.initiative != b.initiative:
			return a.initiative > b.initiative
		return _queue_index[a] < _queue_index[b]
	)
	for u in _queue_units:
		var copies: int = u.remaining_actions() - (1 if (u.turn_open and u == _state.active_unit) else 0)
		for _i in range(maxi(copies, 0)):
			_state.turn_order.append(u)

func recalculate_turn_order():
	_build_turn_order()
	_state.turn_order = _state.turn_order.filter(func(u): return not u.has_acted_this_round)

func _next_turn():
	if _state.waiting_for_player or not _state.battle_running:
		return
	
	while _state.turn_order.size() > 0:
		var next_unit = _state.turn_order[0]
		if next_unit == null or next_unit.current_hp <= 0 or next_unit.has_acted_this_round:
			_state.turn_order.pop_front()
		else:
			break
	
	if _state.turn_order.is_empty():
		if _outcome.check_battle_end():
			return
		start_new_round()
		return
	
	_state.active_unit = _state.turn_order.pop_front()
	_state.active_unit.turn_open = true
	_state.active_unit.combo_extra_action_used = false
	_state.turn_serial += 1
	_state.duna_turn_heal = 0
	
	if _state.active_unit.current_hp <= 0:
		_next_turn.call_deferred()
		return
	
	_trigger_jaw_mark()
	
	# Триггер стойки может сам закончить бой (последний противник погиб) — тогда
	# _check_battle_end() обнуляет active_unit, поэтому стойку снимаем через локальную ссылку.
	var turn_unit: Combatant = _state.active_unit
	# === Стойка с эффектом: срабатывание в начале хода владельца (см. _trigger_stance_at_turn_start) ===
	if _state.active_unit.active_stance != null:
		var set = _state.active_unit.active_stance.stance_effect_type
		if set == "thunder_wrath":
			# Ждём все 5 ударов: раньше серия шла «в фоне», ход Зевса начинался после
			# первого удара, и вспышки/урон остальных приходили вразнобой с ходом.
			await _passives.trigger_thunder_wrath(_state.active_unit)
			turn_unit.break_stance()
			if _turn_aborted():
				return
		else:
			_trigger_stance_at_turn_start(set, turn_unit)

	if _turn_aborted():
		return
	# === Кентавр: «Подавляющий обстрел» — враг, получивший ход, получает урон ===
	_passives.trigger_centaur_suppressive_fire(_state.active_unit)
	if _turn_aborted():
		return
	if _state.active_unit.current_hp <= 0:
		_next_turn.call_deferred()
		return

	# === Оборотень: «Засада» — следующий враг, совершивший действие, получает урон ===
	_passives.trigger_oboroten_ambush(_state.active_unit)
	if _turn_aborted():
		return
	if _state.active_unit.current_hp <= 0:
		_next_turn.call_deferred()
		return
	
	# === Марки: срабатывание "once" в начале хода владельца ===
	_marks.trigger_once_for_caster(_state.active_unit)
	if _turn_aborted():
		return
	
	# === Марки: срабатывание "persistent" в начале хода юнита стоящего на марке ===
	_marks.trigger_persistent_for_unit(_state.active_unit)
	if _turn_aborted():
		return
	
	# === Neverending Storm: удар 60% за каждую метку в начале хода ===
	await _passives.trigger_storm_marks(_state.active_unit)
	if _turn_aborted():
		return
	
	_turn_start_unit_effects()

	# Марки могли убить владельца хода (например, персистентная марка на его позиции)
	# ещё до того, как ему дали действовать — без этой проверки waiting_for_player
	# взводился бы для уже мёртвого юнита, и все следующие ходы молча блокировались бы.
	if _state.active_unit.current_hp <= 0:
		_next_turn.call_deferred()
		return

	# Подсветка HP-бара юнита, чей сейчас ход.
	_events.active_highlight_changed.emit()

	if _state.active_unit.is_stunned:
		_events.add_log(Tr.f("%s оглушён и пропускает ход.", _state.active_unit.unit_name))
		finish_unit_turn.call_deferred(_state.active_unit)
		return

	# Снимок эффектов на начало хода: эффекты, наложенные на себя в этом ходе,
	# не должны терять длительность за ход наложения (правило «ход наложения не считается»).
	_state.active_unit.snapshot_turn_start_effects()

	if _state.is_player_hero(_state.active_unit):
		_state.last_turn_was_hero = true
		_state.waiting_for_player = true
		_events.player_turn_started.emit(_state.active_unit)
	else:
		# Небольшая пауза именно на переходе "бог → враг" (не враг → враг), чтобы
		# действие противника не читалось как мгновенное продолжение хода бога.
		if _state.last_turn_was_hero:
			_state.last_turn_was_hero = false
			await _scene.battle_wait(BattleScene.HERO_TO_ENEMY_TURN_DELAY_SEC)
			if not _state.battle_running:
				return
		_events.add_log(Tr.f("Ход врага: %s", _state.active_unit.unit_name))
		_run_enemy_turn(_state.active_unit)


## Угорь: метка челюсти — отложенная атака 100% урона в начале следующего хода владельца.
func _trigger_jaw_mark() -> void:
	# ═══ Угорь: метка челюсти — отложенная атака 100% в начале след. хода ═══
	if _state.active_unit.jaw_mark_target != null:
		var _jm_target = _state.active_unit.jaw_mark_target
		_state.active_unit.jaw_mark_target = null
		if _jm_target and _jm_target.current_hp > 0 and _state.active_unit.current_hp > 0:
			var _jm_dmg = _state.active_unit.damage
			var _jm_hp_b = _jm_target.current_hp
			_jm_target.take_damage(_jm_dmg)
			_events.add_log(Tr.f("🦈 [Метка челюсти] %s наносит %d урона %s. HP: %d → %d", [_state.active_unit.unit_name, _jm_dmg, _jm_target.unit_name, _jm_hp_b, _jm_target.current_hp]))
			if _jm_target.current_hp <= 0:
				_events.add_log(Tr.f("  → %s повержен меткой челюсти!", _jm_target.unit_name))
				_unit_events.on_unit_killed(_jm_target)
				var _jm_team = _state.heroes_team if not _jm_target.is_enemy else _state.enemies_team
				_formation.compact_team(_jm_team)

## Начало хода: лечение Посейдона за баффы, потеря HP от Пера феникса.
func _turn_start_unit_effects() -> void:
	# === Посейдон: лечение за каждый уникальный бафф в начале хода ===
	if _state.active_unit.special_effect_type == Mechanics.POSEIDON_BUFF_HEAL:
		_passives.trigger_poseidon_heal(_state.active_unit)

	# ═══ Перо феникса: -5% максимального здоровья в начале хода носителя ═══
	if _state.active_unit.has_item_effect("phoenix_feather") and _state.active_unit.current_hp > 0:
		var _pf_dmg := int(_state.active_unit.max_hp * 0.05)
		if _pf_dmg > 0:
			var _pf_hp_b = _state.active_unit.current_hp
			_state.active_unit.take_damage(_pf_dmg)
			_events.add_log(Tr.f("🔥 [Перо феникса] %s теряет %d HP в начале хода (%d → %d).", [_state.active_unit.unit_name, _pf_dmg, _pf_hp_b, _state.active_unit.current_hp]))

## Стойки, срабатывающие в начале хода владельца: stance_effect_type → обработчик.
## После срабатывания стойка снимается,
## кроме KEEP_STANCE_AT_TURN_START; BREAK_ONLY_AT_TURN_START — стойка просто снимается
## (её эффект действовал «до следующего хода»). Стойки вне этих списков в начале хода
## ничего не делают. «Гнев Бога Грома» — отдельно в _next_turn: он ждёт все 5 ударов.
func _stance_turn_start_handlers() -> Dictionary[String, Callable]:
	if _stance_handlers_cache.is_empty():
		_stance_handlers_cache = {
			"indigo_hunt_stance": _stance_indigo_hunt_stance,
			"filibuster_double_hit": _stance_filibuster_double_hit,
			"bombardment_stance": _stance_bombardment_stance,
			"set_true_king": _stance_set_true_king,
			"loki_ragnarok": _stance_loki_ragnarok,
			"odin_foresight": _stance_odin_foresight,
			"oni_flaming_rain": _stance_oni_flaming_rain,
			"titan_born_to_battle": _stance_titan_born_to_battle,
			"immortal_my_battle_not_over": _stance_immortal_my_battle_not_over,
			"sphinx_statue_form": _stance_sphinx_statue_form,
			"scarab_bury_in_sand": _stance_scarab_bury_in_sand,
			"ra_sun_glory": _stance_ra_sun_glory,
			"nightmare_unforgettable": _stance_nightmare_unforgettable,
			"lava_boar_heart": _stance_lava_boar_heart,
			"kirin_lightning_dodge": _stance_kirin_lightning_dodge,
			"sea_power_stance": _stance_sea_power_stance,
			"warrior_of_day_stance": _stance_warrior_of_day_stance,
			"warrior_of_night_stance": _stance_warrior_of_night_stance,
			"pegasus_arrow_rain": _stance_pegasus_arrow_rain,
			"jester_deadly_strike": _stance_jester_deadly_strike,
			"wizard_armageddon": _stance_wizard_armageddon,
			"smith_forge": _stance_smith_forge,
			"giant_ceiling": _stance_giant_ceiling,
		}
	return _stance_handlers_cache

var _stance_handlers_cache: Dictionary[String, Callable] = {}

const KEEP_STANCE_AT_TURN_START: Array[String] = ["odin_foresight"]
const BREAK_ONLY_AT_TURN_START: Array[String] = [
	"koschei_immortal",
	"titan_indestructible",
	"novice_training",
	"hoplite_shield_wall",
	"centaur_suppressive_fire",
	"princess_in_trouble",
	"knight_magic_supremacy",
	"guardsman_halt",
]

func _trigger_stance_at_turn_start(stance_type: String, turn_unit: Combatant) -> void:
	var handler: Callable = _stance_turn_start_handlers().get(stance_type, Callable())
	if handler.is_valid():
		handler.call()
	elif not BREAK_ONLY_AT_TURN_START.has(stance_type):
		return
	if not KEEP_STANCE_AT_TURN_START.has(stance_type):
		turn_unit.break_stance()

func _stance_indigo_hunt_stance() -> void:
	_passives.trigger_indigo_hunt_stance(_state.active_unit)

func _stance_filibuster_double_hit() -> void:
	_passives.trigger_filibuster_double_hit(_state.active_unit)

func _stance_bombardment_stance() -> void:
	_passives.trigger_bombardment_stance(_state.active_unit)

func _stance_set_true_king() -> void:
	_passives.trigger_set_true_king(_state.active_unit)

func _stance_loki_ragnarok() -> void:
	_passives.trigger_loki_ragnarok(_state.active_unit)

func _stance_odin_foresight() -> void:
	# Не прерываем стойку — баффы обновляются каждый ход, пока её не собьют движением/станом.
	_passives.refresh_odin_foresight_aura(_state.active_unit)

func _stance_oni_flaming_rain() -> void:
	_passives.trigger_oni_flaming_rain(_state.active_unit)

func _stance_titan_born_to_battle() -> void:
	_passives.trigger_titan_born_to_battle(_state.active_unit)

func _stance_immortal_my_battle_not_over() -> void:
	_passives.trigger_immortal_my_battle_not_over(_state.active_unit)

func _stance_sphinx_statue_form() -> void:
	_passives.trigger_sphinx_statue_form(_state.active_unit)

func _stance_scarab_bury_in_sand() -> void:
	_passives.trigger_scarab_bury_in_sand(_state.active_unit)

func _stance_ra_sun_glory() -> void:
	_passives.trigger_ra_sun_glory(_state.active_unit)

func _stance_nightmare_unforgettable() -> void:
	# Кошмар: в начале след хода получает щит от смерти (эффект на 1 ход)
	_state.active_unit.active_effects.append(BattleEffect.make("invulnerable", 0, 1, "nightmare_death_shield", &"nightmare.unforgettable"))
	_events.add_log(Tr.f("😈 [Кошмар] %s: щит от смерти активирован на 1 ход.", _state.active_unit.unit_name))

func _stance_lava_boar_heart() -> void:
	# Восстановление 10% HP + увеличение отскока пассивки на 5%
	var _lb_heal := int(_state.active_unit.max_hp * 0.10)
	if _lb_heal > 0:
		var _lb_hp_before = _state.active_unit.current_hp
		_state.active_unit.apply_stat_change("hp", _lb_heal)
		_events.add_log(Tr.f("🔥 [Горячее сердце] %s восстанавливает %d HP (%d → %d).", [_state.active_unit.unit_name, _lb_heal, _lb_hp_before, _state.active_unit.current_hp]))
	var _warm_stacks := 0
	for e in _state.active_unit.active_effects:
		if e.effect_id == "lava_boar_warm_heart_stack":
			_warm_stacks += 1
	_state.active_unit.active_effects.append(BattleEffect.make("trigger_marker", 0, -1, "lava_boar_warm_heart_stack"))
	_events.add_log(Tr.f("🔥 [Горячее сердце] %s: отражение урона усилено (%d%%).", [_state.active_unit.unit_name, 10 + _warm_stacks * 5 + 5]))

func _stance_kirin_lightning_dodge() -> void:
	# +1 инициатива навсегда
	_state.active_unit.apply_stat_change("initiative", 1)
	_state.active_unit.active_effects.append(BattleEffect.make("initiative", 1, -1, "kirin_lightning_init", &"kirin.lightning_fast"))
	_events.add_log(Tr.f("⚡ [Быстрый как молния] %s: +1 инициативы (итого %d).", [_state.active_unit.unit_name, _state.active_unit.initiative]))

func _stance_sea_power_stance() -> void:
	var _sp_team = _state.enemies_team if _state.active_unit.is_enemy else _state.heroes_team
	for _sp_ally in _sp_team:
		if _sp_ally and _sp_ally.current_hp > 0:
			_sp_ally.apply_stat_change("damage", 20)
			_sp_ally.active_effects.append(BattleEffect.make("damage", 20, 1, "sea_power_buff", &"mermaid_sorceress.sea_power"))
	_events.add_log(Tr.f("🌊 [Сила моря] Все союзники %s: +20 урона на 1 ход.", _state.active_unit.unit_name))

func _stance_warrior_of_day_stance() -> void:
	_state.active_unit.apply_stat_change("max_hp", 10)
	_state.active_unit.current_hp += 10
	_state.active_unit.apply_stat_change("armor", 10)
	_state.active_unit.active_effects.append(BattleEffect.make("armor", 10, 3, "warrior_of_day_armor", &"golden_valkerie.warrior_of_day"))
	_state.active_unit.apply_stat_change("evasion", 10)
	_state.active_unit.active_effects.append(BattleEffect.make("evasion", 10, 3, "warrior_of_day_evasion", &"golden_valkerie.warrior_of_day"))
	_events.add_log(Tr.f("☀ [Воин дня] %s: +10 макс. HP, +10 брони и +10 уклонения на 3 хода.", _state.active_unit.unit_name))

func _stance_warrior_of_night_stance() -> void:
	_state.active_unit.apply_stat_change("damage", 10)
	_state.active_unit.active_effects.append(BattleEffect.make("damage", 10, 3, "warrior_of_night_damage", &"silver_valkerie.warrior_of_night"))
	_state.active_unit.apply_stat_change("accuracy", 10)
	_state.active_unit.active_effects.append(BattleEffect.make("accuracy", 10, 3, "warrior_of_night_accuracy", &"silver_valkerie.warrior_of_night"))
	_state.active_unit.apply_stat_change("crit", 10)
	_state.active_unit.active_effects.append(BattleEffect.make("crit", 10, 3, "warrior_of_night_crit", &"silver_valkerie.warrior_of_night"))
	_events.add_log(Tr.f("🌙 [Воин ночи] %s: +10 урона, +10 точности и +10 удачи на 3 хода.", _state.active_unit.unit_name))

func _stance_pegasus_arrow_rain() -> void:
	var _ar_foe_team = _state.heroes_team if _state.active_unit.is_enemy else _state.enemies_team
	for _ar_foe in _ar_foe_team:
		if _ar_foe and _ar_foe.current_hp > 0:
			var _ar_dmg := int(_state.active_unit.damage * 0.8)
			var _ar_hp_b = _ar_foe.current_hp
			_ar_foe.take_damage(_ar_dmg)
			_events.add_log(Tr.f("🏹 [Дождь стрел] %s наносит %d урона %s. HP: %d → %d", [_state.active_unit.unit_name, _ar_dmg, _ar_foe.unit_name, _ar_hp_b, _ar_foe.current_hp]))

## ═══ Замок — Шут: «Смертельный удар» — атака случайного врага на 60% HP ═══
func _stance_jester_deadly_strike() -> void:
	var _ds_foe_team = _state.heroes_team if _state.active_unit.is_enemy else _state.enemies_team
	var _ds_targets: Array = []
	for _ds_foe in _ds_foe_team:
		if _ds_foe and _ds_foe.current_hp > 0:
			_ds_targets.append(_ds_foe)
	if not _ds_targets.is_empty():
		var _ds_target = _ds_targets.pick_random()
		var _ds_dmg := int(_ds_target.current_hp * 0.6)
		var _ds_hp_b = _ds_target.current_hp
		_ds_target.take_damage(_ds_dmg)
		_events.add_log(Tr.f("🃏 [Смертельный удар] %s наносит %d урона %s (60%% текущего HP). HP: %d → %d", [_state.active_unit.unit_name, _ds_dmg, _ds_target.unit_name, _ds_hp_b, _ds_target.current_hp]))
		if _ds_target.current_hp <= 0:
			_events.add_log(Tr.f("  → %s повержен смертельным ударом!", _ds_target.unit_name))
			_ds_target.killed_by = _state.active_unit
			_unit_events.on_unit_killed(_ds_target)
			var _ds_team = _state.heroes_team if not _ds_target.is_enemy else _state.enemies_team
			_formation.compact_team(_ds_team)

## ═══ Замок — Волшебник: «Армагеддон» — 0.8 урона всем остальным юнитам ═══
func _stance_wizard_armageddon() -> void:
	for _ag_unit in _state.heroes_team + _state.enemies_team:
		if _ag_unit and _ag_unit.current_hp > 0 and _ag_unit != _state.active_unit:
			var _ag_dmg := int(_state.active_unit.damage * 0.8)
			var _ag_hp_b = _ag_unit.current_hp
			_ag_unit.take_damage(_ag_dmg)
			_events.add_log(Tr.f("☄️ [Армагеддон] %s наносит %d урона %s. HP: %d → %d", [_state.active_unit.unit_name, _ag_dmg, _ag_unit.unit_name, _ag_hp_b, _ag_unit.current_hp]))
			if _ag_unit.current_hp <= 0:
				_events.add_log(Tr.f("  → %s повержен Армагеддоном!", _ag_unit.unit_name))
				_ag_unit.killed_by = _state.active_unit
				_unit_events.on_unit_killed(_ag_unit)
				var _ag_team = _state.heroes_team if not _ag_unit.is_enemy else _state.enemies_team
				_formation.compact_team(_ag_team)

## ═══ Туннели — Дварф-кузнец: «Ковать железо» — жетон ковки ═══
func _stance_smith_forge() -> void:
	_state.active_unit.mech.smith_forge_tokens += 1
	var _forge_tokens: int = _state.active_unit.mech.smith_forge_tokens
	_events.add_log(Tr.f("🔨 [Ковать железо] %s: получен жетон ковки (всего: %d).", [_state.active_unit.unit_name, _forge_tokens]))

## ═══ Туннели — Великан воин: «Обрушить потолок» — 0.7 урона всем врагам + -10 брони ═══
func _stance_giant_ceiling() -> void:
	var _gc_foe_team = _state.heroes_team if _state.active_unit.is_enemy else _state.enemies_team
	for _gc_foe in _gc_foe_team:
		if _gc_foe and _gc_foe.current_hp > 0:
			var _gc_dmg := int(_state.active_unit.damage * 0.7)
			var _gc_hp_b = _gc_foe.current_hp
			_gc_foe.take_damage(_gc_dmg)
			_events.add_log(Tr.f("⛰️ [Обрушить потолок] %s наносит %d урона %s. HP: %d → %d", [_state.active_unit.unit_name, _gc_dmg, _gc_foe.unit_name, _gc_hp_b, _gc_foe.current_hp]))
			_effects.add_debuff(_gc_foe, BattleEffect.make("armor", -10, -1, "giant_ceiling_armor", &"stone_giant_warrior.fall_the_ceiling"))
			if _gc_foe.current_hp <= 0:
				_events.add_log(Tr.f("  → %s повержен обрушенным потолком!", _gc_foe.unit_name))
				_gc_foe.killed_by = _state.active_unit
				_unit_events.on_unit_killed(_gc_foe)
				var _gc_team = _state.heroes_team if not _gc_foe.is_enemy else _state.enemies_team
				_formation.compact_team(_gc_team)

## Марки, стойки и пассивки начала хода могут сами закончить бой: _check_battle_end()
## тогда выключает battle_running и обнуляет active_unit — продолжать ход нельзя.
func _turn_aborted() -> bool:
	return not _state.battle_running or _state.active_unit == null

func _run_enemy_turn(monster: Combatant) -> void:
	if not _state.battle_running or monster == null:
		return
	if monster.current_hp <= 0:
		_next_turn.call_deferred()
		return
	# Пауза между ходами (ENEMY_TURN_DELAY_SEC) отсчитывается от начала действия врага
	# в реальном времени и идёт ОДНОВРЕМЕННО со звуком/вспышкой удара (пауза боя). Раньше
	# пауза начиналась только после звука, и ход врага растягивался до «звук + пауза» (до ~3,5 с).
	var _action_started_msec: int = Time.get_ticks_msec()
	var decision := _ai.get_ai_decision(monster)
	if decision.is_action():
		var _used_ability: AbilityResource = decision.ability
		if _used_ability.majesty_cost > 0:
			monster.modify_majesty(-_targeting.effective_majesty_cost(monster, _used_ability))
		_abilities.use_ability(monster, decision.target, _used_ability)
	else:
		_events.add_log(Tr.f("%s не нашёл подходящего действия и пропускает ход.", monster.unit_name))
	var _serial_at_start: int = _state.turn_serial
	# Бой уже покинут (смена сцены во время хода врага) — дерева нет, ждать нечего.
	if not _scene.is_inside_tree():
		return
	# Ждём, пока доиграет звук/вспышка удара…
	await _scene.wait_while_paused()
	if not _scene.is_inside_tree():
		return
	# …и только остаток паузы между ходами, который звук не покрыл.
	await _scene.battle_wait(_remaining_enemy_turn_delay(_action_started_msec))
	if not _state.battle_running or _serial_at_start != _state.turn_serial:
		return
	finish_unit_turn(monster)

## Сколько ещё (в секундах игрового времени) ждать после действия врага и его звука:
## ENEMY_TURN_DELAY_SEC минус уже прошедшее с начала действия время.
func _remaining_enemy_turn_delay(action_started_msec: int) -> float:
	if RealTimeWait.is_automated():
		return BattleScene.ENEMY_TURN_DELAY_SEC
	var speed: float = maxf(0.01, GameSettings.battle_speed)
	var elapsed_game: float = float(Time.get_ticks_msec() - action_started_msec) / 1000.0 * speed
	return maxf(0.05, BattleScene.ENEMY_TURN_DELAY_SEC - elapsed_game)

func on_wait_button_pressed():
	if _scene._is_battle_paused():
		return
	if _state.active_unit == null or _state.active_unit.has_acted_this_round:
		return
	if not _state.waiting_for_player or not _state.is_player_hero(_state.active_unit):
		return
	_info.clear_pinned_unit_info()
	_hud.hide_ability_controls()
	_defer_active_unit_turn()
	_state.waiting_for_player = false
	_scene.waiting_for_target = false
	_scene.selected_ability = null
	_next_turn.call_deferred()

func on_skip_turn_pressed():
	if _scene._is_battle_paused():
		return
	if _state.active_unit == null:
		return
	if not _state.waiting_for_player or not _state.is_player_hero(_state.active_unit):
		return
	_hud.hide_ability_controls()
	_events.add_log(Tr.f("%s пропускает ход.", _state.active_unit.unit_name))
	finish_unit_turn(_state.active_unit)

func _defer_active_unit_turn():
	var unit = _state.active_unit
	# Ход отложен, а не завершён: его место занимает копия в очереди ниже, поэтому turn_open
	# снимаем (иначе пересборка очереди «съела» бы один ход). Из очереди самого юнита здесь
	# ничего не удаляем: у юнита с несколькими ходами там лежат его СЛЕДУЮЩИЕ ходы.
	unit.turn_open = false
	unit.wait_action()
	unit.round_wait_stamp = _state.wait_counter
	_state.wait_counter += 1
	
	# Кто ждал позже (больший номер) — ходит раньше среди «ждущих»
	var insert_at = _state.turn_order.size()
	for i in range(_state.turn_order.size()):
		var queued = _state.turn_order[i]
		if queued.round_wait_stamp >= 0 and queued.round_wait_stamp < unit.round_wait_stamp:
			insert_at = i
			break
	_state.turn_order.insert(insert_at, unit)
	
	_events.add_log(Tr.f("%s ждёт — ход перенесён в конец очереди (позиция %d из %d).", [
		unit.unit_name, insert_at + 1, _state.turn_order.size()
	]))

## after_action — бог только что применил способность: перед следующим ходом пауза
## (HERO_AFTER_ACTION_DELAY_SEC после того, как доиграют звук и вспышка удара), чтобы
## игрок успел увидеть цифры урона и лечения. Пропуск хода и «Ждать» паузы не дают.
func finish_unit_turn(unit: Combatant, after_action: bool = false):
	_events.unit_info_cleared.emit()
	if unit == null:
		_state.waiting_for_player = false
		_next_turn.call_deferred()
		return
	# Идемпотентность: если для этого юнита ход уже завершался в этом раунде (гонка
	# между ожидающей AI-корутиной и случайным повторным кликом — см. баг-репорт про
	# "боги ходят сами"), повторный вызов не должен снова тикать эффекты/двигать очередь.
	if unit.has_acted_this_round or not unit.turn_open:
		return
	# Комбинация «Странствия Ронина»: после первого действия — второе в этом же ходу.
	if after_action and unit.combo_double_action and not unit.combo_extra_action_used and unit.current_hp > 0 \
			and _state.battle_running and _state.is_player_hero(unit) and not unit.is_stunned:
		unit.combo_extra_action_used = true
		_events.add_log(Tr.f("✦ [Комбинация] %s действует ещё раз в этом ходу!", unit.unit_name))
		_state.waiting_for_player = true
		_events.player_turn_started.emit(unit)
		return
	unit.tick_effects()
	if unit.current_hp <= 0:
		_events.add_log(Tr.f("☠ %s погибает от периодического урона в конце хода.", unit.unit_name))
		_unit_events.on_unit_killed(unit)
		_formation.compact_team(_state.heroes_team if not unit.is_enemy else _state.enemies_team)
	# ═══ Трезубец Посейдона: в конце хода +7 к случайной характеристике на 1 ход ═══
	if unit.current_hp > 0 and unit.has_item_effect("poseidon_trident_end_turn_buff"):
		var _pt_stats = ["damage", "armor", "accuracy", "evasion", "initiative"]
		var _pt_stat = _pt_stats.pick_random()
		unit.apply_stat_change(_pt_stat, 7)
		unit.active_effects.append(BattleEffect.make(_pt_stat, 7, 1, "poseidon_trident_buff", &"item.poseidon_trident"))
		_events.add_log(Tr.f("🔱 [Трезубец Посейдона] %s получает +7 к «%s» на 1 ход.", [unit.unit_name, _pt_stat]))
	# ═══ Туннели — Голем: в конце хода +5 урона, +3 брони (навсегда) ═══
	if unit.current_hp > 0 and unit.special_effect_type == Mechanics.GOLEM_END_TURN_GROWTH:
		var _g_mult = 2 if unit.mech.golem_double_passive else 1
		unit.apply_stat_change("damage", 5 * _g_mult)
		unit.apply_stat_change("armor", 3 * _g_mult)
		if unit.mech.golem_double_passive:
			unit.mech.golem_double_passive = false
			_events.add_log(Tr.f("🪨 [Рост x2] %s: +%d урона, +%d брони («Вперёд» удвоил пассивку).", [unit.unit_name, 5 * _g_mult, 3 * _g_mult]))
		else:
			_events.add_log(Tr.f("🪨 [Рост] %s: +5 урона, +3 брони (навсегда).", unit.unit_name))
	# Дану: в конце своего хода получает +урон на 1 ход = половина всего HP, восстановленного кому-либо за её ход
	if unit.current_hp > 0 and unit.special_effect_type == Mechanics.DUNA_HEAL_DAMAGE and _state.duna_turn_heal > 0:
		var _dh_buff := int(_state.duna_turn_heal / 2)
		if _dh_buff > 0:
			var _dh_duration = _abilities.compute_effect_duration(unit, unit, 3, false)
			unit.apply_stat_change("damage", _dh_buff)
			unit.active_effects.append(BattleEffect.make("damage", _dh_buff, _dh_duration, "duna_heal_damage", &"passive.danu"))
			_events.add_log(Tr.f("🌿 [Дану] %s восстановила %d HP за ход → +%d урона на %d хода.", [unit.unit_name, _state.duna_turn_heal, _dh_buff, _dh_duration]))
		_state.duna_turn_heal = 0
	_scene.notify_units_changed()
	# Ход завершён; has_acted_this_round ставится только после последнего хода раунда
	# (у обычного юнита с одним ходом — сразу).
	unit.actions_taken_this_round += 1
	unit.turn_open = false
	if unit.actions_taken_this_round >= unit.actions_per_round:
		unit.has_acted_this_round = true
	_state.waiting_for_player = false
	_scene.waiting_for_target = false
	_scene._waiting_for_spell_target = false
	_scene._selected_spell = null
	_events.targeting_cleared.emit()
	if _outcome.check_battle_end():
		return
	if after_action and _state.is_player_hero(unit):
		await _scene.wait_while_paused()
		await _scene.battle_wait(BattleScene.HERO_AFTER_ACTION_DELAY_SEC)
		if not _state.battle_running or not _scene.is_inside_tree():
			return
	_next_turn.call_deferred()
