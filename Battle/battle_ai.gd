extends RefCounted
class_name BattleAI

## ИИ врагов: выбор способности и цели (скриптовые логики боссов и случайный выбор).
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

## Fallback ИИ: выбирает случайную доступную способность и валидную цель.
## Используется, когда у юнита нет ai_script (или в скрипте нет decide()).
func _get_random_ai_decision(monster: Combatant) -> Dictionary:
	var usable: Array = []
	for ab in monster.active_abilities:
		if ab == null:
			continue
		if ab.usable_from_positions.size() > monster.position_index:
			if ab.usable_from_positions[monster.position_index]:
				usable.append(ab)
	if usable.is_empty():
		return {}
	usable.shuffle()
	for ab in usable:
		if ab.target_type == "Self":
			return {"ability": ab, "target": monster}
		var valid: Array = []
		# Цели-враги (герои)
		for h in _state.heroes_team:
			if h and h.current_hp > 0 and Combatant.can_be_targeted_at(h, ab):
				valid.append(h)
		# Цели-союзники (для Ally/All_Allies)
		if ab.target_type == "Ally" or ab.target_type == "All_Allies":
			valid.clear()
			for a in _state.enemies_team:
				if a and a.current_hp > 0 and a != monster and Combatant.can_be_targeted_at(a, ab):
					valid.append(a)
		if valid.size() > 0:
			return {"ability": ab, "target": valid.pick_random()}
	return {}

func get_ai_decision(monster: Combatant) -> Dictionary:
	# Скрипт ИИ врага (Enemy_logic/*_logic.gd, наследник EnemyAI) сам решает, что делать:
	# BattleAI только собирает данные боя в EnemyAI.Context и вызывает его decide().
	if monster.ai_rule != null:
		return monster.ai_rule.decide(monster, make_ai_context())
	if monster.ai_script == null or not monster.ai_script.has_method("decide"):
		return _get_random_ai_decision(monster)
	return monster.ai_script.call("decide", monster, make_ai_context())

## Данные боя для скриптов ИИ.
func make_ai_context() -> EnemyAI.Context:
	var ctx := EnemyAI.Context.new()
	ctx.heroes = _state.heroes_team
	ctx.allies = _state.enemies_team
	ctx.current_round = _state.current_round
	ctx.is_fog_round = _state.is_fog_round
	# Глубина: «Бурные потоки» — нечётный раунд (урон при перемещении).
	ctx.is_raging = (_state.current_round % 2 == 1) and CombatManager.selected_location_id == Locations.DEPTHS
	return ctx


# ══════════════════════════════════════════════
#  ИСПОЛЬЗОВАНИЕ СПОСОБНОСТЕЙ
# ══════════════════════════════════════════════
