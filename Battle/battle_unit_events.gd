extends RefCounted
class_name BattleUnitEvents

## Реакции на события юнитов: урон, лечение, смерть/убийство, щиты воскрешения, сбитая стойка.
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _effects: BattleEffects:
	get: return _scene.effects
var _events: BattleEvents:
	get: return _scene.events
var _formation: BattleFormation:
	get: return _scene.formation

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

## Наносит урон цели и помечает его критическим (для всплывающих чисел), если is_crit.
func deal_damage(target: Combatant, amount: int, is_crit: bool = false) -> void:
	if is_crit:
		target.pending_crit = true
	target.take_damage(amount)
	# Шива «Карма»: отражение и копирование дебаффов обрабатываются в блоке реакций _use_ability

## Урон юниту: вспышку на спрайте показывает презентер; статистика миссии.
func on_unit_damaged(_amount: int, unit: Combatant):
	if unit == null:
		return
	_events.unit_damaged.emit(unit)
	_track_mission_damage_stats(unit, _amount)

## Статистика урона за миссию (см. MissionState.run.hero_battle_stats), для итогового
## экрана после её завершения. «Получено» — считаем прямо на пострадавшем боге.
## «Нанесено» — приписываем текущему активному юниту хода, если это бог, а урон
## получил враг (эвристика: не проходит per-source атрибуцию через все точки
## take_damage(), но верно покрывает подавляющее большинство реального урона —
## прямые попадания способностей/ульт/заклинаний — и не путает урон себе/от эффектов).
func _track_mission_damage_stats(unit: Combatant, amount: int) -> void:
	if not CombatManager.battle.from_mission or unit == null or amount <= 0:
		return
	if not unit.is_enemy and unit.source_resource_path != "":
		MissionState.add_hero_damage_taken(unit.source_resource_path, amount)
	elif unit.is_enemy and _state.active_unit != null and not _state.active_unit.is_enemy and _state.active_unit.source_resource_path != "":
		MissionState.add_hero_damage_dealt(_state.active_unit.source_resource_path, amount)

## Учёт исцеления за миссию (см. MissionState.run.hero_battle_stats) — только для героев,
## считаем прямо на исцелённом боге (кто вылечил — не различаем, как и с уроном выше).
func on_unit_healed(amount: int, unit: Combatant) -> void:
	if not CombatManager.battle.from_mission or unit == null or amount <= 0:
		return
	if not unit.is_enemy and unit.source_resource_path != "":
		MissionState.add_hero_damage_healed(unit.source_resource_path, amount)

## Подстраховка на случай, если какой-то конкретный источник урона забудет вручную
## вызвать on_unit_killed()/_compact_team()/_check_battle_end() (см. Combatant.died,
## эмитится один раз при первом падении HP до 0). Намеренно НЕ вызывает
## _compact_team()/_check_battle_end() отсюда — died эмитится синхронно изнутри
## take_damage(), а вызывающий код по всему файлу часто ещё держит в работе
## индексы/итераторы по heroes_team/enemies_team, которые компоновка команды
## могла бы сломать. on_unit_killed() же безопасен: он не меняет сами массивы
## команд, только очередь ходов, визуал и «кладбище» — и теперь идемпотентен.
func on_unit_died(unit: Combatant) -> void:
	on_unit_killed(unit)

## Щит «вместо смерти» спас бойца (Combatant.death_prevented, см. DeathGuards).
func on_death_prevented(kind: StringName, unit: Combatant) -> void:
	match kind:
		DeathGuards.PHOENIX_FEATHER:
			_events.add_log(Tr.f("🔥 [Перо феникса] %s: гибель предотвращена, здоровье полностью восстановлено!", unit.unit_name))
		DeathGuards.KOSCHEI_LIFE_CHARGE:
			_events.add_log(Tr.f("💀 [Кощей] %s теряет 1 заряд жизни (осталось: %d). HP восстановлено до %d.", [unit.unit_name, unit.life_charges, unit.current_hp]))
		DeathGuards.IMMORTAL_SHIELD:
			_events.add_log(Tr.f("🛡 [Щит смерти] %s: восстанавливает полное HP (%d) вместо гибели!", [unit.unit_name, unit.current_hp]))
	_scene.notify_units_changed()

## Стойки, чей эффект наложен не только на самого юнита, а на всю его команду —
## при прерывании/окончании стойки эффект нужно снять со всех, не только с юнита,
## у которого была стойка (combatant.gd::break_stance() снимает только свои эффекты).
func on_unit_stance_broken(stance_effect_type: String, unit: Combatant) -> void:
	if stance_effect_type == "duna_harmony":
		var team: Array = _state.enemies_team if unit.is_enemy else _state.heroes_team
		for ally in team:
			if ally:
				ally._strip_effects_by_source(&"danu.duna_ab4")
		_scene.notify_units_changed()

## Вызывается при смерти юнита. Обрабатывает пассивки, зависящие от убийства.
func on_unit_killed(victim: Combatant, log_lines: Array = []):
	# Идемпотентность: обычный код и подстраховка через сигнал died могут оба
	# попытаться обработать одну и ту же смерть — разово-смертные пассивки
	# (Банши, проклятие Принцессы и т.п.) не должны сработать дважды.
	if victim.death_processed:
		return
	victim.death_processed = true
	_death_castle_reactions(victim, log_lines)

	_death_bookkeeping(victim)

	_death_opposing_team_reactions(victim, log_lines)
	
	_death_ally_reactions(victim, log_lines)
	# Арт погибшего убирается со сцены, чтобы он не перекрывал живых юнитов.
	_events.unit_visual_removed.emit(victim)
	# Убираем погибшего из очереди ходов и обновляем полосу.
	_state.turn_order = _state.turn_order.filter(func(u): return u != victim)
	_events.turn_order_changed.emit()


## Смерть бойца, Замок: смерти раунда (Рыцарь «Отважный удар»), убийца (Стражник, Принцесса),
## предсмертное проклятие Принцессы.
func _death_castle_reactions(victim: Combatant, log_lines: Array) -> void:
	# Замок: трекинг смертей в этом раунде (Рыцарь «Отважный удар»)
	if victim.is_enemy:
		_state.enemies_died_this_round = true
	else:
		_state.heroes_died_this_round = true

	# Замок: отметить убийцу (Стражник, Принцесса)
	if victim.killed_by != null and victim.killed_by.current_hp > 0:
		if victim.is_enemy:
			victim.killed_by.has_killed_hero = true
		else:
			victim.killed_by.has_killed_enemy = true

	# ═══ Замок — Принцесса: предсмертное проклятие убийцы ═══
	if victim.special_effect_type == Mechanics.PRINCESS_DEATH_CURSE and victim.killed_by != null and victim.killed_by.current_hp > 0:
		var _killer = victim.killed_by
		var _armor_loss := maxi(1, int(_killer.armor * 0.15))
		_effects.add_debuff(_killer, BattleEffect.make("armor", -_armor_loss, -1, "princess_death_curse", &"passive.princess_death_curse"))
		# Метка провокации до конца боя
		var _has_mark := false
		for _pe in _killer.active_effects:
			if _pe.effect_id == "princess_provocation":
				_has_mark = true
				break
		if not _has_mark:
			_killer.active_effects.append(BattleEffect.make("provocation_mark", 1, -1, "princess_provocation", &"passive.princess_death_curse").not_dispellable())
		var _pmsg := Tr.f("  → [Принцесса] Предсмертное проклятие! %s теряет %d брони навсегда и получает метку провокации.", [_killer.unit_name, _armor_loss])
		if log_lines.size() > 0:
			log_lines.append(_pmsg)
		else:
			_events.add_log(_pmsg)

## Смерть бойца: снять отслеживание Топи, записать в «кладбище» команды (Жрец Анубиса).
func _death_bookkeeping(victim: Combatant) -> void:
	# Очистка локации Топь
	if victim == _state.swamp_tracked_unit:
		_state.swamp_tracked_unit = null
	if victim == _state.swamp_grace_unit:
		_state.swamp_grace_unit = null
		_state.swamp_grace_turns_left = 0
	
	# Записываем погибшего в «кладбище» его команды (для воскрешения Жрецом Анубиса)
	if victim.is_enemy:
		if not _state.enemy_graveyard.has(victim):
			_state.enemy_graveyard.append(victim)
	else:
		if not _state.hero_graveyard.has(victim):
			_state.hero_graveyard.append(victim)

## Смерть бойца — реакции противников: визг Банши, величие Сета, фантазия Аида.
func _death_opposing_team_reactions(victim: Combatant, log_lines: Array) -> void:
	# Банши: при смерти все герои получают +20 к урону на 1 ход
	if victim.is_enemy and victim.special_effect_type == Mechanics.BANSHEE_DEATH_DEBUFF:
		for hero in _state.heroes_team:
			if hero and hero.current_hp > 0:
				hero.apply_stat_change("damage", 20)
				hero.active_effects.append(BattleEffect.make("damage", 20, 1, "banshee_death", &"banshee"))
		var banshee_msg := Tr.t("  → [Банши] Предсмертный визг! Все герои получают +20 к урону на 1 ход.")
		if log_lines.size() > 0:
			log_lines.append(banshee_msg)
		else:
			_events.add_log(banshee_msg)
	
	var opposing_team = _state.heroes_team if victim.is_enemy else _state.enemies_team
	for ally in opposing_team:
		if ally and ally.current_hp > 0 and ally.special_effect_type == Mechanics.SET_KILL_MAJESTY:
			ally.modify_majesty(20)
			var msg := Tr.f("  → [Сет] %s получает 20 величия за убийство противника.", ally.unit_name)
			if log_lines.size() > 0:
				log_lines.append(msg)
			else:
				_events.add_log(msg)
		# Аид: +6 очков фантазии за смерть противника
		if ally and ally.current_hp > 0 and ally.special_effect_type == Mechanics.HADES_KILL_FANTASY:
			# Шлем Аида: удваивает эффект пассивки, если противника убил сам Аид.
			var _hades_gain := 6
			if victim.killed_by == ally and ally.has_item_effect("hades_helm_self_kill_double"):
				_hades_gain = 12
			_state.current_fantasy = mini(_state.max_fantasy, _state.current_fantasy + _hades_gain)
			var msg2 := Tr.f("  → [Аид] %s восстанавливает %d фантазии за смерть врага (итого: %d).", [ally.unit_name, _hades_gain, _state.current_fantasy])
			if log_lines.size() > 0:
				log_lines.append(msg2)
			else:
				_events.add_log(msg2)
			_events.fantasy_changed.emit()

## Смерть бойца — реакции его союзников: Лернейский лев, Золотой скарабей, Краб-коллектор,
## Жрец Анубиса.
func _death_ally_reactions(victim: Combatant, log_lines: Array) -> void:
	# ═══ Лернейский лев: при смерти союзника — полностью восстановить HP ═══
	var victim_team = _state.enemies_team if victim.is_enemy else _state.heroes_team
	for ally in victim_team:
		if ally and ally.current_hp > 0 and ally != victim and ally.special_effect_type == Mechanics.LION_ALLY_DEATH_HEAL:
			var _hp_before_lion = ally.current_hp
			ally.apply_stat_change("hp", ally.max_hp)
			var _msg_lion := Tr.f("  → [Лев] Союзник пал! %s полностью восстанавливает HP (%d → %d).", [ally.unit_name, _hp_before_lion, ally.current_hp])
			if log_lines.size() > 0:
				log_lines.append(_msg_lion)
			else:
				_events.add_log(_msg_lion)

	# ═══ Золотой скарабей: при смерти исцелить остальных союзников на 15% HP ═══
	if victim.special_effect_type == Mechanics.SCARAB_DEATH_HEAL_ALLIES:
		for ally in victim_team:
			if ally and ally.current_hp > 0 and ally != victim:
				var _heal := int(ally.max_hp * 0.15)
				if _heal > 0:
					var _hp_b = ally.current_hp
					ally.apply_stat_change("hp", _heal)
					var _msg := Tr.f("  → [Скарабей] %s: последняя удача! %s исцеляется на %d HP (%d → %d).", [victim.unit_name, ally.unit_name, _heal, _hp_b, ally.current_hp])
					if log_lines.size() > 0:
						log_lines.append(_msg)
					else:
						_events.add_log(_msg)

	# ═══ Краб-коллектор: при смерти копирует свои баффы всем союзникам ═══
	if victim.special_effect_type == Mechanics.CRAB_COLLECTOR_DEATH_COPY:
		var _victim_buffs: Array = []
		for e in victim.active_effects:
			var _bstat = e.stat
			var _bval = e.value
			if _bval > 0 and _bstat != "stun" and _bstat != "periodic_damage":
				_victim_buffs.append(e.copy())
		for ally in victim_team:
			if ally and ally.current_hp > 0 and ally != victim:
				for be in _victim_buffs:
					var _bstat2 = be.stat
					var _bval2 = be.value
					ally.apply_stat_change(_bstat2, _bval2)
					var _copy = be.copy()
					_copy.with_source(&"passive.crab_copy")
					ally.active_effects.append(_copy)
				var _cmsg := Tr.f("  → [Краб-коллектор] %s передаёт свои баффы %s (%d {эффект|эффекта|эффектов}).", [victim.unit_name, ally.unit_name, _victim_buffs.size()])
				if log_lines.size() > 0:
					log_lines.append(_cmsg)
				else:
					_events.add_log(_cmsg)
		_scene.notify_units_changed()

	# ═══ Жрец Анубиса: при смерти воскрешает мёртвого союзника с полным HP ═══
	if victim.special_effect_type == Mechanics.ANUBIS_RESURRECT:
		var graveyard = _state.enemy_graveyard if victim.is_enemy else _state.hero_graveyard
		var revived: Combatant = null
		for dead_ally in graveyard:
			if dead_ally != victim:
				revived = dead_ally
				break
		if revived != null:
			revived.current_hp = revived.max_hp
			revived.active_effects.clear()
			revived.is_stunned = false
			revived.death_processed = false
			graveyard.erase(revived)
			# Сначала компактируем команду: мёртвая жертва покинет свой слот,
			# освободив место для воскрешённого (исключает коллизию позиций).
			_formation.compact_team(victim_team)
			# Помещаем воскрешённого в первый свободный слот
			if not victim_team.has(revived):
				for slot in range(victim_team.size()):
					if victim_team[slot] == null:
						revived.position_index = slot
						victim_team[slot] = revived
						break
			var _msg := Tr.f("  → [Жрец Анубиса] %s приносит себя в жертву: %s воскрешён с полным HP (%d)!", [victim.unit_name, revived.unit_name, revived.current_hp])
			if log_lines.size() > 0:
				log_lines.append(_msg)
			else:
				_events.add_log(_msg)
			_events.unit_visual_needed.emit(revived)
			_scene.notify_units_changed()

## Проверяет, есть ли живой юнит с указанной пассивкой в команде
## _has_special_on_team перенесена в battle_effects.gd (см. effects._has_special_on_team()).
