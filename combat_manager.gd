extends Node

## всё, что передаётся СЛЕДУЮЩЕМУ бою (состав, построение, локация,
## модификаторы, одноразовые эффекты сцен миссии, постбоевые флаги), — один объект.
## Описание полей — Battle/battle_request.gd.
var battle: BattleRequest = BattleRequest.new()

# Всё, что живёт одну миссию (отряд, павшие, иммунитеты локаций, баффы до конца миссии,
# реген фантазии), — в MissionState.run (Missions/mission_run.gd).

## Новый запрос на следующий бой. Вызывается при старте и конце миссии, при входе на экран
## выбора боя и после каждого боя — вместо ручного сброса полей: всё одноразовое (эффекты
## сцен, постбоевые флаги) остаётся в отыгравшем запросе и в следующий бой не перетекает.
func new_battle_request() -> BattleRequest:
	battle = BattleRequest.new()
	return battle

## Часть раздела "mission" файла сохранения: идёт ли бой миссии.
func to_save_dict() -> Dictionary:
	return {"is_mission_battle": battle.from_mission}

func from_save_dict(src: Dictionary) -> void:
	new_battle_request()
	battle.from_mission = bool(src.get("is_mission_battle", false))

## Локация боя (фон, туманный фон Хельхейма, название — в самом ресурсе). Одна ссылка
## вместо пяти копий полей записи локации.
var selected_location: LocationResource = null
## id выбранной локации ("" — не выбрана); только чтение — выбирается select_location().
var selected_location_id: String:
	get: return String(selected_location.id) if selected_location != null else ""

## Выбрать локацию боя по id. false — нет такой локации.
func select_location(location_id: String) -> bool:
	var loc := Locations.find(StringName(location_id.strip_edges()))
	if loc == null:
		return false
	selected_location = loc
	return true

## Числовые правила локации боя — поля LocationResource (группа «Правила боя»);
## без выбранной локации — значения по умолчанию.
static var _DEFAULT_RULES := LocationResource.new()

func _rules() -> LocationResource:
	return selected_location if selected_location != null else _DEFAULT_RULES

## Возвращает глобальный множитель урона от способностей (не периодического).
func get_damage_multiplier() -> float:
	return _rules().ability_damage_multiplier

## Возвращает true если броня должна игнорироваться.
func is_armor_ignored() -> bool:
	return false

## Возвращает множитель критического урона (по умолчанию x2).
func get_crit_multiplier() -> float:
	return _rules().crit_multiplier

## Возвращает множитель стоимости заклинаний по очкам фантазии.
func get_spell_cost_multiplier() -> float:
	return _rules().spell_cost_multiplier

## Возвращает true если можно применить 2 заклинания за раунд (Замок).
func can_cast_two_spells() -> bool:
	return _rules().two_spells_per_round

## Возвращает true если данная локация — Корабли (уникальное заклинание «Ром»).
func is_ships_location() -> bool:
	return selected_location_id == Locations.SHIPS

## Переключение полноэкранного режима: F11 или Alt+Enter.
## Работает во всех сценах, так как CombatManager — автозагрузчик.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var toggle: bool = (event.keycode == KEY_F11) or (event.keycode == KEY_ENTER and event.alt_pressed)
		if toggle:
			var w: Window = get_window()
			if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
				w.mode = Window.MODE_WINDOWED
			else:
				w.mode = Window.MODE_FULLSCREEN
			get_viewport().set_input_as_handled()
