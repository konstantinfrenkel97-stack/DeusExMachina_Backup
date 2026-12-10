extends MissionEffect
class_name EnemyBuffEffect

## Бафф/дебафф ВСЕМ врагам в ближайшем следующем бою (одноразово).
## Заменяет legacy MissionOutcome.enemy_buffs. Цель не выбирается (всегда "все враги"),
## поэтому наследуется от MissionEffect напрямую, а не от HeroTargetEffect.

@export var buffs: Array[BuffEntry] = []


func apply() -> void:
	for buff in buffs:
		if buff != null:
			CombatManager.battle.enemy_buffs.append(buff)


func describe() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for buff in buffs:
		if buff == null:
			continue
		var d := MissionEffect.describe_buff(buff)
		d.text = Tr.t("%s — враги в следующем бою") % d.text
		out.append(d)
	return out
