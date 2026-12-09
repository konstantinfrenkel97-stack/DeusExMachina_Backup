extends EnemyAI
class_name FilibusterLogic

## Флибустьер: если нет баффа на удачу → «Морской кураж».
## Если есть бафф на удачу → «Я знаю, что делаю».
## Иначе → другой доступный навык.

const SEA_FERVOR_PATH = "res://Enemies/Sea/Ships/Filibuster/sea_fervor.tres"  # «Морской кураж»
const I_KNOW_PATH = "res://Enemies/Sea/Ships/Filibuster/i_know_what_im_doing.tres"  # «Я знаю, что делаю»

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var has_luck_buff = _has_crit_buff(monster)
	
	# 1. Нет баффа на удачу → Морской кураж
	if not has_luck_buff:
		var fervor = find_ability(monster, SEA_FERVOR_PATH)
		if fervor and is_usable(monster, fervor):
			var target = random_target(heroes, fervor)
			if target:
				return {"ability": fervor, "target": target}
	
	# 2. Есть бафф на удачу → Я знаю, что делаю
	if has_luck_buff:
		var iknow = find_ability(monster, I_KNOW_PATH)
		if iknow and is_usable(monster, iknow):
			# Стойка — цель на себя (не используется для атаки)
			return {"ability": iknow, "target": monster}
	
	# 3. Другой доступный навык
	var usable = usable_abilities_except(monster, [SEA_FERVOR_PATH, I_KNOW_PATH])
	if not usable.is_empty():
		for ab in usable:
			var t = random_target(heroes, ab)
			if t:
				return {"ability": ab, "target": t}
	
	# 4. Резерв — любой доступный
	var all_usable = usable_abilities(monster)
	for ab in all_usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		var t = random_target(heroes, ab)
		if t:
			return {"ability": ab, "target": t}
	
	return {}

static func _has_crit_buff(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		var stat = Combatant._effect_get(eff, "stat", "")
		var val = Combatant._effect_get(eff, "value", 0)
		if stat == "crit" and val > 0:
			return true
	return false


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
