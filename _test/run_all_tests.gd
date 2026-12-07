extends Node
## Прогон ВСЕХ тестов одной командой (код-ревью п.20).
##
## Каждый тест — отдельная сцена в _test/, работающая на настоящих данных игры
## (настоящие миссии, бои, диалоги). Раннер запускает каждую сцену отдельным процессом
## Godot (тесты меняют сцены и закрывают игру сами — в одном процессе их не совместить),
## ждёт завершения с таймаутом, читает журнал и печатает сводку.
##
## Windows:  Tools\run_tests.bat            (или ..\Godot\Godot_v4.6.3-stable_win64_console.exe --path . res://_test/run_all_tests.tscn)
## Linux:    Tools/run_tests.sh
## Аргументы после «--»:
##   --full          добавить долгий полный прогон кампании (real_flow_test, ~15+ минут)
##   --only=имя      только тесты, в имени которых есть эта подстрока
##   --render=opengl3  драйвер отрисовки для дочерних процессов (по умолчанию как у Godot)
##
## Итог теста:
##   провал  — строка «FAIL…», «FAILS=N» с N > 0, «HAS_FAILURES», таймаут или падение без итога;
##   пройден — «FAILS=0» / «ALL_TESTS_PASSED», либо тест завершился сам без строк «FAIL».
## Код выхода раннера: 0 — всё пройдено, 1 — есть провалы.

const DEFAULT_TIMEOUT_SEC := 300.0
const GODS_WITH_LOCATIONS := ["Chernobog/Chernobog", "Danu/Danu", "Hades/Hades", "Koschei/Koschei",
	"Loki/Loki", "Morgan/Morgan", "Odin/Odin", "Osiris/Osiris", "Poseidon/Poseidon", "Samdi/Samdi",
	"Set/Set", "Shiva/Shiva", "Susanoo/Susanoo", "Thor/thor", "Zeus/zeus"]
## Сцены в _test/, которые не тесты (утилиты для скриншотов), сам раннер и эталон способностей
## (ability_golden_test запускается вручную с --record/--compare вокруг рефакторинга).
## miss_effects_test сравнивает со снимком старого кода (_test/old_battle_abilities.gd), который
## больше не собирается с текущим BattleAbilities, — устарел, уходит вместе со снимком (п.2).
const NOT_TESTS := ["run_all_tests", "dialogue_shot", "squad_help_shot", "ability_golden_test", "miss_effects_test"]
## Тесты, которым нужны аргументы, или долгие.
const LONG_TESTS := ["real_flow_test"]

var _fails := 0
var _results: Array = []

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _cases(full: bool, only: String) -> Array:
	var cases: Array = []
	var dir := DirAccess.open("res://_test")
	var files: Array = Array(dir.get_files())
	files.sort()
	for f in files:
		if not f.ends_with(".tscn"):
			continue
		var name: String = f.get_basename()
		if NOT_TESTS.has(name):
			continue
		if LONG_TESTS.has(name) and not full:
			continue
		if name == "nemesis_dialogue_test":
			cases.append_array(_nemesis_cases("res://_test/" + f))
			continue
		if name == "god_hub_test":
			for g in GODS_WITH_LOCATIONS:
				cases.append({"name": "god_hub_test[%s]" % g.get_file(), "scene": "res://_test/" + f,
					"args": ["--god=res://Gods/%s.tres" % g, "--auto"]})
			continue
		var timeout := DEFAULT_TIMEOUT_SEC * (6.0 if LONG_TESTS.has(name) else 1.0)
		cases.append({"name": name, "scene": "res://_test/" + f, "args": [], "timeout": timeout})
	if only != "":
		cases = cases.filter(func(c): return str(c["name"]).contains(only))
	return cases

## Немезис-диалог проверяется у каждого бога, у которого он уже написан (есть строка
## nemesis_1): бог и миссия 3 его локации берутся из настоящих данных — из файла диалога.
func _nemesis_cases(scene: String) -> Array:
	var out: Array = []
	for g in GODS_WITH_LOCATIONS:
		var folder: String = g.get_base_dir()
		var path := "res://Dialogues/Gods_dialogue/%s_dialogue_1.tres" % folder
		if not FileAccess.file_exists(path):
			continue
		var text := FileAccess.get_file_as_string(path)
		if not text.contains("line_id = \"nemesis_1\""):
			continue
		var m := RegEx.create_from_string("id=\"nemesis_choice\"\\][\\s\\S]*?required_mission_path = \"([^\"]+)\"").search(text)
		if m == null:
			continue
		out.append({"name": "nemesis_dialogue_test[%s]" % g.get_file(), "scene": scene,
			"args": ["--god=res://Gods/%s.tres" % g, "--mission=" + m.get_string(1)]})
	return out

func _run() -> void:
	var full := false
	var only := ""
	var render := ""
	for a in OS.get_cmdline_user_args():
		if a == "--full": full = true
		elif a.begins_with("--only="): only = a.substr(7)
		elif a.begins_with("--render="): render = a.substr(9)
	var exe := OS.get_executable_path()
	var project := ProjectSettings.globalize_path("res://")
	var log_dir := ProjectSettings.globalize_path("user://test_logs")
	DirAccess.make_dir_recursive_absolute(log_dir)
	var cases := _cases(full, only)
	print("=== Тестов: %d (журналы: %s) ===" % [cases.size(), log_dir])
	var t_all := Time.get_ticks_msec()
	for c in cases:
		var log_path: String = log_dir.path_join(str(c["name"]).replace("[", "_").replace("]", "").replace("/", "_") + ".log")
		if FileAccess.file_exists(log_path):
			DirAccess.remove_absolute(log_path)
		var args: PackedStringArray = ["--path", project, "--log-file", log_path]
		if render != "":
			args.append_array(["--rendering-driver", render])
		args.append(str(c["scene"]))
		if not (c["args"] as Array).is_empty():
			args.append("--")
			for a in c["args"]: args.append(str(a))
		var t0 := Time.get_ticks_msec()
		var pid := OS.create_process(exe, args)
		var timeout_ms := int(float(c.get("timeout", DEFAULT_TIMEOUT_SEC)) * 1000.0)
		var timed_out := false
		while pid > 0 and OS.is_process_running(pid):
			if Time.get_ticks_msec() - t0 > timeout_ms:
				OS.kill(pid)
				timed_out = true
				break
			OS.delay_msec(200)
		var secs := (Time.get_ticks_msec() - t0) / 1000.0
		var verdict := _judge(log_path, timed_out, pid)
		_results.append([c["name"], verdict[0], verdict[1], secs])
		if not verdict[0]:
			_fails += 1
		print("%s  %-34s %5.1f c  %s" % ["ПРОЙДЕН" if verdict[0] else "ПРОВАЛ ", c["name"], secs, verdict[1]])
	print("=== Итог: пройдено %d из %d, провалов %d, время %.0f с ===" % [cases.size() - _fails, cases.size(), _fails, (Time.get_ticks_msec() - t_all) / 1000.0])
	if _fails > 0:
		print("Подробности — в журналах: " + log_dir)
	get_tree().quit(1 if _fails > 0 else 0)

## [пройден?, пояснение]
func _judge(log_path: String, timed_out: bool, pid: int) -> Array:
	if pid <= 0:
		return [false, "не удалось запустить Godot"]
	var text := FileAccess.get_file_as_string(log_path) if FileAccess.file_exists(log_path) else ""
	var fail_lines: Array = []
	var marker := ""
	var script_errors := 0
	var re := RegEx.create_from_string("(?i)\\bFAILS?=\\s*(\\d+)")
	for line in text.split("\n"):
		var l := line.strip_edges()
		if l.begins_with("FAIL"):
			fail_lines.append(l)
		if l.begins_with("SCRIPT ERROR"):
			script_errors += 1
			# Скрипт теста или игры не собрался — тест не проверял ничего, это провал.
			if l.contains("Parse Error") or l.contains("Compile Error"):
				fail_lines.append(l)
		if l.contains("ALL_TESTS_PASSED"):
			marker = "FAILS=0"
		if l.contains("HAS_FAILURES"):
			fail_lines.append(l)
		var m := re.search(l)
		if m != null:
			marker = "FAILS=" + m.get_string(1)
	var note := "" if script_errors == 0 else " (ошибок скриптов: %d)" % script_errors
	if timed_out:
		return [false, "таймаут" + note]
	if marker != "" and marker != "FAILS=0":
		return [false, marker + (" — " + str(fail_lines[0]) if not fail_lines.is_empty() else "") + note]
	if not fail_lines.is_empty():
		return [false, str(fail_lines[0]).left(120) + note]
	if text.strip_edges() == "":
		return [false, "пустой журнал (тест упал при запуске?)"]
	if marker == "":
		return [true, "без итоговой строки" + note]
	return [true, marker + note]
