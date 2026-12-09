extends RefCounted
class_name EnemyAI

## Общая основа ИИ врагов (код-ревью п.5).
##
## Каждый скрипт Enemy_logic/*_logic.gd наследует EnemyAI и объявляет
##     static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary
## — {"ability": AbilityResource, "target": Combatant} или {} (пропустить ход).
## BattleAI вызывает decide() у CharacterResource.ai_script; список скриптов нигде вести не нужно.

## Данные боя, которые нужны ИИ. Собирает BattleAI.make_ai_context().
class Context:
	## Команда противника ИИ (боги игрока), 4 позиции, null — пусто.
	var heroes: Array = []
	## Своя команда (враги), 4 позиции.
	var allies: Array = []
	var current_round: int = 0
	## Хельхейм: раунд тумана.
	var is_fog_round: bool = false
	## Глубина: «Бурные потоки» (нечётный раунд).
	var is_raging: bool = false


# ══════════════════════════════════════════════
#  Общие помощники. Раньше были скопированы в десятки скриптов ИИ; тела перенесены
#  без изменений — порядок проверок и бросков случайных чисел тот же.
# ══════════════════════════════════════════════

## Способность доступна с позиции pos. Позиция не отмечена в usable_from_positions — доступна.
static func is_usable_from_position(ab: AbilityResource, pos: int) -> bool:
	if ab.usable_from_positions.size() > pos:
		return ab.usable_from_positions[pos]
	return true

## Способность доступна с позиции монстра. Строже is_usable_from_position: позиция не
## отмечена в usable_from_positions — НЕдоступна.
static func is_usable(monster: Combatant, ab: AbilityResource) -> bool:
	if ab.usable_from_positions.size() > monster.position_index:
		return ab.usable_from_positions[monster.position_index]
	return false

## Способности, доступные с позиции монстра (строгая проверка, как is_usable).
static func usable_abilities(monster: Combatant) -> Array:
	var abilities: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index:
			if ab.usable_from_positions[monster.position_index]:
				abilities.append(ab)
	return abilities

## Случайный живой бог, по которому можно применить способность; null — таких нет.
static func random_target(heroes: Array, ability: AbilityResource) -> Combatant:
	var valid: Array = []
	for h in heroes:
		if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ability):
			valid.append(h)
	return valid.pick_random() if not valid.is_empty() else null

## Первый (по позиции) живой бог, по которому можно применить способность.
static func first_valid_hero(heroes: Array, ability: AbilityResource) -> Combatant:
	for h in heroes:
		if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ability):
			return h
	return null

## Первый живой бог.
static func first_alive(heroes: Array) -> Combatant:
	for h in heroes:
		if h and h.current_hp > 0:
			return h
	return null

## Способность монстра по ability_marker.
static func find_by_marker(monster: Combatant, marker: String) -> AbilityResource:
	for ab in monster.active_abilities:
		if ab != null and ab.ability_marker == marker:
			return ab
	return null

## Есть ли на юните эффект с таким effect_id.
static func has_effect(unit: Combatant, effect_id: String) -> bool:
	for e in unit.active_effects:
		if Combatant._effect_get(e, "effect_id", "") == effect_id:
			return true
	return false

## Число баффов на юните (положительное значение, кроме стана, периодического урона и регенерации).
static func count_buffs(unit: Combatant) -> int:
	var cnt = 0
	for eff in unit.active_effects:
		var stat_name = Combatant._effect_get(eff, "stat", "")
		var effect_value = Combatant._effect_get(eff, "value", 0)
		var is_buff = effect_value > 0 and stat_name != "stun" and stat_name != "periodic_damage" \
				and stat_name != "regeneration"
		if is_buff:
			cnt += 1
	return cnt

## Поле эффекта (словарь или объект с get()).
static func effect_key(effect, key: String):
	if effect is Dictionary:
		return effect.get(key)
	return effect.get(key) if effect.has_method("get") else null

## Случайная доступная способность (is_usable_from_position), кроме exclude_ab, на первого
## подходящего живого бога (способности на себя — на себя).
static func random_decision(monster: Combatant, heroes: Array, exclude_ab: AbilityResource = null) -> Dictionary:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null or ab == exclude_ab:
			continue
		if is_usable_from_position(ab, monster.position_index):
			usable.append(ab)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}

## То же, но доступность строгая (is_usable).
static func random_decision_strict(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if is_usable(monster, ab):
			usable.append(ab)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}

## Случайная из доступных способностей (строго), цель — случайный подходящий бог;
## способности без цели пропускаются.
static func random_ability_random_target(monster: Combatant, heroes: Array) -> Dictionary:
	var usable = usable_abilities(monster)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ability in usable:
		var target = random_target(heroes, ability)
		if target:
			return {"ability": ability, "target": target}
	return {}

## Одна случайная доступная способность (randi), цель — случайный подходящий бог.
## Если у выбранной способности нет цели — ход пропускается (другие не пробуются).
static func random_pick_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index:
			if ab.usable_from_positions[monster.position_index]:
				usable.append(ab)
	if usable.is_empty():
		return {}
	var ability: AbilityResource = usable[randi() % usable.size()]
	if ability.target_type == "Self":
		return {"ability": ability, "target": monster}
	var target = random_target(heroes, ability)
	if target:
		return {"ability": ability, "target": target}
	return {}

## Способность монстра по пути её файла (.tres). Раньше скрипты искали способности по
## отображаемому имени — переименование или перевод способности ломали ИИ; путь не меняется.
static func find_ability(monster: Combatant, path: String) -> AbilityResource:
	for ab in monster.active_abilities:
		if ab != null and ab.resource_path == path:
			return ab
	return null

## Доступные способности (строго, как is_usable), кроме перечисленных путей.
static func usable_abilities_except(monster: Combatant, excluded_paths: Array) -> Array:
	var abilities: Array = []
	for ab in monster.active_abilities:
		if ab and is_usable(monster, ab) and not ab.resource_path in excluded_paths:
			abilities.append(ab)
	return abilities
