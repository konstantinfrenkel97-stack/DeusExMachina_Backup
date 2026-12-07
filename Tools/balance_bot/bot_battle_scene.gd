extends BattleScene

## Сцена боя для бота баланса (см. Tools/balance_bot/README.md).
##
## Это та же battle_scene.tscn и та же логика BattleScene/Battle/*.gd — подменены только
## модули, которые отвечают за экран, звук и ожидания (баннеры, HUD, визуалы юнитов,
## вспышки/звуки ударов, реплики), и конец боя (без возврата в меню). Плюс крючки:
## ход бога отдаётся боту (bot_policy.gd), урон/лечение/убийства/способности считаются
## для статистики. Ни одна игровая формула здесь не продублирована.
##
## Скрипт ставится на инстанс battle_scene.tscn через set_script() ДО add_child()
## (см. balance_bot.gd::_run_battle), поэтому class_name не нужен.

var bot_policy = null
var bot_max_rounds: int = 60
var bot_log_enabled: bool = false
var bot_log: PackedStringArray = []

var bot_finished: bool = false
var bot_outcome: String = ""
var bot_round_start: bool = false
var bot_turn_requests: int = 0

# Combatant -> Dictionary со статистикой юнита за бой.
var _st_units: Dictionary = {}
# "путь|способность" -> {"uses", "dmg", "heal", "kills"}
var _st_abilities: Dictionary = {}
# название заклинания -> {"casts", "dmg", "kills"}
var _st_spells: Dictionary = {}
# Последнее известное HP юнита — чтобы считать фактический урон/лечение без overkill/overheal.
var _last_hp: Dictionary = {}
var _initial_units: Array = []
var _cur_action_key: String = ""
# Эффекты и оглушения всех юнитов на момент начала способности — чтобы посчитать,
# какие баффы/дебаффы/оглушения она наложила (урон и лечение видны и так).
var _cur_action_attacker: Combatant = null
var _pre_effects: Dictionary = {}
var _pre_stunned: Dictionary = {}
var _cur_spell_name: String = ""


## Ставит модули боя: оригинальные — где важна логика, подклассы — где только экран/звук.
## Повторяет список из BattleScene._init() целиком, чтобы не зависеть от того, вызвал ли
## движок родительский _init() при set_script().
func install_bot_modules(policy, max_rounds: int, log_enabled: bool) -> void:
	bot_policy = policy
	bot_max_rounds = max_rounds
	bot_log_enabled = log_enabled
	# Звук и вспышки ударов показывает презентер (п.4 код-ревью) — боту они не нужны.
	events.attack_effects.disconnect(_presenter._play_attack_effects)
	events.attack_sfx.disconnect(_presenter._play_attack_sfx)
	events.attack_flash.disconnect(_presenter._show_attack_flash)
	_menus = BattleMenus.new(self)
	_start = BotStart.new(self)
	_hud = BotHud.new(self)
	_info = BotUnitInfo.new(self)
	_turns = BotTurns.new(self)
	_targeting = BattleTargeting.new(self)
	_ai = BattleAI.new(self)
	_abilities = BotAbilities.new(self)
	_passives = BattlePassives.new(self)
	_field = BotField.new(self)
	_unit_events = BotUnitEvents.new(self)
	_outcome = BotOutcome.new(self)
	_spells = BotSpells.new(self)


func _process(_delta: float) -> void:
	pass


func _log_combat(message: String):
	if bot_log_enabled:
		bot_log.append(message)


# ══════════════════════════════════════════════
#  Крючки, которые вызывают модули-подклассы
# ══════════════════════════════════════════════

func _bot_after_spawn() -> void:
	for unit in state.heroes_team + state.enemies_team:
		if unit != null and not _initial_units.has(unit):
			_initial_units.append(unit)
			var st := _stats_for(unit)
			st["pos"] = unit.position_index
			_last_hp[unit] = unit.current_hp
			# Лечение врагов игра никуда не отправляет (сигнал healed подключён только у богов) —
			# подписываемся сами, чтобы видеть регенерацию/лечение врагов в статистике.
			if unit.is_enemy and not unit.healed.is_connected(_bot_on_healed):
				unit.healed.connect(_bot_on_healed.bind(unit))


func _bot_request_turn(serial: int) -> void:
	if bot_finished or not state.battle_running or serial != state.turn_serial or not waiting_for_player:
		return
	bot_turn_requests += 1
	if bot_policy != null:
		bot_policy.take_turn(self)
	# Подстраховка: если политика не смогла завершить ход (ошибка в способности, цель стала
	# недоступной и т.п.) — пропускаем ход, иначе бой бы встал.
	if state.battle_running and serial == state.turn_serial and waiting_for_player:
		waiting_for_target = false
		_waiting_for_ultimate_target = false
		_waiting_for_spell_target = false
		selected_ability = null
		_selected_spell = null
		_turns.on_skip_turn_pressed()


func _bot_on_battle_end(outcome: String) -> void:
	if bot_finished:
		return
	bot_finished = true
	bot_outcome = outcome
	state.battle_running = false
	waiting_for_player = false


func _bot_begin_action(attacker: Combatant, ability: AbilityResource) -> void:
	_refresh_last_hp()
	_cur_action_key = "%s|%s" % [attacker.source_resource_path, ability.name]
	var ab := _ability_stats(_cur_action_key)
	ab["uses"] += 1
	var st := _stats_for(attacker)
	if ability == attacker.ultimate_ability:
		st["ults"] += 1
	_cur_action_attacker = attacker
	_pre_effects.clear()
	_pre_stunned.clear()
	for unit in state.heroes_team + state.enemies_team:
		if unit != null and not _pre_effects.has(unit):
			_pre_effects[unit] = unit.active_effects.duplicate(false)
			_pre_stunned[unit] = unit.is_stunned


func _bot_end_action() -> void:
	if _cur_action_key != "" and _cur_action_attacker != null:
		_count_applied_effects(_ability_stats(_cur_action_key), _cur_action_attacker)
	_cur_action_key = ""
	_cur_action_attacker = null


## Новые эффекты после способности: на союзниках (и себе) — баффы, на противниках — дебаффы,
## периодический урон и оглушения.
func _count_applied_effects(ab: Dictionary, attacker: Combatant) -> void:
	for unit in _pre_effects.keys():
		var before: Array = _pre_effects[unit]
		var hostile: bool = unit.is_enemy != attacker.is_enemy
		if hostile and unit.is_stunned and not bool(_pre_stunned.get(unit, false)):
			ab["stuns"] += 1
		for e in unit.active_effects:
			var seen := false
			for old in before:
				if is_same(old, e):
					seen = true
					break
			if seen:
				continue
			var stat := str(Combatant._effect_get(e, "stat", ""))
			var value = Combatant._effect_get(e, "value", 0)
			var negative: bool = (value is int or value is float) and float(value) < 0.0
			if stat == "stun" or stat == "trigger_marker":
				continue
			if hostile:
				if stat == "periodic_damage":
					ab["dots"] += 1
				elif negative:
					ab["debuffs"] += 1
			elif not negative:
				ab["buffs"] += 1


func _bot_begin_spell(spell: SpellResource) -> void:
	_refresh_last_hp()
	_cur_spell_name = spell.spell_name


func _bot_end_spell(spell: SpellResource) -> void:
	_cur_spell_name = ""
	var sp := _spell_stats(spell.spell_name)
	sp["casts"] += 1


func _refresh_last_hp() -> void:
	for unit in state.heroes_team + state.enemies_team:
		if unit != null:
			_last_hp[unit] = unit.current_hp


## Кто «виноват» в изменении HP цели: активный юнит хода, если он с противоположной
## стороны (урон) или с той же (лечение). В начале раунда (локации, ауры) — никто.
func _bot_source_for(target: Combatant, hostile: bool) -> Combatant:
	if bot_round_start or state.active_unit == null:
		return null
	if hostile and state.active_unit.is_enemy != target.is_enemy:
		return state.active_unit
	if not hostile and state.active_unit.is_enemy == target.is_enemy:
		return state.active_unit
	return null


func _bot_on_damaged(amount: int, unit: Combatant) -> void:
	if unit == null or amount <= 0:
		return
	var before: int = int(_last_hp.get(unit, unit.current_hp + amount))
	var real: int = clampi(before - unit.current_hp, 0, amount) if unit.current_hp > 0 else mini(amount, maxi(before, 0))
	_last_hp[unit] = unit.current_hp
	var st := _stats_for(unit)
	st["dmg_taken"] += real
	var src := _bot_source_for(unit, true)
	if src != null:
		_stats_for(src)["dmg_dealt"] += real
		if _cur_action_key != "":
			_ability_stats(_cur_action_key)["dmg"] += real
	if _cur_spell_name != "" and unit.is_enemy:
		_spell_stats(_cur_spell_name)["dmg"] += real


func _bot_on_healed(amount: int, unit: Combatant) -> void:
	if unit == null or amount <= 0:
		return
	var before: int = int(_last_hp.get(unit, unit.current_hp - amount))
	var real: int = clampi(unit.current_hp - before, 0, amount)
	_last_hp[unit] = unit.current_hp
	_stats_for(unit)["heal_recv"] += real
	var src := _bot_source_for(unit, false)
	if src != null:
		_stats_for(src)["heal_done"] += real
		if _cur_action_key != "":
			_ability_stats(_cur_action_key)["heal"] += real


func _bot_on_killed(victim: Combatant) -> void:
	if victim == null or victim.death_processed:
		return
	_stats_for(victim)["died"] = true
	_stats_for(victim)["died_round"] = state.current_round
	var killer: Combatant = victim.killed_by
	if killer == null or killer.is_enemy == victim.is_enemy:
		killer = _bot_source_for(victim, true)
	if killer != null:
		_stats_for(killer)["kills"] += 1
		if _cur_action_key != "" and _cur_action_key.begins_with(killer.source_resource_path + "|"):
			_ability_stats(_cur_action_key)["kills"] += 1
	if _cur_spell_name != "" and victim.is_enemy:
		_spell_stats(_cur_spell_name)["kills"] += 1


func _stats_for(unit: Combatant) -> Dictionary:
	if not _st_units.has(unit):
		_st_units[unit] = {
			"path": unit.source_resource_path, "name": unit.unit_name, "enemy": unit.is_enemy,
			"pos": unit.position_index, "dmg_dealt": 0, "dmg_taken": 0, "heal_done": 0,
			"heal_recv": 0, "kills": 0, "died": false, "actions": 0, "ults": 0,
		}
	return _st_units[unit]


func _ability_stats(key: String) -> Dictionary:
	if not _st_abilities.has(key):
		_st_abilities[key] = {"uses": 0, "dmg": 0, "heal": 0, "kills": 0, "buffs": 0, "debuffs": 0, "dots": 0, "stuns": 0}
	return _st_abilities[key]


func _spell_stats(spell_name: String) -> Dictionary:
	if not _st_spells.has(spell_name):
		_st_spells[spell_name] = {"casts": 0, "dmg": 0, "kills": 0}
	return _st_spells[spell_name]


func bot_note_hero_action(hero: Combatant) -> void:
	_stats_for(hero)["actions"] += 1


## Итог боя для раннера: исход, длительность, доли оставшегося HP и статистика по юнитам.
func bot_collect_result() -> Dictionary:
	var hero_hp := 0
	var hero_max := 0
	var enemy_hp := 0
	var enemy_max := 0
	var units: Array = []
	for unit in _st_units.keys():
		var st: Dictionary = _st_units[unit].duplicate()
		var initial: bool = _initial_units.has(unit)
		st["summon"] = not initial
		st["hp_end"] = maxi(unit.current_hp, 0)
		st["max_hp"] = unit.max_hp
		st["alive"] = unit.current_hp > 0
		units.append(st)
		if not initial:
			continue
		if unit.is_enemy:
			enemy_hp += maxi(unit.current_hp, 0)
			enemy_max += unit.max_hp
		else:
			hero_hp += maxi(unit.current_hp, 0)
			hero_max += unit.max_hp
	return {
		"result": bot_outcome if bot_outcome != "" else "stalled",
		"rounds": state.current_round,
		"hero_hp_frac": float(hero_hp) / float(maxi(hero_max, 1)),
		"enemy_hp_frac": float(enemy_hp) / float(maxi(enemy_max, 1)),
		"fantasy_left": state.current_fantasy,
		"units": units,
		"abilities": _st_abilities,
		"spells": _st_spells,
	}


# ══════════════════════════════════════════════
#  Модули-подклассы: только экран/звук/ожидания + крючки статистики
# ══════════════════════════════════════════════

class BotStart extends BattleStart:
	func spawn_teams_from_resources():
		super()
		_scene.call("_bot_after_spawn")


class BotHud extends BattleHud:
	## Ход бога: вместо кнопок — запрос решения у бота (отложенно, как клик игрока).
	func show_player_interface(god: Combatant):
		_scene.waiting_for_target = false
		_scene.selected_ability = null
		_scene._log_combat("Ваш ход: %s (линия %d)" % [god.unit_name, god.position_index + 1])
		_scene.call_deferred("_bot_request_turn", _scene.state.turn_serial)

	func refresh_ability_buttons_availability(_god: Combatant) -> void:
		pass

	func show_ability_banner(_ability_name: String) -> void:
		pass

	func update_marks_display():
		pass

	func update_turn_order_display():
		pass

	func _show_ability_controls() -> void:
		pass

	func hide_ability_controls() -> void:
		pass


class BotUnitInfo extends BattleUnitInfo:
	func show_unit_info_panel(_unit: Combatant) -> void:
		pass

	func _update_ability_target_preview(_hovered: Combatant) -> void:
		pass

	func clear_ability_target_preview() -> void:
		pass

	func clear_pinned_unit_info() -> void:
		_scene._pinned_hover_unit = null


class BotField extends BattleField:
	## Визуалы юнитов не создаются вовсе: вся логика боя работает с heroes_team/enemies_team,
	## а пути, которые трогают визуалы, проверяют их на null.
	func create_visual(_combatant: Combatant, _path: String, _visuals_array: Array, _index: int):
		pass

	func update_all_visuals():
		# Единственная логическая часть оригинала — пересчёт пассивных аур.
		_scene._passives.refresh_passive_auras_for_all_units()

	func _sync_visual_positions():
		pass

	func sync_status_bar_positions() -> void:
		pass

	func update_active_highlight():
		pass


class BotAbilities extends BattleAbilities:
	func maybe_play_ability_voice_line(_attacker: Combatant, _ability: AbilityResource, _at_stance_trigger: bool = false) -> void:
		pass

	func use_ability(attacker: Combatant, defender: Combatant, ability: AbilityResource):
		_scene.call("_bot_begin_action", attacker, ability)
		super(attacker, defender, ability)
		_scene.call("_bot_end_action")


class BotSpells extends BattleSpells:
	func apply_spell_to_target(target: Combatant, spell: SpellResource):
		_scene.call("_bot_begin_spell", spell)
		super(target, spell)

	func deduct_spell(spell: SpellResource):
		super(spell)
		_scene.call("_bot_end_spell", spell)

	## «Перечитать» перезагрузила бы текущую сцену (т.е. раннер бота) — бот его не применяет,
	## но на всякий случай глушим и здесь.
	func _restart_battle_from_spell() -> void:
		pass


class BotUnitEvents extends BattleUnitEvents:
	## Без вспышки урона на спрайте (визуалов нет); статистика миссии — как в игре.
	func on_unit_damaged(amount: int, unit: Combatant):
		_scene.call("_bot_on_damaged", amount, unit)
		_track_mission_damage_stats(unit, amount)

	func on_unit_healed(amount: int, unit: Combatant) -> void:
		_scene.call("_bot_on_healed", amount, unit)
		super(amount, unit)

	func on_unit_killed(victim: Combatant, log_lines: Array = []):
		_scene.call("_bot_on_killed", victim)
		super(victim, log_lines)


class BotTurns extends BattleTurns:
	func start_new_round():
		if _scene.state.current_round >= int(_scene.get("bot_max_rounds")):
			_scene._log_combat("Бот: лимит раундов — ничья.")
			_scene.call("_bot_on_battle_end", "timeout")
			return
		_scene.set("bot_round_start", true)
		super()
		_scene.set("bot_round_start", false)


class BotOutcome extends BattleOutcome:
	## «Битва»: без синхронизации с кампанией и без возврата в меню — только фиксируем исход.
	## Бой миссии: те же итоги, что в игре (HP и величие богов, побеждённые немезисы,
	## забвение погибших), но без паузы и смены сцены — возврат в миссию делает раннер
	## через bot_return_to_mission().
	func end_battle(victory: bool = false) -> void:
		if _scene.state.battle_ending:
			return
		_scene.state.battle_ending = true
		if CombatManager.is_mission_battle:
			_sync_campaign_hero_health()
			_sync_mission_hero_majesty()
			if victory:
				_mark_defeated_nemeses()
			_apply_death_fading()
		_scene.call("_bot_on_battle_end", "win" if victory else "loss")

	## Как _return_to_mission_after_battle()/_return_to_mission_after_defeat(), без смены сцены.
	func bot_return_to_mission(victory: bool) -> void:
		CombatManager.is_mission_battle = false
		if victory:
			_apply_post_battle_outcome_effects()
			if not MissionState.advance_after_battle():
				MissionState.pending_mission_end_kind = MissionState.MissionEndKind.VICTORY
		else:
			_clear_post_battle_outcome_effects()
			MissionState.pending_mission_end_kind = MissionState.MissionEndKind.DEFEAT
