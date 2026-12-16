extends RefCounted
class_name AIDecision
## Решение ИИ врага на ход: способность и цель. null у способности — пропустить ход.

var ability: AbilityResource = null
var target: Combatant = null


func _init(p_ability: AbilityResource = null, p_target: Combatant = null) -> void:
	ability = p_ability
	target = p_target


## Есть что применить.
func is_action() -> bool:
	return ability != null and target != null


## Из записи помощников EnemyAI ({"ability", "target"} или {} — пропуск).
static func from_dict(d: Dictionary) -> AIDecision:
	return AIDecision.new(d.get("ability"), d.get("target"))
