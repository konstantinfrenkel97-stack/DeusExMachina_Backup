extends EnemyAI
class_name SeaWitchLogic

## Морская ведьма:
## - Бурные потоки (is_raging=true) → «Водоворот».
## - Иначе если ни на ком из врагов не висит «Глубоководное проклятие» → применить его.
## - Иначе «Мрачная сделка» по врагу с макс. Величием.

const WHIRLPOOL_ID := &"sea_witch.whirlpool"  # «Водоворот»
const ABYSSAL_CURSE_ID := &"sea_witch.abyssal_curse"  # «Глубоководное проклятие»
const DARK_DEAL_ID := &"sea_witch.dark_deal"  # «Мрачная сделка»

static func get_decision_depths(monster: Combatant, heroes: Array, is_raging: bool) -> Dictionary:
	var whirlpool_ab := find_ability(monster, WHIRLPOOL_ID)
	var curse_ab := find_ability(monster, ABYSSAL_CURSE_ID)
	var deal_ab := find_ability(monster, DARK_DEAL_ID)

	# 1. Бурные потоки → Водоворот (All_Enemies; цель-маркер — первый враг).
	if is_raging and whirlpool_ab != null and usable_from(whirlpool_ab, monster.position_index, true):
		for h in heroes:
			if h and h.current_hp > 0:
				return {"ability": whirlpool_ab, "target": h}

	# 2. Если ни у кого из врагов нет проклятия → Глубоководное проклятие.
	if curse_ab != null and usable_from(curse_ab, monster.position_index, true):
		if not _any_hero_has_curse(heroes):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, curse_ab):
					return {"ability": curse_ab, "target": h}

	# 3. Мрачная сделка по врагу с макс. Величием.
	if deal_ab != null and usable_from(deal_ab, monster.position_index, true):
		var best: Combatant = null
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, deal_ab):
				if best == null or h.current_majesty > best.current_majesty:
					best = h
		if best != null:
			return {"ability": deal_ab, "target": best}

	# Fallback: любая доступная способность.
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}


static func _any_hero_has_curse(heroes: Array) -> bool:
	for h in heroes:
		if h == null or h.current_hp <= 0:
			continue
		for e in h.active_effects:
			if e.stat == "periodic_damage" \
					and e.source_id == &"sea_witch.abyssal_curse":
				return true
	return false


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision_depths(monster, ctx.heroes, ctx.is_raging))
