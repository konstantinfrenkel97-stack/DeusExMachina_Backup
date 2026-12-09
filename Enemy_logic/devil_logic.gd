extends EnemyAI
class_name DevilLogic

## ИИ Дьявола: если есть противник, у которого меньше 20 величия, — «Наказание для недостойных»
## (сначала по тем, у кого не больше 10 величия — по ним бонус +80% урона, — затем по самому раненому).
## Иначе 70% — «Адская гильотина», 30% — «Оставь надежду».

## Наказание применяется к цели с величием меньше этого порога.
const PUNISHMENT_TARGET_MAJESTY := 20
## У цели с величием не больше этого порога «Наказание» наносит +80% урона (см. battle_abilities.gd).
const PUNISHMENT_BONUS_MAJESTY := 10

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var usable: Array = []
	var pun_ab = null
	var guil_ab = null
	var hope_ab = null
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index and ab.usable_from_positions[monster.position_index]:
			usable.append(ab)
			match ab.ability_marker:
				"devil_punishment": pun_ab = ab
				"devil_guillotine": guil_ab = ab
				"": if ab.is_stance: hope_ab = ab
	if usable.is_empty():
		return {}
	# Есть ли противник, у которого меньше 20 величия?
	var pun_target = null
	for h in heroes:
		if h == null or h.current_hp <= 0 or pun_ab == null:
			continue
		if h.current_majesty >= PUNISHMENT_TARGET_MAJESTY or not Combatant.can_be_targeted_at(h, pun_ab):
			continue
		if pun_target == null or _better_punishment_target(h, pun_target):
			pun_target = h
	if pun_ab != null and pun_target != null:
		return {"ability": pun_ab, "target": pun_target}
	# Иначе 70% гильотина / 30% «Оставь надежду»
	var roll = randf()
	if roll < 0.70 and guil_ab != null:
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, guil_ab):
				return {"ability": guil_ab, "target": h}
	if hope_ab != null:
		return {"ability": hope_ab, "target": monster}
	# Fallback
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		for h in heroes:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				return {"ability": ab, "target": h}
	return {}


## Сначала цель, по которой будет бонус урона (величие ≤ 10), затем самая раненая.
static func _better_punishment_target(a: Combatant, b: Combatant) -> bool:
	var a_bonus: bool = a.current_majesty <= PUNISHMENT_BONUS_MAJESTY
	var b_bonus: bool = b.current_majesty <= PUNISHMENT_BONUS_MAJESTY
	if a_bonus != b_bonus:
		return a_bonus
	return a.current_hp < b.current_hp

## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
