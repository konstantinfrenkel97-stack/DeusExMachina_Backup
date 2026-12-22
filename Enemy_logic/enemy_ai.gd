extends Resource
class_name EnemyAI

## ИИ врага — ресурс в .tres врага (CharacterResource.ai). Наследник переопределяет
##     func decide(me: Combatant, ctx: EnemyAI.Context) -> AIDecision
## и описывает только свою особую логику. Без ИИ (или у базового класса) — случайный выбор
## fallback_decision(). Решения без состояния: один ресурс делят все враги этого типа.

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


## Решение на ход. Базовое поведение — случайная доступная способность и цель.
func decide(me: Combatant, ctx: Context) -> AIDecision:
	return fallback_decision(me, ctx)


## Случайный выбор для врага без своего ИИ: случайная доступная с позиции способность,
## случайная подходящая цель (боги; для способностей на союзников — своя команда).
static func fallback_decision(monster: Combatant, ctx: Context) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab != null and usable_from(ab, monster.position_index, false):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		var valid: Array = []
		for h in ctx.heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				valid.append(h)
		if ab.target_type == TargetTypes.ALLY or ab.target_type == TargetTypes.ALL_ALLIES:
			valid.clear()
			for a in ctx.allies:
				if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, ab):
					valid.append(a)
		if valid.size() > 0:
			return AIDecision.new(ab, valid.pick_random())
	return AIDecision.none()


# ══════════════════════════════════════════════
#  Общие помощники скриптов ИИ (одна копия на все *_logic.gd). Порядок проверок и
#  бросков случайных чисел в них — часть поведения ИИ (эталон ai_golden).
# ══════════════════════════════════════════════

## Случайный выбор бойцов Арены (ArenaRandomLogic) и общий для Кобольда, гномов, Голема,
## Каменных великанов (RandomAI.ARENA*).
## allies — команда самого юнита, нужна для способностей с целью Ally/All_Allies.
## exclude — способности, которые нужно пропустить (например, уже рассмотренные по условию).
static func arena_decision(monster: Combatant, heroes: Array, allies: Array = [], exclude: Array = []) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null or ab in exclude:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		if ab.target_type == TargetTypes.ALLY or ab.target_type == TargetTypes.ALL_ALLIES:
			for a in allies:
				if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, ab):
					return AIDecision.new(ab, a)
			continue
		# Цель — случайный подходящий бог (раньше всегда первый по позиции; 9 декабря владелец:
		# эти враги должны бить случайного).
		var target := random_target(heroes, ab)
		if target != null:
			return AIDecision.new(ab, target)
	return AIDecision.none()

## Способность доступна с позиции pos. Позиция, не отмеченная в usable_from_positions
## (список короче), — unmarked_usable: исторически часть ИИ считала такую позицию доступной,
## часть — нет; поэтому выбор явный при каждом вызове.
static func usable_from(ab: AbilityResource, pos: int, unmarked_usable: bool) -> bool:
	if ab.usable_from_positions.size() > pos:
		return ab.usable_from_positions[pos]
	return unmarked_usable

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
		if e.effect_id == effect_id:
			return true
	return false

## Число баффов на юните (положительное значение, кроме стана, периодического урона и регенерации).
static func count_buffs(unit: Combatant) -> int:
	var cnt := 0
	for eff in unit.active_effects:
		var stat_name = eff.stat
		var effect_value = eff.value
		var is_buff = effect_value > 0 and stat_name != "stun" and stat_name != "periodic_damage" \
				and stat_name != "regeneration"
		if is_buff:
			cnt += 1
	return cnt


## Случайная доступная способность (позиция без отметки — доступна), кроме exclude_ab, на первого
## подходящего живого бога (способности на себя — на себя).
static func random_decision(monster: Combatant, heroes: Array, exclude_ab: AbilityResource = null) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null or ab == exclude_ab:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()

## То же, но доступность строгая (is_usable).
static func random_decision_strict(monster: Combatant, heroes: Array) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, false):
			usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ab in usable:
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return AIDecision.new(ab, h)
	return AIDecision.none()

## Случайная из доступных способностей (строго), цель — случайный подходящий бог;
## способности без цели пропускаются.
static func random_ability_random_target(monster: Combatant, heroes: Array) -> AIDecision:
	var usable = usable_abilities(monster)
	if usable.is_empty():
		return AIDecision.none()
	usable.shuffle()
	for ability in usable:
		var target = random_target(heroes, ability)
		if target:
			return AIDecision.new(ability, target)
	return AIDecision.none()

## Одна случайная доступная способность (randi), цель — случайный подходящий бог.
## Если у выбранной способности нет цели — ход пропускается (другие не пробуются).
static func random_pick_decision(monster: Combatant, heroes: Array) -> AIDecision:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index:
			if ab.usable_from_positions[monster.position_index]:
				usable.append(ab)
	if usable.is_empty():
		return AIDecision.none()
	var ability: AbilityResource = usable[randi() % usable.size()]
	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)
	var target = random_target(heroes, ability)
	if target:
		return AIDecision.new(ability, target)
	return AIDecision.none()

## Способность монстра по её неизменяемому id (AbilityResource.id, см. GameRegistry):
## не зависит ни от имени и языка, ни от места файла.
static func find_ability(monster: Combatant, ability_id: StringName) -> AbilityResource:
	for ab in monster.active_abilities:
		if ab != null and ab.id == ability_id:
			return ab
	return null

## Доступные способности (строго, как is_usable), кроме перечисленных id.
static func usable_abilities_except(monster: Combatant, excluded_ids: Array) -> Array:
	var abilities: Array = []
	for ab in monster.active_abilities:
		if ab and usable_from(ab, monster.position_index, false) and not ab.id in excluded_ids:
			abilities.append(ab)
	return abilities
