extends RefCounted
class_name AIDecision
## Решение ИИ врага на ход: способность и цель. AIDecision.none() — решения нет (пропустить ход
## или перейти к следующему варианту у вызывающего).

var ability: AbilityResource = null
var target: Combatant = null
var _empty := false


func _init(p_ability: AbilityResource = null, p_target: Combatant = null) -> void:
	ability = p_ability
	target = p_target


## Решения нет.
static func none() -> AIDecision:
	var d := AIDecision.new()
	d._empty = true
	return d


## Решения нет (none()).
func is_empty() -> bool:
	return _empty


## Есть что применить.
func is_action() -> bool:
	return ability != null and target != null
