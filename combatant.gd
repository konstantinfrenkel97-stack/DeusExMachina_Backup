extends RefCounted
class_name Combatant

signal damage_taken(amount: int)
signal healed(amount: int)
## Испускается ровно один раз, в момент когда HP впервые опускается до 0.
## battle_scene.gd подписывается на него у каждого юнита в момент создания
## (рядом с damage_taken.connect) — единая подстраховка на случай, если
## какой-то конкретный путь урона забудет вручную вызвать _on_unit_killed().
signal died
## Перо феникса: сработал одноразовый щит от смерти (для боевого лога).
signal phoenix_feather_shield_triggered
## Кощей: сработал щит заряда жизни (для боевого лога) — см. take_damage().
signal koschei_life_shield_triggered
## Бессмертный: сработал одноразовый щит смерти (для боевого лога) — см. take_damage().
signal immortal_death_shield_triggered
## Озвученная фраза при применении способности (см. AbilityResource.voice_lines) —
## CombatantVisual слушает это, чтобы проиграть звук и показать облачко диалога.
signal voice_line_used(text: String, audio: AudioStream)
## Стойка прервалась/закончилась (см. break_stance()). battle_scene.gd слушает это для
## стоек, чьи эффекты нужно снять со ВСЕЙ команды, не только с самого юнита (напр.
## "В гармонии с природой" — иммунитет получают все союзники, не только Дану).
signal stance_broken(stance_effect_type: String)


var unit_name: String
var source_resource_path: String = ""
var sprite_path: String # <--- Ð­Ð¢Ð Ð¡Ð¢Ð ÐžÐšÐ ÐÐ£Ð–ÐÐ
var face_sprite: String # ÐŸÑƒÑ‚ÑŒ Ðº ÑÐ¿Ñ€Ð°Ð¹Ñ‚Ñƒ Ð»Ð¸Ñ†Ð° (Ð´Ð»Ñ Ð¿Ð¾Ñ€Ñ‚Ñ€ÐµÑ‚Ð¾Ð² Ð² Ð¿Ð¾Ð»Ð¾ÑÐµ Ð¾Ñ‡ÐµÑ€ÐµÐ´Ð¸ Ñ…Ð¾Ð´Ð¾Ð²)
var battle_sprite_scale_percent: float = 100.0 # Ð˜Ð½Ð´Ð¸Ð²Ð¸Ð´ÑƒÐ°Ð»ÑŒÐ½Ñ‹Ð¹ Ð¼Ð°ÑÑˆÑ‚Ð°Ð± ÑÐ¿Ñ€Ð°Ð¹Ñ‚Ð° Ð½Ð° Ð¿Ð¾Ð»Ðµ Ð±Ð¾Ñ.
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
var pending_crit: bool = false  # Ð¤Ð»Ð°Ð³: ÑÐ»ÐµÐ´ÑƒÑŽÑ‰Ð¸Ð¹ Ð¿Ð¾Ð»ÑƒÑ‡ÐµÐ½Ð½Ñ‹Ð¹ ÑƒÑ€Ð¾Ð½ â€” ÐºÑ€Ð¸Ñ‚Ð¸Ñ‡ÐµÑÐºÐ¸Ð¹ (Ð´Ð»Ñ Ð²ÑÐ¿Ð»Ñ‹Ð²Ð°ÑŽÑ‰Ð¸Ñ… Ñ‡Ð¸ÑÐµÐ»)
var active_stance: AbilityResource = null # Ð¡ÑÑ‹Ð»ÐºÐ° Ð½Ð° Ñ‚ÐµÐºÑƒÑ‰ÑƒÑŽ ÑÑ‚Ð¾Ð¹ÐºÑƒ
var ai_script: GDScript
## Взведён при первом вызове battle_scene.gd::_on_unit_killed() для этого юнита —
## не даёт разово-смертным пассивкам (Банши, проклятие Принцессы и т.п.) сработать
## дважды, если и обычный код, и подстраховка через сигнал died одновременно
## обработают одну и ту же смерть.
var death_processed: bool = false
## Перо феникса: щит от смерти использован (одноразово за бой).
var phoenix_feather_shield_used: bool = false
var life_charges: int = 0  # ÐšÐ¾Ñ‰ÐµÐ¹: Ð·Ð°Ñ€ÑÐ´Ñ‹ Ð¶Ð¸Ð·Ð½Ð¸ (5 Ð¿Ð¾ ÑƒÐ¼Ð¾Ð»Ñ‡Ð°Ð½Ð¸ÑŽ)
var mission_charges: int = -1  # Â«Ð—Ð°Ñ€ÑÐ´Ñ‹ Ð¿Ð°ÑÑÐ¸Ð²ÐºÐ¸Â» Ð¸Ð· Ð¼Ð¸ÑÑÐ¸Ð¸ (-1 = Ð½Ðµ Ð·Ð°Ð´Ð°Ð½Ð¾)
var ultimate_blocked: bool = false  # Ð‘Ð»Ð¾ÐºÐ¸Ñ€Ð¾Ð²ÐºÐ° ÑƒÐ»ÑŒÑ‚Ð¸Ð¼Ð°Ñ‚Ð¸Ð²Ð½Ð¾Ð¹ ÑÐ¿Ð¾ÑÐ¾Ð±Ð½Ð¾ÑÑ‚Ð¸ (ÐœÑ€Ð°Ñ‡Ð½Ð°Ñ ÑÐ´ÐµÐ»ÐºÐ°)
var jaw_mark_target: Combatant = null  # Ð£Ð³Ð¾Ñ€ÑŒ: Ñ†ÐµÐ»ÑŒ Ð¾Ñ‚Ð»Ð¾Ð¶ÐµÐ½Ð½Ð¾Ð¹ Ð°Ñ‚Ð°ÐºÐ¸ Â«ÐœÐµÑ‚ÐºÐ° Ñ‡ÐµÐ»ÑŽÑÑ‚Ð¸Â»
var moved_this_round: bool = false  # Ð¤Ð»Ð°Ð³: ÑŽÐ½Ð¸Ñ‚ Ð¿ÐµÑ€ÐµÐ¼ÐµÑ‰Ð°Ð»ÑÑ Ð² ÑÑ‚Ð¾Ð¼ Ñ€Ð°ÑƒÐ½Ð´Ðµ (Ð£Ð³Ð¾Ñ€ÑŒ Ð¸ Ð´Ñ€.)
var griffin_first_strike_used: bool = false  # Ð“Ñ€Ð¸Ñ„Ð¾Ð½: Ð¿ÐµÑ€Ð²Ñ‹Ð¹ ÑƒÐ´Ð°Ñ€ Ð² Ñ€Ð°ÑƒÐ½Ð´Ðµ ÑƒÐ¶Ðµ ÑÑ€Ð°Ð±Ð¾Ñ‚Ð°Ð»
var killed_by: Combatant = null  # Ð—Ð°Ð¼Ð¾Ðº: ÐºÑ‚Ð¾ ÑƒÐ±Ð¸Ð» ÑÑ‚Ð¾Ð³Ð¾ ÑŽÐ½Ð¸Ñ‚Ð° (ÐŸÑ€Ð¸Ð½Ñ†ÐµÑÑÐ°, Ð¡Ñ‚Ñ€Ð°Ð¶Ð½Ð¸Ðº)
var has_killed_enemy: bool = false  # Ð—Ð°Ð¼Ð¾Ðº: ÑƒÐ±Ð¸Ð» Ð»Ð¸ Ð²Ñ€Ð°Ð³Ð° (ÑÐ¾ÑŽÐ·Ð½Ð¸ÐºÐ° Ð¡Ñ‚Ñ€Ð°Ð¶Ð½Ð¸ÐºÐ°)
var has_killed_hero: bool = false  # Ð—Ð°Ð¼Ð¾Ðº: ÑƒÐ±Ð¸Ð» Ð»Ð¸ Ð³ÐµÑ€Ð¾Ñ (ÑÐ¾ÑŽÐ·Ð½Ð¸ÐºÐ° ÐŸÑ€Ð¸Ð½Ñ†ÐµÑÑÑ‹)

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
# ÐœÐ°ÑÑÐ¸Ð² ÑÐ»Ð¾Ð²Ð°Ñ€ÐµÐ¹: [{"effect": "str", "value": int, "duration": int}]
# Ð•ÑÐ»Ð¸ duration == -1, ÑÑ„Ñ„ÐµÐºÑ‚ Ð´ÐµÐ¹ÑÑ‚Ð²ÑƒÐµÑ‚ Ð´Ð¾ ÐºÐ¾Ð½Ñ†Ð° Ð±Ð¾Ñ.
var active_effects = []
# Снимок эффектов (по ссылке), активных на начало хода юнита.
# Используется tick_effects() для правила «ход наложения не считается»:
# эффекты, наложенные на себя в текущем ходе, пропускают свой первый тик.
var _turn_start_effects: Array = []

# Экипированные предметы (ItemResource), скопированные из CharacterResource при спавне.
var equipped_weapon: ItemResource = null
var equipped_armor: ItemResource = null
var equipped_trinket: ItemResource = null

func _init(resource: CharacterResource):
	source_resource_path = resource.resource_path
	if source_resource_path == "":
		source_resource_path = str(resource.get_meta(CampaignState.SOURCE_PATH_META, ""))
	unit_name = resource.unit_name
	sprite_path = resource.sprite_path # <--- ÐŸÐ Ð˜Ð¡Ð’ÐžÐ•ÐÐ˜Ð• Ð˜Ð— Ð Ð•Ð¡Ð£Ð Ð¡Ð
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
	active_abilities = resource.active_abilities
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
	ai_script = resource.ai_script
	if special_effect_type == "koschei_life_charges":
		life_charges = get_max_life_charges()
	# Ð—Ð°Ð±Ð²ÐµÐ½Ð¸Ðµ: ÐºÐ°Ð¶Ð´Ñ‹Ð¹ Ñ†ÐµÐ»Ñ‹Ð¹ ÑƒÑ€Ð¾Ð²ÐµÐ½ÑŒ ÑÐ½Ð¸Ð¶Ð°ÐµÑ‚ Ð²ÑÐµ ÑÑ‚Ð°Ñ‚Ñ‹ Ð±Ð¾Ð³Ð° Ð½Ð° 10%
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
	# Ð—Ð²Ñ‘Ð·Ð´Ñ‹ â€” Ð¡ÐºÐ¾Ñ€Ð¿Ð¸Ð¾Ð½: +5% ÑƒÑ€Ð¾Ð½Ð° Ð·Ð° ÐºÐ°Ð¶Ð´Ñ‹Ð¹ Ð´ÐµÐ±Ð°Ñ„Ñ„ Ð½Ð° ÑÐµÐ±Ðµ
	if special_effect_type == "scorpio_debuff_damage":
		bonus += int((base_damage + damage_modifier_flat) * 0.05 * _count_active_debuffs())
	# Рог Нечистого: при 0 величия +20 атаки
	if current_majesty == 0 and has_item_effect("unclean_horn_zero_majesty_buff"):
		bonus += 20
	bonus += get_thor_berserk_bonus()
	var flat_damage: int = int(base_damage) + damage_modifier_flat + bonus
	return maxi(0, int(round(float(flat_damage) * (1.0 + damage_modifier_percent / 100.0))))

## Ð¡Ñ‡Ð¸Ñ‚Ð°ÐµÑ‚ ÐºÐ¾Ð»Ð¸Ñ‡ÐµÑÑ‚Ð²Ð¾ Ð°ÐºÑ‚Ð¸Ð²Ð½Ñ‹Ñ… Ð´ÐµÐ±Ð°Ñ„Ñ„Ð¾Ð² (Ð¾Ñ‚Ñ€Ð¸Ñ†Ð°Ñ‚ÐµÐ»ÑŒÐ½Ñ‹Ðµ ÑÑ„Ñ„ÐµÐºÑ‚Ñ‹ Ð¸ Ð¿ÐµÑ€Ð¸Ð¾Ð´Ð¸Ñ‡ÐµÑÐºÐ¸Ð¹ ÑƒÑ€Ð¾Ð½).
func _count_active_debuffs() -> int:
	var n = 0
	for e in active_effects:
		var st = _effect_get(e, "stat", "")
		var v = _effect_get(e, "value", 0)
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
		if _effect_get(e, "stat", "") == "forget":
			total += float(_effect_get(e, "value", 0))
	return total

func add_forget(levels: float, source: String) -> void:
	active_effects.append({"stat": "forget", "value": levels, "duration": -1, "effect_id": "forget", "source_ability": source})

func get_crit() -> float:
	# Ð—Ð°Ð±Ñ‹Ñ‚ÑŒÑ‘: -10% ÐºÑ€Ð¸Ñ‚Ð° Ð·Ð° ÐºÐ°Ð¶Ð´Ñ‹Ð¹ ÑƒÑ€Ð¾Ð²ÐµÐ½ÑŒ
	var base_val = maxf(0.0, base_crit_chance + crit_modifier - get_forget_levels() * 0.10)
	# ÐÑÑƒÑ€Ð° Â«Ð£Ð´Ð°Ñ€ Ñ…Ð°Ð¾ÑÐ°Â»: Ð²Ñ€ÐµÐ¼ÐµÐ½Ð½Ð¾Ðµ Ð¿ÐµÑ€ÐµÐ¾Ð¿Ñ€ÐµÐ´ÐµÐ»ÐµÐ½Ð¸Ðµ Ð±Ð°Ð·Ð¾Ð²Ð¾Ð¹ ÑƒÐ´Ð°Ñ‡Ð¸
	if has_meta("asura_chaos_crit_override"):
		var _ov_turns = int(get_meta("asura_chaos_crit_turns", 0))
		if _ov_turns > 0:
			return float(get_meta("asura_chaos_crit_override"))
	return base_val

func apply_stat_change(stat: String, amount: int):
	var value = amount
	if special_effect_type == "cyclops_sensitive_accuracy" and stat == "accuracy":
		value *= 2
	# Ð‘Ñ€Ð¾Ð½Ð¸Ñ€Ð¾Ð²Ð°Ð½Ð½Ñ‹Ð¹ Ñ‚Ð¸Ñ‚Ð°Ð½: Ð²ÑÐµ ÑÑ„Ñ„ÐµÐºÑ‚Ñ‹ Ð±Ñ€Ð¾Ð½Ð¸ ÑƒÐ´Ð²Ð°Ð¸Ð²Ð°ÑŽÑ‚ÑÑ
	if special_effect_type == "titan_armor_double" and stat == "armor":
		value *= 2
	# ÐÑ‚Ð°ÐºÑƒÑŽÑ‰Ð¸Ð¹ Ñ‚Ð¸Ñ‚Ð°Ð½: Ð²ÑÐµ ÑÑ„Ñ„ÐµÐºÑ‚Ñ‹ ÑƒÑ€Ð¾Ð½Ð° ÑƒÐ´Ð²Ð°Ð¸Ð²Ð°ÑŽÑ‚ÑÑ
	if special_effect_type == "titan_damage_double" and stat == "damage":
		value *= 2
	# Бальдр: если броня уменьшается — атака растёт на ту же величину.
	if special_effect_type == "baldr_armor_to_attack" and stat == "armor" and value < 0:
		damage_modifier_flat += -value
	match stat:
		"hp":
			current_hp = clampi(current_hp + value, 0, max_hp)
			refresh_passive_auras()
			if value < 0:
				damage_taken.emit(-value)
			elif value > 0:
				healed.emit(value)
		"max_hp":
			max_hp = maxi(1, max_hp + value)
			if current_hp > max_hp:
				current_hp = max_hp
			refresh_passive_auras()
		"accuracy": accuracy_modifier += value
		"damage": damage_modifier_flat += value
		"damage_percent": damage_modifier_percent += value
		"armor": armor_modifier += value
		"evasion": evasion_modifier += value
		"crit": crit_modifier += (float(value) / 100.0)
		"initiative": initiative += value

## ÐŸÑ€Ð¾Ð²ÐµÑ€ÑÐµÑ‚, Ð·Ð°Ð½Ð¸Ð¼Ð°ÐµÑ‚ Ð»Ð¸ ÑŽÐ½Ð¸Ñ‚ ÑƒÐºÐ°Ð·Ð°Ð½Ð½ÑƒÑŽ Ð¿Ð¾Ð·Ð¸Ñ†Ð¸ÑŽ.
## Ð”Ð»Ñ Ð¾Ð±Ñ‹Ñ‡Ð½Ñ‹Ñ… â€” Ñ‚Ð¾Ð»ÑŒÐºÐ¾ position_index. Ð”Ð»Ñ Ð±Ð¾Ð»ÑŒÑˆÐ¸Ñ… â€” Ñ‚Ð°ÐºÐ¶Ðµ position_index + 1.
func occupies_position(pos: int) -> bool:
	if pos == position_index:
		return true
	if is_large and pos == position_index + 1:
		return true
	return false

## ÐŸÑ€Ð¾Ð²ÐµÑ€ÑÐµÑ‚, Ð¼Ð¾Ð¶ÐµÑ‚ Ð»Ð¸ ability Ð²Ñ‹Ð±Ñ€Ð°Ñ‚ÑŒ Ð´Ð°Ð½Ð½Ð¾Ð³Ð¾ ÑŽÐ½Ð¸Ñ‚Ð° ÐºÐ°Ðº Ñ†ÐµÐ»ÑŒ (ÑƒÑ‡Ð¸Ñ‚Ñ‹Ð²Ð°ÐµÑ‚ targetable_positions).
## Ð”Ð»Ñ Ð±Ð¾Ð»ÑŒÑˆÐ¸Ñ… ÑŽÐ½Ð¸Ñ‚Ð¾Ð² â€” Ð´Ð¾ÑÑ‚Ð°Ñ‚Ð¾Ñ‡Ð½Ð¾ ÑÐ¾Ð²Ð¿Ð°Ð´ÐµÐ½Ð¸Ñ Ð¿Ð¾ Ð»ÑŽÐ±Ð¾Ð¹ Ð¸Ð· Ð·Ð°Ð½Ð¸Ð¼Ð°ÐµÐ¼Ñ‹Ñ… Ð¿Ð¾Ð·Ð¸Ñ†Ð¸Ð¹.
static func can_be_targeted_at(unit: Combatant, ability: AbilityResource) -> bool:
	if ability.targetable_positions.size() > unit.position_index:
		if ability.targetable_positions[unit.position_index]:
			return true
	if unit.is_large and unit.position_index + 1 < ability.targetable_positions.size():
		if ability.targetable_positions[unit.position_index + 1]:
			return true
	return false

func get_damage_modifier(target_pos: int) -> float:
	if special_effect_type == "zeus_position_bonus":
		if target_pos == 0: return 0.8
		if target_pos == 2: return 1.2
		if target_pos == 3: return 1.5
	return 1.0

## Ð’Ñ‹Ð·Ñ‹Ð²Ð°ÐµÑ‚ÑÑ ÐºÐ¾Ð³Ð´Ð° Ð¿Ð¾ ÑÑ‚Ð¾Ð¼Ñƒ ÑŽÐ½Ð¸Ñ‚Ñƒ ÐÐÐŸÐ ÐÐ’Ð›Ð•ÐÐ Ð°Ñ‚Ð°ÐºÐ° (Ð´Ð°Ð¶Ðµ ÐµÑÐ»Ð¸ Ð¿Ñ€Ð¾Ð¼Ð°Ñ…). Ð’Ð¾Ð·Ð²Ñ€Ð°Ñ‰Ð°ÐµÑ‚ ÑÑ‚Ñ€Ð¾ÐºÑƒ Ð»Ð¾Ð³Ð° Ð¸Ð»Ð¸ "".
func on_targeted_by_attack() -> String:
	return ""

## Ð’Ñ‹Ð·Ñ‹Ð²Ð°ÐµÑ‚ÑÑ ÐºÐ¾Ð³Ð´Ð° Ð¿Ð¾ ÑÑ‚Ð¾Ð¼Ñƒ ÑŽÐ½Ð¸Ñ‚Ñƒ ÐŸÐžÐŸÐÐ›Ð˜ (ÑƒÑ€Ð¾Ð½ > 0). Ð’Ð¾Ð·Ð²Ñ€Ð°Ñ‰Ð°ÐµÑ‚ ÑÑ‚Ñ€Ð¾ÐºÑƒ Ð»Ð¾Ð³Ð° Ð¸Ð»Ð¸ "".
func on_hit_by_attack() -> String:
	match special_effect_type:
		"draugr_raider":
			crit_modifier += 0.05
			active_effects.append({"stat": "crit", "value": 5, "duration": -1, "effect_id": "draugr_raider_luck", "source_ability": "Пассивка драугра"})
			return "[Ð”Ñ€Ð°ÑƒÐ³Ñ€-Ð½Ð°Ð»Ñ‘Ñ‚Ñ‡Ð¸Ðº] %s: +5%% Ðº ÑƒÐ´Ð°Ñ‡Ðµ (Ð¸Ñ‚Ð¾Ð³Ð¾ %d%%)" % [unit_name, int(crit_chance * 100)]
		"draugr_juggernaut":
			armor_modifier += 5
			active_effects.append({"stat": "armor", "value": 5, "duration": -1, "effect_id": "draugr_juggernaut_armor", "source_ability": "Пассивка драугра"})
			return "[Ð”Ñ€Ð°ÑƒÐ³Ñ€-Ð´Ð¶Ð°Ð³Ð³ÐµÑ€Ð½Ð°ÑƒÑ‚] %s: +5 Ð±Ñ€Ð¾Ð½Ð¸ (Ð¸Ñ‚Ð¾Ð³Ð¾ %d%%)" % [unit_name, armor]
		"draugr_berserker":
			damage_modifier_flat += 5
			active_effects.append({"stat": "damage", "value": 5, "duration": -1, "effect_id": "draugr_berserker_damage", "source_ability": "Пассивка драугра"})
			return "[Ð”Ñ€Ð°ÑƒÐ³Ñ€-Ð±ÐµÑ€ÑÐµÑ€Ðº] %s: +5 Ð°Ñ‚Ð°ÐºÐ¸ (Ð¸Ñ‚Ð¾Ð³Ð¾ %d)" % [unit_name, damage]
	return ""

## Ð’Ð¾Ð·Ð²Ñ€Ð°Ñ‰Ð°ÐµÑ‚ Ð¿Ð¾Ð·Ð¸Ñ†Ð¸Ð¾Ð½Ð½Ñ‹Ð¹ Ð¸Ð½Ð´ÐµÐºÑ ÑŽÐ½Ð¸Ñ‚Ð° Ð¿Ð¾Ð·Ð°Ð´Ð¸ (position_index + 1), Ð¸Ð»Ð¸ -1 ÐµÑÐ»Ð¸ Ð½Ðµ Ð¿Ñ€Ð¸Ð¼ÐµÐ½Ð¸Ð¼Ð¾.
func get_behind_position() -> int:
	return position_index + 1

## Ð’Ð¾Ð·Ð²Ñ€Ð°Ñ‰Ð°ÐµÑ‚ Ð¿Ð¾Ð·Ð¸Ñ†Ð¸Ð¾Ð½Ð½Ñ‹Ð¹ Ð¸Ð½Ð´ÐµÐºÑ ÑŽÐ½Ð¸Ñ‚Ð° Ð¿ÐµÑ€ÐµÐ´ (position_index - 1), Ð¸Ð»Ð¸ -1 ÐµÑÐ»Ð¸ Ð½Ðµ Ð¿Ñ€Ð¸Ð¼ÐµÐ½Ð¸Ð¼Ð¾.
func get_front_position() -> int:
	return position_index - 1

func take_damage(amount: int):
	var _was_alive := current_hp > 0
	current_hp = clampi(current_hp - amount, 0, max_hp)
	refresh_passive_auras()
	if amount > 0:
		damage_taken.emit(amount)
	if _was_alive and current_hp <= 0:
		# Все "щит вместо смерти" эффекты проверяются прямо здесь, ДО died.emit() —
		# died — это не просто уведомление, battle_scene.gd синхронно обрабатывает его
		# как настоящую смерть (уносит визуал со сцены, чистит очередь ходов и т.п.).
		# Если проверить эти щиты позже (например, в вызывающем коде после take_damage),
		# died уже успеет выстрелить и юнит будет выглядеть мёртвым, даже если HP тут же
		# восстановится — щит "спасёт" данные, но не спасёт то, что игрок увидит на экране.
		#
		# Перо феникса: один раз за бой погибель заменяется полным восстановлением HP.
		if has_item_effect("phoenix_feather") and not phoenix_feather_shield_used:
			phoenix_feather_shield_used = true
			current_hp = max_hp
			refresh_passive_auras()
			phoenix_feather_shield_triggered.emit()
			return
		# Кощей: заряды жизни — при смерти восстановить 50% HP вместо гибели, пока есть заряды.
		if special_effect_type == "koschei_life_charges" and life_charges > 0:
			life_charges -= 1
			current_hp = int(max_hp * 0.5)
			active_effects.clear()
			# is_stunned сбрасывается только при истечении записи "stun" — а clear() эту запись
			# стирает, и без явного сброса воскресший юнит пропускал бы все ходы до конца боя.
			is_stunned = false
			koschei_life_shield_triggered.emit()
			if not death_shield_voice_lines.is_empty():
				var _shield_voice_line: VoiceLineResource = death_shield_voice_lines[randi() % death_shield_voice_lines.size()]
				if _shield_voice_line != null and _shield_voice_line.audio != null:
					voice_line_used.emit(_shield_voice_line.text, _shield_voice_line.audio)
			return
		# Бессмертный: щит смерти — впервые при HP=0 восстановить полное HP (одноразово за бой).
		if special_effect_type == "immortal_death_shield":
			var _immortal_shield_used := false
			for _eff in active_effects:
				if _effect_get(_eff, "effect_id", "") == "immortal_shield_used":
					_immortal_shield_used = true
					break
			if not _immortal_shield_used:
				current_hp = max_hp
				active_effects.clear()
				is_stunned = false  # см. комментарий у зарядов Кощея выше
				active_effects.append({"stat": "trigger_marker", "value": 0, "duration": -1, "effect_id": "immortal_shield_used"})
				immortal_death_shield_triggered.emit()
				return
		# Общий пул щитов смерти команды (Яматано Орочи и его союзники).
		if shared_death_shield_provider.is_valid() and shared_death_shield_provider.call(self):
			return
		died.emit()
## Немезиды (is_nemesis) — единственные враги, которые копят и тратят величие, как герои;
## обычные враги величия не имеют (см. "Отличительная особенность немезисов — у них есть величие").
func modify_majesty(amount: int): current_majesty = clampi(current_majesty + amount, 0, 100) if (!is_enemy or is_nemesis or uses_majesty) else 0
## Кракен и его щупальца: сдвинуть их нельзя (см. battle_scene.gd::_apply_shift_effect).
func is_immovable() -> bool: return special_effect_type == "kraken_stats_per_ally" or special_effect_type == "kraken_tentacle"
## Яматано Орочи «Змеиный король»: немедленно срабатывает тик каждого периодического урона,
## длительность при этом уменьшается (как при обычном тике в конце хода). Возвращает сумму урона.
func trigger_periodic_damage_now() -> int:
	var total := 0
	var i := 0
	while i < active_effects.size() and current_hp > 0:
		var effect = active_effects[i]
		if _effect_get(effect, "stat", "") == "periodic_damage":
			var is_invuln := false
			for e in active_effects:
				if _effect_get(e, "stat", "") == "invulnerable":
					is_invuln = true
					break
			var dot_value := int(_effect_get(effect, "value", 0))
			if not is_invuln and dot_value > 0:
				take_damage(dot_value)
				total += dot_value
				# Щит смерти снял все эффекты (см. tick_effects()) — дальше тикать нечего.
				if not _has_effect_ref(effect):
					break
			var dot_duration := int(_effect_get(effect, "duration", 0))
			# Урон мог пересчитать ауры и сдвинуть массив (см. tick_effects()) — индекс берём заново.
			var idx := _effect_index(effect)
			if idx < 0:
				continue
			i = idx
			if dot_duration != -1:
				effect["duration"] = dot_duration - 1
				if int(effect["duration"]) <= 0:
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
		"ÐŸÐµÑ€ÑÐ¾Ð½Ð°Ð¶: %s\n" % unit_name +
		"Ð—Ð´Ð¾Ñ€Ð¾Ð²ÑŒÐµ: %d/%d\n" % [current_hp, max_hp] +
		"Ð£Ñ€Ð¾Ð½: %d\n" % damage +
		"Ð‘Ñ€Ð¾Ð½Ñ: %d\n" % armor +
		"Ð¢Ð¾Ñ‡Ð½Ð¾ÑÑ‚ÑŒ: %d\n" % accuracy +
		"Ð£ÐºÐ»Ð¾Ð½ÐµÐ½Ð¸Ðµ: %d\n" % evasion +
		"ÐšÑ€Ð¸Ñ‚: %d%%" % [crit_chance * 100]
	)
## Запоминает эффекты, активные на начало хода юнита. Вызывается боевой сценой
## перед тем, как юнит получит возможность действовать (накладывать эффекты на себя).
func snapshot_turn_start_effects() -> void:
	_turn_start_effects = active_effects.duplicate(false)

## Есть ли ещё именно этот эффект (по ссылке) среди активных — щиты смерти очищают
## active_effects прямо посреди тика периодического урона.
func _has_effect_ref(effect) -> bool:
	return _effect_index(effect) >= 0

## Индекс именно этого эффекта (по ссылке) в active_effects, или -1.
func _effect_index(effect) -> int:
	for i in range(active_effects.size()):
		if is_same(active_effects[i], effect):
			return i
	return -1

## Был ли эффект активен на начало хода юнита (сравнение по ссылке через is_same).
func _was_active_at_turn_start(effect) -> bool:
	for e in _turn_start_effects:
		if is_same(e, effect):
			return true
	return false

# Ð’Ð½ÑƒÑ‚Ñ€Ð¸ combatant.gd
func tick_effects():
	# Сопротивление оглушению убывает только в ходы, когда юнит НЕ оглушён.
	if stun_resist_turns > 0 and not is_stunned:
		stun_resist_turns -= 1
		if stun_resist_turns == 0:
			stun_resist_chance = 0
	var i = 0
	while i < active_effects.size():
		var effect = active_effects[i]
		var stat_name = _effect_get(effect, "stat")
		var effect_value = _effect_get(effect, "value", 0)
		var effect_duration = _effect_get(effect, "duration", 0)
		var effect_id = _effect_get(effect, "effect_id", "")
		if effect_id == "neverending_storm_mark" or stat_name == "neverending_storm_mark":
			effect["duration"] = -1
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
			effect["duration"] = effect_duration - 1
		
		elif stat_name == "periodic_damage":
				var is_invuln = false
				for e in active_effects:
					if _effect_get(e, "stat", "") == "invulnerable":
						is_invuln = true
						break
				if not is_invuln:
					take_damage(effect_value)
					# Щит смерти (Кощей, Бессмертный) мог сработать от этого тика и снять все
					# эффекты разом — тикать больше нечего, иначе remove_at() ниже вылетит за массив.
					if not _has_effect_ref(effect):
						return
				effect["duration"] = effect_duration - 1
		
		elif effect_duration != -1:
			effect["duration"] = effect_duration - 1
			if effect["duration"] == 0:
				if stat_name != "stun":
					apply_stat_change(stat_name, -effect_value)
				if stat_name == "stun":
					is_stunned = false

		# Лечение/урон в тике пересчитывают ауры (напр. «Берсерк» Тора снимает и заново вешает
		# свои эффекты) — массив мог сдвинуться, поэтому эффект ищем заново по ссылке, а не по i.
		var idx := _effect_index(effect)
		if idx < 0:
			continue  # эффект уже снят побочным действием; на месте i теперь следующий
		if _effect_get(effect, "duration", 0) == 0:
			active_effects.remove_at(idx)
			i = idx
		else:
			i = idx + 1


## Бонус пассивки Тора «Берсерк»: +5 к атаке и броне за каждые полные 10% потерянного HP.
## Считается ЖИВЬЁМ из текущего HP при каждом обращении к get_damage()/get_armor(), а не
## хранится в модификаторах — поэтому всегда соответствует текущему здоровью, как бы оно ни
## изменилось (урон, лечение, перо феникса, эффекты локаций, загрузка HP из кампании и т.д.).
func get_thor_berserk_bonus() -> int:
	if special_effect_type != "thor_berserk" or current_hp <= 0:
		return 0
	var missing_hp := maxi(0, max_hp - current_hp)
	return int(floor((float(missing_hp) / float(maxi(1, max_hp))) * 10.0) * 5.0)

## Синхронизирует ТОЛЬКО отображаемые записи пассивки в active_effects (иконки/подсказки) с
## текущим бонусом. На сами статы это не влияет — они считаются в get_damage()/get_armor().
func refresh_passive_auras() -> void:
	_sync_thor_berserk_display()

func _sync_thor_berserk_display() -> void:
	for i in range(active_effects.size() - 1, -1, -1):
		var effect_id = _effect_get(active_effects[i], "effect_id", "")
		if effect_id == "thor_berserk_aura_damage" or effect_id == "thor_berserk_aura_armor":
			active_effects.remove_at(i)
	var bonus := get_thor_berserk_bonus()
	if bonus <= 0:
		return
	active_effects.append({"stat": "damage", "value": bonus, "duration": -1, "effect_id": "thor_berserk_aura_damage", "source_ability": "Пассивка Тора", "dispellable": false, "display_only": true})
	active_effects.append({"stat": "armor", "value": bonus, "duration": -1, "effect_id": "thor_berserk_aura_armor", "source_ability": "Пассивка Тора", "dispellable": false, "display_only": true})

static func _effect_get(effect, key: String, default = null):
	if effect is Dictionary:
		return effect.get(key, default)
	return default
func enter_stance(stance: AbilityResource):
	active_stance = stance
	# Ð—Ð´ÐµÑÑŒ Ð¼Ð¾Ð¶Ð½Ð¾ Ð¸ÑÐ¿ÑƒÑÐºÐ°Ñ‚ÑŒ ÑÐ¸Ð³Ð½Ð°Ð», Ñ‡Ñ‚Ð¾Ð±Ñ‹ UI Ð¾Ð±Ð½Ð¾Ð²Ð¸Ð»ÑÑ (Ð¸ÐºÐ¾Ð½ÐºÐ° ÑÑ‚Ð¾Ð¹ÐºÐ¸)

func break_stance():
	var broken_effect_type := active_stance.stance_effect_type if active_stance != null else ""
	# «Неубиваемый» Кощея: броня и метка провокации действуют только пока активна стойка.
	if broken_effect_type == "koschei_immortal":
		_strip_effects_by_source("Неубиваемый")
	# «Грациозная осанка» единорога: броня и уклонение действуют только пока активна стойка.
	elif broken_effect_type == "unicorn_grace":
		_strip_effects_by_source("Грациозная осанка")
	active_stance = null
	if broken_effect_type != "":
		stance_broken.emit(broken_effect_type)

## Снимает все активные эффекты с указанным source_ability (с реверсом стат-модификаторов).
func _strip_effects_by_source(source: String) -> void:
	for i in range(active_effects.size() - 1, -1, -1):
		var e = active_effects[i]
		if _effect_get(e, "source_ability", "") != source:
			continue
		var st = _effect_get(e, "stat", "")
		var v = _effect_get(e, "value", 0)
		if st != "provocation_mark" and st != "trigger_marker" and st != "periodic_damage":
			apply_stat_change(st, -v)
		active_effects.remove_at(i)
## Оглушение с нарастающим сопротивлением. Каждое ПРОШЕДШЕЕ оглушение даёт юниту на
## STUN_RESIST_TURNS его собственных ходов шанс избежать следующего: 40%, затем 80%,
## затем 100% (каждое следующее прошедшее оглушение поднимает шаг и обновляет таймер;
## ходы, пропущенные из-за самого оглушения, не считаются). Возвращает false, если
## юнит сопротивился — тогда эффект не накладывается. ignore_resist — для «оглушений»,
## которые на деле защита союзника (Сет «В саркофаг»): без броска и без нарастания.
func apply_stun(duration: int, source_ability: String = "", effect_id: String = "", ignore_resist: bool = false) -> bool:
	if not ignore_resist and resists_stun():
		return false
	is_stunned = true
	var stun_effect := {"stat": "stun", "value": 1, "duration": duration}
	if effect_id != "":
		stun_effect["effect_id"] = effect_id
	if source_ability != "":
		stun_effect["source_ability"] = source_ability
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
	return "%s сопротивляется оглушению (шанс %d%%)." % [unit_name, stun_resist_chance]

func check_stance_interruption(reason: String, new_pos: int = -1):
	if active_stance == null: return
	
	# ÐŸÑ€ÐµÑ€Ñ‹Ð²Ð°Ð½Ð¸Ðµ Ð¿Ð¾ ÑÑ‚Ð°Ð½Ñƒ
	if reason == "stun":
		break_stance()
		return
		
	# ÐŸÑ€ÐµÑ€Ñ‹Ð²Ð°Ð½Ð¸Ðµ Ð¿Ð¾ Ð´Ð²Ð¸Ð¶ÐµÐ½Ð¸ÑŽ
	if reason == "move" and new_pos != -1:
		# ÐŸÑ€Ð¾Ð²ÐµÑ€ÑÐµÐ¼, ÐµÑÑ‚ÑŒ Ð»Ð¸ Ð½Ð¾Ð²Ð°Ñ Ð¿Ð¾Ð·Ð¸Ñ†Ð¸Ñ Ð² ÑÐ¿Ð¸ÑÐºÐµ Ñ€Ð°Ð·Ñ€ÐµÑˆÐµÐ½Ð½Ñ‹Ñ… Ð´Ð»Ñ ÑÑ‚Ð¾Ð¹ ÑÑ‚Ð¾Ð¹ÐºÐ¸
		if new_pos < 0 or new_pos > 3 or not active_stance.usable_from_positions[new_pos]:
			break_stance()
			print(unit_name, " ÑÑ‚Ð¾Ð¹ÐºÐ° Ð¿Ñ€ÐµÑ€Ð²Ð°Ð½Ð° Ð¸Ð·-Ð·Ð° Ð¿ÐµÑ€ÐµÐ¼ÐµÑ‰ÐµÐ½Ð¸Ñ Ð² Ð¿Ð¾Ð·Ð¸Ñ†Ð¸ÑŽ ", new_pos)
			
var ai_class = null # Ð¡ÑŽÐ´Ð° Ð±ÑƒÐ´ÐµÑ‚ Ð·Ð°Ð¿Ð¸ÑÑ‹Ð²Ð°Ñ‚ÑŒÑÑ ÐºÐ»Ð°ÑÑ Ð»Ð¾Ð³Ð¸ÐºÐ¸
