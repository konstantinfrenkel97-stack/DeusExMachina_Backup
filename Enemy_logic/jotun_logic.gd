extends EnemyAI
class_name JotunLogic

## Йотун: приоритетная логика:
## 1) Если может применить «Мощь Йотуна» (позиции 0-1) — 60% шанс → применяет
## 2) Если нет метки провокации → «Недвижим, словно айсберг»
## 3) Иначе → «Дыхание Зимы»

const ICEBERG := &"jotun.immovable_iceberg"  # «недвижим, словно айсберг»
const JOTUN_MIGHT := &"jotun.jotun_might"  # «мощь йотуна»
const WINTER_BREATH := &"jotun.winter_breath"  # «дыхание зимы»

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	# 1) Мощь Йотуна — если стоит на позициях 0-1 и прошёл бросок 60%
	var might = find_ability(monster, JOTUN_MIGHT)
	if might and usable_from(might, monster.position_index, false):
		if randf() < 0.60:
			var target = random_target(heroes, might)
			if target:
				return AIDecision.new(might, target)
	
	# 2) Нет метки провокации → «Недвижим, словно айсберг»
	if not _has_provocation_mark(monster):
		var iceberg = find_ability(monster, ICEBERG)
		if iceberg and usable_from(iceberg, monster.position_index, false):
			return AIDecision.new(iceberg, monster)
	
	# 3) «Дыхание Зимы»
	var breath = find_ability(monster, WINTER_BREATH)
	if breath and usable_from(breath, monster.position_index, false):
		var target = random_target(heroes, breath)
		if target:
			return AIDecision.new(breath, target)
	
	# Запасной вариант: любая доступная способность
	return _fallback(monster, heroes)

## Проверяет, есть ли на юните активная метка провокации.
static func _has_provocation_mark(unit: Combatant) -> bool:
	for effect in unit.active_effects:
		if effect.stat == Stats.PROVOCATION_MARK:
			return true
	return false



## Запасной вариант: любая доступная способность.
static func _fallback(monster: Combatant, heroes: Array) -> AIDecision:
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if not usable_from(ab, monster.position_index, false):
			continue
		if ab.target_type == TargetTypes.SELF:
			return AIDecision.new(ab, monster)
		var target = random_target(heroes, ab)
		if target:
			return AIDecision.new(ab, target)
	return AIDecision.none()
