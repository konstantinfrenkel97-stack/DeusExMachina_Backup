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

## Решение ИИ врага на ход: его ресурс EnemyAI (CharacterResource.ai) или, если ИИ не задан,
## случайный выбор базового EnemyAI.
func get_ai_decision(monster: Combatant) -> AIDecision:
	var ctx := make_ai_context()
	if monster.ai != null:
		return monster.ai.decide(monster, ctx)
	return AIDecision.from_dict(EnemyAI.fallback_decision(monster, ctx))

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
