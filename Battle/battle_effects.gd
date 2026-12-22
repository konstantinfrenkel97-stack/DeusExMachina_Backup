## ════════════════════════════════════════════════════════════════
##  BattleEffects — общая система баффов/дебаффов миссии/боя: разбор строкового
##  effect_types способности в конкретный эффект на юните (apply_effect_to_target),
##  снятие эффектов (dispel), кража баффов, регенерация Мучителя, блокировка баффа
##  стойками «Надежды нет»/«Оставь надежду», применение баффа с пассивками-реакциями
##  (Нага монах, гном-кузнец, Дева, Близнецы).
##  Выделено из battle_scene.gd (тот же приём, что и battle_locations.gd/battle_marks.gd).
##  Вся логика перенесена 1:1; поведение боя не изменено.
##
##  battle_scene делегирует эти вызовы этому объекту через `effects.` — методы и их
##  сигнатуры оставлены как были (с ведущим "_", чтобы не путать с публичным API).
##  Функции, которые используются и ЗА пределами этого модуля (широко расшаренные
##  утилиты вроде _compute_effect_duration, _apply_shift_effect, _is_player_hero,
##  _notify_stun_applied), НЕ перенесены — они остаются на сцене и вызываются здесь
##  через `_scene.`, как и всё прочее состояние/методы сцены.
## ════════════════════════════════════════════════════════════════
extends RefCounted
class_name BattleEffects

# Ссылка на сцену боя — доступ к командам и вспомогательным методам сцены
# (_log_combat, _update_all_visuals, _compute_effect_duration, _apply_shift_effect,
#  _is_player_hero, _notify_stun_applied, _deal_damage, _on_unit_killed,
#  _compact_team, _check_battle_end, _is_fog_round и т.д.).
var _scene: BattleScene  # типизировано: парсер Godot проверяет каждое обращение к сцене
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _abilities: BattleAbilities:
	get: return _scene._abilities
var _events: BattleEvents:
	get: return _scene.events
var _formation: BattleFormation:
	get: return _scene.formation
var _outcome: BattleOutcome:
	get: return _scene._outcome
var _passives: BattlePassives:
	get: return _scene._passives
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events


func _init(scene: BattleScene) -> void:
	_scene = scene


## Проверяет, есть ли у юнита активная метка провокации.
func has_provocation(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		if eff.stat == Stats.PROVOCATION_MARK:
			return true
	return false

## Проверяет, есть ли у юнита активная метка невинности.
func has_innocence(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		if eff.effect_id == "cupid_innocence":
			return true
	return false

func remove_effect_id(unit: Combatant, effect_id: String) -> void:
	if unit == null:
		return
	for i in range(unit.active_effects.size() - 1, -1, -1):
		if unit.active_effects[i].effect_id == effect_id:
			unit.active_effects.remove_at(i)

func has_special_on_team(team: Array, effect_type: String) -> bool:
	for unit in team:
		if unit and unit.current_hp > 0 and unit.special_effect_type == effect_type:
			return true
	return false


## Пегас: когда союзник получает бафф, случайный живой Пегас в той же команде
## получает +5 атаки (перманентно, стакается).
func check_pegasus_ally_buff(buffed_unit: Combatant, log_lines = null):
	if buffed_unit == null:
		return
	var team = _state.enemies_team if buffed_unit.is_enemy else _state.heroes_team
	for pegasus in team:
		if pegasus and pegasus.current_hp > 0 and pegasus != buffed_unit and pegasus.special_effect_type == Mechanics.PEGASUS_ALLY_BUFF:
			pegasus.apply_stat_change("damage", 5)
			pegasus.active_effects.append(BattleEffect.make("damage", 5, -1, "pegasus_ally_buff_stack", &"passive.pegasus"))
			var _pg_line := Tr.f("  → [Пегас] %s: +5 атаки (союзник получил бафф).", pegasus.unit_name)
			if log_lines != null:
				log_lines.append(_pg_line)
			else:
				_events.add_log(_pg_line)
			break


## Разбирает один effect (из AbilityResource.effect_types) и применяет его к target.
## Возвращает строку для боевого лога (или "" если эффект не сработал/не найден).
## Иммунитет к дебаффам ОТ ПРОТИВНИКА. "" — дебафф проходит; иначе дебафф отменён, а
## строка — запись в журнал. Сфинкс и Чёрная маска Чернобога просто не получают дебафф;
## под стойкой Дану «В гармонии с природой» каждый отменённый дебафф лечит цель на 10%
## максимального здоровья. Единая точка для всех путей наложения дебаффа: эффекты
## способностей (apply_effect_to_target), apply_buff_to_unit и add_debuff() — раньше
## пассивки, марки, ауры и особые механики клали дебафф в active_effects напрямую, мимо
## иммунитета, и стойка Дану их не останавливала.
func debuff_blocked(target: Combatant) -> String:
	return target.block_incoming_debuff()


## Наложить дебафф от противника: effect — запись active_effects ({"stat", "value",
## "duration", "effect_id", "source_id"}): характеристика со значением < 0 или
## периодический урон ("periodic_damage", значение — урон за ход). Меняет характеристику
## и добавляет запись, если цель не защищена (debuff_blocked); иначе пишет в журнал, почему
## дебафф отменён. true — дебафф лёг.
func add_debuff(target: Combatant, effect: BattleEffect) -> bool:
	var blocked := debuff_blocked(target)
	if blocked != "":
		_events.add_log("  " + blocked)
		return false
	if effect.stat != Stats.PERIODIC_DAMAGE:
		target.apply_stat_change(effect.stat, effect.value)
	target.active_effects.append(effect)
	return true


func apply_effect_to_target(attacker: Combatant, target: Combatant, effect: String, ability: AbilityResource, is_crit: bool = false) -> String:
	var val = ability.effect_values.get(effect, 0)
	var duration = ability.effect_durations.get(effect, 1)

	# Продление длительности пассивками (Один/Нага монах — баффы; Кикимора/Самди — дебаффы) —
	# см. _compute_effect_duration, единая точка входа для всей этой логики.
	if effect.contains("debuff"):
		duration = _abilities.compute_effect_duration(attacker, target, duration, true)
	elif effect.contains("buff"):
		duration = _abilities.compute_effect_duration(attacker, target, duration, false)

	# Иммунитет к дебаффам (Сфинкс, Чёрная маска Чернобога, стойка Дану) — см. debuff_blocked().
	if effect.contains("debuff") or effect in ["stun", "periodic_damage", "dispel_buffs", "medusa_curse_initiative"]:
		var blocked := debuff_blocked(target)
		if blocked != "":
			return blocked

	if effect.ends_with("push_forward"):
		return _shift_unit(attacker, target, effect, -val, Tr.t("%s продвигается вперёд: линия %d → %d."))
	if effect.ends_with("push_back"):
		return _shift_unit(attacker, target, effect, val, Tr.t("%s отталкивается назад: линия %d → %d."))
	if effect.ends_with("pull_forward"):
		return _shift_unit(attacker, target, effect, -val, Tr.t("%s притягивается вперёд: линия %d → %d."))
	var handler: Callable = _effect_handlers().get(effect, _fx_stat_change)
	return handler.call(attacker, target, effect, ability, val, duration, is_crit)


var _effect_handlers_cache: Dictionary[String, Callable] = {}

## Эффекты способностей с собственной логикой: имя эффекта (effect_types) → обработчик.
## Раньше — одна цепочка elif на 250 строк в apply_effect_to_target. Все обработчики
## принимают одно и то же (attacker, target, effect, ability, val, duration, is_crit) и возвращают
## строку для лога; эффекта нет в таблице — изменение характеристики (_fx_stat_change).
func _effect_handlers() -> Dictionary[String, Callable]:
	if _effect_handlers_cache.is_empty():
		_effect_handlers_cache = {
			"periodic_damage": _fx_periodic_damage,
			"target_root": _fx_target_root,
			"stun": _fx_stun,
			"crit_stun": _fx_crit_stun,
			"self_damage_hp_percent": _fx_self_damage_hp_percent,
			"self_heal_percent": _fx_self_heal_percent,
			"target_heal_percent": _fx_target_heal_percent,
			"heal_flat": _fx_heal_flat,
			"dispel_buffs": _fx_dispel_buffs,
			"all_allies_dispel_debuffs": _fx_all_allies_dispel_debuffs,
			"dispel_debuffs": _fx_dispel_debuffs,
			"self_dispel_debuffs": _fx_dispel_debuffs,
			"cleanse_all": _fx_cleanse_all,
			"regeneration": _fx_regeneration,
			"self_fog_accuracy": _fx_self_fog_accuracy,
			"self_provocation_mark": _fx_self_provocation_mark,
			"self_thor_hammer_of_lightning": _fx_self_thor_hammer_of_lightning,
			"self_thor_fight_me_heal": _fx_self_thor_fight_me_heal,
			"target_stun_chance": _fx_target_stun_chance,
			"target_lose_majesty": _fx_target_lose_majesty,
			"dispel_accuracy_debuffs": _fx_dispel_accuracy_debuffs,
			"siren_to_the_bottom_bonus": _fx_siren_to_the_bottom_bonus,
			"steal_buffs": _fx_steal_buffs,
			"random_stat_buff": _fx_random_stat_buff,
			"target_extend_location_effect": _fx_target_extend_location_effect,
			"medusa_curse_initiative": _fx_medusa_curse_initiative,
		}
	return _effect_handlers_cache


## Сдвиг бойца (push_forward / push_back / pull_forward; «self_…» — двигается сам атакующий).
## steps < 0 — вперёд. text — «%s … линия %d → %d».
func _shift_unit(attacker: Combatant, target: Combatant, effect: String, steps, text: String) -> String:
	var mover = attacker if effect.begins_with("self_") else target
	if mover.is_immovable():
		return Tr.f("%s: невозможно сдвинуть!", mover.unit_name)
	if mover.is_large and not attacker.is_large:
		return Tr.f("%s — слишком велик, чтобы его сдвинуть!", mover.unit_name)
	var old_pos = mover.position_index
	_formation.apply_shift_effect(mover, steps, _state.is_player_hero(mover))
	return text % [mover.unit_name, old_pos + 1, mover.position_index + 1]


func _fx_periodic_damage(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	var pd_duration = _abilities.compute_effect_duration(attacker, target, duration, true)
	var pd_val := int(round(val * (1.0 + attacker.get_periodic_damage_bonus_percent() / 100.0)))
	var dot_effect = BattleEffect.make("periodic_damage", pd_val, pd_duration).with_source(ability.id)
	target.active_effects.append(dot_effect)
	# Мучитель: пассивка — при наложении DoT союзником даёт регенерацию всем Мучителям в команде
	apply_tormentor_regen(attacker, pd_val, pd_duration)
	return Tr.f("%s получает периодический урон (%d) на %d {ход|хода|ходов}.", [target.unit_name, pd_val, pd_duration])

func _fx_target_root(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	# Леший «Ни шагу»: цель не может передвигаться N ходов
	var root_duration = _abilities.compute_effect_duration(attacker, target, duration, true)
	target.active_effects.append(BattleEffect.make("rooted", val, root_duration).with_id("rooted").with_source(ability.id))
	return Tr.f("%s опутан корнями и не может передвигаться %d {ход|хода|ходов}.", [target.unit_name, root_duration])

func _fx_stun(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, _val, duration, _is_crit: bool) -> String:
	var stun_duration = _abilities.compute_effect_duration(attacker, target, duration, true)
	if not target.apply_stun(stun_duration, ability.id):
		return target.stun_resisted_text()
	_passives.notify_stun_applied(target)
	return Tr.f("%s оглушён на %d {ход|хода|ходов}.", [target.unit_name, stun_duration])

func _fx_crit_stun(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, _val, duration, is_crit: bool) -> String:
	if not is_crit or target.is_stunned:
		return ""
	if target.special_effect_type == Mechanics.SPHINX_DEBUFF_IMMUNE or target.has_item_effect("chernobog_debuff_immune"):
		return Tr.f("%s: иммунен к дебаффам.", target.unit_name)
	var cs_duration = _abilities.compute_effect_duration(attacker, target, duration, true)
	if not target.apply_stun(cs_duration, ability.id):
		return target.stun_resisted_text()
	_passives.notify_stun_applied(target)
	return Tr.f("%s оглушён критическим ударом на %d {ход|хода|ходов}.", [target.unit_name, cs_duration])

func _fx_self_damage_hp_percent(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, val, _duration, _is_crit: bool) -> String:
	var self_dmg := int(target.max_hp * val / 100.0)
	target.take_damage(self_dmg)
	return Tr.f("%s получает %d урона (%d%% от макс. HP).", [target.unit_name, self_dmg, val])

func _fx_self_heal_percent(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, val, _duration, _is_crit: bool) -> String:
	var heal_amount := int(target.max_hp * (val / 100.0))
	target.apply_stat_change("hp", heal_amount)
	return Tr.f("%s восстанавливает %d HP.", [target.unit_name, heal_amount])

func _fx_target_heal_percent(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, val, _duration, _is_crit: bool) -> String:
	var heal_amount := int(target.max_hp * (val / 100.0))
	var _hp_before = target.current_hp
	target.apply_stat_change("hp", heal_amount)
	return Tr.f("%s восстанавливает %d HP (%d → %d).", [target.unit_name, heal_amount, _hp_before, target.current_hp])

func _fx_heal_flat(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, val, _duration, _is_crit: bool) -> String:
	target.apply_stat_change("hp", val)
	return Tr.f("%s восстанавливает %d HP.", [target.unit_name, val])

func _fx_dispel_buffs(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, _val, _duration, _is_crit: bool) -> String:
	dispel_effects(target, "buff")
	return Tr.f("С %s сняты положительные эффекты.", target.unit_name)

func _fx_all_allies_dispel_debuffs(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, _val, _duration, _is_crit: bool) -> String:
	dispel_effects(target, "debuff")
	return Tr.f("С %s сняты отрицательные эффекты.", target.unit_name)

func _fx_dispel_debuffs(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, _val, _duration, _is_crit: bool) -> String:
	dispel_effects(target, "debuff")
	return Tr.f("С %s сняты отрицательные эффекты.", target.unit_name)

func _fx_cleanse_all(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, _val, _duration, _is_crit: bool) -> String:
	dispel_effects(target, "all")
	return Tr.f("С %s сняты все эффекты.", target.unit_name)

func _fx_regeneration(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	var regen_duration = _abilities.compute_effect_duration(attacker, target, duration, false)
	target.active_effects.append(BattleEffect.make("regeneration", val, regen_duration).with_source(ability.id))
	return Tr.f("%s получает регенерацию (%d HP) на %d {ход|хода|ходов}.", [target.unit_name, val, regen_duration])

func _fx_self_fog_accuracy(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	if _state.is_fog_round:
		var fog_duration = _abilities.compute_effect_duration(attacker, target, duration, false)
		target.apply_stat_change("accuracy", val)
		target.active_effects.append(BattleEffect.make("accuracy", val, fog_duration).with_id("self_fog_accuracy").with_source(ability.id))
		return Tr.f("%s: +%d точности (туманный раунд).", [target.unit_name, val])
	return Tr.f("%s: тумана нет, бонус точности не применяется.", target.unit_name)

func _fx_self_provocation_mark(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, _val, duration, _is_crit: bool) -> String:
	var prov_duration = _abilities.compute_effect_duration(attacker, target, duration, false)
	target.active_effects.append(BattleEffect.make("provocation_mark", 1, prov_duration).with_id("provocation_mark").with_source(ability.id))
	return Tr.f("%s получает метку провокации на %d {ход|хода|ходов}.", [target.unit_name, prov_duration])

func _fx_self_thor_hammer_of_lightning(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, _val, duration, _is_crit: bool) -> String:
	remove_effect_id(target, "thor_hammer_of_lightning")
	var hol_mark_duration = _abilities.compute_effect_duration(attacker, target, duration, false)
	# Мьёльнир: эффект ульты длится ещё на 1 ход дольше.
	if attacker.has_item_effect("thor_mjolnir_extend_ult"):
		hol_mark_duration += 1
	target.active_effects.append(BattleEffect.make("trigger_marker", 0, hol_mark_duration).with_id("thor_hammer_of_lightning").with_source(ability.id))
	return Tr.f("%s получает метку громового молота на %d {ход|хода|ходов}.", [target.unit_name, hol_mark_duration])

func _fx_self_thor_fight_me_heal(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, _val, duration, _is_crit: bool) -> String:
	remove_effect_id(target, "thor_fight_me_heal")
	var fmh_duration = _abilities.compute_effect_duration(attacker, target, duration, false)
	target.active_effects.append(BattleEffect.make("trigger_marker", 0, fmh_duration).with_id("thor_fight_me_heal").with_source(ability.id))
	return Tr.f("%s будет восстанавливать 7%% здоровья при атаках по нему.", target.unit_name)

func _fx_target_stun_chance(attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	# Щупальце кракена «Захват щупальцем»: с вероятностью val% цель оглушена.
	if target.special_effect_type == Mechanics.SPHINX_DEBUFF_IMMUNE or target.has_item_effect("chernobog_debuff_immune"):
		return Tr.f("%s: иммунен к дебаффам.", target.unit_name)
	if randi() % 100 >= val:
		return Tr.f("%s: оглушение не сработало (шанс %d%%).", [target.unit_name, val])
	var sc_duration = _abilities.compute_effect_duration(attacker, target, duration, true)
	if not target.apply_stun(sc_duration, ability.id):
		return target.stun_resisted_text()
	_passives.notify_stun_applied(target)
	return Tr.f("%s оглушён на %d {ход|хода|ходов}.", [target.unit_name, sc_duration])

func _fx_target_lose_majesty(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, val, _duration, _is_crit: bool) -> String:
	# Цербер «Трое на одного»: цель теряет величие (у обычных врагов величия нет).
	if target.is_enemy and not target.is_nemesis:
		return ""
	var _lm_before: int = target.current_majesty
	target.modify_majesty(-val)
	return Tr.f("%s теряет %d величия (%d → %d).", [target.unit_name, _lm_before - target.current_majesty, _lm_before, target.current_majesty])

func _fx_dispel_accuracy_debuffs(_attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, _val, _duration, _is_crit: bool) -> String:
	dispel_stat_debuffs(target, "accuracy")
	return Tr.f("С %s сняты дебаффы точности.", target.unit_name)

func _fx_siren_to_the_bottom_bonus(_attacker: Combatant, _target: Combatant, _effect: String, _ability: AbilityResource, _val, _duration, _is_crit: bool) -> String:
	# Обрабатывается отдельно в _use_ability через bonus damage
	return ""

func _fx_steal_buffs(attacker: Combatant, target: Combatant, _effect: String, _ability: AbilityResource, _val, _duration, _is_crit: bool) -> String:
	return steal_buffs_from_to(target, attacker)

func _fx_random_stat_buff(_attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	# +val к случайной характеристике: duration -1 — до конца боя (краб «Искать сокровища»),
	# иначе на duration ходов (водяной «Дары водяного»).
	var stats = ["damage", "armor", "initiative", "accuracy", "evasion", "crit"]
	var chosen_stat = stats[randi() % stats.size()]
	target.apply_stat_change(chosen_stat, val)
	target.active_effects.append(BattleEffect.make(chosen_stat, val, duration).with_id("random_stat_buff_%s" % chosen_stat).with_source(ability.id))
	if duration == -1:
		return Tr.f("%s: +%d к %s (перманентно).", [target.unit_name, val, DataTables._effect_stat_name(chosen_stat)])
	return Tr.f("%s: +%d к %s на %d {ход|хода|ходов}.", [target.unit_name, val, DataTables._effect_stat_name(chosen_stat), duration])

func _fx_target_extend_location_effect(_attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, _duration, _is_crit: bool) -> String:
	# Утопленница «Вниз»: цель помечена — когда она покинет позицию 1, эффект Топи
	# держится на ней ещё val ходов (стек сохраняется, если она вернётся до истечения).
	remove_effect_id(target, "utoplennitsa_swamp_extend")
	target.active_effects.append(BattleEffect.make("trigger_marker", val, -1).with_id("utoplennitsa_swamp_extend").with_source(ability.id))
	return Tr.f("%s помечен(а): эффект локации будет держаться на %d {ход|хода|ходов} дольше после ухода с позиции.", [target.unit_name, val])

func _fx_medusa_curse_initiative(_attacker: Combatant, target: Combatant, _effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	target.apply_stat_change("initiative", -val)
	target.active_effects.append(BattleEffect.make("initiative", -val, duration).with_id("medusa_curse_initiative").with_source(ability.id))
	var curse_note := Tr.f("%s: -%d к инициативе на %d {ход|хода|ходов}.", [target.unit_name, val, duration])
	# Накопление: если суммарный дебафф инициативы <= -5 → стан
	var total_init_debuff = 0
	for e in target.active_effects:
		if e.stat == Stats.INITIATIVE and e.value < 0:
			total_init_debuff += e.value
	if total_init_debuff <= -5 and not target.is_stunned:
		if target.apply_stun(1, &"medusa.cursed_gaze"):
			_passives.notify_stun_applied(target)
			curse_note += Tr.f(" Суммарный дебафф инициативы достиг -5 → %s оглушён!", target.unit_name)
		else:
			curse_note += " " + target.stun_resisted_text()
	return curse_note

## Остальные эффекты — изменение характеристики: «…debuff_<стат>» / «…buff_<стат>» (стат — extract_stat_name).
func _fx_stat_change(_attacker: Combatant, target: Combatant, effect: String, ability: AbilityResource, val, duration, _is_crit: bool) -> String:
	var stat = extract_stat_name(effect)
	if effect.contains("debuff"):
		target.apply_stat_change(stat, -val)
		target.active_effects.append(BattleEffect.make(stat, -val, duration).with_id(effect).with_source(ability.id))
		# Кукла вуду: перенести дебафф на связанного (юнита позади) меченой цели

		# ═══ Локация: Сад — при дебаффе на союзника +15 чистого урона ═══
		var garden_note := ""
		if CombatManager.selected_location_id == Locations.GARDEN and not target.is_enemy and target.current_hp > 0:
			var hp_before_g = target.current_hp
			target.take_damage(15)
			garden_note = Tr.f(" [Сад] +15 чистого урона при дебаффе. HP: %d → %d", [hp_before_g, target.current_hp])

		# ═══ Цветочная фея / Фея шипов: реакция на дебафф на противнике ═══
		var _ft_foe_team = _state.enemies_team if not target.is_enemy else _state.heroes_team
		if has_special_on_team(_ft_foe_team, "flower_fairy_debuff_evasion"):
			for _ff_ally in _ft_foe_team:
				if _ff_ally and _ff_ally.current_hp > 0:
					_ff_ally.apply_stat_change("evasion", 3)
					_ff_ally.active_effects.append(BattleEffect.make("evasion", 3, 1, "flower_fairy_debuff_evasion", &"passive.flower_fairy"))
		if has_special_on_team(_ft_foe_team, "thorn_fairy_debuff_damage") and target.current_hp > 0:
			var _tf_hp_b = target.current_hp
			target.take_damage(5)
			garden_note += Tr.f(" [Фея шипов] +5 чистого урона. HP: %d → %d", [_tf_hp_b, target.current_hp])

		return Tr.f("%s: -%d к %s на %d {ход|хода|ходов}.%s", [target.unit_name, val, DataTables._effect_stat_name(stat), duration, garden_note])
	elif effect.contains("buff"):
		if block_buff_for_hopeless_stance(target):
			return ""
		target.apply_stat_change(stat, val)
		target.active_effects.append(BattleEffect.make(stat, val, duration).with_id(effect).with_source(ability.id))
		check_pegasus_ally_buff(target)
		return Tr.f("%s: +%d к %s на %d {ход|хода|ходов}.", [target.unit_name, val, DataTables._effect_stat_name(stat), duration])
	return ""

## Извлекает имя стата из названия эффекта.
## Пример: "target_debuff_accuracy" → "accuracy", "self_buff_damage" → "damage"
func extract_stat_name(effect: String) -> String:
	var stat = effect
	var prefixes = ["All_Enemies_", "All_Allies_", "all_allies_", "all_enemies_", "self_", "target_", "enemy_", "ally_"]
	for p in prefixes:
		if stat.begins_with(p):
			stat = stat.substr(p.length())
			break
	if stat.begins_with("buff_"):
		stat = stat.substr(5)
	elif stat.begins_with("debuff_"):
		stat = stat.substr(7)
	return stat


func dispel_effects(target: Combatant, type: String):
	var i := 0
	while i < target.active_effects.size():
		var effect = target.active_effects[i]
		var stat_name = effect.stat
		var effect_value = effect.value
		var should_remove := false

		var effect_id = effect.effect_id
		if effect.dispellable == false:
			i += 1
			continue
		if effect_id == "neverending_storm_mark":
			i += 1
			continue
		# Не снимаем локационные эффекты (swamp_debuff и helheim_fog)
		if effect_id == "swamp_debuff" or effect_id == "helheim_fog":
			i += 1
			continue
		var is_buff = effect_value > 0 and stat_name != "stun" and stat_name != "periodic_damage"

		if type == "all":
			should_remove = true
		elif type == "buff" and is_buff:
			should_remove = true
		elif type == "debuff" and !is_buff:
			should_remove = true

		if should_remove:
			if stat_name != "stun" and stat_name != "periodic_damage":
				target.apply_stat_change(stat_name, -effect_value)
			elif stat_name == "stun":
				target.is_stunned = false

			target.active_effects.remove_at(i)
		else:
			i += 1
	_scene.notify_units_changed()

## Снимает с юнита все дебаффы указанного стата (например, "accuracy").
## Используется эффектом dispel_accuracy_debuffs (способность «Мотивация» Капитана).
func dispel_stat_debuffs(target: Combatant, stat_name: String):
	var i := 0
	while i < target.active_effects.size():
		var effect = target.active_effects[i]
		var e_stat = effect.stat
		var e_val = effect.value
		if e_stat == stat_name and e_val < 0:
			target.apply_stat_change(e_stat, -e_val)
			target.active_effects.remove_at(i)
		else:
			i += 1
	_scene.notify_units_changed()

## Краб-коллектор: перенос всех баффов с source на dest (без изменения длительности).
func steal_buffs_from_to(source: Combatant, dest: Combatant) -> String:
	var i := 0
	var stolen := 0
	while i < source.active_effects.size():
		var e = source.active_effects[i]
		var e_stat = e.stat
		var e_val = e.value
		if e.dispellable == false:
			i += 1
			continue
		var is_buff = e_val > 0 and e_stat != "stun" and e_stat != "periodic_damage"
		if is_buff:
			# Снимаем с источника (реверс стата)
			source.apply_stat_change(e_stat, -e_val)
			source.active_effects.remove_at(i)
			# Переносим на получателя
			dest.apply_stat_change(e_stat, e_val)
			var _copy = e.copy()
			_copy.with_source(&"passive.crab_steal")
			dest.active_effects.append(_copy)
			stolen += 1
		else:
			i += 1
	_scene.notify_units_changed()
	if stolen > 0:
		return Tr.f("%s крадёт %d {бафф|баффа|баффов} у %s.", [dest.unit_name, stolen, source.unit_name])
	return Tr.f("%s: нет баффов для кражи у %s.", [dest.unit_name, source.unit_name])


func apply_tormentor_regen(caster: Combatant, dot_value: int, dot_duration: int) -> void:
	if caster == null or dot_value <= 0:
		return
	var team = _state.enemies_team if caster.is_enemy else _state.heroes_team
	for _t_u in team:
		if _t_u != null and _t_u.current_hp > 0 and _t_u.special_effect_type == Mechanics.TORMENTOR_DOT_REGEN:
			_t_u.active_effects.append(BattleEffect.make("regeneration", dot_value, dot_duration, "tormentor_regen", &"passive.tormentor"))
			_events.add_log(Tr.f("⛓ [Мучитель] %s получает регенерацию %d%% на %d {ход|хода|ходов} за наложение DoT союзником.", [_t_u.unit_name, dot_value, dot_duration]))
	return

## Чернобог «Надежды нет» / Дьявол «Оставь надежду»: если у цели в команде противников
## активна эта стойка, бафф не применяется — вместо этого цель получает урон (Дьявол
## также забирает 10 величия). Возвращает true, если бафф был заблокирован (вызывающий
## должен пропустить применение бафа). Общая точка входа для всех путей наложения
## баффа — apply_buff_to_unit(), генерального обработчика в apply_effect_to_target()
## и _apply_spell_to_target(); раньше проверка была только в apply_buff_to_unit(),
## и большинство баффов (через effect_types способностей и заклинания) её не проходили.
func block_buff_for_hopeless_stance(target: Combatant) -> bool:
	var enemy_team_of_target = _state.heroes_team if target.is_enemy else _state.enemies_team
	for u in enemy_team_of_target:
		if u != null and u.current_hp > 0 and u.active_stance != null:
			if u.active_stance.stance_effect_type == "chernobog_no_hope":
				var d = CombatCalculator.calculate_fixed_damage(u, target, 0.8)
				if d.is_hit:
					_unit_events.deal_damage(target, d.final_damage, d.is_crit)
					_events.add_log(Tr.f("  → [Надежды нет] %s не может получить бафф! Получает %d урона.", [target.unit_name, d.final_damage]))
					if target.current_hp <= 0:
						_events.add_log(Tr.f("  → %s повержен эффектом «Надежды нет»!", target.unit_name))
						_unit_events.on_unit_killed(target)
						_formation.compact_team(_state.heroes_team if not target.is_enemy else _state.enemies_team)
						_outcome.check_battle_end()
				else:
					_events.add_log(Tr.f("  → [Надежды нет] %s не может получить бафф (промах).", target.unit_name))
				return true
			elif u.active_stance.stance_effect_type == "devil_abandon_hope":
				var dd = CombatCalculator.calculate_fixed_damage(u, target, 0.15)
				if dd.is_hit:
					_unit_events.deal_damage(target, dd.final_damage, dd.is_crit)
				target.modify_majesty(-10)
				_events.add_log(Tr.f("  → [Оставь надежду] %s не может получить бафф! Получает %d урона, -10 величия.", [target.unit_name, dd.final_damage]))
				if target.current_hp <= 0:
					_events.add_log(Tr.f("  → %s повержен эффектом «Оставь надежду»!", target.unit_name))
					_unit_events.on_unit_killed(target)
					_formation.compact_team(_state.heroes_team if not target.is_enemy else _state.enemies_team)
					_outcome.check_battle_end()
				return true
	return false

## Применяет стат и добавляет эффект, при необходимости усиливая/копируя его.
func apply_buff_to_unit(target: Combatant, stat: String, value: int, duration: int, effect_id: String, source: StringName, log_arr: Array = []) -> void:
	if target == null or target.current_hp <= 0:
		return
	var is_buff = value > 0 and stat in [Stats.ACCURACY, Stats.DAMAGE, Stats.ARMOR, Stats.EVASION, Stats.CRIT, Stats.INITIATIVE]
	var team = _state.enemies_team if target.is_enemy else _state.heroes_team
	# Нага монах: «Часть вселенной» — при получении баффа союзником, +7 удачи 1 ход + heal 7%
	if is_buff:
		for _nu_u in team:
			if _nu_u != null and _nu_u.current_hp > 0 and _nu_u != target and _nu_u.active_stance != null and _nu_u.active_stance.stance_effect_type == "naga_universe":
				target.apply_stat_change("crit", 7)
				target.active_effects.append(BattleEffect.make("crit", 7, 1, "naga_universe", &"naga_monk.universe"))
				var _nu_heal := int(target.max_hp * 0.07)
				if _nu_heal > 0:
					target.apply_stat_change("hp", _nu_heal)
				break
		# Гном-кузнец: пассивка — при баффе союзника получает +5 брони на 2 хода
		for _ds_u in team:
			if _ds_u != null and _ds_u.current_hp > 0 and _ds_u != target and _ds_u.special_effect_type == Mechanics.DWARF_SMITH_ALLY_BUFF:
				_ds_u.apply_stat_change("armor", 5)
				_ds_u.active_effects.append(BattleEffect.make("armor", 5, 2, "dwarf_smith_ally_buff", &"passive.dwarf_smith_allies"))
	# Иммунитет к дебаффам (Сфинкс, Чёрная маска Чернобога, стойка Дану)
	if not is_buff and value < 0:
		var blocked := debuff_blocked(target)
		if blocked != "":
			if log_arr != null:
				log_arr.append(blocked)
			return
	# Чернобог: «Надежды нет» / Дьявол: «Оставь надежду» — противники не могут получать баффы
	if is_buff:
		if block_buff_for_hopeless_stance(target):
			return
		# Дева: +100% к изначальному баффу за каждую живую Деву в команде цели (линейно)
		var virgo_count := 0
		for u in team:
			if u and u.current_hp > 0 and u.special_effect_type == Mechanics.VIRGO_BUFF_AMPLIFY:
				virgo_count += 1
		if virgo_count > 0:
			value *= (1 + virgo_count)
			if not log_arr.is_empty():
				log_arr.append(Tr.f("  → [Дева] Бафф %s усилен на +%d%% (x%d, итого %d).", [target.unit_name, virgo_count * 100, 1 + virgo_count, value]))
	target.apply_stat_change(stat, value)
	target.active_effects.append(BattleEffect.make(stat, value, duration).with_id(effect_id).with_source(source))
	if is_buff:
		# Близнецы: копия баффа на каждого живого Близнеца в команде цели
		for u in team:
			if u and u.current_hp > 0 and u != target and u.special_effect_type == Mechanics.GEMINI_BUFF_COPY:
				u.apply_stat_change(stat, value)
				u.active_effects.append(BattleEffect.make(stat, value, duration).with_id(effect_id + "_gemini_copy").with_source(EffectSource.variant(source, &"gemini_copy")))
				if not log_arr.is_empty():
					log_arr.append(Tr.f("  → [Близнецы] %s получает копию: +%d %s.", [u.unit_name, value, stat]))
