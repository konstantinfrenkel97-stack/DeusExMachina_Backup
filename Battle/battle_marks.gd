## ════════════════════════════════════════════════════════════════
##  BattleMarks — подсистема позиционных марок.
##  Выделена из battle_scene.gd (рефакторинг архитектуры).
##  Вся логика перенесена 1:1; поведение боя не изменено.
##
##  battle_scene делегирует размещение/срабатывание/тиканье марок этому
##  объекту и обращается к состоянию через marks.position_marks.
## ════════════════════════════════════════════════════════════════
extends RefCounted
class_name BattleMarks


# Позиционные марки: Array[Dictionary]
# { "caster": Combatant, "team": "enemy"/"ally", "position": int,
#   "type": "once"/"persistent", "rounds_left": int,
#   "damage_percent": float, "damage_type": "Physical"/"Pure",
#   "effect_type": String, "effect_value": int, "effect_duration": int,
#   "triggered_units_this_round": Array }  # для persistent
var position_marks: Array = []

# Ссылка на сцену боя для доступа к командам и вспомогательным методам
# (_log_combat, _on_unit_killed, _compact_team, _check_battle_end,
#  _apply_effect_to_unit, _update_all_visuals и т.д.).
var _scene: BattleScene  # типизировано: парсер Godot проверяет каждое обращение к сцене
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _abilities: BattleAbilities:
	get: return _scene._abilities
var _effects: BattleEffects:
	get: return _scene.effects
var _events: BattleEvents:
	get: return _scene.events
var _formation: BattleFormation:
	get: return _scene.formation
var _outcome: BattleOutcome:
	get: return _scene._outcome
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events


func _init(scene: BattleScene) -> void:
	_scene = scene


# ════════════════════════════════════════════════
#  СИСТЕМА ПОЗИЦИОННЫХ МАРОК
# ════════════════════════════════════════════════

func place_mark(caster: Combatant, ability: AbilityResource, position_override: int = -1) -> void:
	var mark_position: int = ability.mark_position if position_override < 0 else position_override
	var mark = {
		"caster": caster,
		"team": ability.mark_target_team,
		"position": mark_position,
		"type": ability.mark_type,
		"rounds_left": ability.mark_duration if ability.mark_type == "persistent" else 1,
		"damage_percent": ability.mark_damage_percent,
		"damage_type": ability.mark_damage_type,
		"effect_type": ability.mark_effect_type,
		"effect_value": ability.mark_effect_value,
		"effect_duration": ability.mark_effect_duration,
		"majesty_gain": ability.majesty_gain,
		"icon": ability.mark_icon,
		"triggered_units_this_round": []
	}
	add_position_mark(mark)
	if not caster.is_enemy and ability.majesty_gain > 0:
		caster.modify_majesty(ability.majesty_gain)
	_events.add_log(Tr.f("%s накладывает марку на позицию %d (%s).", [
		caster.unit_name, mark_position + 1, Tr.t("союзников") if ability.mark_target_team == "ally" else Tr.t("противников")
	]))
	var target = get_unit_at_mark(mark)
	# Персистентная марка срабатывает сразу при размещении (но не чаще раза за раунд);
	# одноразовая (once) — только в начале следующего хода владельца.
	if target and mark["type"] == "persistent":
		apply_mark_to_unit(mark, target, true)
		mark["triggered_units_this_round"].append(target)
	_scene.notify_units_changed()


## Размещает марку, удалив предыдущие на той же позиции (команда + позиция).
## На одной позиции может висеть только одна марка — последняя наложенная.
func add_position_mark(mark: Dictionary) -> void:
	var team = mark.get("team", "")
	var pos = mark.get("position", -1)
	for i in range(position_marks.size() - 1, -1, -1):
		var m = position_marks[i]
		if m.get("team", "") == team and m.get("position", -1) == pos:
			position_marks.remove_at(i)
	position_marks.append(mark)
	_events.marks_changed.emit()


func get_unit_at_mark(mark: Dictionary) -> Combatant:
	var team = _state.heroes_team if mark["team"] == "ally" else _state.enemies_team
	var pos = mark["position"]
	if pos >= 0 and pos < team.size() and team[pos] and team[pos].current_hp > 0:
		return team[pos]
	return null


## Самди «Кукла вуду»: метка НА ЮНИТЕ (не позиционная марка) — связывает цель
## с живым юнитом позади неё: 50% урона и копии дебаффов уходят связанному.
func apply_voodoo_mark(caster: Combatant, target: Combatant, rounds: int) -> void:
	if caster == null or target == null or target.current_hp <= 0:
		return
	var _v_team = _state.enemies_team if target.is_enemy else _state.heroes_team
	var _linked: Combatant = null
	for _linked_pos in range(target.position_index + 1, _v_team.size()):
		var _candidate = _v_team[_linked_pos]
		if _candidate != null and _candidate != target and _candidate.current_hp > 0:
			_linked = _candidate
			break
	var _vd_duration = _abilities.compute_effect_duration(caster, target, maxi(1, rounds), true)
	target.active_effects.append(BattleEffect.make("voodoo_marked", 0, _vd_duration, "voodoo_marked", &"samdi.samdi_ab5").with_linked(_linked))
	if _linked != null:
		_events.add_log(Tr.f("  [Кукла вуду] %s связан с %s: 50%% урона и дебаффы переходят связанному.", [target.unit_name, _linked.unit_name]))
	else:
		_events.add_log(Tr.f("  [Кукла вуду] %s помечен (позади никого нет).", target.unit_name))


func apply_mark_to_unit(mark: Dictionary, target: Combatant, is_placement: bool = false) -> void:
	var caster: Combatant = mark["caster"]
	if caster == null or caster.current_hp <= 0:
		return
	var log_prefix := Tr.f("  [Марка→%s]", target.unit_name)

	# Урон
	if mark["damage_percent"] > 0:
		var raw := int(caster.damage * mark["damage_percent"] / 100.0)
		var final_dmg = raw
		if mark["damage_type"] == "Physical":
			final_dmg = CombatCalculator.apply_armor(raw, target.armor)
		var hp_before = target.current_hp
		target.take_damage(final_dmg)
		_events.add_log(Tr.f("%s получает %d урона от марки. HP: %d → %d", [
			target.unit_name, final_dmg, hp_before, target.current_hp
		]))
		if target.current_hp <= 0:
			_events.add_log(Tr.f("  → %s повержен маркой!", target.unit_name))
			_unit_events.on_unit_killed(target)
			var team = _state.heroes_team if not target.is_enemy else _state.enemies_team
			_formation.compact_team(team)
			if _outcome.check_battle_end():
				return

	# Эффект (обработчики — _mark_effect_handlers)
	var effect_type: String = mark["effect_type"]
	if effect_type != "":
		var handler: Callable = _mark_effect_handlers().get(effect_type, _mark_generic_effect)
		handler.call(mark, target, caster, log_prefix)

	_scene.notify_units_changed()


var _mark_handlers_cache: Dictionary[String, Callable] = {}

## Эффекты марок с собственной логикой: effect_type → обработчик (mark, target, caster, log_prefix).
## Раньше — цепочка elif в apply_mark_to_unit. Нет в таблице — общий путь эффекта способности.
func _mark_effect_handlers() -> Dictionary[String, Callable]:
	if _mark_handlers_cache.is_empty():
		_mark_handlers_cache = {
			"seawitch_curse_dot": _mark_seawitch_curse_dot,
			"inquisitor_auto_da_fe_dot": _mark_inquisitor_auto_da_fe_dot,
			"raven_mark_accuracy": _mark_raven_mark_accuracy,
			"ally_buff_evasion": _mark_ally_buff_evasion,
			"devil_guillotine": _mark_devil_guillotine,
			"asura_streak_debuff": _mark_asura_streak_debuff,
			"voodoo_mark": _mark_voodoo_mark,
			"chernobog_endless_horror": _mark_chernobog_endless_horror,
			"copy_location_effect": _mark_copy_location_effect,
			"mummy_ancient_curse_mark": _mark_mummy_ancient_curse_mark,
			"root_protection": _mark_root_protection,
		}
	return _mark_handlers_cache

func _mark_seawitch_curse_dot(mark: Dictionary, target: Combatant, _caster: Combatant, log_prefix: String) -> void:
	_effects.add_debuff(target, BattleEffect.make("periodic_damage", mark["effect_value"], mark["effect_duration"], "", &"sea_witch.abyssal_curse"))
	_events.add_log(Tr.f("%s %s получает периодический урон (%d) от марки проклятия на %d ходов.", [log_prefix, target.unit_name, mark["effect_value"], mark["effect_duration"]]))

func _mark_inquisitor_auto_da_fe_dot(mark: Dictionary, target: Combatant, _caster: Combatant, log_prefix: String) -> void:
	# Замок — Инквизитор «Аутодафе»: при входе в меченую клетку — периодический урон
	_effects.add_debuff(target, BattleEffect.make("periodic_damage", mark["effect_value"], mark["effect_duration"], "", &"inquisitor.auto_da_fe"))
	_events.add_log(Tr.f("%s %s получает периодический урон (%d) от марки Аутодафе на %d ходов.", [log_prefix, target.unit_name, mark["effect_value"], mark["effect_duration"]]))

## Один: «Стая воронов» — после атаки меченого врага союзник-владелец получает +15 точности
func _mark_raven_mark_accuracy(mark: Dictionary, target: Combatant, caster: Combatant, log_prefix: String) -> void:
	var _rm_duration = _abilities.compute_effect_duration(caster, target, maxi(1, mark["rounds_left"]), true)
	target.active_effects.append(BattleEffect.make("raven_marked", 0, _rm_duration, "raven_marked", &"odin.flock_of_ravens").with_owner(caster))
	_events.add_log(Tr.f("%s %s помечен вороном: при его атаке союзник получит +15 точности.", [log_prefix, target.unit_name]))

## Осирис: «Лучи славы» — союзник под меткой получает уклонение и величие
func _mark_ally_buff_evasion(mark: Dictionary, target: Combatant, caster: Combatant, log_prefix: String) -> void:
	var _rg_duration = _abilities.compute_effect_duration(caster, target, mark["effect_duration"], false)
	target.apply_stat_change("evasion", mark["effect_value"])
	target.active_effects.append(BattleEffect.make("evasion", mark["effect_value"], _rg_duration, "osiris_rays_of_glory", &"osiris.rays_of_glory"))
	# Осирис уже получает величие через обычный majesty_gain (place_mark) — сама марка даёт то же количество союзнику под ней.
	target.modify_majesty(int(mark.get("majesty_gain", 15)))
	_events.add_log(Tr.f("%s %s получает +%d уклонения и величие от Лучей славы на %d {ход|хода|ходов}.", [log_prefix, target.unit_name, mark["effect_value"], _rg_duration]))

## Дьявол: «Адская гильотина» — once-марка, наносит 1.0 урона + 0.5 уровней забвения
func _mark_devil_guillotine(_mark: Dictionary, target: Combatant, caster: Combatant, log_prefix: String) -> void:
	var _dg_dmg = caster.damage
	var _dg_hp_b = target.current_hp
	target.take_damage(_dg_dmg)
	target.add_forget(0.5, &"devil.guillotine")
	_events.add_log(Tr.f("%s [Адская гильотина] %s получает %d урона и 0.5 уровней забвения. HP: %d → %d", [log_prefix, target.unit_name, _dg_dmg, _dg_hp_b, target.current_hp]))
	if target.current_hp <= 0:
		_events.add_log(Tr.f("  → %s повержен гильотиной!", target.unit_name))
		_unit_events.on_unit_killed(target)
		var _dg_team = _state.heroes_team if target.is_enemy else _state.enemies_team
		_formation.compact_team(_dg_team)

## Асура: «Чёрная полоса» — persistent марка, -20 удачи пока активна
func _mark_asura_streak_debuff(mark: Dictionary, target: Combatant, _caster: Combatant, log_prefix: String) -> void:
	_effects.add_debuff(target, BattleEffect.make("crit", -mark["effect_value"], maxi(1, mark["rounds_left"]), "asura_streak_debuff", &"asura.streak"))
	_events.add_log(Tr.f("%s %s: чёрная полоса (-%d удачи) на %d {ход|хода|ходов}.", [log_prefix, target.unit_name, mark["effect_value"], maxi(1, mark["rounds_left"])]))

## Самди: «Кукла вуду» — связать цель с юнитом позади (50% урона переходит на него)
func _mark_voodoo_mark(mark: Dictionary, target: Combatant, caster: Combatant, _log_prefix: String) -> void:
	apply_voodoo_mark(caster, target, mark["rounds_left"])

## Чернобог: «Ужас без конца» -10 броня/удача/уклонение, +15 атака/точность (обновление, без стэка)
func _mark_chernobog_endless_horror(mark: Dictionary, target: Combatant, caster: Combatant, log_prefix: String) -> void:
	var _eh_id := "chernobog_endless_horror"
	var _eh_dur = _abilities.compute_effect_duration(caster, target, maxi(1, mark["rounds_left"]), true)
	var _already := false
	for e in target.active_effects:
		if e.effect_id == _eh_id:
			e.duration = _eh_dur
			_already = true
	if not _already:
		var _eh_pack = [["armor", -10], ["crit", -10], ["evasion", -10], ["damage", 15], ["accuracy", 15]]
		for p in _eh_pack:
			target.apply_stat_change(p[0], p[1])
			target.active_effects.append(BattleEffect.make(p[0], p[1], _eh_dur).with_id(_eh_id).with_source(&"chernobog.chernobog_ab2"))
	_events.add_log(Tr.f("%s %s: ужас без конца (-10 броня/удача/уклонение, +15 атака/точность) на %d ходов.", [log_prefix, target.unit_name, _eh_dur]))

## Водяной: «Болотное царство» — копирует эффект локации (Топь) на отмеченную цель на 1 ход (обновляется, пока висит марка)
func _mark_copy_location_effect(_mark: Dictionary, target: Combatant, caster: Combatant, log_prefix: String) -> void:
	if CombatManager.selected_location_id == Locations.SWAMP:
		var _bt_ut_count := 0
		for _bt_u in (_state.enemies_team if not target.is_enemy else _state.heroes_team):
			if _bt_u and _bt_u.current_hp > 0 and _bt_u.special_effect_type == Mechanics.UTOPLENNITSA_LOCATION_AMPLIFY:
				_bt_ut_count += 1
		var _bt_mult = 1.0 + 0.05 * _bt_ut_count
		var _bt_armor := int(round(5 * _bt_mult))
		var _bt_evasion := int(round(5 * _bt_mult))
		target.initiative = maxi(target.initiative - 1, 0)
		var _bt_duration = _abilities.compute_effect_duration(caster, target, 1, true)
		_effects.add_debuff(target, BattleEffect.make("armor", -_bt_armor, _bt_duration, "bolotnoe_tsarstvo_mark", &"vodyanoy.bolotnoe_tsarstvo"))
		_effects.add_debuff(target, BattleEffect.make("evasion", -_bt_evasion, _bt_duration, "bolotnoe_tsarstvo_mark", &"vodyanoy.bolotnoe_tsarstvo"))
		_events.add_log(Tr.f("%s %s: болотное царство копирует эффект Топи (-1 инициатива, -%d брони, -%d уклонения).", [log_prefix, target.unit_name, _bt_armor, _bt_evasion]))
	else:
		_events.add_log(Tr.f("%s %s: болотное царство активно, но эффект локации Топь не действует здесь.", [log_prefix, target.unit_name]))

## Мумия: «Древнее проклятие» — метка на позиции, -2 урон/-2 броня до конца боя тому, кто на ней стоит
func _mark_mummy_ancient_curse_mark(mark: Dictionary, target: Combatant, _caster: Combatant, log_prefix: String) -> void:
	var _mc_id := "mummy_ancient_curse_mark"
	var _mc_already := false
	for e in target.active_effects:
		if e.effect_id == _mc_id:
			_mc_already = true
	if not _mc_already:
		var _mc_val := int(mark["effect_value"])
		_effects.add_debuff(target, BattleEffect.make("damage", -_mc_val, -1).with_id(_mc_id).with_source(&"mummy.ancient_curse"))
		_effects.add_debuff(target, BattleEffect.make("armor", -_mc_val, -1).with_id(_mc_id).with_source(&"mummy.ancient_curse"))
	_events.add_log(Tr.f("%s %s: древнее проклятие (-%d урона, -%d брони) до конца боя.", [log_prefix, target.unit_name, int(mark["effect_value"]), int(mark["effect_value"])]))

## Дану: «Защита из корней» — действует на того, кто СТОИТ на позиции под меткой.
func _mark_root_protection(_mark: Dictionary, _target: Combatant, _caster: Combatant, _log_prefix: String) -> void:
	sync_root_protection()

## Остальные эффекты марки — как эффект способности (apply_effect_to_target).
func _mark_generic_effect(mark: Dictionary, target: Combatant, caster: Combatant, log_prefix: String) -> void:
	var fake_ab := AbilityResource.new()
	# effect_values/effect_durations — типизированные Dictionary[String, int],
	# поэтому заполняем через типизированные локальные словари (иначе падает присвоение).
	var _mk_vals: Dictionary[String, int] = {}
	_mk_vals[mark["effect_type"]] = int(mark["effect_value"])
	fake_ab.effect_values = _mk_vals
	var _mk_durs: Dictionary[String, int] = {}
	_mk_durs[mark["effect_type"]] = int(mark["effect_duration"])
	fake_ab.effect_durations = _mk_durs
	var note = _effects.apply_effect_to_target(caster, target, mark["effect_type"], fake_ab)
	if note != "":
		_events.add_log("%s %s" % [log_prefix, note])


func tick() -> void:
	if not position_marks.is_empty():
		# Счётчики раундов на иконках меняются — перерисовать.
		_events.marks_changed.emit()
	var i := 0
	while i < position_marks.size():
		var mark = position_marks[i]
		mark["triggered_units_this_round"] = []
		if mark["type"] == "persistent":
			mark["rounds_left"] -= 1
			if mark["rounds_left"] <= 0:
				_events.add_log(Tr.f("Марка на позиции %d истекла.", (mark["position"] + 1)))
				position_marks.remove_at(i)
				continue
		i += 1
	sync_root_protection()


func trigger_once_for_caster(caster: Combatant) -> void:
	var i := 0
	while i < position_marks.size():
		var mark = position_marks[i]
		if mark["type"] == "once" and mark["caster"] == caster:
			var target = get_unit_at_mark(mark)
			if target:
				_events.add_log(Tr.f("⚑ Одноразовая марка срабатывает на позиции %d!", (mark["position"] + 1)))
				apply_mark_to_unit(mark, target)
			position_marks.remove_at(i)
			_events.marks_changed.emit()
		else:
			i += 1


func trigger_persistent_for_unit(unit: Combatant) -> void:
	sync_root_protection()
	for mark in position_marks:
		if mark["type"] != "persistent":
			continue
		var target_at_pos = get_unit_at_mark(mark)
		if target_at_pos != unit:
			continue
		if unit in mark["triggered_units_this_round"]:
			continue
		mark["triggered_units_this_round"].append(unit)
		_events.add_log(Tr.f("⚑ Марка на позиции %d срабатывает на %s!", [mark["position"] + 1, unit.unit_name]))
		apply_mark_to_unit(mark, unit)


func check_on_move(unit: Combatant) -> void:
	# Ушедший с позиции под «Защитой из корней» теряет её сразу, вошедший — сразу получает.
	sync_root_protection()
	for mark in position_marks:
		if mark["type"] != "persistent":
			continue
		if get_unit_at_mark(mark) != unit:
			continue
		if unit in mark["triggered_units_this_round"]:
			continue
		mark["triggered_units_this_round"].append(unit)
		_events.add_log(Tr.f("⚑ Марка на позиции %d срабатывает на вошедшего %s!", [mark["position"] + 1, unit.unit_name]))
		apply_mark_to_unit(mark, unit)


## Дану «Защита из корней»: +20 брони и шипы 40% (урон в ответ атакующему в момент
## удара) — у каждого, кто стоит на позиции с активной меткой, и только пока он там стоит.
## Эффекты без своей длительности: их ставит и снимает эта синхронизация (при
## размещении метки, движении юнитов, начале хода и истечении метки).
const ROOT_ARMOR := 20
const ROOT_THORNS_PCT := 40
func sync_root_protection() -> void:
	var covered: Array = []
	for mark in position_marks:
		if mark.get("effect_type", "") == "root_protection":
			var u = get_unit_at_mark(mark)
			if u:
				covered.append(u)
	for team in [_state.heroes_team, _state.enemies_team]:
		for u in team:
			if u == null:
				continue
			var has := false
			for e in u.active_effects:
				if e.effect_id == "root_protection":
					has = true
					break
			if u in covered and not has and u.current_hp > 0:
				u.apply_stat_change("armor", ROOT_ARMOR)
				u.active_effects.append(BattleEffect.make("armor", ROOT_ARMOR, -1, "root_protection", &"danu.duna_ab2").not_dispellable())
				u.active_effects.append(BattleEffect.make("trigger_marker", ROOT_THORNS_PCT, -1, "root_thorns", &"danu.duna_ab2").not_dispellable())
				_events.add_log(Tr.f("  → [Защита из корней] %s: +%d брони, шипы %d%%, пока стоит под меткой.", [u.unit_name, ROOT_ARMOR, ROOT_THORNS_PCT]))
				_scene.notify_units_changed()
			elif has and not (u in covered):
				for i in range(u.active_effects.size() - 1, -1, -1):
					var e = u.active_effects[i]
					var eid = e.effect_id
					if eid == "root_protection":
						u.apply_stat_change("armor", -int(e.value))
						u.active_effects.remove_at(i)
					elif eid == "root_thorns":
						u.active_effects.remove_at(i)
				_events.add_log(Tr.f("  → [Защита из корней] %s больше не под меткой.", u.unit_name))
				_scene.notify_units_changed()
