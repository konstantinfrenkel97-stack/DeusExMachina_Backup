extends Node
## Код-ревью «Сцена как склад сервисов»: зависимости модулей боя — явные.
##
## Статическая проверка исходников (без запуска боя, доли секунды):
##  1. Модуль обращается к другим модулям только через объявленные в начале файла
##     зависимости (`var _effects: BattleEffects: get: return _scene.effects`). Прямое
##     `_scene.<модуль>` в коде — ошибка: зависимость спряталась бы в теле функции.
##  2. Модули логики боя (способности, эффекты, пассивки, марки, локации, построение, события
##     бойцов, итог боя, старт боя, ИИ, обработчики маркеров) не зависят от модулей экрана
##     (HUD, панель информации, меню, поле со спрайтами, презентер, выбор цели, панель
##     заклинаний) и берут у сцены только её небольшой общий API (SCENE_API). Поэтому логика
##     идёт и без экрана — бот баланса гоняет её тысячами боёв.

const MODULE_FIELDS := ["events", "effects", "formation", "marks", "locations", "_unit_events", "_passives",
	"_abilities", "_outcome", "_turns", "_targeting", "_spells", "_hud", "_info", "_ai", "_menus", "_field",
	"_start", "_presenter"]
const UI_MODULES := ["_targeting", "_spells", "_hud", "_info", "_menus", "_field", "_presenter"]
## Что логика может брать у сцены напрямую: состояние боя, уведомление об изменении бойцов,
## ожидание с учётом паузы и скорости боя, дерево сцен (смена сцены в конце боя).
const SCENE_API := ["state", "notify_units_changed", "battle_wait", "wait_while_paused", "is_inside_tree", "get_tree"]
const LOGIC_FILES := ["res://Battle/battle_abilities.gd", "res://Battle/battle_passives.gd", "res://battle_effects.gd",
	"res://battle_marks.gd", "res://battle_locations.gd", "res://Battle/battle_formation.gd",
	"res://Battle/battle_unit_events.gd", "res://Battle/battle_outcome.gd", "res://Battle/battle_start.gd",
	"res://Battle/battle_ai.gd", "res://Battle/Markers/marker_handler_group.gd"]
## Модули экрана и оркестратор ходов: им можно брать узлы и поля сцены (это и есть экран).
const VIEW_FILES := ["res://Battle/battle_turns.gd", "res://Battle/battle_targeting.gd", "res://Battle/battle_spells.gd",
	"res://Battle/battle_hud.gd", "res://Battle/battle_unit_info.gd", "res://Battle/battle_menus.gd",
	"res://Battle/battle_field.gd", "res://Battle/battle_presenter.gd"]

var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready() -> void:
	var logic: Array = LOGIC_FILES.duplicate()
	for f in DirAccess.get_files_at("res://Battle/Markers"):
		if f.ends_with(".gd"): logic.append("res://Battle/Markers/" + f)
	var checked := 0
	for path in logic + VIEW_FILES:
		if not FileAccess.file_exists(path): _f("нет файла " + path); continue
		checked += 1
		_check(path, logic.has(path))
	# Каждый модуль сцены — в одном из списков (новый модуль не проскочит мимо проверки).
	for f in DirAccess.get_files_at("res://Battle"):
		var p := "res://Battle/" + f
		if f.ends_with(".gd") and FileAccess.get_file_as_string(p).contains("var _scene: BattleScene") \
				and not logic.has(p) and not VIEW_FILES.has(p):
			_f("%s: модуль сцены не отнесён ни к логике, ни к экрану" % p)
	print("модулей проверено: %d" % checked)
	print("MODULE DEPENDENCIES TEST FAILS=", fails)
	get_tree().quit(0)

func _check(path: String, is_logic: bool) -> void:
	var getter := RegEx.create_from_string('^\\s*get: return _scene\\.(\\w+)\\s*$')
	var use := RegEx.create_from_string('\\b_scene\\.(\\w+)')
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for i in lines.size():
		var line: String = lines[i]
		var code := line.split("#")[0] if not line.strip_edges().begins_with("##") else ""
		var g := getter.search(code)
		if g:
			var dep := g.get_string(1)
			if is_logic and UI_MODULES.has(dep):
				_f("%s:%d: логика боя зависит от модуля экрана %s" % [path.trim_prefix("res://"), i + 1, dep])
			continue
		for m in use.search_all(code):
			var name := m.get_string(1)
			if MODULE_FIELDS.has(name):
				_f("%s:%d: обращение к модулю _scene.%s в обход объявленных зависимостей" % [path.trim_prefix("res://"), i + 1, name])
			elif is_logic and not SCENE_API.has(name):
				_f("%s:%d: логика боя берёт у сцены %s — не входит в SCENE_API" % [path.trim_prefix("res://"), i + 1, name])
