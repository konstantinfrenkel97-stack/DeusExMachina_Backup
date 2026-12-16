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
##   --full          real_flow_test прогоняет ВСЕ выборы всех сцен (--all, ~12 мин), а не по
##                   одному на каждый вид исхода (по умолчанию, ~2 мин; данные каждого исхода
##                   при этом проверяет mission_data_test за секунды)
##   --only=имя      только тесты, в имени которых есть эта подстрока
##   --render=opengl3  драйвер отрисовки для дочерних процессов (по умолчанию как у Godot)
##   --jobs=N        сколько тестов идёт одновременно (по умолчанию — число ядер; на Windows 1).
##                   Каждый параллельный процесс получает СВОЮ папку данных пользователя
##                   (XDG_DATA_HOME) с копией settings.cfg, поэтому тесты, которые пишут
##                   настройки и сохранения, не мешают друг другу. В --full real_flow_test
##                   делится на N частей (--shard=i/N) и тоже идёт параллельно.
##
## Итог теста:
##   провал  — строка «FAIL…», «FAILS=N» с N > 0, «HAS_FAILURES», таймаут или падение без итога;
##   пройден — «FAILS=0» / «ALL_TESTS_PASSED», либо тест завершился сам без строк «FAIL».
## Код выхода раннера: 0 — всё пройдено, 1 — есть провалы.

const DEFAULT_TIMEOUT_SEC := 300.0
const GODS_WITH_LOCATIONS := ["Chernobog/Chernobog", "Danu/Danu", "Hades/Hades", "Koschei/Koschei",
	"Loki/Loki", "Morgan/Morgan", "Odin/Odin", "Osiris/Osiris", "Poseidon/Poseidon", "Samdi/Samdi",
	"Set/Set", "Shiva/Shiva", "Susanoo/Susanoo", "Thor/thor", "Zeus/zeus"]
## Сцены в _test/, которые не тесты (утилиты для скриншотов) и сам раннер.
const NOT_TESTS := ["run_all_tests", "dialogue_shot", "squad_help_shot", "ui_snapshot"]
## Эталоны поведения (без аргументов сравнивают с хэшами в _test/data/golden/): идут в каждом
## прогоне, им нужно больше времени (~6 мин каждый).
const GOLDEN_TESTS := ["ability_golden_test", "ai_golden_test"]
## Тесты, которым нужны аргументы, или долгие.
const LONG_TESTS := ["real_flow_test"]

var _fails := 0
var _results: Array = []
var _jobs := 1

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
		if name == "nemesis_dialogue_test":
			cases.append_array(_nemesis_cases("res://_test/" + f))
			continue
		if name == "god_hub_test":
			for g in GODS_WITH_LOCATIONS:
				cases.append({"name": "god_hub_test[%s]" % g.get_file(), "scene": "res://_test/" + f,
					"args": ["--god=res://Gods/%s.tres" % g, "--auto"]})
			continue
		var timeout := DEFAULT_TIMEOUT_SEC * (6.0 if LONG_TESTS.has(name) or GOLDEN_TESTS.has(name) else 1.0)
		if name == "real_flow_test" and _jobs > 1:
			for i in _jobs:
				var shard_args := ["--shard=%d/%d" % [i, _jobs]]
				if full: shard_args.append("--all")
				cases.append({"name": "real_flow_test[%d/%d]" % [i, _jobs], "scene": "res://_test/" + f,
					"args": shard_args, "timeout": timeout})
			continue
		var case_args: Array = []
		# ИИ-эталон: по одному бою на врага в обычном прогоне, все три — в --full.
		if name == "ai_golden_test" and not full: case_args = ["--seeds=1"]
		cases.append({"name": name, "scene": "res://_test/" + f, "args": case_args, "timeout": timeout})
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
	_jobs = 1 if OS.get_name() == "Windows" else maxi(1, OS.get_processor_count())
	for a in OS.get_cmdline_user_args():
		if a == "--full": full = true
		elif a.begins_with("--only="): only = a.substr(7)
		elif a.begins_with("--render="): render = a.substr(9)
		elif a.begins_with("--jobs="): _jobs = maxi(1, int(a.substr(7)))
	if OS.get_name() == "Windows" and _jobs > 1:
		print("На Windows тесты идут по одному: отдельную папку данных процессу там не задать.")
		_jobs = 1
	var exe := OS.get_executable_path()
	var project := ProjectSettings.globalize_path("res://")
	var log_dir := ProjectSettings.globalize_path("user://test_logs")
	DirAccess.make_dir_recursive_absolute(log_dir)
	var cases := _cases(full, only)
	# Долгие — первыми, чтобы параллельный прогон не заканчивался одним длинным хвостом.
	cases.sort_custom(func(a, b): return float(a.get("timeout", DEFAULT_TIMEOUT_SEC)) > float(b.get("timeout", DEFAULT_TIMEOUT_SEC)))
	print("=== Тестов: %d, одновременно: %d (журналы: %s) ===" % [cases.size(), _jobs, log_dir])
	var t_all := Time.get_ticks_msec()
	var slots: Array = []  # на слот: {"case", "pid", "t0", "log"} или null
	for k in _jobs: slots.append(null)
	var next := 0
	while next < cases.size() or slots.any(func(x): return x != null):
		for k in _jobs:
			var run = slots[k]
			if run != null:
				var elapsed: int = Time.get_ticks_msec() - int(run.t0)
				var timeout_ms := int(float(run.case.get("timeout", DEFAULT_TIMEOUT_SEC)) * 1000.0)
				var timed_out := false
				if int(run.pid) > 0 and OS.is_process_running(int(run.pid)):
					if elapsed <= timeout_ms:
						continue
					OS.kill(int(run.pid))
					timed_out = true
				_finish(run, timed_out, elapsed / 1000.0)
				slots[k] = null
			if next < cases.size():
				slots[k] = _start(cases[next], k, exe, project, log_dir, render)
				next += 1
		OS.delay_msec(200)
	print("=== Итог: пройдено %d из %d, провалов %d, время %.0f с ===" % [cases.size() - _fails, cases.size(), _fails, (Time.get_ticks_msec() - t_all) / 1000.0])
	if _fails > 0:
		print("Подробности — в журналах: " + log_dir)
	get_tree().quit(1 if _fails > 0 else 0)


func _start(c: Dictionary, slot: int, exe: String, project: String, log_dir: String, render: String) -> Dictionary:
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
	var pid := -1
	if _jobs > 1:
		# Своя папка данных пользователя на слот: настройки и сохранения одного теста не
		# видны соседнему. Начальные настройки — копия настоящих (язык, громкость…).
		var data_home := log_dir.path_join("slot_%d" % slot)
		var user_dir := data_home.path_join("godot/app_userdata").path_join(ProjectSettings.get_setting("application/config/name"))
		DirAccess.make_dir_recursive_absolute(user_dir)
		var settings_src := ProjectSettings.globalize_path("user://settings.cfg")
		if FileAccess.file_exists(settings_src):
			DirAccess.copy_absolute(settings_src, user_dir.path_join("settings.cfg"))
		var env_args: PackedStringArray = ["XDG_DATA_HOME=" + data_home, exe]
		env_args.append_array(args)
		pid = OS.create_process("/usr/bin/env", env_args)
	else:
		pid = OS.create_process(exe, args)
	return {"case": c, "pid": pid, "t0": Time.get_ticks_msec(), "log": log_path}


func _finish(run: Dictionary, timed_out: bool, secs: float) -> void:
	var verdict := _judge(str(run.log), timed_out, int(run.pid))
	_results.append([run.case["name"], verdict[0], verdict[1], secs])
	if not verdict[0]:
		_fails += 1
	print("%s  %-34s %5.1f c  %s" % ["ПРОЙДЕН" if verdict[0] else "ПРОВАЛ ", run.case["name"], secs, verdict[1]])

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
