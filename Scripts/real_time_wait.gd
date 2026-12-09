extends RefCounted
class_name RealTimeWait

## Ждёт seconds РЕАЛЬНОГО (wall-clock) времени, независимо от Engine.time_scale —
## даже когда он ровно 0.0 (пока держится пауза боя, см. battle_scene.gd::
## _adjust_attack_effect_count). Обходит баг движка: SceneTree.create_timer(...,
## ignore_time_scale=true) при time_scale ровно 0.0 срабатывает почти мгновенно
## вместо честного отсчёта реального времени (проверено эмпирически: запрошенные
## 300ms при time_scale=0.0 завершались за ~8ms). Tween.set_ignore_time_scale()
## этим багом не страдает и отрабатывает корректно — там его использовать можно
## и нужно (см. CombatantVisual.show_attack_effect_flash, scene_transition.gd).
## Детерминированный режим для автоматических прогонов боёв (сравнение логов до/после
## рефакторинга): ждём фиксированное число кадров вместо настенного времени, иначе порядок
## событий зависит от скорости машины. В обычной игре мета не выставляется.
const DETERMINISTIC_META := &"deterministic_real_time_wait"
## Режим бота баланса (Tools/balance_bot): паузы не ждём вовсе — серия ударов (Гнев Бога
## Грома, Нескончаемый шторм) отрабатывает сразу, как и видит её игрок до своего хода.
## В обычной игре мета не выставляется.
const INSTANT_META := &"instant_real_time_wait"

static func wait(node: Node, seconds: float) -> void:
	if Engine.has_meta(INSTANT_META):
		return
	if Engine.has_meta(DETERMINISTIC_META):
		for i in maxi(1, ceili(seconds * 60.0)):
			if not _in_tree(node):
				return
			await node.get_tree().process_frame
		return
	var start := Time.get_ticks_msec()
	var target_ms := int(seconds * 1000.0)
	while Time.get_ticks_msec() - start < target_ms:
		# Сцену сменили посреди паузы (конец боя, выход в меню) — ждать больше нечего.
		if not _in_tree(node):
			return
		await node.get_tree().process_frame

## Без типа у параметра: удалённый узел («previously freed») не проходит проверку типа Node
## ещё до is_instance_valid и даёт SCRIPT ERROR.
static func _in_tree(node) -> bool:
	return is_instance_valid(node) and (node as Node).is_inside_tree()
