extends RefCounted
class_name BattleField

## Поле боя на экране: спрайты юнитов, их места на позициях, подсветка, всплывающие
## «промах». Порядок юнитов и перемещения — логика, они в BattleFormation (код-ревью п.4).
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _hud: BattleHud:
	get: return _scene._hud
var _info: BattleUnitInfo:
	get: return _scene._info
var _targeting: BattleTargeting:
	get: return _scene._targeting

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

func create_visual(combatant: Combatant, path: String, visuals_array: Array, index: int):
	var vis = BattleScene.COMBATANT_VISUAL.instantiate()
	_scene.get_node(path).add_child(vis)
	vis.setup(combatant)
	vis.unit_clicked.connect(_targeting.on_unit_selected)
	vis.unit_hovered.connect(_info.on_unit_hovered)
	vis.unit_unhovered.connect(_info.on_unit_unhovered)
	visuals_array[index] = vis

## Пассивные ауры пересчитывает логика до события (BattleScene.notify_units_changed).
func update_all_visuals():
	# Синхронизируем позиции визуалов с актуальным состоянием команд,
	# чтобы после компоновки (смерть/перемещение) визуалы перемещались вместе с логикой.
	sync_visual_positions()
	for v in _scene.hero_visuals + _scene.enemy_visuals:
		if v:
			v.update_visuals()
	sync_status_bar_positions()
	_hud.update_marks_display()
	# Доступность способностей зависит от текущей позиции/величия — обновляем
	# кнопки активного бога при любом изменении (движение заклинанием и т.п.).
	if _state.waiting_for_player and _state.active_unit != null:
		_hud.refresh_ability_buttons_availability(_state.active_unit)

## Подсветка HP-бара юнита, чей сейчас ход (снимает подсветку с остальных).
func sync_status_bar_positions() -> void:
	var bar_top: float = _hud.get_bottom_status_top()
	for v in _scene.hero_visuals + _scene.enemy_visuals:
		if v and v.has_method("set_status_bars_global_top"):
			v.set_status_bars_global_top(bar_top)

func update_active_highlight():
	for v in _scene.hero_visuals + _scene.enemy_visuals:
		if v:
			v.set_active(v.data != null and v.data == _state.active_unit)
	# Обновляем полосу очереди ходов (текущий ходящий подсвечивается).
	_hud.update_turn_order_display()

func sync_visual_positions():
	# Крупный юнит (is_large) присутствует и в team[i], и в team[i+1].
	# Чтобы не сдвигать его визуал дважды (он бы уехал на соседний слот),
	# каждый юнит помещаем один раз — на свой первичный слот.
	var placed_heroes: Dictionary = {}
	var placed_enemies: Dictionary = {}
	for i in range(4):
		if _state.heroes_team[i]:
			var u = _state.heroes_team[i]
			if not placed_heroes.has(u):
				placed_heroes[u] = true
				var vis = find_visual_for_unit(u, _scene.hero_visuals)
				# Герои идут справа налево: центр крупного юнита — между этим и следующим слотом (-70px).
				_move_visual_to_slot(vis, "HeroPositions/Pos" + str(i + 1), Vector2(-70, 0) if u.is_large else Vector2.ZERO)
		if _state.enemies_team[i]:
			var u = _state.enemies_team[i]
			if not placed_enemies.has(u):
				placed_enemies[u] = true
				var vis = find_visual_for_unit(u, _scene.enemy_visuals)
				# Враги идут слева направо: центр крупного юнита — между этим и следующим слотом (+70px).
				_move_visual_to_slot(vis, "EnemyPositions/Pos" + str(i + 1), Vector2(70, 0) if u.is_large else Vector2.ZERO)

func find_visual_for_unit(unit: Combatant, visuals: Array) -> Node2D:
	for v in visuals:
		if v and v.data == unit:
			return v
	return null

## Удаляет визуал (спрайт, полоски) мёртвого юнита со сцены,
## чтобы его арт не оставался на поле и не перекрывал живых юнитов.
func remove_visual_for_unit(unit: Combatant):
	if unit == null:
		return
	var visuals = _scene.enemy_visuals if unit.is_enemy else _scene.hero_visuals
	for i in range(visuals.size()):
		var v = visuals[i]
		if v and v.data == unit:
			# Слот освобождаем сразу (игровая логика видит место свободным немедленно),
			# а сам узел лишь плавно растворяется и убирается из сцены чуть позже —
			# чисто визуальный эффект, ни на что механическое не влияет.
			visuals[i] = null
			_fade_out_and_free_visual(v)
			return

## Растворяет спрайт погибшего юнита до полной прозрачности за 1 секунду, затем
## удаляет узел. Вызывается вместо мгновенного queue_free() в remove_visual_for_unit.
func _fade_out_and_free_visual(visual: Node2D) -> void:
	if visual == null or not is_instance_valid(visual):
		return
	var tween := _scene.create_tween()
	tween.tween_property(visual, "modulate:a", 0.0, 1.0)
	tween.tween_callback(visual.queue_free)

## Создаёт визуал юниту, если у него его нет (нужно при воскрешении Жрецом Анубиса).
func ensure_visual_for_unit(unit: Combatant):
	if unit == null:
		return
	if find_visual_for_unit(unit, _scene.hero_visuals) != null or find_visual_for_unit(unit, _scene.enemy_visuals) != null:
		return
	var visuals = _scene.enemy_visuals if unit.is_enemy else _scene.hero_visuals
	var prefix = "EnemyPositions/Pos" if unit.is_enemy else "HeroPositions/Pos"
	for i in range(visuals.size()):
		if visuals[i] == null:
			var path = prefix + str(i + 1)
			if _scene.has_node(path):
				create_visual(unit, path, visuals, i)
			return

## Переезд юнита на позицию: визуал (спрайт вместе с полосками здоровья/величия и
## значками эффектов — это его дочерние узлы) плавно едет из того места, где он был,
## а не телепортируется. Логика боя уже переставила юнита; анимация только догоняет её.
## Все, кто поменял позицию в одном пересчёте, едут одновременно. Если юнит снова
## сдвинут посреди переезда — новый переезд начинается с того места, где он сейчас.
const MOVE_TIME := 0.6
const MOVE_MIN_DISTANCE := 1.0

func _move_visual_to_slot(visual: Node2D, path: String, offset: Vector2 = Vector2.ZERO):
	if visual == null or not _scene.has_node(path):
		return
	var slot = _scene.get_node(path)
	var was_placed: bool = visual.is_inside_tree()
	var from_global: Vector2 = visual.global_position
	if visual.get_parent() != slot:
		if visual.get_parent():
			visual.get_parent().remove_child(visual)
		slot.add_child(visual)
	if visual.has_meta("_move_tween"):
		var old: Tween = visual.get_meta("_move_tween")
		if old != null and old.is_valid():
			old.kill()
		visual.remove_meta("_move_tween")
	var from_local: Vector2 = slot.to_local(from_global)
	if not was_placed or from_local.distance_to(offset) < MOVE_MIN_DISTANCE:
		visual.position = offset
		return
	visual.position = from_local
	var tween := visual.create_tween()
	tween.tween_property(visual, "position", offset, MOVE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	visual.set_meta("_move_tween", tween)
func show_miss_popup(unit: Combatant) -> void:
	if unit == null:
		return
	var vis = find_visual_for_unit(unit, _scene.hero_visuals)
	if vis == null:
		vis = find_visual_for_unit(unit, _scene.enemy_visuals)
	if vis != null and vis.has_method("show_floating_number"):
		vis.show_floating_number(0, "miss")
