extends RefCounted
class_name RealTimeWait

## Ждёт seconds РЕАЛЬНОГО времени, независимо от скорости боя (Engine.time_scale 1–3):
## длина звука удара, промежутки между ударами серии «Гнева Бога Грома». Задержки самого
## боя, которые должны ускоряться и стоять на паузе, — BattleScene.battle_wait().
##
## Раньше здесь был опрос часов по кадрам: пауза боя ставила Engine.time_scale = 0, а при
## нуле таймер движка с ignore_time_scale срабатывал почти сразу. Пауза теперь не трогает
## time_scale (см. battle_scene.gd, «Пауза боя»), так что работает обычный таймер движка.

## Детерминированный режим для автоматических прогонов боёв: ждём фиксированное число кадров
## вместо настенного времени. В обычной игре мета не выставляется.
const DETERMINISTIC_META := &"deterministic_real_time_wait"
## Режим бота баланса и golden-теста ИИ: паузы не ждём вовсе — серия ударов (Гнев Бога
## Грома, Нескончаемый шторм) отрабатывает сразу. В обычной игре мета не выставляется.
const INSTANT_META := &"instant_real_time_wait"

static func wait(node: Node, seconds: float) -> void:
	if Engine.has_meta(INSTANT_META):
		return
	if not _in_tree(node):
		return
	if Engine.has_meta(DETERMINISTIC_META):
		for i in maxi(1, ceili(seconds * 60.0)):
			if not _in_tree(node):
				return
			await node.get_tree().process_frame
		return
	var timer := node.get_tree().create_timer(seconds, true, false, true)
	while timer.time_left > 0.0:
		# Сцену сменили посреди ожидания (конец боя, выход в меню) — ждать больше нечего.
		if not _in_tree(node):
			return
		await node.get_tree().process_frame

## Без типа у параметра: удалённый узел («previously freed») не проходит проверку типа Node
## ещё до is_instance_valid и даёт SCRIPT ERROR.
static func _in_tree(node) -> bool:
	return is_instance_valid(node) and (node as Node).is_inside_tree()
