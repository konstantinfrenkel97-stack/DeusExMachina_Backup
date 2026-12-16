extends RefCounted
class_name AbilityMarkerHandlers

## Уникальные механики способностей по ability_marker (код-ревью п.1).
##
## Раньше все они были ветками `if ability.ability_marker == "..."` внутри одной огромной
## BattleAbilities._use_ability(). Теперь у каждой механики свой метод, а _use_ability()
## в нужной точке цикла по целям вызывает dispatch(фаза, контекст) — выполняется только
## обработчик маркера этой способности (у способности ровно один маркер).
##
## Фазы (порядок внутри цикла по целям сохранён как был):
##   before_targets — один раз до цикла по целям;
##   post_hit      — сразу после урона/эффектов по цели;
##   post_majesty  — после стандартного DoT, self-эффектов и начисления величия;
##   post_stars    — после проверки «Молота молний» Тора (бывший блок «Звёзд» и далее);
##   damage_bonus / damage_pure / damage_scaling / damage_fate — модификаторы урона
##                   при попадании, в тех же местах среди пассивок, где были ветки;
##   after_damage  — сразу после нанесения урона цели.
##
## Обработчики разложены по группам (Battle/Markers/*_marker_handlers.gd): боги игрока и враги
## по мирам. Новая механика: метод `func _мой_маркер(ctx: AbilityContext) -> void` в файле
## своей группы + строка в её register(). Один маркер — в одной группе (проверяется при старте).
## Состояние текущего применения — в AbilityContext (ctx.attacker, ctx.target, ctx.log_lines, ...).
## `ctx.abort = true` + return — прервать всё применение (бой закончился);
## `ctx.skip_target` / `ctx.stop_targets` — бывшие continue/break цикла по целям.

## Группы обработчиков. Таблица фаз хранит Callable на их методы, а Callable не удерживает
## объект — поэтому группы держим здесь.
const GROUP_SCRIPTS := [
	preload("res://Battle/Markers/god_marker_handlers.gd"),
	preload("res://Battle/Markers/civilization_marker_handlers.gd"),
	preload("res://Battle/Markers/dungeon_marker_handlers.gd"),
	preload("res://Battle/Markers/forest_marker_handlers.gd"),
	preload("res://Battle/Markers/sea_marker_handlers.gd"),
	preload("res://Battle/Markers/sky_marker_handlers.gd"),
]
const PHASES: Array[StringName] = [&"before_targets", &"damage_bonus", &"damage_pure", &"damage_scaling",
	&"damage_fate", &"after_damage", &"post_hit", &"post_majesty", &"post_stars"]

var _groups: Array[MarkerHandlerGroup] = []
var _phases: Dictionary = {}

func _init(owner_scene: BattleScene) -> void:
	for phase in PHASES:
		_phases[phase] = {}
	for script in GROUP_SCRIPTS:
		var group: MarkerHandlerGroup = script.new(owner_scene)
		group.register(_phases)
		_groups.append(group)

## Обработчик маркера способности для фазы (или ничего).
func dispatch(phase: StringName, c: AbilityContext) -> void:
	c.skip_target = false
	c.stop_targets = false
	var marker: String = c.ability.ability_marker
	if marker == "":
		return
	var table: Dictionary = _phases.get(phase, {})
	var handler: Variant = table.get(marker)
	if handler != null:
		(handler as Callable).call(c)

## Есть ли обработчик маркера хотя бы в одной фазе (data_known_to_code_test и т.п.).
func has_marker(marker: String) -> bool:
	for phase in _phases:
		if (_phases[phase] as Dictionary).has(marker):
			return true
	return false
