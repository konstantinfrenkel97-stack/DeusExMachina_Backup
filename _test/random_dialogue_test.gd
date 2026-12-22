extends Node
## Случайные диалоги богов на «Передышке» (RandomDialoguePool) — реальный путь:
## новая кампания → настоящая миссия «Добро пожаловать в Хельхейм» через
## MissionState.start_mission → настоящие кнопки mission_scene; первая сцена ведёт в
## настоящий battle_scene (бой завершается штатной победой BattleOutcome.end_battle(true)) →
## «Передышка» (helheim_respite.tres): кнопка выбора → «Продолжить».
## Шанс 1/3 бросает сама игра (randf() в RandomDialoguePool.roll); тест лишь подбирает
## зерно ГСЧ перед нажатием «Продолжить», чтобы нужный исход броска выпал наверняка.
## Прогоны:
##   pair   — в отряде Тор+Шива и Осирис+Один, бросок удачный → звучит ОДИН из их диалогов,
##            реплики по очереди, Тор/Осирис слева, собеседник справа; после — следующая сцена.
##   miss   — тот же отряд, бросок неудачный → диалога нет, миссия идёт дальше.
##   dead   — Тор+Шива, но Шива пал (0 HP) после боя → диалога нет при удачном броске.
##   nopair — в отряде нет ни одной пары из пула → диалога нет при удачном броске.
## Дополнительно (не реальный путь): повтор за миссию исключён — candidates() с
## played_random_dialogues; ключ сохранения played_random_dialogues переживает to/from_save_dict.

const MISSION := "res://Missions/Helheim/welcome_to_helheim_mission.tres"
const RESPITE := "res://Scenes/HelheimScenes/helheim_respite.tres"

static func test_cases(_full: bool, _jobs: int) -> Array:
	return [
		{"name": "pair", "args": ["--mode=pair"]},
		{"name": "miss", "args": ["--mode=miss"]},
		{"name": "dead", "args": ["--mode=dead"]},
		{"name": "nopair", "args": ["--mode=nopair"]},
	]

var MODE := "pair"
var fails := 0

func _f(m: String) -> void:
	fails += 1
	print("FAIL: ", m)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="): MODE = a.substr(7)
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _wait(pred: Callable, sec: float = 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame
		if pred.call(): return true
	return pred.call()

func _squad() -> Array[String]:
	var s: Array[String] = []
	match MODE:
		"pair", "miss": s.assign(["res://Gods/Thor/thor.tres", "res://Gods/Shiva/Shiva.tres", "res://Gods/Osiris/Osiris.tres", "res://Gods/Odin/Odin.tres"])
		"dead": s.assign(["res://Gods/Thor/thor.tres", "res://Gods/Shiva/Shiva.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Poseidon/Poseidon.tres"])
		_: s.assign(["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"])
	return s

func _buttons(cs) -> Array:
	var out := []
	for b in cs.choices_container.get_children():
		if b is Button and not b.is_queued_for_deletion() and not b.disabled: out.append(b)
	return out

## Зерно, при котором ПЕРВЫЙ randf() даёт нужный исход броска шанса.
func _seed_for(want_hit: bool, chance: float) -> int:
	for k in 1000:
		seed(7000 + k)
		if (randf() < chance) == want_hit: return 7000 + k
	return 7000

func _run() -> void:
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	var squad := _squad()
	for g in squad: CampaignState.add_god(g)
	MissionState.clear_mission_run()
	MissionState.run.heroes = squad.duplicate(); MissionState.run.heroes_set = true
	CombatManager.battle.heroes = squad.duplicate()
	var pool := RandomDialoguePool.load_pool()
	print("POOL dialogues=", pool.dialogues.size(), " chance=", pool.chance)
	if not MissionState.start_mission(load(MISSION), squad):
		_f("миссия не стартовала"); _end(); return
	get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
	# --- до «Передышки»: настоящие кнопки, настоящий бой
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs == null: continue
		if cs is BattleScene:
			for k in 20: await get_tree().process_frame
			if not is_instance_valid(cs) or get_tree().current_scene != cs: continue
			if not cs.state.battle_ending:
				print("BATTLE won (штатный end_battle(true))")
				cs._outcome.end_battle(true)
			await _wait(func(): return not (get_tree().current_scene is BattleScene), 10.0)
			continue
		if not cs.has_method("_apply_outcome_effects"): continue
		if MissionState.run.scene != null and MissionState.run.scene.resource_path == RESPITE and _buttons(cs).size() > 0 and _buttons(cs)[0].text != "Продолжить":
			break
		var bs := _buttons(cs)
		if bs.is_empty(): continue
		var id_before = cs.get_instance_id()
		var txt: String = bs[0].text
		bs[0].pressed.emit()
		await _wait(func():
			var c2 = get_tree().current_scene
			if c2 == null or c2.get_instance_id() != id_before: return true
			for b in _buttons(c2): if b.text != txt: return true
			return false, 8.0)
	var ms = get_tree().current_scene
	if MissionState.run.scene == null or MissionState.run.scene.resource_path != RESPITE:
		_f("не дошли до «Передышки»"); _end(); return
	print("SCENE ", RESPITE.get_file(), " index=", MissionState.run.scene_index)
	if MODE == "dead":
		CampaignState.gods.set_god_current_hp("res://Gods/Shiva/Shiva.tres", 0, CampaignState.gods.get_god_max_hp("res://Gods/Shiva/Shiva.tres"))
		print("DEAD Shiva hp=", CampaignState.gods.get_god_current_hp("res://Gods/Shiva/Shiva.tres"))
	# --- выбор на передышке → «Продолжить» (здесь применяются награды и бросается шанс)
	var first: Button = _buttons(ms)[1]  # «Продумать стратегию» — без лечения, чтобы павший остался павшим
	print("CHOICE ", first.text)
	first.pressed.emit()
	await _wait(func(): return _buttons(ms).any(func(b): return b.text == "Продолжить"))
	var cont: Button = null
	for b in _buttons(ms): if b.text == "Продолжить": cont = b
	if cont == null: _f("нет кнопки «Продолжить»"); _end(); return
	var idx_before: int = MissionState.run.scene_index
	seed(_seed_for(MODE != "miss", pool.chance))
	cont.pressed.emit()
	await _wait(func(): return DialogueManager.is_active() or MissionState.run.scene_index != idx_before, 5.0)
	var want := MODE == "pair"
	print("DIALOGUE active=", DialogueManager.is_active(), " played=", MissionState.run.played_random_dialogues)
	if want != DialogueManager.is_active():
		_f("диалог %s, ожидалось %s" % ["звучит" if DialogueManager.is_active() else "не звучит", "звучит" if want else "не звучит"])
	if DialogueManager.is_active():
		var p = DialogueManager._player
		var d: RandomDialogue = p._dialogue
		var file: String = d.resource_path.get_file()
		if not ["thor_shiva.tres", "osiris_odin.tres"].has(file): _f("неподходящий диалог " + file)
		if MissionState.run.played_random_dialogues.size() != 1: _f("в played_random_dialogues не 1 диалог")
		if _buttons(ms).size() > 0: _f("кнопки сцены активны во время диалога")
		if MissionState.run.scene_index != idx_before: _f("миссия ушла дальше, не дождавшись конца диалога")
		var shown := 0
		var first_god: String = d.lines[0].speaker_name
		for i in 200:
			await get_tree().process_frame
			if not DialogueManager.is_active(): break
			var line = p._get_current_line()
			if line == null: continue
			shown += 1
			var on_right: bool = p._get_effective_mirror_layout(line, p._get_speaker_profile(line))
			if (line.speaker_name == first_god) == on_right: _f("сторона портрета: %s справа=%s" % [line.speaker_name, on_right])
			if shown <= 4 or not DialogueManager.is_active():
				print("LINE ", p.speaker_label.text, " | ", p.body_label.text.left(70), " | portrait=", p.portrait_rect.texture != null, " right=", on_right)
			# клик мышью по окну диалога — настоящий обработчик _input проигрывателя
			var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
			ev.position = p.body_label.get_global_rect().get_center()
			p._input(ev)
			for k in 2: await get_tree().process_frame
		print("DIALOGUE ", file, " lines shown=", shown, " of ", d.lines.size())
		if shown != d.lines.size(): _f("показано %d реплик из %d" % [shown, d.lines.size()])
	# --- миссия продолжается
	var moved := await _wait(func(): return MissionState.run.scene_index != idx_before, 8.0)
	print("NEXT scene_index=", MissionState.run.scene_index, " scene=", MissionState.run.scene.resource_path.get_file() if MissionState.run.scene else "null")
	if not moved: _f("миссия не перешла к следующей сцене")
	# --- дополнения (не реальный путь)
	if MODE == "pair":
		var alive: Array[String] = squad.duplicate()
		var played: Array[String] = MissionState.run.played_random_dialogues.duplicate()
		var left := pool.candidates(alive, played).map(func(x): return x.resource_path.get_file())
		print("CANDIDATES after play=", left)
		if left.size() != 1 or played.has("res://Dialogues/Random/" + str(left[0])): _f("повтор за миссию не исключён")
		var back := MissionRun.from_save_dict(MissionState.run.to_save_dict())
		if back.played_random_dialogues != MissionState.run.played_random_dialogues: _f("played_random_dialogues не сохраняется")
	_end()

func _end() -> void:
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	print("RANDOM DIALOGUE TEST [", MODE, "] FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)
