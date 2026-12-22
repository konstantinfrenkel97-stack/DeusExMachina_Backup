extends RefCounted
class_name Combatant

signal damage_taken(amount: int)
signal healed(amount: int)
## Испускается ровно один раз, в момент когда HP впервые опускается до 0.
## battle_scene.gd подписывается на него у каждого юнита в момент создания
## (рядом с damage_taken.connect) — единая подстраховка на случай, если
## какой-то конкретный путь урона забудет вручную вызвать _on_unit_killed().
signal died
## Щит «вместо смерти» спас бойца (для боевого лога); kind — DeathGuards.PHOENIX_FEATHER и т.п.
signal death_prevented(kind: StringName)
## Озвученная фраза при применении способности (см. AbilityResource.voice_lines) —
## CombatantVisual слушает это, чтобы проиграть звук и показать облачко диалога.
signal voice_line_used(text: String, audio: AudioStream)
## Стойка прервалась/закончилась (см. break_stance()). battle_scene.gd слушает это для
## стоек, чьи эффекты нужно снять со ВСЕЙ команды, не только с самого юнита (напр.
## "В гармонии с природой" — иммунитет получают все союзники, не только Дану).
signal stance_broken(stance_effect_type: String)


## id ресурса бойца (CharacterResource.id) — по нему логика узнаёт бойца. Не зависит от языка.
var unit_id: StringName = &""
## Исходное имя из ресурса (русский текст = ключ перевода). Не показывать напрямую.
var _source_unit_name: String = ""
## Имя для показа — переводится при КАЖДОМ чтении, поэтому смена языка сразу видна везде.
## Для логики не использовать: сравнивать бойцов по unit_id.
var unit_name: String:
	get: return Tr.t(_source_unit_name)
	set(value): _source_unit_name = value
var source_resource_path: String = ""
var sprite_path: String
var face_sprite: String
var battle_sprite_scale_percent: float = 100.0
var battle_sprite_y_offset_percent: float = 0.0
var max_hp: int
var current_hp: int
var base_damage: int
var base_armor: int
var base_accuracy: int
var base_evasion: int
var base_crit_chance: float
var initiative: int
var is_enemy: bool
var active_abilities: Array[AbilityResource] = []
var ultimate_ability: AbilityResource
var original_ultimate_ability: AbilityResource
var has_usurped_ultimate: bool = false
var position_index: int = 0
var current_majesty: int = 0
var has_waited_this_round: bool = false
var has_acted_this_round: bool = false
# Несколько ходов за раунд: сколько ходов положено (из CharacterResource.actions_per_round),
# сколько уже завершено, и идёт ли сейчас чей-то ход этого юнита (см. battle_scene.gd::_next_turn).
# has_acted_this_round становится true только после ПОСЛЕДНЕГО хода раунда.
var actions_per_round: int = 1
var large_uses_any_slot_for_abilities: bool = false
var uses_majesty: bool = false
## Общий для боя обработчик «щита вместо смерти» (Callable(unit) -> bool): ставится сценой боя
## (battle_scene.gd), сейчас — общий пул щитов смерти Яматано Орочи. Вызывается при смертельном
## уроне после личных щитов юнита; true = смерть отменена.
static var shared_death_shield_provider: Callable = Callable()
var actions_taken_this_round: int = 0
var turn_open: bool = false
var round_wait_stamp: int = -1
var special_effect_type: String = ""
var death_shield_voice_lines: Array[VoiceLineResource] = []
var god_level: int = 1
var is_large: bool = false
var is_boss: bool = false
var is_nemesis: bool = false
var is_stunned: bool = false
## Нарастающее сопротивление оглушению (см. apply_stun()): шанс избежать следующего
## оглушения и сколько собственных ходов юнита он ещё держится.
const STUN_RESIST_STEPS: Array[int] = [40, 80, 100]
const STUN_RESIST_TURNS := 2
var stun_resist_chance: int = 0
var stun_resist_turns: int = 0
var pending_crit: bool = false
var active_stance: AbilityResource = null
var ai: EnemyAI
## Состояние особых механик бойца на этот бой (см. Battle/unit_mechanics.gd).
var mech := UnitMechanics.new()
## Взведён при первом вызове battle_scene.gd::_on_unit_killed() для этого юнита —
## не даёт разово-смертным пассивкам (Банши, проклятие Принцессы и т.п.) сработать
## дважды, если и обычный код, и подстраховка через сигнал died одновременно
## обработают одну и ту же смерть.
var death_processed: bool = false
## Перо феникса: щит от смерти использован (одноразово за бой).
var phoenix_feather_shield_used: bool = false
var life_charges: int = 0
var mission_charges: int = -1
## Комбинации богов (GodCombo, battle_start.gd::_apply_mission_combos). По умолчанию — нет эффекта.
## Множитель всего наносимого урона (Команда злодеев: 1.2).
var combo_damage_mult: float = 1.0
## Величие не растёт (Команда злодеев); траты величия работают как обычно.
var combo_no_majesty: bool = false
## HP в начале каждого раунда (Вечный цикл).
var combo_hp_per_round: int = 0
## Атаки лечат на % от нанесённого урона (Странствия Ронина).
var combo_lifesteal_percent: int = 0
## Крит лечит на % от макс. здоровья (Абсолютный хаос).
var combo_crit_heal_percent: int = 0
## Атака этого бога даёт остальным союзникам +урон до конца боя (Белый трон).
var combo_attack_ally_damage: int = 0
## Два действия за ход (Странствия Ронина); второе уже использовано в этом ходу.
var combo_double_action: bool = false
var combo_extra_action_used: bool = false
var ultimate_blocked: bool = false
var jaw_mark_target: Combatant = null
var moved_this_round: bool = false
var griffin_first_strike_used: bool = false
var killed_by: Combatant = null
var has_killed_enemy: bool = false
var has_killed_hero: bool = false

var accuracy_modifier: int = 0
var damage_modifier_flat: int = 0
var damage_modifier_percent: float = 0.0
var armor_modifier: int = 0
var evasion_modifier: int = 0
var crit_modifier: float = 0.0

var accuracy: int: get = get_accuracy
var damage: int: get = get_damage
var armor: int: get = get_armor
var evasion: int: get = get_evasion
var crit_chance: float: get = get_crit
var active_effects: Array[BattleEffect] = []
# Снимок эффектов (по ссылке), активных на начало хода юнита.
# Используется tick_effects() для правила «ход наложения не считается»:
# эффекты, наложенные на себя в текущем ходе, пропускают свой первый тик.
var _turn_start_effects: Array[BattleEffect] = []

# Экипированные предметы (ItemResource), скопированные из CharacterResource при спавне.
var equipped_weapon: ItemResource = null
var equipped_armor: ItemResource = null
var equipped_trinket: ItemResource = null

func _init(resource: CharacterResource):
	source_resource_path = resource.resource_path
	if source_resource_path == "":
		source_resource_path = str(resource.get_meta(CampaignState.gods.SOURCE_PATH_META, ""))
	unit_id = resource.id
	_source_unit_name = resource.unit_name_ru
	sprite_path = resource.sprite_path
	face_sprite = resource.face_sprite
	battle_sprite_scale_percent = resource.battle_sprite_scale_percent
	battle_sprite_y_offset_percent = resource.battle_sprite_y_offset_percent
	max_hp = resource.max_hp
	current_hp = resource.max_hp
	base_damage = resource.damage
	base_armor = resource.armor
	base_accuracy = resource.accuracy
	base_evasion = resource.evasion
	base_crit_chance = resource.crit_chance
	initiative = resource.initiative
	actions_per_round = maxi(1, resource.actions_per_round)
	large_uses_any_slot_for_abilities = resource.large_uses_any_slot_for_abilities
	uses_majesty = resource.uses_majesty
	is_enemy = resource.is_enemy
	# Свой список: боец может менять набор способностей, ресурс — только шаблон.
	active_abilities = resource.active_abilities.duplicate()
	ultimate_ability = resource.ultimate_ability
	original_ultimate_ability = resource.ultimate_ability
	special_effect_type = resource.special_effect_type
	death_shield_voice_lines = resource.death_shield_voice_lines
	is_large = resource.is_large
	is_boss = resource.is_boss
	is_nemesis = resource.is_nemesis
	equipped_weapon = resource.equipped_weapon
	equipped_armor = resource.equipped_armor
	equipped_trinket = resource.equipped_trinket
	god_level = resource.get_clamped_level()
	_apply_level_bonuses(resource.get_total_level_bonus())
	ai = resource.ai
	if special_effect_type == Mechanics.KOSCHEI_LIFE_CHARGES:
		life_charges = get_max_life_charges()
	if not is_enemy and resource.forgetting_level > 0.0:
		var fm: float = resource.get_forgetting_multiplier()
		max_hp = maxi(1, int(max_hp * fm))
		current_hp = max_hp
		base_damage = maxi(1, int(base_damage * fm))
		base_armor = int(base_armor * fm)
		base_accuracy = int(base_accuracy * fm)
		base_evasion = int(base_evasion * fm)
		base_crit_chance = base_crit_chance * fm
		initiative = maxi(1, int(initiative * fm))
	# Экипировка (оружие/броня/безделушка) — применяется последней и не зависит
	# от "забвения": сила предмета не тускнеет от того, что бога подзабыли.
	_apply_equipment_bonuses()
	# Постоянный бонус удачи из сюжетных исходов (CampaignState.permanent_god_crit_bonus) —
	# личная черта бога, а не снаряжение/уровень, поэтому тоже не зависит от забвения.
	if not is_enemy:
		base_crit_chance += float(CampaignState.permanent_god_crit_bonus.get(source_resource_path, 0.0))
		# Постоянный бонус максимального здоровья из сюжетных исходов (напр. Осирис +5 навсегда).
		var _perm_hp_bonus: int = int(CampaignState.permanent_god_max_hp_bonus.get(source_resource_path, 0))
		if _perm_hp_bonus != 0:
			var _was_full_hp_perm := current_hp >= max_hp
			max_hp = maxi(1, max_hp + _perm_hp_bonus)
			current_hp = max_hp if _was_full_hp_perm else clampi(current_hp, 0, max_hp)

func _apply_level_bonuses(bonuses: Dictionary) -> void:
	if bonuses.is_empty():
		return
	var hp_bonus := int(bonuses.get("max_hp", 0))
	var was_full_hp := current_hp >= max_hp
	max_hp = maxi(1, max_hp + hp_bonus)
	if was_full_hp:
		current_hp = max_hp
	else:
		current_hp = clampi(current_hp, 0, max_hp)
	base_damage += int(bonuses.get("damage", 0))
	base_armor += int(bonuses.get("armor", 0))
	initiative += int(bonuses.get("initiative", 0))
	base_accuracy += int(bonuses.get("accuracy", 0))
	base_evasion += int(bonuses.get("evasion", 0))
	base_crit_chance += float(bonuses.get("crit_chance", 0.0))

## Суммирует бонусы статов экипированных предметов (ItemResource.bonus_*) в базовые
## статы юнита — так же постоянно на весь бой, как и бонусы уровня. Регенерация
## фантазии от предметов (fantasy_regen_per_turn) сюда не входит — она читается
## живьём каждый раунд через get_equipped_items() (см. battle_scene.gd).
func _apply_equipment_bonuses() -> void:
	for item in get_equipped_items():
		var was_full_hp := current_hp >= max_hp
		max_hp = maxi(1, max_hp + item.bonus_max_hp)
		if was_full_hp:
			current_hp = max_hp
		else:
			current_hp = clampi(current_hp, 0, max_hp)
		base_damage += item.bonus_damage
		base_armor += item.bonus_armor
		initiative += item.bonus_initiative
		base_accuracy += item.bonus_accuracy
		base_evasion += item.bonus_evasion
		base_crit_chance += item.bonus_crit_chance
		current_majesty += item.bonus_majesty

## Суммирует бонус % к периодическому урону (яды/поджоги и т.п.) со всех экипированных
## предметов (ItemResource.bonus_periodic_damage_percent) — читается живьём при наложении
## каждого тика, а не запекается в статы (см. battle_effects.gd/_apply_spell_to_target).
func get_periodic_damage_bonus_percent() -> float:
	var total := 0.0
	for item in get_equipped_items():
		total += item.bonus_periodic_damage_percent
	return total

## Возвращает список экипированных предметов (без null-слотов).
## Общая точка входа для любой пассивной логики предметов (регенерация, будущие эффекты).
func get_equipped_items() -> Array[ItemResource]:
	var items: Array[ItemResource] = []
	if equipped_weapon != null:
		items.append(equipped_weapon)
	if equipped_armor != null:
		items.append(equipped_armor)
	if equipped_trinket != null:
		items.append(equipped_trinket)
	return items

## Проверяет, есть ли среди экипированных предметов один с указанным кодом ItemResource.effect.
func has_item_effect(code: String) -> bool:
	for item in get_equipped_items():
		if item.effect == code:
			return true
	return false

## Кощей: максимум зарядов жизни (5 по умолчанию, +1 от «Смерть Кощея»).
func get_max_life_charges() -> int:
	return 6 if has_item_effect("koschei_death_extra_charge") else 5

func get_accuracy() -> int: return max(0, base_accuracy + accuracy_modifier)
func get_damage() -> int:
	var bonus = 0
	if special_effect_type == Mechanics.SCORPIO_DEBUFF_DAMAGE:
		bonus += int((base_damage + damage_modifier_flat) * 0.05 * _count_active_debuffs())
	# Рог Нечистого: при 0 величия +20 атаки
	if current_majesty == 0 and has_item_effect("unclean_horn_zero_majesty_buff"):
		bonus += 20
	bonus += get_thor_berserk_bonus()
	var flat_damage: int = int(base_damage) + damage_modifier_flat + bonus
	return maxi(0, int(round(float(flat_damage) * (1.0 + damage_modifier_percent / 100.0))))

func _count_active_debuffs() -> int:
	var n := 0
	for e in active_effects:
		var st = e.stat
		var v = e.value
		if st == "periodic_damage":
			n += 1
		elif v < 0 and st != "stun":
			n += 1
	return n
func get_armor() -> int:
	var bonus = 0
	# Рог Нечистого: при 0 величия +15 брони
	if current_majesty == 0 and has_item_effect("unclean_horn_zero_majesty_buff"):
		bonus += 15
	bonus += get_thor_berserk_bonus()
	return base_armor + armor_modifier + bonus
func get_evasion() -> int: return max(0, base_evasion + evasion_modifier)
func get_forget_levels() -> float:
	var total: float = 0.0
	for e in active_effects:
		if e.stat == Stats.FORGET:
			total += e.forget_levels
	return total

func add_forget(levels: float, source: StringName) -> void:
	active_effects.append(BattleEffect.forget(levels, source))

func get_crit() -> float:
	var base_val := maxf(0.0, base_crit_chance + crit_modifier - get_forget_levels() * 0.10)
	if mech.chaos_crit_turns > 0:
		return mech.chaos_crit_override
	return base_val

func apply_stat_change(stat: String, amount: int):
	var value = amount
	if special_effect_type == Mechanics.CYCLOPS_SENSITIVE_ACCURACY and stat == Stats.ACCURACY:
		value *= 2
	if special_effect_type == Mechanics.TITAN_ARMOR_DOUBLE and stat == Stats.ARMOR:
		value *= 2
	if special_effect_type == Mechanics.TITAN_DAMAGE_DOUBLE and stat == Stats.DAMAGE:
		value *= 2
	# Бальдр: если броня уменьшается — атака растёт на ту же величину.
	if special_effect_type == Mechanics.BALDR_ARMOR_TO_ATTACK and stat == Stats.ARMOR and value < 0:
		damage_modifier_flat += -value
	match stat:
		Stats.HP:
			current_hp = clampi(current_hp + value, 0, max_hp)
			if value < 0:
				damage_taken.emit(-value)
			elif value > 0:
				healed.emit(value)
		Stats.MAX_HP:
			max_hp = maxi(1, max_hp + value)
			if current_hp > max_hp:
				current_hp = max_hp
		Stats.ACCURACY: accuracy_modifier += value
		Stats.DAMAGE: damage_modifier_flat += value
		Stats.DAMAGE_PERCENT: damage_modifier_percent += value
		Stats.ARMOR: armor_modifier += value
		Stats.EVASION: evasion_modifier += value
		Stats.CRIT: crit_modifier += (float(value) / 100.0)
		Stats.INITIATIVE: initiative += value

func occupies_position(pos: int) -> bool:
	if pos == position_index:
		return true
	if is_large and pos == position_index + 1:
		return true
	return false

static func can_be_targeted_at(unit: Combatant, ability: AbilityResource) -> bool:
	if ability.targetable_positions.size() > unit.position_index:
		if ability.targetable_positions[unit.position_index]:
			return true
	if unit.is_large and unit.position_index + 1 < ability.targetable_positions.size():
		if ability.targetable_positions[unit.position_index + 1]:
			return true
	return false

func get_damage_modifier(target_pos: int) -> float:
	if special_effect_type == Mechanics.ZEUS_POSITION_BONUS:
		if target_pos == 0: return 0.8
		if target_pos == 2: return 1.2
		if target_pos == 3: return 1.5
	return 1.0

func on_targeted_by_attack() -> String:
	return ""

func on_hit_by_attack() -> String:
	match special_effect_type:
		Mechanics.DRAUGR_RAIDER:
			crit_modifier += 0.05
			active_effects.append(BattleEffect.make("crit", 5, -1, "draugr_raider_luck", &"passive.draugr"))
			return Tr.f("[Драугр-налётчик] %s: +5%% к удаче (итого %d%%)", [unit_name, int(crit_chance * 100)])
		Mechanics.DRAUGR_JUGGERNAUT:
			armor_modifier += 5
			active_effects.append(BattleEffect.make("armor", 5, -1, "draugr_juggernaut_armor", &"passive.draugr"))
			return Tr.f("[Драугр-джаггернаут] %s: +5 брони (итого %d%%)", [unit_name, armor])
		Mechanics.DRAUGR_BERSERKER:
			damage_modifier_flat += 5
			active_effects.append(BattleEffect.make("damage", 5, -1, "draugr_berserker_damage", &"passive.draugr"))
			return Tr.f("[Драугр-берсерк] %s: +5 атаки (итого %d)", [unit_name, damage])
	return ""

func get_behind_position() -> int:
	return position_index + 1

func get_front_position() -> int:
	return position_index - 1

func take_damage(amount: int):
	var _was_alive := current_hp > 0
	current_hp = clampi(current_hp - amount, 0, max_hp)
	if amount > 0:
		damage_taken.emit(amount)
	if _was_alive and current_hp <= 0:
		# Щиты «вместо смерти» — до died.emit() (почему именно здесь — см. DeathGuards).
		if DeathGuards.try_prevent(self):
			return
		# Общий пул щитов смерти команды (Яматано Орочи и его союзники).
		if shared_death_shield_provider.is_valid() and shared_death_shield_provider.call(self):
			return
		died.emit()
## Немезиды (is_nemesis) — единственные враги, которые копят и тратят величие, как герои;
## обычные враги величия не имеют (см. "Отличительная особенность немезисов — у них есть величие").
func modify_majesty(amount: int):
	if amount > 0 and combo_no_majesty:
		return
	current_majesty = clampi(current_majesty + amount, 0, 100) if (!is_enemy or is_nemesis or uses_majesty) else 0
## Кракен и его щупальца: сдвинуть их нельзя (см. battle_scene.gd::_apply_shift_effect).
func is_immovable() -> bool: return special_effect_type == Mechanics.KRAKEN_STATS_PER_ALLY or special_effect_type == Mechanics.KRAKEN_TENTACLE
## Яматано Орочи «Змеиный король»: немедленно срабатывает тик каждого периодического урона,
## длительность при этом уменьшается (как при обычном тике в конце хода). Возвращает сумму урона.
func trigger_periodic_damage_now() -> int:
	var total := 0
	var i := 0
	while i < active_effects.size() and current_hp > 0:
		var effect = active_effects[i]
		if effect.stat == Stats.PERIODIC_DAMAGE:
			var is_invuln := false
			for e in active_effects:
				if e.stat == Stats.INVULNERABLE:
					is_invuln = true
					break
			var dot_value := int(effect.value)
			if not is_invuln and dot_value > 0:
				take_damage(dot_value)
				total += dot_value
				# Щит смерти снял все эффекты (см. tick_effects()) — дальше тикать нечего.
				if not _has_effect_ref(effect):
					break
			var dot_duration := int(effect.duration)
			# Урон мог пересчитать ауры и сдвинуть массив (см. tick_effects()) — индекс берём заново.
			var idx := _effect_index(effect)
			if idx < 0:
				continue
			i = idx
			if dot_duration != -1:
				effect.duration = dot_duration - 1
				if int(effect.duration) <= 0:
					active_effects.remove_at(i)
					continue
		i += 1
	return total
## Можно ли применить способность с текущей позиции юнита (usable_from_positions).
## Большой юнит с large_uses_any_slot_for_abilities проверяется по обеим занимаемым клеткам.
func can_use_ability_from_position(ability: AbilityResource) -> bool:
	var allowed: Array = ability.usable_from_positions
	if allowed.size() <= position_index or allowed[position_index]:
		return true
	return is_large and large_uses_any_slot_for_abilities and position_index + 1 < allowed.size() and allowed[position_index + 1]

## Сколько ходов в этом раунде юниту ещё осталось (без учёта идущего прямо сейчас).
func remaining_actions() -> int: return maxi(0, actions_per_round - actions_taken_this_round)
func start_new_round(): actions_taken_this_round = 0; turn_open = false; has_waited_this_round = false; has_acted_this_round = false; round_wait_stamp = -1; moved_this_round = false; griffin_first_strike_used = false
func wait_action(): has_waited_this_round = true

func get_status_report() -> String:
	return (
		Tr.f("Персонаж: %s\n", unit_name) +
		Tr.f("Здоровье: %d/%d\n", [current_hp, max_hp]) +
		Tr.f("Урон: %d\n", damage) +
		Tr.f("Броня: %d\n", armor) +
		Tr.f("Точность: %d\n", accuracy) +
		Tr.f("Уклонение: %d\n", evasion) +
		Tr.f("Крит: %d%%", [crit_chance * 100])
	)
## Запоминает эффекты, активные на начало хода юнита. Вызывается боевой сценой
## перед тем, как юнит получит возможность действовать (накладывать эффекты на себя).
func snapshot_turn_start_effects() -> void:
	_turn_start_effects = active_effects.duplicate(false)

## Есть ли ещё именно этот эффект (по ссылке) среди активных — щиты смерти очищают
## active_effects прямо посреди тика периодического урона.
func _has_effect_ref(effect: BattleEffect) -> bool:
	return _effect_index(effect) >= 0

## Индекс именно этого эффекта (по ссылке) в active_effects, или -1.
func _effect_index(effect: BattleEffect) -> int:
	for i in range(active_effects.size()):
		if is_same(active_effects[i], effect):
			return i
	return -1

## Был ли эффект активен на начало хода юнита (сравнение по ссылке через is_same).
func _was_active_at_turn_start(effect: BattleEffect) -> bool:
	for e in _turn_start_effects:
		if is_same(e, effect):
			return true
	return false

func tick_effects():
	# Сопротивление оглушению убывает только в ходы, когда юнит НЕ оглушён.
	if stun_resist_turns > 0 and not is_stunned:
		stun_resist_turns -= 1
		if stun_resist_turns == 0:
			stun_resist_chance = 0
	var i = 0
	while i < active_effects.size():
		var effect = active_effects[i]
		var stat_name = effect.stat
		var effect_value = effect.value
		var effect_duration = effect.duration
		var effect_id = effect.effect_id
		if effect_id == "neverending_storm_mark" or stat_name == "neverending_storm_mark":
			effect.duration = -1
			i += 1
			continue
		
		# ═══ Правило «ход наложения не считается» ═══
		# Эффектов, которых не было на начало хода (наложены на себя в текущем ходе),
		# длительность начинает убывать только со следующего хода.
		if effect_duration > 0 and not _turn_start_effects.is_empty() and not _was_active_at_turn_start(effect):
			i += 1
			continue
		
		if stat_name == "regeneration":
			apply_stat_change("hp", int(max_hp * float(effect_value) / 100.0))
			effect.duration = effect_duration - 1
		
		elif stat_name == "periodic_damage":
				var is_invuln := false
				for e in active_effects:
					if e.stat == Stats.INVULNERABLE:
						is_invuln = true
						break
				if not is_invuln:
					take_damage(effect_value)
					# Щит смерти (Кощей, Бессмертный) мог сработать от этого тика и снять все
					# эффекты разом — тикать больше нечего, иначе remove_at() ниже вылетит за массив.
					if not _has_effect_ref(effect):
						return
				effect.duration = effect_duration - 1
		
		elif effect_duration != -1:
			effect.duration = effect_duration - 1
			if effect.duration == 0:
				if stat_name != "stun":
					apply_stat_change(stat_name, -effect_value)
				if stat_name == "stun":
					is_stunned = false

		# Лечение/урон в тике пересчитывают ауры (напр. «Берсерк» Тора снимает и заново вешает
		# свои эффекты) — массив мог сдвинуться, поэтому эффект ищем заново по ссылке, а не по i.
		var idx := _effect_index(effect)
		if idx < 0:
			continue  # эффект уже снят побочным действием; на месте i теперь следующий
		if effect.duration == 0:
			active_effects.remove_at(idx)
			i = idx
		else:
			i = idx + 1


## Бонус пассивки Тора «Берсерк»: +5 к атаке и броне за каждые полные 10% потерянного HP.
## Считается ЖИВЬЁМ из текущего HP при каждом обращении к get_damage()/get_armor(), а не
## хранится в модификаторах — поэтому всегда соответствует текущему здоровью, как бы оно ни
## изменилось (урон, лечение, перо феникса, эффекты локаций, загрузка HP из кампании и т.д.).
func get_thor_berserk_bonus() -> int:
	if special_effect_type != Mechanics.THOR_BERSERK or current_hp <= 0:
		return 0
	var missing_hp := maxi(0, max_hp - current_hp)
	return int(floor((float(missing_hp) / float(maxi(1, max_hp))) * 10.0) * 5.0)

## Записи для показа (иконки, подсказки), которых нет среди эффектов боя: бонус пассивки
## Тора считается прямо в get_damage()/get_armor(), а здесь только описывается игроку.
## Создаются заново при каждом вызове и в active_effects не попадают — логика их не видит.
func display_effects() -> Array[BattleEffect]:
	var out: Array[BattleEffect] = []
	var bonus := get_thor_berserk_bonus()
	if bonus > 0:
		out.append(BattleEffect.make("damage", bonus, -1, "thor_berserk_aura_damage", &"passive.thor").not_dispellable().for_display())
		out.append(BattleEffect.make("armor", bonus, -1, "thor_berserk_aura_armor", &"passive.thor").not_dispellable().for_display())
	return out

func enter_stance(stance: AbilityResource):
	active_stance = stance

func break_stance():
	var broken_effect_type := active_stance.stance_effect_type if active_stance != null else ""
	# «Неубиваемый» Кощея: броня и метка провокации действуют только пока активна стойка.
	if broken_effect_type == "koschei_immortal":
		_strip_effects_by_source(&"koschei.immortal")
	# «Грациозная осанка» единорога: броня и уклонение действуют только пока активна стойка.
	elif broken_effect_type == "unicorn_grace":
		_strip_effects_by_source(&"unicorn.graceful_posture")
	active_stance = null
	if broken_effect_type != "":
		stance_broken.emit(broken_effect_type)

## Снимает все активные эффекты с указанным источником (id, см. EffectSource), с реверсом статов.
func _strip_effects_by_source(source: StringName) -> void:
	for i in range(active_effects.size() - 1, -1, -1):
		var e = active_effects[i]
		if e.source_id != source:
			continue
		var st = e.stat
		var v = e.value
		if st != "provocation_mark" and st != "trigger_marker" and st != "periodic_damage":
			apply_stat_change(st, -v)
		active_effects.remove_at(i)
## Оглушение с нарастающим сопротивлением. Каждое ПРОШЕДШЕЕ оглушение даёт юниту на
## STUN_RESIST_TURNS его собственных ходов шанс избежать следующего: 40%, затем 80%,
## затем 100% (каждое следующее прошедшее оглушение поднимает шаг и обновляет таймер;
## ходы, пропущенные из-за самого оглушения, не считаются). Возвращает false, если
## юнит сопротивился — тогда эффект не накладывается. ignore_resist — для «оглушений»,
## которые на деле защита союзника (Сет «В саркофаг»): без броска и без нарастания.
func apply_stun(duration: int, source_id: StringName = &"", effect_id: String = "", ignore_resist: bool = false) -> bool:
	_last_debuff_block_text = ""
	if not ignore_resist:
		var blocked := block_incoming_debuff()
		if blocked != "":
			_last_debuff_block_text = blocked
			return false
	if not ignore_resist and resists_stun():
		return false
	is_stunned = true
	var stun_effect := BattleEffect.make("stun", 1, duration, effect_id, source_id)
	active_effects.append(stun_effect)
	check_stance_interruption("stun")
	if not ignore_resist:
		on_stun_applied()
	return true

## Бросок сопротивления (случайное число тратится только если сопротивление есть).
func resists_stun() -> bool:
	return stun_resist_chance > 0 and stun_resist_turns > 0 and randi() % 100 < stun_resist_chance

## Оглушение прошло: следующий шаг сопротивления и полный таймер. Для мест, которые
## накладывают оглушение сами (копии дебаффов, эффекты миссии), а не через apply_stun().
func on_stun_applied() -> void:
	var step := STUN_RESIST_STEPS.find(stun_resist_chance) if stun_resist_turns > 0 else -1
	stun_resist_chance = STUN_RESIST_STEPS[mini(step + 1, STUN_RESIST_STEPS.size() - 1)]
	stun_resist_turns = STUN_RESIST_TURNS

func stun_resisted_text() -> String:
	if _last_debuff_block_text != "":
		return _last_debuff_block_text
	return Tr.f("%s сопротивляется оглушению (шанс %d%%).", [unit_name, stun_resist_chance])


## Иммунитет к дебаффам от противника (Сфинкс, Чёрная маска Чернобога, стойка Дану
## «В гармонии с природой»). "" — дебафф проходит; иначе он отменён, а строка — запись
## в журнал. Под стойкой Дану каждый отменённый дебафф лечит на 10% макс. здоровья.
## Через неё идут все пути наложения дебаффа (BattleEffects.debuff_blocked/add_debuff,
## apply_stun); новые пути наложения дебаффа тоже должны идти через неё.
func block_incoming_debuff() -> String:
	if special_effect_type == Mechanics.SPHINX_DEBUFF_IMMUNE or has_item_effect("chernobog_debuff_immune"):
		return Tr.f("%s: иммунен к дебаффам.", unit_name)
	for e in active_effects:
		if e.effect_id == "duna_harmony_immune":
			var heal := int(max_hp * 0.10)
			if heal > 0:
				apply_stat_change("hp", heal)
			return Tr.f("%s защищён природой — дебафф отменён, восстановлено %d HP (10%%).", [unit_name, heal])
	return ""

## Почему отменено последнее оглушение (иммунитет) — для stun_resisted_text().
var _last_debuff_block_text: String = ""

func check_stance_interruption(reason: String, new_pos: int = -1):
	if active_stance == null: return
	
	if reason == "stun":
		break_stance()
		return
		
	if reason == "move" and new_pos != -1:
		if new_pos < 0 or new_pos > 3 or not active_stance.usable_from_positions[new_pos]:
			break_stance()
			print(unit_name, " стойка прервана из-за перемещения в позицию ", new_pos)
			
var ai_class = null
