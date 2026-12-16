extends RefCounted
class_name RealTimeWait

## Ждёт seconds РЕАЛЬНОГО времени, независимо от скорости боя (Engine.time_scale 1–3):
## длина звука удара, промежутки между ударами серии «Гнева Бога Грома». Задержки самого
## боя, которые должны ускоряться и стоять на паузе, — BattleScene.battle_wait().
##
## Отсчёт — по настенным часам (Time.get_ticks_usec), с проверкой раз в кадр. Таймер движка
## (create_timer) не годится: он уменьшается на delta следующего кадра, а в delta входит и та
## часть текущего кадра, что прошла ДО создания таймера. После тяжёлого кадра (первый удар
## серии: первая загрузка звука и вспышки) пауза выходила на ~90 мс короче — интервал между
## первым и вторым ударом «Гнева Бога Грома» был ~410 мс вместо 500.

## Детерминированный режим для автоматических прогонов боёв: ждём фиксированное число кадров
## вместо настенного времени. В обычной игре выключен.
static var deterministic: bool = false
## Режим бота баланса и golden-теста ИИ: паузы не ждём вовсе — серия ударов (Гнев Бога
## Грома, Нескончаемый шторм) отрабатывает сразу. В обычной игре выключен.
static var instant: bool = false

## Включён один из режимов автоматического прогона (instant или deterministic).
static func is_automated() -> bool:
	return instant or deterministic

static func wait(node: Node, seconds: float) -> void:
	if instant:
		return
	if not _in_tree(node):
		return
	if deterministic:
		for i in maxi(1, ceili(seconds * 60.0)):
			if not _in_tree(node):
				return
			await node.get_tree().process_frame
		return
	var deadline := Time.get_ticks_usec() + int(seconds * 1000000.0)
	while Time.get_ticks_usec() < deadline:
		# Сцену сменили посреди ожидания (конец боя, выход в меню) — ждать больше нечего.
		if not _in_tree(node):
			return
		await node.get_tree().process_frame

## Без типа у параметра: удалённый узел («previously freed») не проходит проверку типа Node
## ещё до is_instance_valid и даёт SCRIPT ERROR.
static func _in_tree(node) -> bool:
	return is_instance_valid(node) and (node as Node).is_inside_tree()
