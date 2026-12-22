extends RefCounted
class_name BattleFormation

## Построение команд: порядок юнитов на позициях, сдвиги, уплотнение
## после гибели, «Водоворот», хуки перемещения. Чистая логика боя — спрайты не трогает:
## о смене позиций сообщает событием positions_changed, их показывает BattleField.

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
var _locations: BattleLocations:
	get: return _scene.locations
var _marks: BattleMarks:
	get: return _scene.marks
var _outcome: BattleOutcome:
	get: return _scene._outcome
var _passives: BattlePassives:
	get: return _scene._passives
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

func apply_shift_effect(target: Combatant, distance: int, is_hero: bool):
	var team = _state.heroes_team if is_hero else _state.enemies_team
	var members = get_living_team_members(team)
	var idx = members.find(target)
	if idx < 0:
		return
	# Леший «Ни шагу» / иммобилизация: цель с эффектом «rooted» не может двигаться
	for _rs_eff in target.active_effects:
		if _rs_eff.stat == Stats.ROOTED:
			_events.add_log(Tr.f("🌿 %s опутан корнями и не может двигаться.", target.unit_name))
			return
	
	# Кракен и его щупальца: невозможно сдвинуть.
	if target.is_immovable():
		_events.add_log(Tr.f("🐙 %s невозможно сдвинуть.", target.unit_name))
		return

	var new_idx := clampi(idx + distance, 0, members.size() - 1)
	if new_idx == idx:
		return
	
	var unit = members[idx]
	members.remove_at(idx)
	members.insert(new_idx, unit)
	_apply_member_order_to_team(team, members)
	target.check_stance_interruption("move", target.position_index)
	# Посейдон: «Штиль» — при движении противника 70% урона
	for enemy in _state.heroes_team + _state.enemies_team:
		if enemy != null and enemy.current_hp > 0 and enemy != target:
			if enemy.active_stance != null and enemy.active_stance.stance_effect_type == "poseidon_calm":
				var _is_enemy_of_mover = (enemy.is_enemy != target.is_enemy)
				if _is_enemy_of_mover:
					var calm_dmg = CombatCalculator.calculate_fixed_damage(enemy, target, 0.7)
					if calm_dmg.is_hit and calm_dmg.final_damage > 0:
						_unit_events.deal_damage(target, calm_dmg.final_damage, calm_dmg.is_crit)
						_events.add_log(Tr.f("  → [Штиль] %s наносит %d урона за движение %s.", [enemy.unit_name, calm_dmg.final_damage, target.unit_name]))
						if target.current_hp <= 0:
							_events.add_log(Tr.f("  → %s повержен Штилем!", target.unit_name))
							_unit_events.on_unit_killed(target)
							compact_team(_state.heroes_team if not target.is_enemy else _state.enemies_team)
							_outcome.check_battle_end()
						break
	_marks.check_on_move(target)
	# Нага воин: пассивка — при перемещении +7 удачи на 2 хода
	if target.special_effect_type == Mechanics.NAGA_MOVE_LUCK:
		target.apply_stat_change("crit", 7)
		target.active_effects.append(BattleEffect.make("crit", 7, 2, "naga_move_luck", &"passive.naga_warrior"))
		_events.add_log(Tr.f("🐍 [Нага] %s получает +7 удачи за перемещение (2 хода).", target.unit_name))
	# Асура: сброс «Чёрной полосы» meta, если марка истекла (проверка активных марок streak)
	var _asura_has_streak := false
	for _as_m in _marks.position_marks:
		if _as_m.get("effect_type", "") == "asura_streak_debuff":
			_asura_has_streak = true
			break
	if not _asura_has_streak:
		target.mech.asura_streak_active = false
	_passives.apply_kappa_auras()
	_events.positions_changed.emit()
	
	# ═══ Хуки перемещения для юнитов Глубины ═══
	_on_unit_moved(target)
	
	# ═══ Звёзды — Овен: при перемещении получает бафф каждой пройденной клетки (1 ход) ═══
	if target.special_effect_type == Mechanics.ARIES_PATH_BUFFS and CombatManager.selected_location_id == Locations.STARS:
		for _ar_pos in range(mini(idx, new_idx), maxi(idx, new_idx) + 1):
			_locations.apply_star_cell_buff(target, _ar_pos, 1)
		_events.add_log(Tr.f("🐏 [Овен] %s получает звёздные баффы пройденных клеток.", target.unit_name))

	# ═══ Локация: Глубина — урон/лечение при смене позиции ═══
	_locations.location_depths_on_move(target)

func get_living_team_members(team: Array) -> Array:
	var members: Array = []
	for u in team:
		if u and u.current_hp > 0 and not members.has(u):
			members.append(u)
	members.sort_custom(func(a, b): return a.position_index < b.position_index)
	return members

func _apply_member_order_to_team(team: Array, members: Array) -> void:
	for i in range(4):
		team[i] = null
	var pos := 0
	for i in range(members.size()):
		if pos >= 4:
			push_warning("_apply_member_order_to_team: некорректное построение — не помещается в 4 позиции, юнит отброшен.")
			break
		var m = members[i]
		m.position_index = pos
		team[pos] = m
		pos += 1
		if m.is_large and pos < 4:
			team[pos] = m  # Большой юнит занимает соседнюю позицию
			pos += 1

func compact_team(team: Array):
	_apply_member_order_to_team(team, get_living_team_members(team))

## Хуки перемещения для юнитов Глубины (вызывается при любом перемещении юнита).
func _on_unit_moved(target: Combatant):
	if target == null or target.current_hp <= 0:
		return
	target.moved_this_round = true
	# Русал воин: +10 удачи (крит) на 1 ход при собственном перемещении
	if target.special_effect_type == Mechanics.MERWARRIOR_MOVE_LUCK:
		target.apply_stat_change("crit", 10)
		target.active_effects.append(BattleEffect.make("crit", 10, 1, "merwarrior_move_luck", &"passive.merman_warrior"))
	# Тритон: когда враг двигается — -10 брони на 1 ход
	var _tr_team = _state.enemies_team if not target.is_enemy else _state.heroes_team
	for _triton in _tr_team:
		if _triton and _triton.current_hp > 0 and _triton.special_effect_type == Mechanics.TRITON_ENEMY_MOVE_ARMOR:
			_effects.add_debuff(target, BattleEffect.make("armor", -10, 1, "triton_enemy_move_armor", &"passive.triton"))
			break
	# Рассекающий волны: когда враг двигается — наносит ему 15% урона носителя
	for _wc_u in _tr_team:
		if _wc_u and _wc_u.current_hp > 0 and _wc_u.has_item_effect("wave_cleaver_move_punish"):
			var _wc_dmg := int(_wc_u.damage * 0.15)
			if _wc_dmg > 0 and target.current_hp > 0:
				var _wc_hp_before = target.current_hp
				target.take_damage(_wc_dmg)
				_events.add_log(Tr.f("🌊 [Рассекающий волны] %s получает %d урона за перемещение. HP: %d → %d", [target.unit_name, _wc_dmg, _wc_hp_before, target.current_hp]))
				if target.current_hp <= 0:
					_events.add_log(Tr.f("  → %s повержен!", target.unit_name))
					target.killed_by = _wc_u
					_unit_events.on_unit_killed(target)
					var _wc_team = _state.heroes_team if target.is_enemy == false else _state.enemies_team
					compact_team(_wc_team)
					_passives.apply_kappa_auras()
			break

## Морская ведьма: «Водоворот» — разворот позиций противников (1↔4, 2↔3), считается 4 перемещениями для локации.
func swap_enemy_positions(caster: Combatant) -> Array[String]:
	var lines: Array[String] = []
	var team = _state.heroes_team if caster.is_enemy else _state.enemies_team
	var members = get_living_team_members(team)
	if members.size() < 2:
		return lines
	var reversed_members: Array = []
	for i in range(members.size() - 1, -1, -1):
		reversed_members.append(members[i])
	_apply_member_order_to_team(team, reversed_members)
	lines.append(Tr.t("  → [Водоворот] Позиции противников перевёрнуты!"))
	for u in reversed_members:
		if u and u.current_hp > 0:
			u.check_stance_interruption("move", u.position_index)
			_marks.check_on_move(u)
	_passives.apply_kappa_auras()
	_events.positions_changed.emit()
	for u in reversed_members:
		if u and u.current_hp > 0:
			_on_unit_moved(u)
			_locations.location_depths_on_move(u)
	_scene.notify_units_changed()
	return lines


## Можно ли выбрать бойца целью способности (позиция; Чернобог «неснимаемый» для союзников).
func can_target_unit(target: Combatant, ability: AbilityResource) -> bool:
	# Чернобог: союзники не могут выбрать его целью (пассивка «uncurseable»).
	# Белая маска снимает это ограничение.
	if target.special_effect_type == Mechanics.CHERNOBOG_UNCURSEABLE and not target.is_enemy \
			and not target.has_item_effect("chernobog_white_mask_allow_target"):
		if ability.target_type == TargetTypes.ALLY or ability.target_type == TargetTypes.ALL_ALLIES or ability.mark_target_team == "ally":
			return false
	return Combatant.can_be_targeted_at(target, ability)

## Все допустимые живые цели способности; attacker == null — с точки зрения игрока.
func get_all_targets(ability: AbilityResource, attacker: Combatant = null) -> Array:
	var targets := []
	var is_enemy_target = (ability.target_type == TargetTypes.ENEMY or ability.target_type == TargetTypes.ALL_ENEMIES)
	var team: Array
	if attacker != null:
		# Команда определяется относительно атакующего
		if is_enemy_target:
			team = _state.heroes_team if attacker.is_enemy else _state.enemies_team
		else:
			team = _state.enemies_team if attacker.is_enemy else _state.heroes_team
	else:
		# Перспектива игрока (героя)
		team = _state.enemies_team if is_enemy_target else _state.heroes_team
	for u in team:
		if u and u.current_hp > 0 and can_target_unit(u, ability):
			targets.append(u)
	return targets
