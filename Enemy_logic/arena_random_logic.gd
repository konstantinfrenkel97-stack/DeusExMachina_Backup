extends EnemyAI
class_name ArenaRandomLogic

## Универсальный ИИ для юнитов Арены (Новичок, Гладиатор, Гоплит, Кентавр)
## и общий рандомный фоллбэк для других юнитов (Кобольд, Гном-щитовик, Гном-кузнец,
## Голем, Каменные великаны).
## Выбирает случайную доступную способность из текущей позиции и случайную подходящую цель-бога
## (союзник для способностей на союзников — первый подходящий).
## allies — команда самого юнита, нужна для способностей с целью Ally/All_Allies.
## exclude — способности, которые нужно пропустить (например, уже рассмотренные по условию).

static func get_decision(monster: Combatant, heroes: Array, allies: Array = [], exclude: Array = []) -> Dictionary:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null or ab in exclude:
			continue
		if usable_from(ab, monster.position_index, true):
			usable.append(ab)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		if ab.target_type == "Ally" or ab.target_type == "All_Allies":
			for a in allies:
				if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, ab):
					return {"ability": ab, "target": a}
			continue
		# Цель — случайный подходящий бог (раньше всегда первый по позиции; 9 декабря владелец:
		# эти враги должны бить случайного).
		var target := random_target(heroes, ab)
		if target != null:
			return {"ability": ab, "target": target}
	return {}


## Решение на ход (EnemyAI.decide): данные боя — в ctx.
func decide(monster: Combatant, ctx: EnemyAI.Context) -> AIDecision:
	return AIDecision.from_dict(get_decision(monster, ctx.heroes))
