extends EnemyAI
class_name DraugrJuggernautLogic

const UNSTOPPABLE_ADVANCE = "res://Enemies/Dungeon/Helheim/Draugr_Juggernaut/unstoppable_advance.tres"  # «неостановимое наступление»
const SHREDDING_CUT = "res://Enemies/Dungeon/Helheim/Draugr_Juggernaut/shredding_cut.tres"  # «рассекающий удар»
const FINAL_BLOW = "res://Enemies/Dungeon/Helheim/Draugr_Juggernaut/Final_blow.tres"  # «добивающий удар»
const ARMOR_DEBUFF_THRESHOLD = -30

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var pos = monster.position_index

	# На задних позициях (2-3): выдвигаемся вперёд
	if pos >= 2:
		var advance = find_ability(monster, UNSTOPPABLE_ADVANCE)
		if advance:
			return {"ability": advance, "target": monster}

	# На передних позициях (0-1): атакуем
	# Приоритет: если у бога дебафф брони >= 30 — добивающий удар
	var debuffed_target = _find_high_armor_debuff_target(heroes)
	if debuffed_target:
		var final_blow = find_ability(monster, FINAL_BLOW)
		if final_blow and Combatant.can_be_targeted_at(debuffed_target, final_blow):
			return {"ability": final_blow, "target": debuffed_target}

	# По умолчанию: рассекающий удар
	var cut = find_ability(monster, SHREDDING_CUT)
	if cut:
		var cut_target = random_target(heroes, cut)
		if cut_target:
			return {"ability": cut, "target": cut_target}

	# Запасной вариант: любая доступная способность
	return _fallback_ability(monster, heroes)


static func _find_high_armor_debuff_target(heroes: Array) -> Combatant:
	# Каждое применение «Рассекающего удара» добавляет отдельную запись в active_effects
	# (записи не мёржатся), поэтому дебафф брони нужно суммировать, а не смотреть одну запись.
	for h in heroes:
		if h and h.current_hp > 0:
			var total_armor_debuff: float = 0.0
			for effect in h.active_effects:
				var stat = effect_key(effect, "stat")
				var value = effect_key(effect, "value")
				if stat == "armor" and (value is int or value is float) and value < 0:
					total_armor_debuff += value
			if total_armor_debuff <= ARMOR_DEBUFF_THRESHOLD:
				return h
	return null


static func _fallback_ability(monster: Combatant, heroes: Array) -> Dictionary:
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		var target = random_target(heroes, ab)
		if target:
			return {"ability": ab, "target": target}
	return {}


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
