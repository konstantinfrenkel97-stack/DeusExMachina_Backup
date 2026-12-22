extends EnemyAI
class_name VodyanoyLogic

## Водяной: если не активна марка "Болотное царство" — применяет её (70%).
## Иначе применяет другой доступный навык.

func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	var heroes: Array = ctx.heroes
	var usable: Array = usable_abilities(monster)
	var mark_ability: AbilityResource = null
	for ab in usable:
		if ab.ability_marker == "bolotnoe_tsarstvo":
			mark_ability = ab

	if usable.is_empty():
		return AIDecision.none()

	# Проверяем, активна ли уже марка «Болотное царство» на ком-то из героев
	# (сама марка хранится в BattleMarks и недоступна отсюда напрямую, поэтому
	# используем тот же приём, что и у Феи шипов: метка узнаётся по effect_id
	# на цели, на которую был применён эффект марки).
	var mark_active := false
	for h in heroes:
		if h == null or h.current_hp <= 0:
			continue
		for e in h.active_effects:
			if e.effect_id == "bolotnoe_tsarstvo_mark":
				mark_active = true
				break
		if mark_active:
			break

	# Если марка не активна — 70% шанс применить её
	if not mark_active and mark_ability and randi() % 100 < 70:
		var target = random_target(heroes, mark_ability)
		if target:
			return AIDecision.new(mark_ability, target)

	# Иначе — случайный другой навык
	var other: Array = []
	for ab in usable:
		if ab != mark_ability:
			other.append(ab)
	if other.is_empty() and mark_ability:
		other = [mark_ability]
	if other.is_empty():
		return AIDecision.none()

	var ability: AbilityResource = other[randi() % other.size()]
	if ability.target_type == TargetTypes.SELF:
		return AIDecision.new(ability, monster)

	var target = random_target(heroes, ability)
	if target:
		return AIDecision.new(ability, target)

	return AIDecision.none()
