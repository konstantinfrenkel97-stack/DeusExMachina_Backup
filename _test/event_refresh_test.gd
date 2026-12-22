extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## экраны обновляются по событиям, а не каждый кадр. Всё — на настоящих сценах.
##
## 1. Миссия (п.7): MissionState.start_mission(настоящая миссия) → mission_scene; жмём настоящие
##    кнопки выборов (случайный доступный вариант, несколько миссий пустыни, где выборы бьют/лечат
##    отряд) и после каждого шага сверяем полоски HP/величия отряда с CampaignState/MissionState.
##    Плюс изменение HP/величия теми же функциями, что вызывает игра после боя, и проверка, что в
##    покое полоски не пересчитываются.
## 2. Бой (п.9): настоящий battle_scene, Один применяет «Стаю воронов» (марка на позицию) →
##    иконка марки появляется; в покое не перерисовывается; тики раундов → марка истекает и
##    иконка исчезает.
## 3. Карта храма (п.8): настоящий экран кампании. Сетка точек экрана → комната под точкой
##    сверяется с эталоном, записанным на прежней реализации (контуры + маски):
##    res://_test/data/campaign_rooms_golden.json. Настоящие события мыши: наведение на каждую
##    комнату показывает её подпись; открытый кликом оверлей гасит подсветку без движения мыши.
##
## Аргументы: --record-rooms=<путь>  записать эталон комнат (на старой реализации)
##            --measure              только замер среднего времени кадра на трёх экранах
var fails := 0
var record_rooms := ""
var measure_only := false
const ROOMS_GOLDEN := "res://_test/data/campaign_rooms_golden.json"
## Эталон комнат записан, когда комнаты звались по-русски: по первой букве названия
## (Ворота и Весы — обе «В», эталон их не различает). Комнаты теперь — ascii id; буква — та же.
const ROOM_LETTER := {"library": "Б", "memory_well": "К", "altar": "А", "gates": "В",
	"creation_garden": "С", "decoration_halls": "З", "scales": "В"}
const GRID_STEP := 6
const SQUAD := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]
const MISSIONS := ["res://Missions/Desert/welcome_to_desert.tres", "res://Missions/Desert/desert_mission_3.tres"]

func _f(m): fails += 1; print("FAIL: ", m)

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--record-rooms="): record_rooms = a.substr(15)
		if a == "--measure": measure_only = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame

## Среднее время _process за n кадров (мс), по счётчику движка.
func _avg_process_ms(n: int) -> float:
	var total := 0.0
	for k in n:
		await get_tree().process_frame
		total += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	return total / n

func _run():
	if record_rooms != "":
		await _campaign_open()
		_record_rooms(record_rooms)
		get_tree().quit(0)
		return
	if measure_only:
		await _measure()
		get_tree().quit(0)
		return
	await _mission_part()
	await _battle_part()
	await _campaign_part()
	print("EVENT REFRESH TEST FAILS=", fails)
	get_tree().quit(0)

# ═══ 1. Миссия ═══

func _squad() -> Array[String]:
	var sq: Array[String] = []
	for g in SQUAD: sq.append(g)
	return sq

func _mission_open(path: String, scene_index: int = 0, scene_path: String = "") -> Node:
	var sq := _squad()
	MissionState.clear_mission_run()
	MissionState.run.heroes = sq.duplicate()
	MissionState.run.heroes_set = true
	CombatManager.battle.heroes = sq.duplicate()
	if not MissionState.start_mission(load(path), sq):
		_f("миссия %s не стартовала" % path); return null
	var mission: MissionResource = load(path)
	MissionState.run.scene_index = scene_index
	MissionState.run.scene = load(scene_path) if scene_path != "" else mission.scenes[scene_index]
	get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
	await _frames(20)
	var ms := get_tree().current_scene
	if ms == null or not ("_mission_hp_bars" in ms):
		print("  %s сцена %d: экран миссии сразу ушёл в %s — пропуск" % [path.get_file(), scene_index, ms])
		return null
	return ms

func _bars_ok(ms: Node, where: String) -> bool:
	var ok := true
	for p in ms._mission_hp_bars:
		var bar: ProgressBar = ms._mission_hp_bars[p]
		var want_max := maxi(1, CampaignState.gods.get_god_max_hp(p))
		var want := CampaignState.gods.get_god_current_hp(p)
		if int(bar.max_value) != want_max or int(bar.value) != want:
			_f("%s: HP %s — полоска %d/%d, в кампании %d/%d" % [where, p.get_file(), int(bar.value), int(bar.max_value), want, want_max]); ok = false
	for p in ms._mission_majesty_bars:
		var bar: ProgressBar = ms._mission_majesty_bars[p]
		if int(bar.value) != MissionState.get_hero_majesty(p):
			_f("%s: величие %s — полоска %d, в миссии %d" % [where, p.get_file(), int(bar.value), MissionState.get_hero_majesty(p)]); ok = false
	return ok

func _truth() -> String:
	var parts := []
	for p in SQUAD:
		parts.append("%d/%d/%d" % [CampaignState.gods.get_god_current_hp(p), CampaignState.gods.get_god_max_hp(p), MissionState.get_hero_majesty(p)])
	return ",".join(parts)

func _mission_part() -> void:
	CampaignState.reset_all()
	for g in SQUAD: CampaignState.add_god(g)
	var changes := 0
	var steps := 0
	# Сцены миссий пустыни, где выборы бьют/лечат отряд (буря, оазис, караван, стражи
	# сокровищ, привал) — каждый вариант выбора по нескольку раз (проверки характеристик
	# случайны), сцена открывается в настоящей миссии, кнопка — настоящая.
	var cases := [
		["res://Missions/Desert/welcome_to_desert.tres", "res://Scenes/DesertScenes/sandstorm.tres"],
		["res://Missions/Desert/desert_mission_3.tres", "res://Scenes/DesertScenes/sandstorm.tres"],
		["res://Missions/Desert/desert_mission_2.tres", "res://Scenes/DesertScenes/oasis_garden.tres"],
		["res://Missions/Desert/desert_mission_2.tres", "res://Scenes/DesertScenes/lost_caravan.tres"],
		["res://Missions/Desert/desert_mission_3.tres", "res://Scenes/DesertScenes/treasure_guards.tres"],
		["res://Missions/Desert/welcome_to_desert.tres", "res://Scenes/rest.tres"],
	]
	var run := 0
	for c in cases:
		for choice_i in 4:
			for attempt in 3:
				run += 1
				seed(900 + run)
				var ms := await _mission_open(c[0], 0, c[1])
				if ms == null: continue
				var scene_name: String = c[1].get_file()
				_bars_ok(ms, "сцена %s" % scene_name)
				var buttons := []
				for b in ms.choices_container.get_children():
					if b is Button and not b.is_queued_for_deletion(): buttons.append(b)
				if choice_i >= buttons.size() or buttons[choice_i].disabled: break
				# Пусть отряд будет ранен — тогда видно и лечение.
				for p in SQUAD:
					var half := maxi(1, CampaignState.gods.get_god_max_hp(p) / 2)
					CampaignState.gods.update_god_state(p, func(s: GodState): s.current_hp = half)
				await _frames(2)
				var before := _truth()
				var btn: Button = buttons[choice_i]
				var btn_text := btn.text.left(40)
				btn.pressed.emit()
				await _frames(3)
				# Исход показывается текстом, эффекты применяются кнопкой «Продолжить»; переход
				# к следующей сцене перезагружает экран миссии (новый узел) — проверяем и его.
				for follow in 3:
					var cur := get_tree().current_scene
					if cur == null or not ("_mission_hp_bars" in cur): break
					ms = cur
					steps += 1
					if _truth() != before:
						changes += 1
						print("  %s «%s»: %s → %s" % [scene_name, btn_text, before, _truth()])
						before = _truth()
					_bars_ok(ms, "%s после «%s»" % [scene_name, btn_text])
					var next_btn: Button = null
					for b in ms.choices_container.get_children():
						if b is Button and not b.disabled and not b.is_queued_for_deletion(): next_btn = b; break
					if next_btn == null or follow == 2: break
					btn_text = next_btn.text.left(40)
					next_btn.pressed.emit()
					await _frames(5)
	print("MISSION: шагов %d, из них меняли HP/величие отряда: %d" % [steps, changes])
	if changes == 0: _f("ни один выбор не поменял HP/величие — проверка обновления не сработала")
	# Те же функции, что вызывает игра после боя (battle_outcome: синхронизация HP и величия).
	var ms: Node = null
	for i in 6:
		ms = await _mission_open(MISSIONS[0], i)
		if ms != null: break
	if ms == null: _f("ни одна сцена миссии не открылась"); return
	var thor := SQUAD[0]
	CampaignState.gods.update_god_state(thor, func(s: GodState): s.current_hp = 7)
	MissionState.set_hero_majesty(SQUAD[1], 55)
	CampaignState.add_permanent_god_max_hp_bonus(SQUAD[2], 5)
	await _frames(2)
	_bars_ok(ms, "после update_god_state/set_hero_majesty/бонуса HP")
	if ms._hero_bars_refresh_queued: _f("обновление полосок осталось в очереди")
	# В покое — ни одного пересчёта (раньше: каждый кадр 8× load_character_resource).
	var hp_bar: ProgressBar = ms._mission_hp_bars[thor]
	hp_bar.value = 1  # подменяем значение: если кто-то пересчитает в покое — оно вернётся
	await _frames(30)
	if int(hp_bar.value) != 1: _f("полоски пересчитываются в покое")
	print("MISSION: средн. _process %.3f мс/кадр" % await _avg_process_ms(120))

# ═══ 2. Бой ═══

func _battle_open() -> Node:
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	MissionState.clear_mission_run()
	var heroes := _squad()
	for g in heroes: CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	await _frames(60)
	scn.state.battle_running = false
	return scn

func _battle_part() -> void:
	var scn = await _battle_open()
	var odin: Combatant = null
	for u in scn.state.heroes_team: if u != null and u.source_resource_path.get_file() == "Odin.tres": odin = u
	var enemy: Combatant = null
	for e in scn.state.enemies_team: if e != null: enemy = e; break
	if odin == null or enemy == null: _f("в бою нет Одина/врага"); return
	var ravens: AbilityResource = load("res://Gods/Odin/flock_of_ravens.tres")
	scn._abilities.use_ability(odin, enemy, ravens)
	await _frames(2)
	var n_marks: int = scn.marks.position_marks.size()
	print("BATTLE: марок %d, на поле %s" % [n_marks, _mark_view(scn)])
	if n_marks == 0: _f("«Стая воронов» не поставила марку")
	_check_mark_view(scn, "после «Стаи воронов»")
	var icon = scn._mark_nodes[0] if not scn._mark_nodes.is_empty() else null
	await _frames(30)
	if icon != null and (scn._mark_nodes.is_empty() or scn._mark_nodes[0] != icon): _f("иконки марок перерисовываются в покое")
	print("BATTLE: средн. _process %.3f мс/кадр" % await _avg_process_ms(120))
	# Тики раундов (как в начале каждого раунда) до истечения марки.
	for r in 10:
		if scn.marks.position_marks.is_empty(): break
		scn.marks.tick()
		await _frames(2)
		print("BATTLE: тик %d → марок %d, на поле %s" % [r + 1, scn.marks.position_marks.size(), _mark_view(scn)])
		_check_mark_view(scn, "после тика %d" % (r + 1))
	if not scn.marks.position_marks.is_empty(): _f("марка не истекла за 10 раундов")
	if not scn._mark_nodes.is_empty(): _f("иконка истёкшей марки осталась на поле")

## Что нарисовано на поле: иконки марок (Sprite2D) и числа раундов (Label).
func _mark_view(scn) -> Dictionary:
	var sprites := 0
	var rounds := []
	for n in scn._mark_nodes:
		if not is_instance_valid(n) or n.is_queued_for_deletion(): continue
		if n is Sprite2D: sprites += 1
		elif n is Label: rounds.append(int(n.text))
	return {"icons": sprites, "rounds": rounds}

func _check_mark_view(scn, where: String) -> void:
	var want_rounds := []
	for m in scn.marks.position_marks:
		if int(m.get("rounds_left", 0)) > 0: want_rounds.append(int(m.get("rounds_left", 0)))
	var v := _mark_view(scn)
	if v.icons != scn.marks.position_marks.size() or v.rounds != want_rounds:
		_f("%s: на поле %s, а марок %d с раундами %s" % [where, v, scn.marks.position_marks.size(), want_rounds])

# ═══ 3. Карта храма ═══

func _campaign_open() -> Node:
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	CampaignState.open_location("helheim")
	for g in SQUAD: CampaignState.add_god(g)
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _frames(60)
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	await _frames(5)
	return get_tree().current_scene

func _rooms_grid(cs) -> Dictionary:
	var vp: Vector2 = cs.get_viewport().get_visible_rect().size
	var cells := []
	for y in range(0, int(vp.y), GRID_STEP):
		var row := ""
		for x in range(0, int(vp.x), GRID_STEP):
			var sec: String = cs._map._campaign_section_at_position(Vector2(x + 0.5, y + 0.5))
			row += "." if sec == "" else str(ROOM_LETTER[sec])
		cells.append(row)
	return {"viewport": [int(vp.x), int(vp.y)], "step": GRID_STEP, "rows": cells}

func _record_rooms(path: String) -> void:
	var cs = get_tree().current_scene
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(_rooms_grid(cs)))
	print("ROOMS GOLDEN записан: ", path)

func _move_mouse(pos: Vector2) -> void:
	# Настоящий курсор окна (под xvfb — курсор X-сервера) + событие движения, как от мыши.
	get_viewport().warp_mouse(pos)
	var ev := InputEventMouseMotion.new()
	ev.position = pos; ev.global_position = pos
	Input.parse_input_event(ev)
	await _frames(3)

func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button; ev.pressed = pressed; ev.position = pos; ev.global_position = pos
		Input.parse_input_event(ev)
		await _frames(2)

func _find_button(n: Node, text: String) -> Button:
	if n is Button and n.visible and n.text == text and not n.is_queued_for_deletion(): return n
	for c in n.get_children():
		var b := _find_button(c, text)
		if b != null: return b
	return null

func _campaign_part() -> void:
	var cs = await _campaign_open()
	# 3a. Комнаты по сетке — как в прежней реализации.
	var grid := _rooms_grid(cs)
	var golden = JSON.parse_string(FileAccess.get_file_as_string(ROOMS_GOLDEN)) if FileAccess.file_exists(ROOMS_GOLDEN) else null
	if golden == null:
		_f("нет эталона комнат %s" % ROOMS_GOLDEN)
	elif Array(golden.viewport) != [float(grid.viewport[0]), float(grid.viewport[1])] and Array(golden.viewport) != grid.viewport:
		_f("эталон комнат записан для окна %s, сейчас %s" % [golden.viewport, grid.viewport])
	else:
		var diff := 0
		var total := 0
		for y in grid.rows.size():
			var a: String = grid.rows[y]; var b: String = golden.rows[y]
			for x in a.length():
				total += 1
				if a[x] == b[x]: continue
				diff += 1
				# На самой границе комнаты допустимо: прежний контур проверялся в точке
				# курсора, карта попаданий — по пикселю фона. Значит, в соседней точке
				# сетки (6 px) прежняя реализация должна давать тот же ответ.
				var near := false
				for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var nx: int = x + d.x; var ny: int = y + d.y
					if ny >= 0 and ny < golden.rows.size() and nx >= 0 and nx < a.length() and String(golden.rows[ny])[nx] == a[x]: near = true
				if not near: _f("комната в точке (%d, %d): «%s», прежде «%s» — не на границе" % [x * GRID_STEP, y * GRID_STEP, a[x], b[x]])
		print("CAMPAIGN: точек сетки %d, расхождений с прежней реализацией %d (все — на границах комнат, если нет FAIL выше)" % [total, diff])
		if diff * 1000 > total: _f("слишком много расхождений с прежней реализацией: %d из %d" % [diff, total])
	# 3b. Настоящая мышь: наведение на каждую комнату.
	var points := {}
	for y in grid.rows.size():
		for x in grid.rows[y].length():
			var p := Vector2(x * GRID_STEP + 0.5, y * GRID_STEP + 0.5)
			var sec: String = cs._map._campaign_section_at_position(p)
			if sec != "" and not points.has(sec) and y % 10 == 5: points[sec] = p
	for sec in points:
		await _move_mouse(points[sec])
		var shown: bool = cs._campaign_hover_label_panel.visible and cs._campaign_hover_fill.visible
		print("CAMPAIGN: наведение на «%s» → подсветка=%s, подпись «%s»" % [sec, shown, cs._campaign_hover_label.text])
		if not shown or cs._campaign_hover_label.text != CampaignMap.section_label(sec): _f("наведение на «%s» не показало подсветку" % sec)
	await _move_mouse(Vector2(2, 2))
	if cs._campaign_hover_label_panel.visible: _f("подсветка не погасла вне комнат")
	# 3c. Клик по комнате открывает оверлей — подсветка гаснет без движения мыши.
	if points.has(CampaignMap.SECTION_CREATION_GARDEN):
		var p: Vector2 = points[CampaignMap.SECTION_CREATION_GARDEN]
		await _move_mouse(p)
		await _click(p)
		await _frames(5)
		var opened: bool = cs._creation_overlay != null and is_instance_valid(cs._creation_overlay)
		print("CAMPAIGN: клик по «Сад творения» → оверлей=%s, подсветка=%s" % [opened, cs._campaign_hover_label_panel.visible])
		if not opened: _f("клик по «Сад творения» не открыл окно")
		elif cs._campaign_hover_label_panel.visible: _f("подсветка комнаты осталась под открытым окном")
		# ПКМ закрывает верхнее окно; после Сада может остаться подсказка обучения — закрываем всё.
		for k in 5:
			if not cs._map._campaign_room_input_is_blocked(): break
			if DialogueManager.is_active(): DialogueManager.close_dialogue()
			var ok_btn := _find_button(get_tree().root, "Понятно")
			if ok_btn != null:
				ok_btn.pressed.emit()  # подсказка обучения закрывается своей кнопкой
			else:
				await _click(p, MOUSE_BUTTON_RIGHT)
			await _frames(5)
		print("CAMPAIGN: окна закрыты (блокировка=%s), подсветка=%s" % [cs._map._campaign_room_input_is_blocked(), cs._campaign_hover_label_panel.visible])
		if cs._creation_overlay != null and is_instance_valid(cs._creation_overlay): _f("ПКМ не закрыл окно Сада")
		elif not cs._campaign_hover_label_panel.visible: _f("после закрытия окна подсветка под курсором не вернулась")
	else:
		_f("на сетке не нашлось «Сад творения»")
	await _move_mouse(Vector2(2, 2))
	print("CAMPAIGN: средн. _process %.3f мс/кадр (мышь над пустым местом)" % await _avg_process_ms(120))
	if points.has(CampaignMap.SECTION_GATES):
		await _move_mouse(points[CampaignMap.SECTION_GATES])
		print("CAMPAIGN: средн. _process %.3f мс/кадр (мышь над «Ворота»)" % await _avg_process_ms(120))

# ═══ Замер (работает и на прежней реализации) ═══

func _measure() -> void:
	CampaignState.reset_all()
	for g in SQUAD: CampaignState.add_god(g)
	var scn = await _battle_open()
	var odin: Combatant = null
	for u in scn.state.heroes_team: if u != null and u.source_resource_path.get_file() == "Odin.tres": odin = u
	var enemy: Combatant = null
	for e in scn.state.enemies_team: if e != null: enemy = e; break
	scn._abilities.use_ability(odin, enemy, load("res://Gods/Odin/flock_of_ravens.tres"))
	await _frames(10)
	print("MEASURE battle (марок %d) _process %.3f мс/кадр" % [scn.marks.position_marks.size(), await _avg_process_ms(300)])
	CampaignState.reset_all()
	for g in SQUAD: CampaignState.add_god(g)
	var ms: Node = null
	for i in 6:
		ms = await _mission_open(MISSIONS[0], i)
		if ms != null: break
	await _frames(30)
	print("MEASURE mission _process %.3f мс/кадр" % await _avg_process_ms(300))
	# Работа, которую прежняя версия делала КАЖДЫЙ кадр: пересчёт полосок отряда.
	var t0 := Time.get_ticks_usec()
	for k in 200: ms._refresh_mission_hero_bars()
	print("MEASURE mission: пересчёт полосок отряда %.3f мс за раз" % ((Time.get_ticks_usec() - t0) / 200000.0))
	var cs = await _campaign_open()
	var pts := [Vector2(2, 2)]
	var vp: Vector2 = cs.get_viewport().get_visible_rect().size
	for x in range(0, int(vp.x), 40):
		var p := Vector2(x, vp.y * 0.4)
		if cs._map._campaign_section_at_position(p) == CampaignMap.SECTION_GATES: pts.append(p); break
	for p in pts:
		await _move_mouse(p)
		print("MEASURE campaign %s _process %.3f мс/кадр" % [p, await _avg_process_ms(300)])
		# Работа прежней версии каждый кадр: поиск комнаты под курсором.
		var t1 := Time.get_ticks_usec()
		for k in 200: cs._map._campaign_room_at_position(p)
		print("MEASURE campaign %s: поиск комнаты под курсором %.3f мс за раз" % [p, (Time.get_ticks_usec() - t1) / 200000.0])
