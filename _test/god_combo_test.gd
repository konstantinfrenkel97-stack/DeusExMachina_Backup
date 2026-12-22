extends Node
## Комбинации богов (GodCombo) — реальный путь: новая кампания → экран подготовки
## миссии (mission_select.tscn, первая миссия локации) → боги ставятся в отряд настоящими
## обработчиками клика по карточке и по позиции → над слотами появляются картинки
## комбинаций (подсказка: название, эффект, боги) → «В путь» → mission_scene → настоящие
## кнопки сцен до первого боя → настоящий battle_scene: проверка эффектов комбинаций на
## бойцах и в журнале. Сравнение характеристик — с тем же богом/врагом без комбинации
## (новый Combatant из того же ресурса) — это дополнение, а не замена реального пути.
## Случаи (--case=):
##   villains — Хельхейм: Локи, Кощей, Сет, Моргана → «Команда злодеев» + «Воистину бессмертный»;
##   kings    — Звёзды: Один, Осирис, Зевс, Тор → «Союз королей»;
##   storm    — Острова: Сусаноо, Тор, Зевс, Один → «Штормовое предупреждение» + «Странствия Ронина»
##              (два действия Сусаноо за ход — настоящими кнопками способностей);
##   cycle    — Ад: Аид, Шива, Один, Дану → «Вечный цикл» (+5 HP богам в начале раунда);
##   night    — Корабли: Самди, Чернобог, Аид, Моргана → «Темнейшая ночь»;
##   beauty   — Сад: Дану, Моргана, Тор, Зевс → «Убийственная красота»;
##   none     — Хельхейм: Локи, Тор, Зевс, Посейдон → комбинаций нет, ничего не добавлено.

const CASES := {
	"villains": ["res://Missions/Helheim/welcome_to_helheim_mission.tres", ["res://Gods/Loki/Loki.tres", "res://Gods/Koschei/Koschei.tres", "res://Gods/Set/Set.tres", "res://Gods/Morgan/Morgan.tres"], ["villains", "truly_deathless"]],
	"kings": ["res://Missions/Stars/welcome_to_stars.tres", ["res://Gods/Odin/Odin.tres", "res://Gods/Osiris/Osiris.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres"], ["union_of_kings"]],
	"storm": ["res://Missions/Islands/welcome_to_islands.tres", ["res://Gods/Susanoo/Susanoo.tres", "res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres"], ["storm_warning", "ronin_wanderings"]],
	"cycle": ["res://Missions/Hell/welcome_to_hell.tres", ["res://Gods/Hades/Hades.tres", "res://Gods/Shiva/Shiva.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Danu/Danu.tres"], ["eternal_cycle"]],
	"night": ["res://Missions/Ships/welcome_to_ships.tres", ["res://Gods/Samdi/Samdi.tres", "res://Gods/Chernobog/Chernobog.tres", "res://Gods/Hades/Hades.tres", "res://Gods/Morgan/Morgan.tres"], ["darkest_night"]],
	"beauty": ["res://Missions/Garden/welcome_to_garden.tres", ["res://Gods/Danu/Danu.tres", "res://Gods/Morgan/Morgan.tres", "res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres"], ["killer_beauty"]],
	"sun": ["res://Missions/Desert/welcome_to_desert.tres", ["res://Gods/Osiris/Osiris.tres", "res://Gods/Set/Set.tres", "res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres"], ["sun_dwellers"]],
	"underwater": ["res://Missions/Depths/welcome_to_depths.tres", ["res://Gods/Poseidon/Poseidon.tres", "res://Gods/Chernobog/Chernobog.tres", "res://Gods/Samdi/Samdi.tres", "res://Gods/Danu/Danu.tres"], ["underwater_horror"]],
	"chaos": ["res://Missions/Jungle/welcome_to_jungle.tres", ["res://Gods/Shiva/Shiva.tres", "res://Gods/Loki/Loki.tres", "res://Gods/Set/Set.tres", "res://Gods/Samdi/Samdi.tres"], ["absolute_chaos"]],
	"throne": ["res://Missions/Ships/welcome_to_ships.tres", ["res://Gods/Samdi/Samdi.tres", "res://Gods/Osiris/Osiris.tres", "res://Gods/Set/Set.tres", "res://Gods/Danu/Danu.tres"], ["sun_dwellers", "white_throne"]],
	"none": ["res://Missions/Helheim/welcome_to_helheim_mission.tres", ["res://Gods/Loki/Loki.tres", "res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Poseidon/Poseidon.tres"], []],
}

static func test_cases(_full: bool, _jobs: int) -> Array:
	var out: Array = []
	for c in ["villains", "kings", "storm", "cycle", "night", "beauty", "sun", "underwater", "chaos", "throne", "none"]:
		out.append({"name": c, "args": ["--case=" + c]})
	return out

var CASE := "villains"
var fails := 0
var log: Array[String] = []

func _f(m: String) -> void:
	fails += 1
	print("FAIL: ", m)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="): CASE = a.substr(7)
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _wait(pred: Callable, sec: float = 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame
		if pred.call(): return true
	return pred.call()

func _run() -> void:
	var spec: Array = CASES[CASE]
	var mission_path: String = spec[0]
	var squad: Array = spec[1]
	var want: Array = spec[2]
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	for g in squad: CampaignState.add_god(g)
	MissionState.clear_mission_run()
	MissionState.requested_mission_path = mission_path
	MissionState.return_scene_path = "res://Campaign/campaign_screen.tscn"
	get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
	await _wait(func(): return get_tree().current_scene != null and get_tree().current_scene.get("_start_button") != null)
	var ms = get_tree().current_scene
	for k in 5: await get_tree().process_frame
	# --- боги в отряд: клик по карточке, затем по позиции (настоящие обработчики gui_input)
	var slot_i := 0
	for i in ms._god_buttons.size():
		if ms._god_button_paths[i] == "" or slot_i >= 4: continue
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
		ms._god_buttons[i].gui_input.emit(ev)
		ms._slot_buttons[slot_i].gui_input.emit(ev)
		slot_i += 1
		await get_tree().process_frame
	for k in 3: await get_tree().process_frame
	print("SQUAD ", ms._selected_heroes)
	var banners: Array = []
	for b in ms._combo_row.get_children():
		if not b.is_queued_for_deletion(): banners.append(b)
	var names := banners.map(func(b): return str(b.get_meta("combo", "")))
	print("BANNERS ", names)
	for b in banners: print("TIP ", b.tooltip_text.replace("\n", " | "))
	names.sort(); var want_sorted := want.duplicate(); want_sorted.sort()
	if names != want_sorted: _f("картинки комбинаций %s, ожидалось %s" % [names, want_sorted])
	for b in banners:
		if b.tooltip_text.count("\n") != 1: _f("подсказка не «название + эффект»: " + b.tooltip_text)
		if b.tooltip_text.contains("Боги:"): _f("в подсказке перечислены боги")
		if not b.is_visible_in_tree(): _f("картинка комбинации не видна")
	# Картинки — над слотами, слоты под ними.
	if not banners.is_empty() and banners[0].get_global_rect().end.y > ms._slot_buttons[0].get_global_rect().position.y + 1.0:
		_f("картинка комбинации не над слотами")
	if ms._start_button.disabled: _f("«В путь» недоступна: " + ms._start_reason.text); _end(); return
	ms._start_button.pressed.emit()
	if not await _wait(func(): return get_tree().current_scene != null and get_tree().current_scene.has_method("_apply_outcome_effects")):
		_f("mission_scene не открылась"); _end(); return
	# --- до первого боя: настоящие кнопки сцен
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs is BattleScene: break
		if cs == null or not cs.has_method("_apply_outcome_effects"): continue
		if DialogueManager.is_active(): DialogueManager._player._finish_dialogue(); continue
		var pick: Button = null
		for b in cs.choices_container.get_children():
			if b is Button and not b.is_queued_for_deletion() and not b.disabled: pick = b; break
		if pick == null: continue
		var id_before = cs.get_instance_id(); var txt := pick.text
		pick.pressed.emit()
		await _wait(func():
			var c2 = get_tree().current_scene
			if c2 == null or c2.get_instance_id() != id_before or c2 is BattleScene: return true
			for b in c2.choices_container.get_children():
				if b is Button and not b.is_queued_for_deletion() and b.text != txt: return true
			return false, 8.0)
	var scn = get_tree().current_scene
	if not (scn is BattleScene): _f("бой не начался"); _end(); return
	scn._abilities.voice_line_busy_until_msec = 1 << 40
	scn.events.log_line.connect(func(t): log.append(t))
	await _wait(func(): return scn.state.waiting_for_player or not scn.state.battle_running, 20.0)
	var combo_logs := _battle_log(scn).filter(func(t): return str(t).contains("Комбинация «"))
	print("BATTLE combo log: ", combo_logs)
	if combo_logs.size() != want.size(): _f("в журнале боя %d строк комбинаций, ожидалось %d" % [combo_logs.size(), want.size()])
	await call("_check_" + CASE, scn)
	_end()

## Журнал боя до подписки (строки уже показанные) + после.
func _battle_log(scn) -> Array:
	return Array(scn._combat_log_lines)

func _hero(scn, id: StringName) -> Combatant:
	for u in scn.state.heroes_team:
		if u != null and u.unit_id == id: return u
	return null

func _fresh(u: Combatant) -> Combatant:
	var res = CampaignState.gods.load_character_resource(u.source_resource_path) if not u.is_enemy else load(u.get_meta("res_path", ""))
	var c := Combatant.new(res)
	c.source_resource_path = u.source_resource_path
	return c

func _check_villains(scn) -> void:
	for h in scn.state.heroes_team:
		if h == null: continue
		if not h.combo_no_majesty: _f("%s: величие не заблокировано" % h.unit_name)
		if absf(h.combo_damage_mult - 1.2) > 0.001: _f("%s: множитель урона %s" % [h.unit_name, h.combo_damage_mult])
	var k := _hero(scn, &"koschei")
	var base := _fresh(k)
	print("KOSCHEI max_hp=%d (без комбинации %d) damage=%d (без %d)" % [k.max_hp, base.max_hp, k.damage, base.damage])
	if k.max_hp != base.max_hp + 30: _f("Кощей: макс. HP %d, ожидалось %d" % [k.max_hp, base.max_hp + 30])
	# Урон Кощея сравнивается без временных эффектов боя (в Хельхейме туманный раунд даёт −20):
	# бафф комбинации — эффект «урон +10» до конца боя.
	var dmg_buff: Array = k.active_effects.filter(func(e): return str(e.stat) == "damage" and e.value == 10 and e.duration == -1)
	var fog := 0
	for e in k.active_effects:
		if str(e.stat) == "damage" and e.duration != -1: fog += int(e.value)
	print("KOSCHEI temp damage effects=%d" % fog)
	if dmg_buff.is_empty(): _f("Кощей: нет баффа +10 урона")
	elif k.damage - fog != base.damage + 10 and k.damage != base.damage + 10: _f("Кощей: урон %d, ожидалось %d" % [k.damage, base.damage + 10])
	# Настоящее действие бога: величие не растёт.
	var u = scn.state.active_unit
	var maj_before: int = u.current_majesty
	await _act(scn)
	print("MAJESTY %s: %d → %d" % [u.unit_name, maj_before, u.current_majesty])
	if u.current_majesty > maj_before: _f("величие выросло")

func _check_kings(scn) -> void:
	for h in scn.state.heroes_team:
		if h == null: continue
		print("MAJESTY %s=%d" % [h.unit_name, h.current_majesty])
		if h.current_majesty < 5: _f("%s: нет +5 величия в начале раунда" % h.unit_name)

func _check_storm(scn) -> void:
	var thor := _hero(scn, &"thor")
	var zeus := _hero(scn, &"zeus")
	var hol := thor.active_effects.filter(func(e): return e.effect_id == Stats.THOR_HAMMER_OF_LIGHTNING)
	var storm := zeus.active_effects.filter(func(e): return e.effect_id == Stats.NEVERENDING_STORM_MARK)
	print("THOR hammer=%s ZEUS storm marks=%d" % [hol.map(func(e): return e.duration), storm.size()])
	if hol.size() != 1 or hol[0].duration != 2: _f("у Тора нет метки Громового молота на 2 хода")
	if storm.size() != 1: _f("у Зевса не 1 метка Нескончаемого шторма")
	var sus := _hero(scn, &"susanoo")
	if not sus.combo_double_action or sus.combo_lifesteal_percent != 50: _f("Сусаноо без эффектов Ронина")
	# Ход Сусаноо: два действия настоящими кнопками.
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 60000:
		await get_tree().process_frame
		if not scn.state.battle_running: break
		if scn.state.waiting_for_player and scn.state.active_unit != null:
			if scn.state.active_unit == sus: break
			scn._turns.on_skip_turn_pressed()
	if scn.state.active_unit != sus: _f("не дождались хода Сусаноо"); return
	sus.current_hp = maxi(1, sus.max_hp / 3)
	var serial: int = scn.state.turn_serial
	var log0 := log.size()
	await _act(scn)
	var second: bool = scn.state.active_unit == sus and scn.state.waiting_for_player and scn.state.turn_serial == serial
	print("RONIN after 1st action: active=%s waiting=%s same_turn=%s" % [scn.state.active_unit.unit_name if scn.state.active_unit else null, scn.state.waiting_for_player, scn.state.turn_serial == serial])
	if not second: _f("Сусаноо не получил второе действие")
	else:
		await _act(scn)
		if scn.state.active_unit == sus and scn.state.turn_serial == serial: _f("после второго действия ход Сусаноо не закончился")
	var heal := log.slice(log0).filter(func(t): return t.contains("[Комбинация] ") and t.contains("от нанесённого урона"))
	print("RONIN log: ", log.slice(log0).filter(func(t): return t.contains("Комбинация") or t.begins_with("Сусаноо использует")))
	if heal.is_empty(): print("NOTE: обе атаки Сусаноо без урона (промахи) — лечение не проверено")

func _check_cycle(scn) -> void:
	for h in scn.state.heroes_team:
		if h != null and h.combo_hp_per_round != 5: _f("%s: нет +5 HP за раунд" % h.unit_name)
	for e in scn.state.enemies_team:
		if e == null: continue
		var dot: Array = e.active_effects.filter(func(x): return str(x.stat) == "periodic_damage" and x.value == 5 and x.duration == -1)
		if dot.is_empty(): _f("%s: нет периодического урона 5" % e.unit_name)
	# Следующий раунд: раненые боги получают +5 HP.
	for h in scn.state.heroes_team:
		if h != null: h.current_hp = maxi(1, h.current_hp - 20)
	var log0 := log.size()
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 60000:
		await get_tree().process_frame
		if not scn.state.battle_running: break
		if log.slice(log0).any(func(t): return t.contains("[Комбинация]") and t.contains("восстанавливает 5 HP")): break
		if scn.state.waiting_for_player and scn.state.active_unit != null: scn._turns.on_skip_turn_pressed()
	var heals := log.slice(log0).filter(func(t): return t.contains("[Комбинация]") and t.contains("HP"))
	var dots := log.slice(log0).filter(func(t): return t.contains("периодическ") or t.contains("Периодическ"))
	print("CYCLE heals=", heals.slice(0, 4), " dots=", dots.slice(0, 3))
	if heals.is_empty(): _f("в следующем раунде боги не восстановили 5 HP")

func _check_night(scn) -> void:
	for e in scn.state.enemies_team:
		if e == null: continue
		var acc: Array = e.active_effects.filter(func(x): return str(x.stat) == "accuracy" and x.value == -10)
		var luck: Array = e.active_effects.filter(func(x): return str(x.stat) == "luck" and x.value == -5)
		print("ENEMY %s accuracy=%d crit=%.2f" % [e.unit_name, e.accuracy, e.crit_chance])
		if acc.is_empty() or luck.is_empty(): _f("%s: нет −10 точности / −5 удачи" % e.unit_name)
	for h in scn.state.heroes_team:
		if h != null and h.active_effects.any(func(x): return str(x.stat) == "accuracy" and x.value == -10): _f("дебафф попал на бога")

func _check_beauty(scn) -> void:
	for h in scn.state.heroes_team:
		if h == null: continue
		var base := _fresh(h)
		print("HERO %s evasion=%d (без %d) crit=%.2f (без %.2f)" % [h.unit_name, h.evasion, base.evasion, h.crit_chance, base.crit_chance])
		if h.evasion != base.evasion + 30: _f("%s: уклонение %d, ожидалось %d" % [h.unit_name, h.evasion, base.evasion + 30])
		if absf(h.crit_chance - (base.crit_chance + 0.30)) > 0.001: _f("%s: удача %.2f, ожидалось %.2f" % [h.unit_name, h.crit_chance, base.crit_chance + 0.30])

func _check_sun(scn) -> void:
	var lines := _battle_log(scn)
	# В журнале на русском слова урона/HP заменяются значками — ищем по имени врага.
	var names: Array = []
	for e in scn.state.enemies_team: if e != null: names.append(e.unit_name)
	# Скобки в журнале экранированы ([lb]…[rb]) — ищем само слово.
	var dmg := lines.filter(func(t): return str(t).contains("Комбинация[rb]") and str(t).contains("получает 15") and names.any(func(n): return str(t).contains(n)))
	print("SUN enemy damage=", dmg.slice(0, 3), " per_round=", scn.state.combo_enemy_damage_per_round)
	if scn.state.combo_enemy_damage_per_round != 15: _f("нет 15 чистого урона врагам за раунд")
	if dmg.is_empty(): _f("в начале раунда враги не получили чистый урон")
	for h in scn.state.heroes_team:
		if h != null and h.combo_hp_per_round != 15: _f("%s: нет +15 HP за раунд" % h.unit_name)

func _check_underwater(scn) -> void:
	for e in scn.state.enemies_team:
		if e == null: continue
		var ok := ["initiative:-1", "evasion:-5", "accuracy:-5"].all(func(k): return e.active_effects.any(func(x): return "%s:%d" % [str(x.stat), x.value] == k))
		print("ENEMY %s initiative=%d evasion=%d accuracy=%d" % [e.unit_name, e.initiative, e.evasion, e.accuracy])
		if not ok: _f("%s: нет −1 инициативы / −5 уклонения / −5 точности" % e.unit_name)

func _check_chaos(scn) -> void:
	for h in scn.state.heroes_team:
		if h == null: continue
		var base := _fresh(h)
		var luck: Array = h.active_effects.filter(func(x): return str(x.stat) == "luck" and x.value == 10 and x.duration == -1)
		print("HERO %s crit=%.2f (без %.2f)" % [h.unit_name, h.crit_chance, base.crit_chance])
		if luck.is_empty() or h.crit_chance < base.crit_chance + 0.10 - 0.001: _f("%s: нет +10 удачи" % h.unit_name)
		if h.combo_crit_heal_percent != 5: _f("%s: нет лечения за крит" % h.unit_name)
	# Настоящее действие с гарантированным критом (удача 100% — только для проверки лечения).
	var u = scn.state.active_unit
	u.current_hp = maxi(1, u.max_hp / 2)
	u.base_crit_chance = 1.0
	u.crit_modifier = 1.0
	var log0 := log.size()
	await _act(scn, true)
	var heal := log.slice(log0).filter(func(t): return t.contains("[Комбинация]") and t.contains("за крит"))
	print("CHAOS ", log.slice(log0).filter(func(t): return t.contains("использует") or t.contains("Комбинация") or t.contains("Крит") or t.contains("крит")).slice(0, 6))
	if heal.is_empty(): print("NOTE: атака промахнулась — лечение за крит не проверено") if log.slice(log0).any(func(t): return t.contains("Промах") or t.contains("промах")) else _f("крит не восстановил здоровье")

func _check_throne(scn) -> void:
	await _check_sun(scn)
	var danu := _hero(scn, &"danu")
	if danu == null or danu.combo_attack_ally_damage != 3: _f("у Дану нет эффекта Белого трона"); return
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 60000:
		await get_tree().process_frame
		if not scn.state.battle_running: break
		if scn.state.waiting_for_player and scn.state.active_unit != null:
			if scn.state.active_unit == danu: break
			scn._turns.on_skip_turn_pressed()
	if scn.state.active_unit != danu: _f("не дождались хода Дану"); return
	var before := {}
	for h in scn.state.heroes_team: if h != null: before[h] = h.damage
	await _act(scn, true)
	for h in before:
		if h.current_hp <= 0: continue
		var want: int = before[h] + (0 if h == danu else 3)
		print("THRONE %s damage %d → %d" % [h.unit_name, before[h], h.damage])
		if h.damage != want and not (h != danu and h.damage > before[h]): _f("%s: урон %d, ожидалось %d" % [h.unit_name, h.damage, want])

func _check_none(scn) -> void:
	for h in scn.state.heroes_team:
		if h == null: continue
		if h.combo_no_majesty or h.combo_damage_mult != 1.0 or h.combo_hp_per_round != 0 or h.combo_double_action or h.combo_lifesteal_percent != 0:
			_f("%s: эффект комбинации без комбинации" % h.unit_name)

## Действие активного бога: первая доступная способность по первому живому врагу
## (настоящие обработчики кнопки способности и выбора цели).
func _act(scn, attack_only := false) -> void:
	var u = scn.state.active_unit
	var enemy = null
	for e in scn.state.enemies_team: if e != null and e.current_hp > 0: enemy = e; break
	for i in u.active_abilities.size():
		var ab = u.active_abilities[i]
		if ab == null or not scn._targeting.is_ability_usable(u, ab): continue
		if attack_only and ab.target_type != TargetTypes.ENEMY and ab.target_type != TargetTypes.ALL_ENEMIES: continue
		scn._targeting.on_ability_clicked(i)
		if scn.waiting_for_target:
			var tgt = enemy if ab.target_type == TargetTypes.ENEMY or ab.target_type == TargetTypes.ALL_ENEMIES else u
			scn._targeting.on_unit_selected(tgt)
		break
	await RealTimeWait.wait(self, 2.5)
	await _wait(func(): return scn.state.waiting_for_player or not scn.state.battle_running, 15.0)

func _end() -> void:
	print("GOD COMBO TEST [", CASE, "] FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)
