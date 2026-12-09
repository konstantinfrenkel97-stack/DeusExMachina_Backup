extends EnemyAI
class_name OniSorcererLogic

const BEADS_PATH = "res://Enemies/Sky/Mountains/Oni_sorcerer/oni_flaming_beads.tres"  # «Пылающие бусы»
## Имя способности в source_ability её эффектов (эффект хранит имя, а не путь).
const BEADS_NAME = "пылающие бусы"

## Красный Они: если ни на ком нет дебаффа пылающих бусин — 70% использовать их.
## Иначе применяет другой доступный навык.

static func get_decision(monster: Combatant, heroes: Array) -> Dictionary:
	var beads_ability = _find_beads_ability(monster)
	var has_beads_debuff = _any_hero_has_beads_debuff(heroes)

	# Нет дебаффа на врагах и бусины доступны — 70% шанс
	if not has_beads_debuff and beads_ability != null:
		if randf() < 0.70:
			var target = random_target(heroes, beads_ability)
			if target:
				return {"ability": beads_ability, "target": target}

	# Иначе случайная доступная способность — не бусины, если дебафф уже есть
	# (если условие для бусин выше просто не выпало на броске, они остаются в пуле)
	var usable = usable_abilities(monster)
	if has_beads_debuff and beads_ability != null:
		usable.erase(beads_ability)
	usable.shuffle()
	for ability in usable:
		var target = random_target(heroes, ability)
		if target:
			return {"ability": ability, "target": target}

	# Фолбэк — бусины как последний вариант, только если дебаффа ещё ни на ком нет
	if not has_beads_debuff and beads_ability != null:
		var target = random_target(heroes, beads_ability)
		if target:
			return {"ability": beads_ability, "target": target}

	return {}

static func _find_beads_ability(monster: Combatant) -> AbilityResource:
	for ab in monster.active_abilities:
		if ab and ab.resource_path == BEADS_PATH:
			return ab
	return null

static func _any_hero_has_beads_debuff(heroes: Array) -> bool:
	for h in heroes:
		if h == null or h.current_hp <= 0:
			continue
		for eff in h.active_effects:
			var src = Combatant._effect_get(eff, "source_ability", "")
			if src != "" and src.to_lower() == BEADS_NAME:
				return true
			var eid = Combatant._effect_get(eff, "effect_id", "")
			if eid != "" and eid == "oni_flaming_beads":
				return true
	return false


## Вход для BattleAI (код-ревью п.5): данные боя — в ctx.
static func decide(monster: Combatant, ctx: EnemyAI.Context) -> Dictionary:
	return get_decision(monster, ctx.heroes)
