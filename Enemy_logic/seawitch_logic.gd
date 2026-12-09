extends EnemyAI
class_name SeaWitchLogic

## Морская ведьма:
## - Бурные потоки (is_raging=true) → «Водоворот».
## - Иначе если ни на ком из врагов не висит «Глубоководное проклятие» → применить его.
## - Иначе «Мрачная сделка» по врагу с макс. Величием.

const WHIRLPOOL_PATH = "res://Enemies/Sea/Depths/Sea_Witch/whirlpool.tres"  # «Водоворот»
const ABYSSAL_CURSE_PATH = "res://Enemies/Sea/Depths/Sea_Witch/abyssal_curse.tres"  # «Глубоководное проклятие»
const DARK_DEAL_PATH = "res://Enemies/Sea/Depths/Sea_Witch/dark_deal.tres"  # «Мрачная сделка»

static func get_decision_depths(monster: Combatant, heroes: Array, is_raging: bool) -> Dictionary:
	var whirlpool_ab := find_ability(monster, WHIRLPOOL_PATH)
	var curse_ab := find_ability(monster, ABYSSAL_CURSE_PATH)
	var deal_ab := find_ability(monster, DARK_DEAL_PATH)

	# 1. Бурные потоки → Водоворот (All_Enemies; цель-маркер — первый враг).
	if is_raging and whirlpool_ab != null and is_usable_from_position(whirlpool_ab, monster.position_index):
		for h in heroes:
			if h and h.current_hp > 0:
				return {"ability": whirlpool_ab, "target": h}

	# 2. Если ни у кого из врагов нет проклятия → Глубоководное проклятие.
	if curse_ab != null and is_usable_from_position(curse_ab, monster.position_index):
		if not _any_hero_has_curse(heroes):
			for h in heroes:
				if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, curse_ab):
					return {"ability": curse_ab, "target": h}

	# 3. Мрачная сделка по врагу с макс. Величием.
	if deal_ab != null and is_usable_from_position(deal_ab, monster.position_index):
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
		if is_usable_from_position(ab, monster.position_index):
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
			if Combatant._effect_get(e, "stat", "") == "periodic_damage" \
					and Combatant._effect_get(e, "source_ability", "") == "Глубоководное проклятие":
				return true
	return false


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision_depths(monster, ctx.heroes, ctx.is_raging)
