extends RefCounted
class_name MarkerHandlerGroup
## Группа обработчиков маркеров способностей (см. Battle/ability_marker_handlers.gd).
## Наследник объявляет методы-обработчики и в register() кладёт их в таблицу фаз.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state
## Общие помощники применения (длительность эффектов, стандартный DoT и т.п.).
## Не храним ссылку на BattleAbilities: она сама держит обработчики — получился бы
## цикл ссылок RefCounted, и после выхода из боя объекты не освобождались бы.
var _ab: BattleAbilities:
	get: return _scene._abilities

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

func register(_phases: Dictionary) -> void:
	pass

## Добавить обработчики фазы; один маркер в фазе может обрабатывать только одна группа.
static func add(phases: Dictionary, phase: StringName, entries: Dictionary) -> void:
	assert(phases.has(phase), "неизвестная фаза маркеров: %s" % phase)
	var table: Dictionary = phases[phase]
	for marker in entries:
		if table.has(marker):
			push_error("Маркер «%s» в фазе %s объявлен в двух группах" % [marker, phase])
		table[marker] = entries[marker]
