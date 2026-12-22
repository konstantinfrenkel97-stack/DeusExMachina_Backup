extends RefCounted
class_name BattleAbilities

## Применение способностей (use_ability) и его звук/вспышки/реплики, длительность эффектов.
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
var _marks: BattleMarks:
	get: return _scene.marks
var _outcome: BattleOutcome:
	get: return _scene._outcome
var _passives: BattlePassives:
	get: return _scene._passives
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events
## Уникальные механики способностей по ability_marker (Battle/ability_marker_handlers.gd).
var _markers: AbilityMarkerHandlers

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene
	_markers = AbilityMarkerHandlers.new(owner_scene)

## Проигрывает одну из ability.voice_lines для бога-игрока (не для врагов). Правила:
## - ПЕРВОЕ применение конкретной способности этим богом в этом бою — всегда (100%),
##   игрок должен хотя бы раз услышать реплику новой способности;
## - ультимативная способность — всегда (100%);
## - иначе — базовый шанс из настроек (GameSettings.voice_line_base_chance(): редко 15%,
##   обычно 30%, часто 50%);
## - одна и та же фраза не повторяется чаще, чем раз в VOICE_LINE_REPEAT_COOLDOWN_ROUNDS
##   раундов — если в пуле способности есть другие варианты, выбирается один из них;
## - НИКОГДА две реплики не звучат одновременно по всей команде богов: пока предыдущая
##   ещё не доиграла (оценка по реальной длительности трека, _voice_line_busy_until_msec),
##   новая не запускается вовсе (не встаёт в очередь — просто эта конкретная попытка молчит).
## Само облачко/звук рисует CombatantVisual, подписанный на Combatant.voice_line_used.
## Стойки, у которых реплика звучит в момент самого удара (срабатывания стойки
## на следующем ходу), а не при входе в стойку.
const VOICE_AT_STANCE_TRIGGER := ["loki_ragnarok", "thunder_wrath"]

# Состояние анти-повтора реплик — живёт только на время этого боя (модуль создаётся
# вместе со сценой боя).
var voice_line_first_cast_seen: Dictionary = {}
var voice_line_last_round: Dictionary = {}
var voice_line_busy_until_msec: int = 0

func maybe_play_ability_voice_line(attacker: Combatant, ability: AbilityResource, at_stance_trigger: bool = false) -> void:
	if attacker == null or ability == null or attacker.is_enemy or ability.voice_lines.is_empty():
		return
	# «Рагнарек» Локи и «Гнев Бога Грома» Зевса: реплика звучит в момент удара
	# (_trigger_loki_ragnarok/_trigger_thunder_wrath вызывают с at_stance_trigger=true),
	# а не при входе в стойку — иначе она проигрывалась бы за ход до самой атаки.
	# Раньше этот же фильтр срабатывал и при вызове из _trigger_loki_ragnarok, и
	# реплика «Рагнарека» не звучала вовсе.
	if not at_stance_trigger and VOICE_AT_STANCE_TRIGGER.has(ability.stance_effect_type):
		return
	if Time.get_ticks_msec() < voice_line_busy_until_msec:
		return

	var cast_key: String = "%d|%d" % [attacker.get_instance_id(), ability.get_instance_id()]
	var is_first_cast: bool = not voice_line_first_cast_seen.has(cast_key)
	var is_ultimate: bool = ability == attacker.ultimate_ability
	if not (is_first_cast or is_ultimate) and randf() >= GameSettings.voice_line_base_chance():
		return

	# Избегаем фразы, звучавшей от этого бога совсем недавно, если в пуле есть другая.
	var candidates: Array[VoiceLineResource] = ability.voice_lines.duplicate()
	if candidates.size() > 1:
		var fresh: Array[VoiceLineResource] = []
		for vl in candidates:
			var line_key: String = "%d|%s" % [attacker.get_instance_id(), vl.text]
			var last_round: int = int(voice_line_last_round.get(line_key, -BattleScene.VOICE_LINE_REPEAT_COOLDOWN_ROUNDS))
			if _state.current_round - last_round >= BattleScene.VOICE_LINE_REPEAT_COOLDOWN_ROUNDS:
				fresh.append(vl)
		if not fresh.is_empty():
			candidates = fresh
	var voice_line: VoiceLineResource = candidates[randi() % candidates.size()]
	if voice_line == null or voice_line.audio == null:
		return

	voice_line_first_cast_seen[cast_key] = true
	voice_line_last_round["%d|%s" % [attacker.get_instance_id(), voice_line.text]] = _state.current_round
	var length_sec: float = voice_line.audio.get_length()
	voice_line_busy_until_msec = Time.get_ticks_msec() + int(maxf(length_sec, 0.6) * 1000.0)
	attacker.voice_line_used.emit(voice_line.text, voice_line.audio)

## Шанс, с которым Метка невинности, Сатир и Провокация перехватывают одиночную атаку.
const SINGLE_TARGET_REDIRECT_CHANCE := 0.5
## «Сердце природы» (Дану): доля макс. здоровья, которую получает самый раненый союзник.
const DANU_HEART_HEAL_FRACTION := 0.10

## Одиночная атака по противнику может уйти на другого юнита — по порядку:
## 1) Метка невинности на цели — на случайного союзника цели;
## 2) Сатир-цель (special_effect_type "satyr_redirect") — на случайного союзника;
## 3) союзник цели с Провокацией — на него самого (первый такой в команде).
## Каждый шаг смотрит на уже перенаправленную цель. Порядок проверок и бросков randf() —
## часть поведения (эталон способностей).
func redirect_single_target_attack(attacker: Combatant, defender: Combatant, ability: AbilityResource, log_lines: Array[String]) -> Combatant:
	if ability.target_type == TargetTypes.SELF or ability.target_type == TargetTypes.ALL_ENEMIES or ability.target_type == TargetTypes.ALL_ALLIES:
		return defender
	if attacker.is_enemy != defender.is_enemy and _effects.has_innocence(defender):
		defender = _redirect_to_random_ally(defender, Tr.t("  → [Метка невинности] %s перенаправляет атаку на %s!"), log_lines)
	if attacker.is_enemy != defender.is_enemy and defender.special_effect_type == Mechanics.SATYR_REDIRECT:
		defender = _redirect_to_random_ally(defender, Tr.t("  → [Сатир] Атака перенаправлена с %s на %s!"), log_lines)
	if attacker.is_enemy != defender.is_enemy:
		var target_team: Array = _state.enemies_team if defender.is_enemy else _state.heroes_team
		for ally in target_team:
			if ally and ally.current_hp > 0 and ally != defender and _effects.has_provocation(ally):
				if randf() < SINGLE_TARGET_REDIRECT_CHANCE:
					log_lines.append(Tr.f("  → [Провокация] %s перенаправляет атаку на себя!", ally.unit_name))
					defender = ally
				break
	return defender

## С шансом SINGLE_TARGET_REDIRECT_CHANCE — случайный живой союзник цели вместо неё.
func _redirect_to_random_ally(defender: Combatant, log_format: String, log_lines: Array[String]) -> Combatant:
	var team: Array = _state.heroes_team if not defender.is_enemy else _state.enemies_team
	var allies: Array = _formation.get_living_team_members(team).filter(func(unit): return unit != defender)
	if not allies.is_empty() and randf() < SINGLE_TARGET_REDIRECT_CHANCE:
		var redirected: Combatant = allies.pick_random()
		log_lines.append(log_format % [defender.unit_name, redirected.unit_name])
		return redirected
	return defender

func use_ability(attacker: Combatant, defender: Combatant, ability: AbilityResource):
	_events.ability_banner.emit(ability)
	maybe_play_ability_voice_line(attacker, ability)
	var log_lines: Array[String] = []
	log_lines.append(Tr.f("%s использует «%s».", [attacker.unit_name, ability.get_display_name()]))
	var voodoo_effect_snapshot: Array = _passives.snapshot_active_effects()
	# Контекст применения — единственное место, где живёт его состояние (цель, попадание,
	# крит, урон); фазы ниже и обработчики маркеров читают и меняют одни и те же поля.
	var ctx := AbilityContext.new(attacker, defender, ability, [], log_lines, voodoo_effect_snapshot)
	_on_ability_start(ctx)
	# ═══ Перенаправление одиночной атаки: Метка невинности → Сатир → Провокация ═══
	ctx.defender = redirect_single_target_attack(attacker, defender, ability, log_lines)
	_apply_self_effects(ctx)
	ctx.targets = _collect_targets(attacker, ctx.defender, ability)
	# Маркеры, срабатывающие один раз до цикла по целям (Посейдон «ШТОРМ»).
	_markers.dispatch(&"before_targets", ctx)
	for target_idx in range(ctx.targets.size()):
		var target: Combatant = ctx.targets[target_idx]
		if target == null or target.current_hp <= 0:
			continue
		ctx.target = target
		ctx.target_idx = target_idx
		_resolve_target(ctx)
		if ctx.abort:
			return
		if ctx.stop_targets:
			break
	_finish_ability(ctx)


## Одна цель применения. Выход с ctx.abort (бой окончен), ctx.stop_targets (больше целей
## не обрабатывать) или ctx.skip_target (дальше по этой цели не идти) — от обработчиков маркеров.
func _resolve_target(ctx: AbilityContext) -> void:
	_begin_target(ctx)
	if ctx.deals_damage:
		_react_to_incoming_attack(ctx)
		_roll_ability_damage(ctx)
		if not ctx.dmg_result.is_hit:
			_on_attack_missed(ctx)
		else:
			_on_attack_hit(ctx)
			if ctx.abort:
				return
	_on_target_resolved(ctx)
	if ctx.abort:
		return
	# ═══ Обработчики маркеров способностей (post_hit) — см. Battle/ability_marker_handlers.gd ═══
	_markers.dispatch(&"post_hit", ctx)
	if ctx.abort or ctx.stop_targets or ctx.skip_target:
		return
	_after_target_hit(ctx)
	# ═══ Обработчики маркеров способностей (post_majesty) ═══
	_markers.dispatch(&"post_majesty", ctx)
	if ctx.abort or ctx.stop_targets or ctx.skip_target:
		return
	# ── Запускаемые один раз за применение способности ──
	ctx._stars_run_once = ctx.targets.is_empty() or ctx.target == ctx.targets[0]
	if ctx._stars_run_once and _passives.should_trigger_thor_hammer_of_lightning(ctx.attacker, ctx.ability):
		_passives.trigger_thor_hammer_of_lightning(ctx.attacker, ctx.log_lines)
	# ═══ Обработчики маркеров способностей (post_stars) ═══
	_markers.dispatch(&"post_stars", ctx)


## Попадание ударной способностью: урон и все реакции на него.
func _on_attack_hit(ctx: AbilityContext) -> void:
	_compute_hit_damage(ctx)
	_deal_hit_damage(ctx)
	_react_to_damage_taken(ctx)
	if ctx.abort:
		return
	_on_target_wounded(ctx)
	_on_target_low_hp(ctx)
	_on_hit_passives(ctx)
	_log_hit_result(ctx)


## Список целей: на себя, по всей команде или выбранная цель + extra_targets_count позади.
func _collect_targets(attacker: Combatant, defender: Combatant, ability: AbilityResource) -> Array:
	var targets: Array = []
	if ability.target_type == TargetTypes.SELF:
		targets = [attacker]
	elif ability.target_type == TargetTypes.ALL_ENEMIES or ability.target_type == TargetTypes.ALL_ALLIES:
		targets = _formation.get_all_targets(ability, attacker)
	else:
		targets.append(defender)
		if ability.extra_targets_count > 0:
			var team = _state.enemies_team if defender.is_enemy else _state.heroes_team
			for i in range(ability.extra_targets_count):
				var next_pos = defender.position_index + i + 1
				for unit in team:
					if unit and unit.position_index == next_pos and unit.current_hp > 0:
						targets.append(unit)
						break
	return targets


## Сердце природы (Дану): лечение самого раненого союзника при каждом применении.
func _on_ability_start(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var log_lines: Array[String] = ctx.log_lines
	# ═══ Сердце природы: каждый раз, когда Дану применяет способность, бог с наименьшим
	# HP в её команде восстанавливает 10% от макс. здоровья ═══
	if attacker.has_item_effect("duna_heart_heal_lowest"):
		var _dh_team = _state.enemies_team if attacker.is_enemy else _state.heroes_team
		var _dh_lowest: Combatant = null
		for _dh_u in _dh_team:
			if _dh_u and _dh_u.current_hp > 0:
				if _dh_lowest == null or _dh_u.current_hp < _dh_lowest.current_hp:
					_dh_lowest = _dh_u
		if _dh_lowest != null:
			var _dh_heal := int(_dh_lowest.max_hp * DANU_HEART_HEAL_FRACTION)
			if _dh_heal > 0:
				var _dh_hp_before = _dh_lowest.current_hp
				_dh_lowest.apply_stat_change("hp", _dh_heal)
				log_lines.append(Tr.f("  → [Сердце природы] %s восстанавливает %d HP (%d → %d).", [_dh_lowest.unit_name, _dh_heal, _dh_hp_before, _dh_lowest.current_hp]))


## Эффекты способности на самого применяющего (self_*, Метка Вечной Бури).
func _apply_self_effects(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var log_lines: Array[String] = ctx.log_lines
	# 1. Self-эффекты (бафф на атакующего и т.п.)
	for effect in ability.effect_types:
		if effect == "neverending_storm_mark":
			attacker.active_effects.append(BattleEffect.make("neverending_storm_mark", 1, -1, "neverending_storm_mark").not_dispellable())
			log_lines.append(Tr.f("  → %s получает Метку Вечной Бури (стаки: %d).", [
				attacker.unit_name,
				attacker.active_effects.filter(func(e): return e.effect_id == "neverending_storm_mark").size()
			]))
		elif effect.begins_with("self_"):
			var note = _effects.apply_effect_to_target(attacker, attacker, effect, ability)
			if note != "":
				log_lines.append("  → " + note)


## Наносит ли удар; промах для способностей без урона; вспышка «при применении».
func _begin_target(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	ctx.deals_damage = ability.damage_modifier > 0
	# Флибустьер «Я знаю, что делаю» / Матрос с бомбой «Бомбардировка»: damage_modifier
	# здесь используется только отложенным триггером стойки (2/4 удара в начале след. хода) —
	# сам момент входа в стойку не должен наносить немедленный удар по цели.
	# Красный Они «Пламенный дождь» — то же самое: 0.3 — множитель 5 ударов в начале
	# следующего хода; раньше вход в стойку бил по самому Они (цель «На себя»).
	if ability.stance_effect_type == "filibuster_double_hit" or ability.stance_effect_type == "bombardment_stance" \
			or ability.stance_effect_type == "oni_flaming_rain" or ability.stance_effect_type == "indigo_hunt_stance":
		ctx.deals_damage = false
	# Применять ли эффекты/дебаффы по цели: на союзника (или себя) — всегда;
	# на врага — по проверке точности vs уклонения, даже если способность не наносит
	# урон напрямую (иначе дебафф накладывался бы гарантированно, минуя промах).
	# Наносящие урон способности сами проверяют попадание чуть ниже.
	ctx.attack_landed = not ctx.deals_damage
	if not ctx.deals_damage and target.is_enemy != attacker.is_enemy:
		ctx.attack_landed = CombatCalculator.check_hit(attacker.accuracy, target.evasion)
		if not ctx.attack_landed:
			log_lines.append(Tr.f("  → %s промахивается мимо %s.", [attacker.unit_name, target.unit_name]))
	# Способности без обычного удара (баффы, лечение, стойки, дебаффы) с флагом
	# attack_effect_on_cast: вспышка и звук — в момент применения, на каждой цели
	# (на противнике — только при попадании). Ударные показывают их ниже, при ударе.
	if not ctx.deals_damage and ctx.attack_landed and ability.attack_effect_on_cast \
			and ability.attack_effect_texture != null:
		_events.attack_effects.emit(ability, target)
	ctx.is_crit_landed = false


## Реакции цели на саму попытку атаки (Налётчик, стойки титанов, Единорог, Колючий куст).
func _react_to_incoming_attack(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# Налётчик реагирует на саму попытку атаки, даже на промах
	var targeted_note = target.on_targeted_by_attack()
	if targeted_note != "":
		log_lines.append("  → " + targeted_note)


	# ═══ Реакция стоек титанов на направленную по ним атаку ═══
	if target.active_stance != null:
		var _tstance = target.active_stance.stance_effect_type
		if _tstance == "titan_indestructible":
			target.apply_stat_change("armor", 5)
			target.active_effects.append(BattleEffect.make("armor", 5, 3, "titan_indestructible_armor", &"armored_titan.titan_indestructible"))
			log_lines.append(Tr.f("  → [Несокрушимый] %s: +5 брони за атаку по нему (3 хода).", target.unit_name))
		elif _tstance == "titan_born_to_battle":
			target.apply_stat_change("damage", 10)
			target.active_effects.append(BattleEffect.make("damage", 10, 2, "titan_born_to_battle_damage", &"attacking_titan.titan_born_to_battle"))
			log_lines.append(Tr.f("  → [Рождённый для битвы] %s: +10 урона за атаку по нему (2 хода).", target.unit_name))
		elif _tstance == "kirin_lightning_dodge":
			# +3 уклонения за каждую единицу разницы в инициативе с атакующим
			var _kdiff := absi(target.initiative - attacker.initiative)
			var _kev = 3 * _kdiff
			if _kev > 0:
				target.apply_stat_change("evasion", _kev)
				target.active_effects.append(BattleEffect.make("evasion", _kev, 1, "kirin_lightning_dodge", &"kirin.lightning_fast"))
				log_lines.append(Tr.f("  → [Быстрый как молния] %s: +%d уклонения за разницу инициатив (%d).", [target.unit_name, _kev, _kdiff]))
		elif _tstance == "hoplite_shield_wall":
			# Поднять щиты: 0.6 ответного урона атакующему
			var _hs_dmg := int(target.damage * 0.6)
			if _hs_dmg > 0 and attacker.current_hp > 0:
				var _hs_hp_before = attacker.current_hp
				attacker.take_damage(_hs_dmg)
				log_lines.append(Tr.f("  → [Поднять щиты] %s наносит %d ответного урона %s. HP: %d → %d", [target.unit_name, _hs_dmg, attacker.unit_name, _hs_hp_before, attacker.current_hp]))
				if attacker.current_hp <= 0:
					log_lines.append(Tr.f("  → %s повержен ответным уроном!", attacker.unit_name))
					_unit_events.on_unit_killed(attacker, log_lines)
					var _hs_team = _state.heroes_team if attacker.is_enemy == false else _state.enemies_team
					_formation.compact_team(_hs_team)
					_passives.apply_kappa_auras()

		# ═══ Сад — Единорог: пассивка — атаковавший получает -15 точности на 2 хода (даже при промахе) ═══
		if target.special_effect_type == Mechanics.UNICORN_COUNTER_ACCURACY and attacker.current_hp > 0:
			_effects.add_debuff(attacker, BattleEffect.make("accuracy", -15, 2, "unicorn_counter_accuracy", &"passive.unicorn"))
			log_lines.append(Tr.f("  → [Единорог] %s теряет 15 точности за атаку по %s (2 хода).", [attacker.unit_name, target.unit_name]))

		# ═══ Сад — Фея шипов: «Колючий куст» — атаковавший получает 30% урона владельца марки ═══
		for _tb_e in target.active_effects:
			if _tb_e.stat == Stats.THORN_BUSH_MARK:
				var _tb_owner = _tb_e.owner
				if _tb_owner and _tb_owner.current_hp > 0 and attacker.current_hp > 0:
					var _tb_dmg := int(_tb_owner.damage * 0.3)
					if _tb_dmg > 0:
						var _tb_hp_b = attacker.current_hp
						attacker.take_damage(_tb_dmg)
						log_lines.append(Tr.f("  → [Колючий куст] %s получает %d ответного урона. HP: %d → %d", [attacker.unit_name, _tb_dmg, _tb_hp_b, attacker.current_hp]))
				break


## Бросок попадания и расчёт урона калькулятором (Стражник, Точный выстрел, Ужасный конец).
func _roll_ability_damage(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# ═══ Замок — Стражник: бонус против убийц союзников ═══
	var _gkb_applied := false
	if attacker.special_effect_type == Mechanics.GUARDSMAN_KILLER_BONUS and target.has_killed_enemy:
		attacker.accuracy_modifier += 30
		attacker.crit_modifier += 0.15
		_gkb_applied = true
	if ability.never_miss or ability.ability_marker == "centaur_precise_shot" or ability.ability_marker == "wizard_magic_arrow":
		# Точный выстрел / Волшебная стрела — никогда не промахивается
		ctx.dmg_result = CombatCalculator.calculate_forced_hit_damage(attacker, target, ability)
	elif ability.ability_marker == "chernobog_terrifying_end" and float(attacker.current_hp) / float(maxi(1, attacker.max_hp)) < 0.50:
		# Чернобог «Ужасный конец»: чистый урон (damage_type Pure) + не промахивается при HP < 50%.
		# damage_type Pure только для этого расчёта — при HP >= 50%
		# способность обычная физическая (см. .tres, где damage_type больше не задан статически).
		# Расчёт идёт по копии способности: исходный ресурс — только шаблон, его не меняем.
		var pure_ability := ability.duplicate() as AbilityResource
		pure_ability.damage_type = "Pure"
		ctx.dmg_result = CombatCalculator.calculate_forced_hit_damage(attacker, target, pure_ability)
		log_lines.append(Tr.f("  → [Ужасный конец] %s в отчаянии (HP<50%%) — атака не промахнётся и наносит чистый урон!", attacker.unit_name))
	else:
		ctx.dmg_result = CombatCalculator.calculate_ability_damage(attacker, target, ability)
	if _gkb_applied:
		attacker.accuracy_modifier -= 30
		attacker.crit_modifier -= 0.15
		log_lines.append(Tr.f("  → [Стражник] +30 точности и +15%% удачи против убийцы союзников.", []))


## Промах ударной способности (Цербер, OnMiss, Отражение Сусаноо).
func _on_attack_missed(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	ctx.attack_landed = false
	_events.attack_missed.emit(target)
	log_lines.append(Tr.f("  → %s промахивается по %s.", [attacker.unit_name, target.unit_name]))
	# ═══ Цербер (пассивка «Большой»): промах атакой — 15 чистого урона себе ═══
	if attacker.special_effect_type == Mechanics.CERBERUS_MISS_SELF_DAMAGE and attacker.current_hp > 0:
		var _cb_hp_b = attacker.current_hp
		attacker.take_damage(15)
		log_lines.append(Tr.f("  → [Большой] %s промахнулся и получает 15 чистого урона. HP: %d → %d", [attacker.unit_name, _cb_hp_b, attacker.current_hp]))
	# ═══ OnMiss: способность «Подлая заточка» и аналогичные ═══
	if "condition" in ability and ability.condition == "OnMiss":
		_effects.apply_effect_to_target(attacker, attacker, ability.condition_effect, _condition_ability(ability))
		log_lines.append(Tr.f("  → [Промах] %s: %s.", [attacker.unit_name, DataTables.describe_effect(ability.condition_effect, ability.condition_effect_value)]))
	# Сусаноо «Отражение»: контратакует и промахнувшихся по нему
	if target.active_stance != null and target.active_stance.stance_effect_type == "susanoo_reflection" and target.current_hp > 0 and attacker.current_hp > 0:
		var _refl_miss_result = CombatCalculator.calculate_fixed_damage(target, attacker, 0.4)
		if _refl_miss_result.is_hit:
			var _refl_miss_hp_b = attacker.current_hp
			_events.attack_effects.emit(target.active_stance, attacker)
			attacker.take_damage(_refl_miss_result.final_damage)
			log_lines.append(Tr.f("  → [Отражение] %s контратакует %s на %d урона. HP: %d → %d", [target.unit_name, attacker.unit_name, _refl_miss_result.final_damage, _refl_miss_hp_b, attacker.current_hp]))
			if attacker.current_hp <= 0:
				log_lines.append(Tr.f("  → %s повержен Отражением!", attacker.unit_name))
				_unit_events.on_unit_killed(attacker, log_lines)
				_formation.compact_team(_state.heroes_team if not attacker.is_enemy else _state.enemies_team)


## Модификаторы урона попадания: пассивки и маркеры (damage_bonus/pure/scaling/fate).
func _compute_hit_damage(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	ctx.attack_landed = true
	ctx.is_crit = ctx.dmg_result.is_crit
	ctx.is_crit_landed = ctx.is_crit
	ctx.raw_damage = ctx.dmg_result.raw_damage
	ctx.final_damage = ctx.dmg_result.final_damage

	# ═══ Туннели — Кобольд: +30% урона, если у цели больше HP чем у атакующего ═══
	if attacker.special_effect_type == Mechanics.KOBOLD_HP_ADVANTAGE and target.current_hp > attacker.current_hp:
		ctx.final_damage = int(ctx.final_damage * 1.3)
		log_lines.append(Tr.t("  → [Преимущество HP] +30%% урона (цель здоровее)."))

	# ═══ Топь — Леший: наносит дополнительный урон за каждый дебафф на цели ═══
	if attacker.special_effect_type == Mechanics.LESHY_DAMAGE_PER_DEBUFF:
		var _lsh_debuffs = _state.count_debuffs_on_unit(target)
		if _lsh_debuffs > 0:
			var _lsh_bonus := int(ctx.raw_damage * 0.1 * _lsh_debuffs)
			if _lsh_bonus > 0:
				ctx.final_damage += _lsh_bonus
				log_lines.append(Tr.f("  → [Леший] +%d урона за %d {дебафф|дебаффа|дебаффов} на цели.", [_lsh_bonus, _lsh_debuffs]))

	# ═══ Туннели — Дварф-щитовик: -50% урона от атакующих на позициях 3-4 ═══
	if target.special_effect_type == Mechanics.DWARF_SHIELD_BACK_PROTECT and attacker.position_index >= 2:
		ctx.final_damage = int(ctx.final_damage * 0.5)
		log_lines.append(Tr.f("  → [Защитник тыла] %s получает на 50%% меньше урона с задних позиций.", target.unit_name))

	# Модификаторы урона по ability_marker (damage_bonus) — Battle/ability_marker_handlers.gd
	_markers.dispatch(&"damage_bonus", ctx)
	# Адская гончая: пассивка — +1% урона за каждый 1% недостающего HP цели
	if attacker.special_effect_type == Mechanics.HELLHOUND_MISSING_HP_DAMAGE:
		var _hh_missing_pct = float(target.max_hp - target.current_hp) / float(maxi(1, target.max_hp)) * 100.0
		if _hh_missing_pct > 0:
			var _hh_bonus := int(ctx.final_damage * _hh_missing_pct / 100.0)
			if _hh_bonus > 0:
				ctx.final_damage += _hh_bonus
				log_lines.append(Tr.f("  → [Гончая] +%d урона за %d%% недостающего HP цели.", [_hh_bonus, int(_hh_missing_pct)]))
	# Кошмар: пассивка — +1% урона за каждое величие, которого не хватает противнику до 100
	if attacker.special_effect_type == Mechanics.NIGHTMARE_MAJESTY_DAMAGE:
		var _nm_missing := maxi(0, 100 - target.current_majesty)
		if _nm_missing > 0:
			var _nm_bonus := int(ctx.final_damage * _nm_missing / 100.0)
			if _nm_bonus > 0:
				ctx.final_damage += _nm_bonus
				log_lines.append(Tr.f("  → [Кошмар] +%d урона за %d недостающего величия.", [_nm_bonus, _nm_missing]))
	# Суккуб: пассивка — -30% урона от богов (кроме Дану/Моргана/Чернобог) к Суккубу
	if target.special_effect_type == Mechanics.SUCCUBUS_GOD_RESIST and not attacker.is_enemy:
		# attacker — бог (герой). Список иммунных: Дану, Моргана, Чернобог
		if not GameIds.SUCCUBUS_RESIST_IGNORED_BY.has(attacker.unit_id):
			ctx.final_damage = int(ctx.final_damage * 0.7)
			log_lines.append(Tr.f("  → [Суккуб] -30%% урона от бога %s.", attacker.unit_name))
	# Асура: пассивка — если атака не критическая, урон по Асуре -50%
	if target.special_effect_type == Mechanics.ASURA_NONCRIT_REDUCE and not ctx.is_crit:
		ctx.final_damage = int(ctx.final_damage * 0.5)
		log_lines.append(Tr.t("  → [Асура] -50%% урона (не крит)."))
	# Модификаторы урона по ability_marker (damage_pure) — Battle/ability_marker_handlers.gd
	_markers.dispatch(&"damage_pure", ctx)

	# ═══ Кирин: пассивка — +5% урона за каждую единицу разницы инициатив с целью ═══
	if attacker.special_effect_type == Mechanics.KIRIN_INITIATIVE_DAMAGE:
		var _kidiff := absi(attacker.initiative - target.initiative)
		if _kidiff > 0:
			var _kibonus := int(ctx.raw_damage * 0.05 * _kidiff)
			ctx.final_damage += _kibonus
			log_lines.append(Tr.f("  → [Кирин] +%d урона за разницу инициатив (%d).", [_kibonus, _kidiff]))

	# Модификаторы урона по ability_marker (damage_scaling) — Battle/ability_marker_handlers.gd
	_markers.dispatch(&"damage_scaling", ctx)

	# ═══ Пушка: урон по цепочке целей — 150% первой цели, 120% второй, 90% третьей и далее ═══
	if attacker.special_effect_type == Mechanics.CANNON_POSITION_DAMAGE:
		var _cannon_mult := maxf(0.3, 1.5 - 0.3 * ctx.target_idx)
		ctx.final_damage = int(ctx.final_damage * _cannon_mult)
		log_lines.append(Tr.f("  → [Пушка] Цель %d по цепочке: урон %d%% (%d).", [ctx.target_idx + 1, int(_cannon_mult * 100), ctx.final_damage]))

	# Модификаторы урона по ability_marker (damage_fate) — Battle/ability_marker_handlers.gd
	_markers.dispatch(&"damage_fate", ctx)


## Неуязвимость, нанесение урона и маркеры after_damage.
func _deal_hit_damage(ctx: AbilityContext) -> void:
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	var _is_invuln := false
	for _inv in target.active_effects:
		if _inv.stat == Stats.INVULNERABLE:
			_is_invuln = true
			break
	if _is_invuln:
		ctx.final_damage = 0
		log_lines.append(Tr.f("  → %s неуязвим! Урон поглощён.", target.unit_name))

	# Флаг крита для всплывающего числа (крупнее и полностью красное).
	if ctx.is_crit:
		target.pending_crit = true
	_events.attack_effects.emit(ability, target)
	target.take_damage(ctx.final_damage)
	ctx.total_damage_dealt += ctx.final_damage
	if ctx.final_damage > 0:
		var thor_heal_note = _passives.trigger_thor_fight_me_heal(target)
		if thor_heal_note != "":
			log_lines.append("  → " + thor_heal_note)
	# Модификаторы урона по ability_marker (after_damage) — Battle/ability_marker_handlers.gd
	_markers.dispatch(&"after_damage", ctx)


## Ответы на полученный урон (Карма, Отражение, Кукла вуду, шипы корней, Грифон, Птица…). ctx.abort — бой окончен.
func _react_to_damage_taken(ctx: AbilityContext) -> void:
	_counter_damage_reactions(ctx)
	if ctx.abort:
		return
	_attacker_hit_reactions(ctx)
	_strike_back_reactions(ctx)


## Реакции раненой цели и её союзников (Джаггернаут, Кикимора, Весы, Угорь, Мумия, Лавовый кабан).
func _on_target_wounded(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# Джаггернаут и берсерк — только при реальном уроне
	if ctx.final_damage > 0:
		var hit_note = target.on_hit_by_attack()
		if hit_note != "":
			log_lines.append("  → " + hit_note)
		# ═══ Кикимора: «Неоценённая красота» — при получении урона всем противникам 0.2 урона ═══
		if target.active_stance != null and target.active_stance.stance_effect_type == "kikimora_beauty" and target.current_hp > 0:
			var _kk_dmg := int(target.damage * 0.2)
			if _kk_dmg > 0:
				var _kk_foes = _state.heroes_team if target.is_enemy else _state.enemies_team
				for _kk_foe in _kk_foes:
					if _kk_foe != null and _kk_foe.current_hp > 0:
						var _kk_hp_b = _kk_foe.current_hp
						_kk_foe.take_damage(_kk_dmg)
						log_lines.append(Tr.f("  → [Неоценённая красота] %s наносит %d урона %s. HP: %d → %d", [target.unit_name, _kk_dmg, _kk_foe.unit_name, _kk_hp_b, _kk_foe.current_hp]))
	# ═══ Звёзды — Весы: «Равновесие» — союзник получил урон → все враги получают 1/4 чистым ═══
		var _lb_team = _state.enemies_team if target.is_enemy else _state.heroes_team
		for _lb_ally in _lb_team:
			if _lb_ally == null or _lb_ally.current_hp <= 0 or _lb_ally == target:
				continue
			if _lb_ally.active_stance != null and _lb_ally.active_stance.stance_effect_type == "libra_balance":
				var _lb_reflect := int(ctx.final_damage / 4.0)
				if _lb_reflect > 0:
					var _lb_foe_team = _state.heroes_team if _lb_ally.is_enemy else _state.enemies_team
					for _lb_foe in _lb_foe_team:
						if _lb_foe != null and _lb_foe.current_hp > 0:
							var _lfb = _lb_foe.current_hp
							_lb_foe.take_damage(_lb_reflect)
							log_lines.append(Tr.f("  → [Равновесие] %s отражает %d чистого урона на %s. HP: %d → %d", [_lb_ally.unit_name, _lb_reflect, _lb_foe.unit_name, _lfb, _lb_foe.current_hp]))
					break
		# ═══ Угорь: 5% шанс контр-оглушения при получении урона (x2 если двигался) ═══
		if target.special_effect_type == Mechanics.EEL_COUNTER_STUN and attacker.current_hp > 0:
			var _cs_chance = 0.05 * (2.0 if target.moved_this_round else 1.0)
			if randf() < _cs_chance:
				if attacker.apply_stun(1, &"passive.eel"):
					log_lines.append(Tr.f("  → [Угорь] %s: %s оглушён контратакой!", [target.unit_name, attacker.unit_name]))
				else:
					log_lines.append(Tr.t("  → [Угорь] ") + attacker.stun_resisted_text())
		# ═══ Мумия: при попадании по ней атакующий теряет -5 макс. HP до конца боя (рассеиваемо) ═══
		if target.special_effect_type == Mechanics.MUMMY_HIT_MAX_HP_REDUCE and attacker.current_hp > 0:
			var _mummy_blocked := _effects.debuff_blocked(attacker)
			if _mummy_blocked != "":
				log_lines.append("  → [Мумия] " + _mummy_blocked)
			else:
				attacker.max_hp = maxi(1, attacker.max_hp - 5)
				attacker.active_effects.append(BattleEffect.make("max_hp", -5, -1, "mummy_curse_max_hp", &"passive.mummy"))
				if attacker.current_hp > attacker.max_hp:
					attacker.current_hp = attacker.max_hp
				log_lines.append(Tr.f("  → [Мумия] %s: -5 макс. HP (итого %d) до конца боя.", [attacker.unit_name, attacker.max_hp]))
		# ═══ Лавовый кабан: пассивка — при попадании атакующий получает урон (% от урона кабана) ═══
		if target.special_effect_type == Mechanics.LAVA_BOAR_THORNS and attacker.current_hp > 0:
			var _th_pct = _passives.lava_boar_thorns_percent(target)
			var _th_dmg := int(target.damage * _th_pct / 100.0)
			if _th_dmg > 0:
				var _th_hp_before = attacker.current_hp
				attacker.take_damage(_th_dmg)
				log_lines.append(Tr.f("  → [Горячее сердце] %s отражает %d урона (%d%%) на %s. HP: %d → %d", [
					target.unit_name, _th_dmg, _th_pct, attacker.unit_name, _th_hp_before, attacker.current_hp]))
				if attacker.current_hp <= 0:
					log_lines.append(Tr.f("  → %s повержен отражённым уроном!", attacker.unit_name))
					_unit_events.on_unit_killed(attacker, log_lines)
					var _th_team = _state.heroes_team if attacker.is_enemy == false else _state.enemies_team
					_formation.compact_team(_th_team)
					_passives.apply_kappa_auras()


## Пороговые пассивки цели (Матрос с бомбой <20%, Ярость Они <50%).
func _on_target_low_hp(ctx: AbilityContext) -> void:
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# Матрос с бомбой: при HP <20% — толкает вперёд на 2 (однократно)
	if target.special_effect_type == Mechanics.SAILOR_BOMBER_LOW_HP and target.current_hp > 0:
		if float(target.current_hp) / float(target.max_hp) < 0.20:
			var already_triggered := false
			for eff in target.active_effects:
				if eff.effect_id == "sailor_bomber_low_hp_triggered":
					already_triggered = true
					break
			if not already_triggered:
				var old_pos_bomber = target.position_index
				_formation.apply_shift_effect(target, -2, false)
				target.active_effects.append(BattleEffect.make("trigger_marker", 0, -1, "sailor_bomber_low_hp_triggered"))
				log_lines.append(Tr.f("  → [Матрос с бомбой] %s: HP <20%%, толкается вперёд (линия %d → %d)!", [target.unit_name, old_pos_bomber + 1, target.position_index + 1]))

	# ═══ Они: «Ярость Они» — при HP <50% активируется ярость (+5 инициативы, +15 урона) ═══
	if target.special_effect_type == Mechanics.ONI_RAGE and target.current_hp > 0:
		if float(target.current_hp) / float(target.max_hp) < 0.50:
			var _oni_rage_on := false
			for _eff in target.active_effects:
				if _eff.effect_id == "oni_rage_active":
					_oni_rage_on = true
					break
			if not _oni_rage_on:
				target.apply_stat_change("initiative", 5)
				target.apply_stat_change("damage", 15)
				target.active_effects.append(BattleEffect.make("trigger_marker", 0, -1, "oni_rage_active"))
				log_lines.append(Tr.f("  → [Ярость Они] %s: HP <50%%, ярость! +5 инициативы, +15 урона до конца боя.", target.unit_name))


## Пассивки и артефакты атакующего при попадании и крите, OnCrit, локация «Облака».
func _on_hit_passives(ctx: AbilityContext) -> void:
	_attacker_on_hit_passives(ctx)
	_crit_and_location_effects(ctx)


## Строка журнала об уроне; Загадка Сфинкса.
func _log_hit_result(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	if ctx.final_damage > 0:
		var crit_text = Tr.t(" (крит!)") if ctx.is_crit else ""
		var armor_note := ""
		if ability.damage_type == "Physical" and ctx.final_damage < ctx.raw_damage:
			armor_note = Tr.f(" (броня %d%%)", target.armor)
		log_lines.append(Tr.f("  → %s получает %d урона%s%s. HP: %d → %d", [
			target.unit_name, ctx.final_damage, crit_text, armor_note, ctx.dmg_result.hp_before, target.current_hp
		]))
		# ═══ Сфинкс: «Загадка» — меченый атакующий, ранивший сфинкса ═══
		if target.special_effect_type == Mechanics.SPHINX_DEBUFF_IMMUNE:
			var _riddle_on_attacker := false
			for _eff in attacker.active_effects:
				if _eff.effect_id == "sphinx_riddle":
					_riddle_on_attacker = true
					break
			if _riddle_on_attacker:
				_passives.resolve_sphinx_riddle(attacker, target, log_lines)
	else:
		log_lines.append(Tr.f("  → %s: урон %d полностью поглощён броней (%d%%).", [
			target.unit_name, ctx.raw_damage, target.armor
		]))


## OnKill, гибель цели, эффекты и снос стоек при попадании. ctx.abort — бой окончен.
func _on_target_resolved(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	if "condition" in ability and ability.condition == "OnKill" and target.current_hp <= 0:
		_effects.apply_effect_to_target(attacker, attacker, ability.condition_effect, _condition_ability(ability))

	# Примечание: щиты "Кощей: заряды жизни" и "Бессмертный: щит смерти" теперь
	# проверяются прямо в Combatant.take_damage(), ДО died.emit() — см. звук/лог
	# по сигналу death_prevented.
	if target.current_hp <= 0:
		log_lines.append(Tr.f("  → %s повержен!", target.unit_name))
		target.killed_by = attacker
		_unit_events.on_unit_killed(target, log_lines)
		var team = _state.heroes_team if target.is_enemy == false else _state.enemies_team
		_formation.compact_team(team)
		_passives.apply_kappa_auras()

		if _outcome.check_battle_end():
			for line in log_lines:
				_events.add_log(line)
			ctx.abort = true
			return

	# Эффекты/дебаффы и снос стоек применяются только при попадании
	# (для способностей без урона attack_landed всегда true).
	if ctx.attack_landed:
		if ability.breaks_enemy_stances:
			target.break_stance()

		for effect in ability.effect_types:
			if not effect.begins_with("self_"):
				var effect_note = _effects.apply_effect_to_target(attacker, target, effect, ability, ctx.is_crit_landed)
				if effect_note != "":
					log_lines.append("  → " + effect_note)


## Периодический урон удара, урон себе от нанесённого, величие.
func _after_target_hit(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# ═══ Пост-уроновые self-эффекты (зависят от нанесённого урона) ═══
	# Стандартный механизм: периодический урон после удара (AbilityResource.hit_dot_*)
	if ability.has_standard_hit_dot() and not ability.hit_dot_only_on_crit and (ctx.attack_landed or not ability.hit_dot_only_on_landed):
		_apply_standard_hit_dot(attacker, target, ability, log_lines)
	for effect in ability.effect_types:
		if effect == "self_damage_dealt_percent" and ctx.total_damage_dealt > 0:
			var pct = ability.effect_values.get("self_damage_dealt_percent", 0)
			var self_dmg := int(ctx.total_damage_dealt * pct / 100.0)
			if self_dmg > 0:
				attacker.take_damage(self_dmg)
				log_lines.append(Tr.f("  → %s получает %d ответного урона (%d%% от нанесённого).", [attacker.unit_name, self_dmg, pct]))

	if (not attacker.is_enemy or attacker.is_nemesis or attacker.uses_majesty) and ability.majesty_gain > 0 and not attacker.mech.cerberus_three_active and not attacker.combo_no_majesty:
		if not _passives.redirect_majesty_to_set_true_king(attacker, ability.majesty_gain, log_lines):
			attacker.modify_majesty(ability.majesty_gain)
			log_lines.append(Tr.f("  → %s получает %d величия.", [attacker.unit_name, ability.majesty_gain]))
			# Щупальце кракена: всё полученное величие получает и Кракен.
			if attacker.special_effect_type == Mechanics.KRAKEN_TENTACLE:
				for _kr in _state.enemies_team:
					if _kr != null and _kr.current_hp > 0 and _kr.special_effect_type == Mechanics.KRAKEN_STATS_PER_ALLY:
						_kr.modify_majesty(ability.majesty_gain)
						log_lines.append(Tr.f("  → [Щупальце] %s тоже получает %d величия.", [_kr.unit_name, ability.majesty_gain]))
						break


## После всех целей: стойка, Индиго, марки, Кукла вуду, журнал.
func _finish_ability(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var log_lines: Array[String] = ctx.log_lines
	_enter_ability_stance(ctx)
	# ═══ Комбинация «Странствия Ронина»: атаки лечат на % от нанесённого урона ═══
	if attacker.combo_lifesteal_percent > 0 and ctx.total_damage_dealt > 0 and attacker.current_hp > 0:
		var _ls_heal := int(ctx.total_damage_dealt * attacker.combo_lifesteal_percent / 100.0)
		var _ls_before := attacker.current_hp
		if _ls_heal > 0:
			attacker.apply_stat_change("hp", _ls_heal)
		if attacker.current_hp > _ls_before:
			log_lines.append(Tr.f("  → [Комбинация] %s восстанавливает %d HP (%d%% от нанесённого урона): %d → %d.", [attacker.unit_name, attacker.current_hp - _ls_before, attacker.combo_lifesteal_percent, _ls_before, attacker.current_hp]))
	# ═══ Комбинация «Белый трон»: атака этого бога — остальным союзникам +урон до конца боя ═══
	if attacker.combo_attack_ally_damage > 0 and (ability.target_type == TargetTypes.ENEMY or ability.target_type == TargetTypes.ALL_ENEMIES):
		var _wt := attacker.combo_attack_ally_damage
		for _wt_u in (_state.enemies_team if attacker.is_enemy else _state.heroes_team):
			if _wt_u == null or _wt_u == attacker or _wt_u.current_hp <= 0:
				continue
			_wt_u.apply_stat_change("damage", _wt)
			_wt_u.active_effects.append(BattleEffect.make("damage", _wt, -1, "combo_attack_ally_damage", &"mission.spell"))
		log_lines.append(Tr.f("  → [Комбинация] Союзники %s получают +%d урона до конца боя.", [attacker.unit_name, _wt]))
	# ═══ Индиго: при использовании Охоты/Разорвать — снять все стаки «Взять след» ═══
	if GameIds.is_ability(ability, GameIds.INDIGO_HUNT) or GameIds.is_ability(ability, GameIds.INDIGO_TEAR):
		_passives.remove_indigo_trail_buffs(attacker, log_lines)

	_place_ability_mark(ctx)

	_passives.propagate_new_voodoo_debuffs(ctx.voodoo_effect_snapshot, log_lines)
	_scene.notify_units_changed()
	for line in log_lines:
		_events.add_log(line)


## Ответный урон и передача дебаффов от стоек и меток цели: Карма, Отражение, Кукла вуду, Защита из корней. ctx.abort — бой окончен.
func _counter_damage_reactions(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# ════ Реакции новых механик на полученный целью урон ════
	# Шива «Карма»: 50% урона обратно атакующему + копирование своих дебаффов на него
	if ctx.final_damage > 0 and target.active_stance != null and target.active_stance.stance_effect_type == "shiva_karma" and target.current_hp > 0:
		var _km_amt := int(ctx.final_damage * 0.5)
		if _km_amt > 0 and attacker.current_hp > 0:
			var _km_hp_b = attacker.current_hp
			attacker.take_damage(_km_amt)
			log_lines.append(Tr.f("  → [Карма] %s отражает %d урона в %s. HP: %d → %d", [target.unit_name, _km_amt, attacker.unit_name, _km_hp_b, attacker.current_hp]))
			if attacker.current_hp <= 0:
				log_lines.append(Tr.f("  → %s повержен Кармой!", attacker.unit_name))
				_unit_events.on_unit_killed(attacker, log_lines)
				_formation.compact_team(_state.heroes_team if not attacker.is_enemy else _state.enemies_team)
				if _outcome.check_battle_end():
					for line in log_lines:
						_events.add_log(line)
					ctx.abort = true
					return
		if attacker.current_hp > 0:
			for _km_eff in target.active_effects:
				var _km_st = _km_eff.stat
				var _km_vl = _km_eff.value
				if _km_vl < 0 or _km_st == "periodic_damage" or _km_st == "stun":
					if _km_st == "stun" and attacker.resists_stun():
						log_lines.append(Tr.t("  → [Карма] ") + attacker.stun_resisted_text())
						continue
					attacker.active_effects.append(_km_eff.copy())
					if _km_st == "stun":
						attacker.is_stunned = true
						attacker.check_stance_interruption("stun")
						attacker.on_stun_applied()
			log_lines.append(Tr.f("  → [Карма] %s копирует свои дебаффы на %s.", [target.unit_name, attacker.unit_name]))
	# Сусаноо «Отражение»: пока стойка активна, каждый атаковавший его получает 40% урона в ответ
	if ctx.final_damage > 0 and target.active_stance != null and target.active_stance.stance_effect_type == "susanoo_reflection" and target.current_hp > 0 and attacker.current_hp > 0:
		var _refl_result = CombatCalculator.calculate_fixed_damage(target, attacker, 0.4)
		if _refl_result.is_hit:
			var _refl_hp_b = attacker.current_hp
			_events.attack_effects.emit(target.active_stance, attacker)
			attacker.take_damage(_refl_result.final_damage)
			log_lines.append(Tr.f("  → [Отражение] %s контратакует %s на %d урона. HP: %d → %d", [target.unit_name, attacker.unit_name, _refl_result.final_damage, _refl_hp_b, attacker.current_hp]))
			if attacker.current_hp <= 0:
				log_lines.append(Tr.f("  → %s повержен Отражением!", attacker.unit_name))
				_unit_events.on_unit_killed(attacker, log_lines)
				_formation.compact_team(_state.heroes_team if not attacker.is_enemy else _state.enemies_team)
				if _outcome.check_battle_end():
					for line in log_lines:
						_events.add_log(line)
					ctx.abort = true
					return
	# Самди «Кукла вуду»: связанный (позади) юнит получает 50% урона и копии дебаффов меченой цели
	if ctx.final_damage > 0:
		for _vd_e in target.active_effects:
			if _vd_e.effect_id == "voodoo_marked":
				var _vlink = _vd_e.linked
				if _vlink != null and _vlink.current_hp > 0 and _vlink != attacker:
					var _vd_dmg := int(ctx.final_damage * 0.5)
					if _vd_dmg > 0:
						var _vd_hp_b = _vlink.current_hp
						_vlink.take_damage(_vd_dmg)
						log_lines.append(Tr.f("  → [Кукла вуду] %s получает %d урона (50%% от %s). HP: %d → %d", [_vlink.unit_name, _vd_dmg, target.unit_name, _vd_hp_b, _vlink.current_hp]))
				break
	# Дану «Защита из корней»: атакующий получает % урона шипами (пока активен эффект root_thorns)
	if ctx.final_damage > 0 and attacker.current_hp > 0:
		for _rt_e in target.active_effects:
			if _rt_e.effect_id == "root_thorns":
				var _rt_pct := int(_rt_e.value)
				var _rt_dmg := int(ctx.final_damage * _rt_pct / 100.0)
				if _rt_dmg > 0:
					var _rt_hp_b = attacker.current_hp
					attacker.take_damage(_rt_dmg)
					log_lines.append(Tr.f("  → [Защита из корней] %s получает %d ответного урона (%d%%). HP: %d → %d", [attacker.unit_name, _rt_dmg, _rt_pct, _rt_hp_b, attacker.current_hp]))
					if attacker.current_hp <= 0:
						log_lines.append(Tr.f("  → %s повержен шипами корней!", attacker.unit_name))
						_unit_events.on_unit_killed(attacker, log_lines)
						_formation.compact_team(_state.heroes_team if not attacker.is_enemy else _state.enemies_team)
						if _outcome.check_battle_end():
							for line in log_lines:
								_events.add_log(line)
							ctx.abort = true
							return
				break


## Последствия попадания для атакующего: Стая воронов, Тролль, Растительный яд, Цикл разрушения.
func _attacker_hit_reactions(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# Один «Стая воронов»: атаковавший меченую позицию получает +15 точности (1 ход)
	if ctx.final_damage > 0 and attacker.current_hp > 0:
		var _rv_marked := false
		for _rv_e in target.active_effects:
			if _rv_e.effect_id == "raven_marked":
				_rv_marked = true
				break
		if not _rv_marked and _marks != null:
			# Эффекта нет (юнит сменился/истёк) — проверяем позиционную марку.
			for _rv_m in _marks.position_marks:
				if str(_rv_m.get("team", "")) == "enemy" \
						and int(_rv_m.get("position", -1)) == target.position_index \
						and str(_rv_m.get("effect_type", "")) == "raven_mark_accuracy":
					_rv_marked = true
					break
		if _rv_marked:
			var _rva_duration = compute_effect_duration(attacker, attacker, 1, false)
			attacker.apply_stat_change("accuracy", 15)
			attacker.active_effects.append(BattleEffect.make("accuracy", 15, _rva_duration, "raven_accuracy", &"odin.flock_of_ravens"))
			log_lines.append(Tr.f("  → [Стая воронов] %s получает +15 точности за атаку меченой позиции (%d {ход|хода|ходов}).", [attacker.unit_name, _rva_duration]))
		# Тролль: применил атаку, но не нанёс урона (промах/неуязвимость) — самооглушение на 1 ход
		if ctx.final_damage <= 0 and attacker.current_hp > 0 \
				and attacker.special_effect_type == Mechanics.TROLL_SELF_STUN_ON_NO_DAMAGE and not attacker.is_stunned:
			var _tss_duration = compute_effect_duration(attacker, attacker, 1, true)
			if attacker.apply_stun(_tss_duration, &"passive.troll", "troll_self_stun"):
				_passives.notify_stun_applied(attacker)
				log_lines.append(Tr.f("  → [Тролль] %s не нанёс урона и оглушает себя (1 ход).", attacker.unit_name))
			else:
				log_lines.append(Tr.t("  → [Тролль] ") + attacker.stun_resisted_text())
		# Дану «Растительный яд»: союзник с баффом яда накладывает DoT 20% от урона ДАНУ на 4 хода при атаке
	if ctx.final_damage > 0 and target.current_hp > 0 and attacker.mech.plant_poison_source_damage > 0:
		var _pp_has := false
		for _pp_e in attacker.active_effects:
			if _pp_e.effect_id == "plant_poison_buff":
				_pp_has = true
				break
		if _pp_has:
			var _pp_dot := int(attacker.mech.plant_poison_source_damage * 0.2)
			if _pp_dot > 0:
				_effects.add_debuff(target, BattleEffect.make("periodic_damage", _pp_dot, 4, "", &"danu.duna_ab3"))
				log_lines.append(Tr.f("  → [Растительный яд] %s получает периодический урон (%d) на 4 хода.", [target.unit_name, _pp_dot]))
	# Шива «Цикл разрушения»: при действии противника — 0.7 урона, при крите — повтор удара
	if ctx.final_damage > 0 and not attacker.mech.destruction_cycle_guard:
		var _dc_shiva = null
		var _dc_opp = _state.heroes_team if attacker.is_enemy else _state.enemies_team
		for _dc_u in _dc_opp:
			if _dc_u != null and _dc_u.current_hp > 0 and _dc_u.active_stance != null and _dc_u.active_stance.stance_effect_type == "shiva_destruction_cycle":
				_dc_shiva = _dc_u
				break
		if _dc_shiva != null:
			attacker.mech.destruction_cycle_guard = true
			for _dc_n in range(2):
				if attacker.current_hp <= 0 or _outcome.check_battle_end():
					break
				var _dc_r = CombatCalculator.calculate_fixed_damage(_dc_shiva, attacker, 0.7)
				if not _dc_r.is_hit:
					log_lines.append(Tr.f("  → [Цикл разрушения] %s промахивается по %s.", [_dc_shiva.unit_name, attacker.unit_name]))
					break
				var _dc_hp_b = attacker.current_hp
				attacker.take_damage(_dc_r.final_damage)
				log_lines.append(Tr.f("  → [Цикл разрушения] %s наносит %d урона %s%s.", [_dc_shiva.unit_name, _dc_r.final_damage, attacker.unit_name, Tr.t(" (крит!)") if _dc_r.is_crit else ""]))
				if attacker.current_hp <= 0:
					log_lines.append(Tr.f("  → %s повержен Циклом разрушения!", attacker.unit_name))
					_unit_events.on_unit_killed(attacker, log_lines)
					_formation.compact_team(_state.heroes_team if not attacker.is_enemy else _state.enemies_team)
					break
				if not _dc_r.is_crit:
					break
			attacker.mech.destruction_cycle_guard = false


## Ответный удар цели: Грифон (первая атака в раунде), Птица (при смерти). ctx.abort — бой окончен.
func _strike_back_reactions(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# ═══ Грифон: первый атакующий в раунде получает 100% урона (если удар не смертельный) ═══
	if ctx.final_damage > 0 and target.special_effect_type == Mechanics.GRIFFIN_FIRST_STRIKE and not target.griffin_first_strike_used and target.current_hp > 0 and attacker.current_hp > 0:
		target.griffin_first_strike_used = true
		var _gs_dmg = target.damage
		var _gs_hp_b = attacker.current_hp
		attacker.take_damage(_gs_dmg)
		log_lines.append(Tr.f("  → [Грифон] %s наносит %d ответного урона %s (первая атака). HP: %d → %d", [target.unit_name, _gs_dmg, attacker.unit_name, _gs_hp_b, attacker.current_hp]))
		if attacker.current_hp <= 0:
			log_lines.append(Tr.f("  → %s повержен ответным уроном Грифона!", attacker.unit_name))
			_unit_events.on_unit_killed(attacker, log_lines)
			var _gs_team = _state.heroes_team if not attacker.is_enemy else _state.enemies_team
			_formation.compact_team(_gs_team)
			if _outcome.check_battle_end():
				for line in log_lines:
					_events.add_log(line)
				ctx.abort = true
				return
	# ═══ Птица: при смерти от атаки наносит 0,8 урона убийце ═══
	if ctx.final_damage > 0 and target.current_hp <= 0 and target.special_effect_type == Mechanics.BIRD_DEATH_DAMAGE and attacker.current_hp > 0:
		var _bd_dmg := int(target.damage * 0.8)
		var _bd_hp_b = attacker.current_hp
		attacker.take_damage(_bd_dmg)
		log_lines.append(Tr.f("  → [Птица] %s наносит %d урона %s перед смертью. HP: %d → %d", [target.unit_name, _bd_dmg, attacker.unit_name, _bd_hp_b, attacker.current_hp]))
		if attacker.current_hp <= 0:
			log_lines.append(Tr.f("  → %s повержен ответным уроном Птицы!", attacker.unit_name))
			_unit_events.on_unit_killed(attacker, log_lines)
			var _bd_team = _state.heroes_team if not attacker.is_enemy else _state.enemies_team
			_formation.compact_team(_bd_team)
			if _outcome.check_battle_end():
				for line in log_lines:
					_events.add_log(line)
				ctx.abort = true
				return


## Пассивки и артефакты атакующего при попадании и крите (Флибустьер, Сусаноо, Копьё Гора, Молния Зевса, Крючок Мауи, Сокрушающий землю, Колесо сансары, Локи).
func _attacker_on_hit_passives(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# Пассивка атакующего — Флибустьер: +10% удачи при крите
	if ctx.is_crit and attacker.special_effect_type == Mechanics.FILIBUSTER_CRIT_LUCK and ctx.final_damage > 0:
		attacker.crit_modifier += 0.10
		log_lines.append(Tr.f("  → [Флибустьер] %s: +10%% к удаче за крит (итого %d%%)", [attacker.unit_name, int(attacker.crit_chance * 100)]))

	# Пассивка атакующего — Сусаноо: +5% удачи за каждое попадание
	if attacker.special_effect_type == Mechanics.SUSANOO_HIT_CRIT and ctx.final_damage > 0:
		attacker.crit_modifier += 0.05
		log_lines.append(Tr.f("  → [Сусаноо] +5%% к удаче (итого: %d%%)", int(attacker.crit_chance * 100)))
		# Тоцука-но цуруги: пассивка Сусаноо даёт ещё +2% удачи за стак
		if attacker.has_item_effect("susanoo_extra_luck_stack"):
			attacker.crit_modifier += 0.02
			log_lines.append(Tr.f("  → [Тоцука-но цуруги] +2%% к удаче (итого: %d%%)", int(attacker.crit_chance * 100)))

	# Копьё Гора: каждое попадание по противнику даёт +5 величия
	if ctx.final_damage > 0 and attacker.has_item_effect("horus_spear_majesty_on_hit"):
		var _hs_majesty_before = attacker.current_majesty
		attacker.modify_majesty(5)
		if attacker.current_majesty != _hs_majesty_before:
			log_lines.append(Tr.f("  → [Копьё Гора] %s получает 5 величия (итого: %d).", [attacker.unit_name, attacker.current_majesty]))

	# Молния Зевса: критические атаки наносят периодический урон (30% урона, 3 хода)
	if ctx.is_crit and ctx.final_damage > 0 and attacker.has_item_effect("zeus_lightning_crit_dot") and target.current_hp > 0:
		var _zl_dot := int(attacker.damage * 0.3)
		if _zl_dot > 0:
			var _zl_duration = compute_effect_duration(attacker, target, 3, true)
			_effects.add_debuff(target, BattleEffect.make("periodic_damage", _zl_dot, _zl_duration, "", &"item.zeus_lightning"))
			log_lines.append(Tr.f("  → [Молния Зевса] %s получает %d периодического урона на %d хода.", [target.unit_name, _zl_dot, _zl_duration]))

	# Крючок Мауи: критический удар даёт владельцу +3 инициативы на 2 хода
	# (повторный крит обновляет длительность, а не складывает бонус).
	if ctx.is_crit and ctx.final_damage > 0 and attacker.has_item_effect("maui_hook_crit_initiative"):
		var _mh_existing = null
		for _mh_e in attacker.active_effects:
			if _mh_e.effect_id == "maui_hook_initiative":
				_mh_existing = _mh_e
		if _mh_existing != null:
			_mh_existing.duration = 2
		else:
			attacker.apply_stat_change("initiative", 3)
			attacker.active_effects.append(BattleEffect.make("initiative", 3, 2, "maui_hook_initiative", &"item.maui_hook"))
		log_lines.append(Tr.f("  → [Крючок Мауи] %s: +3 инициативы на 2 хода.", attacker.unit_name))

	# Сокрушающий землю: критические удары наносят 50% урона соседним целям
	if ctx.is_crit and ctx.final_damage > 0 and attacker.has_item_effect("earth_crusher_crit_splash") and target.current_hp > 0:
		var _ec_team = _state.enemies_team if target.is_enemy else _state.heroes_team
		var _ec_splash := int(ctx.final_damage * 0.5)
		if _ec_splash > 0:
			for _ec_pos in [target.position_index - 1, target.position_index + 1]:
				for _ec_u in _ec_team:
					if _ec_u and _ec_u.current_hp > 0 and _ec_u.position_index == _ec_pos:
						var _ec_hp_before = _ec_u.current_hp
						_ec_u.take_damage(_ec_splash)
						log_lines.append(Tr.f("  → [Сокрушающий землю] %s получает %d урона (сплэш). HP: %d → %d", [_ec_u.unit_name, _ec_splash, _ec_hp_before, _ec_u.current_hp]))
						if _ec_u.current_hp <= 0:
							log_lines.append(Tr.f("  → %s повержен!", _ec_u.unit_name))
							_ec_u.killed_by = attacker
							_unit_events.on_unit_killed(_ec_u, log_lines)
							_formation.compact_team(_ec_team)
							_passives.apply_kappa_auras()
						break

	# Колесо сансары: у кого-то из команды атакующего есть артефакт — кто кританул, лечится
	# на 5% от нанесённого критического урона.
	if ctx.is_crit and ctx.final_damage > 0:
		var _sw_team = _state.enemies_team if attacker.is_enemy else _state.heroes_team
		for _sw_u in _sw_team:
			if _sw_u and _sw_u.current_hp > 0 and _sw_u.has_item_effect("samsara_wheel_crit_heal"):
				var _sw_heal := int(ctx.final_damage * 0.05)
				if _sw_heal > 0:
					attacker.apply_stat_change("hp", _sw_heal)
					log_lines.append(Tr.f("  → [Колесо сансары] %s восстанавливает %d HP от критического урона.", [attacker.unit_name, _sw_heal]))
				break

	# Пассивка атакующего — Локи: крит = стан на цели (1 ход)
	if ctx.is_crit and attacker.special_effect_type == Mechanics.LOKI_CRIT_STUN and target.current_hp > 0:
		if target.apply_stun(1):
			_passives.notify_stun_applied(target)
			log_lines.append(Tr.f("  → [Локи] %s оглушён критическим ударом!", target.unit_name))
		else:
			log_lines.append(Tr.t("  → [Локи] ") + target.stun_resisted_text())


## Крит по данным способности (стан, DoT, OnCrit), Сару, Коатль, локация «Облака».
func _crit_and_location_effects(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var target: Combatant = ctx.target
	var log_lines: Array[String] = ctx.log_lines
	# ════ ДЖУНГЛИ: on_crit пассивки ════
	# Стандартный механизм: стан при крите (данные AbilityResource.crit_stun_*)
	if ctx.is_crit and ability.has_standard_crit_stun():
		_apply_standard_crit_stun(target, ability, log_lines)
	# Сару: пассивка — при любом крите все Сару получают +7% уклонения на 1 ход
	if ctx.is_crit:
		var _sr_team = _state.heroes_team if attacker.is_enemy else _state.enemies_team
		for _sr_u in _sr_team:
			if _sr_u != null and _sr_u.current_hp > 0 and _sr_u.special_effect_type == Mechanics.SARU_CRIT_EVASION:
				_sr_u.apply_stat_change("evasion", 7)
				_sr_u.active_effects.append(BattleEffect.make("evasion", 7, 1, "saru_crit_ev", &"passive.saru"))
				log_lines.append(Tr.f("  → [Сару] %s получает +7%% уклонения за крит (1 ход).", _sr_u.unit_name))
	# Комбинация «Абсолютный хаос»: крит бога восстанавливает % от макс. здоровья.
	if ctx.is_crit and attacker.combo_crit_heal_percent > 0 and attacker.current_hp > 0:
		var _cc_before := attacker.current_hp
		attacker.apply_stat_change("hp", maxi(1, int(attacker.max_hp * attacker.combo_crit_heal_percent / 100.0)))
		if attacker.current_hp > _cc_before:
			log_lines.append(Tr.f("  → [Комбинация] %s восстанавливает %d HP за крит (%d → %d).", [attacker.unit_name, attacker.current_hp - _cc_before, _cc_before, attacker.current_hp]))
	# Коатль: пассивка — при крите восстанавливает 5% HP
	if ctx.is_crit and attacker.special_effect_type == Mechanics.COATL_CRIT_HEAL:
		var _ct_heal := int(attacker.max_hp * 0.05)
		if _ct_heal > 0:
			attacker.apply_stat_change("hp", _ct_heal)
			log_lines.append(Tr.f("  → [Коатль] %s восстанавливает %d HP за крит.", [attacker.unit_name, _ct_heal]))
	# Асура: пассивка — если атака НЕ крит, урон по Асуре -50% (ниже в блоке урона)

	# Стандартный механизм: периодический урон только при крите
	if ctx.is_crit and ability.has_standard_hit_dot() and ability.hit_dot_only_on_crit:
		_apply_standard_hit_dot(attacker, target, ability, log_lines)

	# ═══ OnCrit: условие способности — срабатывает при критическом ударе ═══
	if ctx.is_crit and "condition" in ability and ability.condition == "OnCrit":
		if ability.ability_marker == "loki_replay":
			var behind_pos = target.position_index + 1
			var replay_team = _state.enemies_team if target.is_enemy else _state.heroes_team
			for behind_unit in replay_team:
				if behind_unit and behind_unit.current_hp > 0 and behind_unit.position_index == behind_pos:
					# 15% от урона Локи — периодический урон на юнит позади жертвы крита
					var pdmg := int(attacker.damage * 0.15)
					if pdmg > 0:
						_effects.add_debuff(behind_unit, BattleEffect.make("periodic_damage", pdmg, 2, "", &"loki.replay"))
						log_lines.append(Tr.f("  → [Переиграть/Крит] %s (за %s) получает периодический урон (%d) на 2 хода.", [behind_unit.unit_name, target.unit_name, pdmg]))
					break
		else:
			_effects.apply_effect_to_target(attacker, attacker, ability.condition_effect, _condition_ability(ability))
			log_lines.append(Tr.f("  → [Крит] %s: %s.", [attacker.unit_name, DataTables.describe_effect(ability.condition_effect, ability.condition_effect_value)]))

	# ═══ Локация: Облака — после попадания по врагу (не богу) ═══
	if CombatManager.selected_location_id == Locations.CLOUDS and target.is_enemy and ctx.final_damage > 0 and target.current_hp > 0:
		var _clouds_val = 20 if target.special_effect_type == Mechanics.CUPID_DOUBLE_LOCATION else 10
		target.apply_stat_change("evasion", _clouds_val)
		target.active_effects.append(BattleEffect.make("evasion", _clouds_val, 1, "clouds_evasion", &"location.clouds"))
		log_lines.append(Tr.f("  → [Облака] %s получает +%d уклонения на 1 ход (складывается).", [target.unit_name, _clouds_val]))
		_effects.check_pegasus_ally_buff(target, log_lines)


## Вход в стойку и её немедленные эффекты.
func _enter_ability_stance(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var ability: AbilityResource = ctx.ability
	var log_lines: Array[String] = ctx.log_lines
	if ability.is_stance:
		attacker.enter_stance(ability)
		log_lines.append(Tr.f("  → %s входит в стойку: %s.", [attacker.unit_name, ability.get_display_name()]))
		# Гном-кузнец: «Ковать железо» не наносит урона, поэтому единственный момент
		# для звука/вспышки удара молотом — сам вход в стойку (удар по наковальне).
		if ability.stance_effect_type == "smith_forge":
			_events.attack_effects.emit(ability, attacker)
		# Новичок: «Я только учусь» — +30 уклонения, пока активна стойка
		if ability.stance_effect_type == "novice_training":
			attacker.apply_stat_change("evasion", 30)
			attacker.active_effects.append(BattleEffect.make("evasion", 30, 2, "novice_training", &"novice.just_learning"))
			log_lines.append(Tr.f("  → [Я только учусь] %s: +30 уклонения.", attacker.unit_name))
		# Гоплит: «Поднять щиты» — +20 брони, пока активна стойка
		elif ability.stance_effect_type == "hoplite_shield_wall":
			attacker.apply_stat_change("armor", 20)
			attacker.active_effects.append(BattleEffect.make("armor", 20, 2, "hoplite_shield_armor", &"hoplite.raise_shields"))
			log_lines.append(Tr.f("  → [Поднять щиты] %s: +20 брони.", attacker.unit_name))
		# Золотая валькирия: «Воин дня» — +10 уклонения + распространение на серебряных валькирий
		elif ability.stance_effect_type == "warrior_of_day_stance":
			attacker.apply_stat_change("evasion", 10)
			attacker.active_effects.append(BattleEffect.make("evasion", 10, 1, "warrior_of_day_stance", &"golden_valkerie.warrior_of_day"))
			log_lines.append(Tr.f("  → [Воин дня] %s: +10 уклонения.", attacker.unit_name))
			_passives.propagate_valkyrie_buff(attacker, "golden_valkyrie", "silver_valkyrie", "evasion", 10, 1, log_lines)
		# Серебрянная валькирия: «Воин ночи» — +10 уклонения + распространение на золотых валькирий
		elif ability.stance_effect_type == "warrior_of_night_stance":
			attacker.apply_stat_change("evasion", 10)
			attacker.active_effects.append(BattleEffect.make("evasion", 10, 1, "warrior_of_night_stance", &"silver_valkerie.warrior_of_night"))
			log_lines.append(Tr.f("  → [Воин ночи] %s: +10 уклонения.", attacker.unit_name))
			_passives.propagate_valkyrie_buff(attacker, "silver_valkyrie", "golden_valkyrie", "evasion", 10, 1, log_lines)
		# ═══ Замок — Принцесса: «В беде» — метка провокации, +20 уклонения ═══
		elif ability.stance_effect_type == "princess_in_trouble":
			attacker.active_effects.append(BattleEffect.make("provocation_mark", 1, 1, "provocation_mark", &"princess.in_trouble"))
			attacker.apply_stat_change("evasion", 20)
			attacker.active_effects.append(BattleEffect.make("evasion", 20, 1, "princess_in_trouble", &"princess.in_trouble"))
			log_lines.append(Tr.f("  → [В беде] %s: метка провокации, +20 уклонения.", attacker.unit_name))
		# ═══ Замок — Рыцарь: «Сила превыше магии» — +15 брони + +2 к стоимости заклинаний ═══
		elif ability.stance_effect_type == "knight_magic_supremacy":
			attacker.apply_stat_change("armor", 15)
			attacker.active_effects.append(BattleEffect.make("armor", 15, 1, "knight_magic_supremacy", &"knight.magic_supremacy"))
			attacker.active_effects.append(BattleEffect.make("trigger_marker", 0, 1, "knight_magic_supremacy_cost", &"knight.magic_supremacy"))
			log_lines.append(Tr.f("  → [Сила превыше магии] %s: +15 брони, +2 к стоимости заклинаний.", attacker.unit_name))
		# ═══ Замок — Стражник: «Стой, кто идёт!» — все враги -20 уклонения ═══
		elif ability.stance_effect_type == "guardsman_halt":
			var _halt_foe_team = _state.heroes_team if attacker.is_enemy else _state.enemies_team
			for _halt_foe in _halt_foe_team:
				if _halt_foe and _halt_foe.current_hp > 0:
					_effects.add_debuff(_halt_foe, BattleEffect.make("evasion", -20, 1, "guardsman_halt", &"guardsman.halt"))
			log_lines.append(Tr.t("  → [Стой, кто идёт!] Все враги: -20 уклонения."))

		# Звёзды — Весы: «Равновесие» — стойка (реакция на урон союзника обрабатывается в блоке попадания)
		elif ability.stance_effect_type == "libra_balance":
			log_lines.append(Tr.f("  → [Равновесие] %s: пока союзники получают урон, враги страдают (1/4 чистым).", attacker.unit_name))
		# Сад — Единорог: «Грациозная осанка» — +20 брони и +20 уклонения
		elif ability.stance_effect_type == "unicorn_grace":
			attacker.apply_stat_change("armor", 20)
			attacker.active_effects.append(BattleEffect.make("armor", 20, -1, "unicorn_grace_armor", &"unicorn.graceful_posture"))
			attacker.apply_stat_change("evasion", 20)
			attacker.active_effects.append(BattleEffect.make("evasion", 20, -1, "unicorn_grace_evasion", &"unicorn.graceful_posture"))
			log_lines.append(Tr.f("  → [Грациозная осанка] %s: +20 брони, +20 уклонения.", attacker.unit_name))
		# Сад — Сатир: «Чарующая песня» — все враги -4 атаки (эффект растёт в начале следующего раунда)
		elif ability.stance_effect_type == "satyr_charm":
			attacker.mech.satyr_charm_stacks = 0
			log_lines.append(Tr.f("  → [Чарующая песня] %s: враги теряют по 4 атаки каждый раунд стойки.", attacker.unit_name))
		# Один: «Предвидеть» — все союзники +20 уклонения и +15 удачи на 1 ход (стойка, обновляется каждый ход)
		elif ability.stance_effect_type == "odin_foresight":
			_passives.refresh_odin_foresight_aura(attacker)
		# Дану: «В гармонии с природой» — назад 1, союзники иммунны к дебаффам
		elif ability.stance_effect_type == "duna_harmony":
			_formation.apply_shift_effect(attacker, 1, _state.is_player_hero(attacker))
			var _hteam = _state.heroes_team if not attacker.is_enemy else _state.enemies_team
			for ally in _hteam:
				if ally and ally.current_hp > 0:
					ally.active_effects.append(BattleEffect.make("trigger_marker", 0, -1, "duna_harmony_immune", &"danu.duna_ab4"))
			log_lines.append(Tr.f("  → [В гармонии с природой] %s: назад 1. Союзники иммунны к негативным эффектам.", attacker.unit_name))
			_marks.check_on_move(attacker)
			_scene.notify_units_changed()
		# Шива: «Карма» — противник получает 50% урона + копирует дебаффы
		elif ability.stance_effect_type == "shiva_karma":
			log_lines.append(Tr.f("  → [Карма] %s: противники получают 50%% урона и копируют дебаффы.", attacker.unit_name))
		# Чернобог: «Надежды нет» — противники не могут получать баффы
		elif ability.stance_effect_type == "chernobog_no_hope":
			log_lines.append(Tr.f("  → [Надежды нет] %s: противники не могут получать баффы; попытка = 80%% урона.", attacker.unit_name))
		# Посейдон: «Штиль» — при движении противника 70% урона
		elif ability.stance_effect_type == "poseidon_calm":
			log_lines.append(Tr.f("  → [Штиль] %s: при движении противника — 70%% урона.", attacker.unit_name))
		# Шива: «Цикл разрушения» — реакция на действие + крит повтор + вперёд 2
		elif ability.stance_effect_type == "shiva_destruction_cycle":
			_formation.apply_shift_effect(attacker, -2, _state.is_player_hero(attacker))
			log_lines.append(Tr.f("  → [Цикл разрушения] %s: вперёд 2. При действии врага — 0.7 урона. Крит — повтор.", attacker.unit_name))
			_marks.check_on_move(attacker)
			_scene.notify_units_changed()


## Марка способности на позиции цели (своя или чужая сторона).
func _place_ability_mark(ctx: AbilityContext) -> void:
	var attacker: Combatant = ctx.attacker
	var defender: Combatant = ctx.defender
	var ability: AbilityResource = ctx.ability
	var log_lines: Array[String] = ctx.log_lines
	# ═══ Марка от ИИ (Пытка попугаем, Болотное царство и т.п.): разместить марку на позиции цели ═══
	if ability.mark_type_int > 0 and ability.target_type == TargetTypes.ENEMY and defender:
		var mark = {
			"caster": attacker,
			"team": "enemy" if defender.is_enemy else "ally",
			"position": defender.position_index,
			"type": ability.mark_type,
			"rounds_left": ability.mark_duration if ability.mark_type == "persistent" else 1,
			"damage_percent": ability.mark_damage_percent,
			"damage_type": ability.mark_damage_type,
			"effect_type": ability.mark_effect_type,
			"effect_value": ability.mark_effect_value,
			"effect_duration": ability.mark_effect_duration,
			"icon": ability.mark_icon,
			"triggered_units_this_round": []
		}
		_marks.add_position_mark(mark)
		log_lines.append(Tr.f("  → %s накладывает марку «%s» на позицию %d на %d {ход|хода|ходов}.", [
			attacker.unit_name, ability.get_display_name(), defender.position_index + 1, ability.mark_duration]))
		# Персистентная марка срабатывает сразу при наложении (но не чаще раза за раунд);
		# одноразовая (once) — только в начале следующего хода заклинателя.
		if ability.mark_type == "persistent" and defender.current_hp > 0:
			_marks.apply_mark_to_unit(mark, defender, true)
			mark["triggered_units_this_round"].append(defender)
	# Марки прочих типов цели (Position у ИИ, Ally, Self и др.):
	# ставятся на позицию выбранной цели, на стороне этой цели.
	elif ability.mark_type_int > 0 and ability.target_type != TargetTypes.ENEMY and defender:
		var _pos_mark = {
			"caster": attacker,
			"team": "enemy" if defender.is_enemy else "ally",
			"position": defender.position_index,
			"type": ability.mark_type,
			"rounds_left": ability.mark_duration if ability.mark_type == "persistent" else 1,
			"damage_percent": ability.mark_damage_percent,
			"damage_type": ability.mark_damage_type,
			"effect_type": ability.mark_effect_type,
			"effect_value": ability.mark_effect_value,
			"effect_duration": ability.mark_effect_duration,
			"icon": ability.mark_icon,
			"triggered_units_this_round": []
		}
		_marks.add_position_mark(_pos_mark)
		log_lines.append(Tr.f("  → %s накладывает марку «%s» на позицию %d на %d {ход|хода|ходов}.", [
			attacker.unit_name, ability.get_display_name(), defender.position_index + 1, _pos_mark["rounds_left"]]))
		if ability.mark_type == "persistent" and defender.current_hp > 0:
			_marks.apply_mark_to_unit(_pos_mark, defender, true)
			_pos_mark["triggered_units_this_round"].append(defender)


## Периодический урон от удара по данным способности:
## int(урон * доля) [+ int(макс.HP цели * доля)], либо round(... * (1 + бонус%)) с бонусом.
func _apply_standard_hit_dot(attacker: Combatant, target: Combatant, ability: AbilityResource, log_lines: Array[String]) -> void:
	if target == null or target.current_hp <= 0:
		return
	var base: float = attacker.damage * ability.hit_dot_attack_ratio + target.max_hp * ability.hit_dot_target_max_hp_ratio
	var dot: int
	if ability.hit_dot_apply_periodic_bonus:
		dot = int(round(base * (1.0 + attacker.get_periodic_damage_bonus_percent() / 100.0)))
	else:
		dot = int(base)
	if ability.hit_dot_min_one:
		dot = maxi(1, dot)
	if dot <= 0:
		return
	var duration: int = ability.hit_dot_duration
	if ability.hit_dot_extendable:
		duration = compute_effect_duration(attacker, target, duration, true)
	_effects.add_debuff(target, BattleEffect.make("periodic_damage", dot, duration).with_source(ability.id))
	if ability.hit_dot_tormentor_regen:
		_effects.apply_tormentor_regen(attacker, dot, duration)
	log_lines.append(Tr.f("  → [%s] %s получает периодический урон (%d) на %d {ход|хода|ходов}.", [ability.get_display_name(), target.unit_name, dot, duration]))

## Оглушение цели при критическом ударе по данным способности.
func _apply_standard_crit_stun(target: Combatant, ability: AbilityResource, log_lines: Array[String]) -> void:
	if target == null or target.current_hp <= 0 or target.is_stunned:
		return
	if target.apply_stun(ability.crit_stun_turns, ability.id):
		_passives.notify_stun_applied(target)
		log_lines.append(Tr.f("  → [%s] %s оглушён критическим ударом!", [ability.get_display_name(), target.unit_name]))
	else:
		log_lines.append("  → [%s] " % ability.get_display_name() + target.stun_resisted_text())

## Централизованный расчёт итоговой длительности НОВОГО баффа/дебаффа с учётом пассивок,
## которые её продлевают. Единственная точка входа для этой логики — использовать её
## везде, где создаётся эффект с ограниченной длительностью, вместо копирования проверок
## по месту в каждой способности.
## base_duration <= 0 (например -1 = навсегда/до конца боя) возвращается как есть —
## такие эффекты пассивками продления не трогаются.
## is_debuff: true — «Кикимора»/«Самди» (дебаффы), false — «Один»/«Нага монах» (баффы).
func compute_effect_duration(attacker: Combatant, target: Combatant, base_duration: int, is_debuff: bool) -> int:
	if attacker == null or target == null or base_duration <= 0:
		return base_duration
	var duration := base_duration
	if not is_debuff:
		# Один + Нага монах: неуникальные баффы союзников (по стороне ЦЕЛИ) длятся на 1 ход дольше.
		var target_team = _state.heroes_team if not target.is_enemy else _state.enemies_team
		if _effects.has_special_on_team(target_team, "odin_buff_duration"):
			duration += 1
		if _effects.has_special_on_team(target_team, "naga_monk_buff_duration"):
			duration += 1
		# Мысль и память: баффы на самого Одина длятся ещё на 1 ход дольше (сверх общей пассивки).
		if attacker == target and target.has_item_effect("odin_self_buff_extend"):
			duration += 1
	else:
		var caster_team = _state.enemies_team if attacker.is_enemy else _state.heroes_team
		# Кикимора: дебафф её команды НА БОГА (не на своих союзников) — +1 ход.
		if not target.is_enemy and _effects.has_special_on_team(caster_team, "kikimora_extended_debuffs"):
			duration += 1
		# Самди: дебафф его команды НА ВРАГА (не на своих союзников) — 50% шанс +1 ход.
		if target.is_enemy != attacker.is_enemy and _effects.has_special_on_team(caster_team, "samdi_extend_debuffs") and randf() < 0.5:
			duration += 1
		# ═══ Шляпа Самди: когда противник Самди получает дебафф, наносит ему 15% урона Самди ═══
		if target.current_hp > 0:
			var _samdi_hat_team = _state.enemies_team if target.is_enemy else _state.heroes_team
			for _samdi_u in _samdi_hat_team:
				if _samdi_u and _samdi_u.current_hp > 0 and _samdi_u.is_enemy != target.is_enemy and _samdi_u.has_item_effect("samdi_hat_debuff_punish"):
					var _sh_dmg := int(_samdi_u.damage * 0.15)
					if _sh_dmg > 0:
						var _sh_hp_before = target.current_hp
						target.take_damage(_sh_dmg)
						_events.add_log(Tr.f("🎩 [Шляпа Самди] %s получает %d урона за дебафф. HP: %d → %d", [target.unit_name, _sh_dmg, _sh_hp_before, target.current_hp]))
					break
			# ═══ Цветок кикиморы: владелец восстанавливает 3% HP каждый раз, получая дебафф ═══
			if target.current_hp > 0 and target.has_item_effect("kikimora_flower_heal_on_debuff"):
				var _kf_heal := int(target.max_hp * 0.03)
				if _kf_heal > 0:
					var _kf_hp_before = target.current_hp
					target.apply_stat_change("hp", _kf_heal)
					_events.add_log(Tr.f("🌸 [Цветок кикиморы] %s восстанавливает %d HP от дебаффа. HP: %d → %d", [target.unit_name, _kf_heal, _kf_hp_before, target.current_hp]))
	return duration

## _apply_effect_to_target() и _extract_stat_name() перенесены в battle_effects.gd
## (см. effects._apply_effect_to_target()).

# ══════════════════════════════════════════════
#  ПАССИВНЫЕ СПОСОБНОСТИ ПЕРСОНАЖЕЙ
# ══════════════════════════════════════════════


## Условный эффект (OnMiss/OnCrit/…) хранит значение и длительность в condition_effect_value/
## condition_effect_duration, а apply_effect_to_target читает effect_values/effect_durations.
## Раньше туда передавалась сама способность — и значение было 0 (матрос «Подлая заточка»
## давал +0 уклонения вместо +15).
func _condition_ability(ability: AbilityResource) -> AbilityResource:
	var ab := ability.duplicate() as AbilityResource
	var vals: Dictionary[String, int] = {}
	vals[ability.condition_effect] = ability.condition_effect_value
	ab.effect_values = vals
	var durs: Dictionary[String, int] = {}
	durs[ability.condition_effect] = ability.condition_effect_duration
	ab.effect_durations = durs
	return ab
