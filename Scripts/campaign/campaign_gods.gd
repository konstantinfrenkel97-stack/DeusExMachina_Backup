extends RefCounted
class_name CampaignGods

## Боги кампании (код-ревью п.6): состояние каждого бога (GodState), здоровье, уровень,
## экипировка, улучшение способностей, забвение, загрузка CharacterResource с учётом
## состояния и диалоги богов. Выделено из CampaignState (было ~350 строк в нём);
## доступ — CampaignState.gods. Сигналы god_state_changed/roster_changed остаются на
## CampaignState — на них подписаны экраны.

var _c  # CampaignState (автозагрузка) — без типа, чтобы не зависеть от порядка разбора

func _init(campaign) -> void:
	_c = campaign

const MIN_GOD_LEVEL := 1
const MAX_GOD_LEVEL := 6
const ULTIMATE_UPGRADE_LEVEL := 6

## Состояния богов кампании: путь к CharacterResource → GodState (см. Scripts/god_state.gd).
var _god_states: Dictionary = {}

## Пустое состояние (бог без записи) — общее, только для чтения через peek().
var _empty_state := GodState.new()
## Кэш «вида» бога для чтения: копия ресурса с применённым GodState (см. character_view()).
var _views: Dictionary = {}
## Кэш пути к диалогу бога: он у бога не меняется.
var _dialogue_paths: Dictionary = {}

func clear_god_states() -> void:
	_god_states.clear()
	_views.clear()
	_c.god_state_changed.emit("")

## Копия состояния бога (изменения копии ничего не меняют — для записи update_god_state).
func god_state(path: String) -> GodState:
	return peek(path).copy()

## Состояние бога ТОЛЬКО для чтения — сам объект, без копии. Менять — только через
## update_god_state() (иначе изменение не нормализуется и не сообщится экранам).
func peek(path: String) -> GodState:
	var stored: GodState = _god_states.get(path.strip_edges())
	return stored if stored != null else _empty_state

## Изменить состояние бога: change получает копию GodState и меняет нужные поля;
## результат приводится к границам (GodState.normalize) и сохраняется.
func update_god_state(path: String, change: Callable) -> GodState:
	path = path.strip_edges()
	if path == "":
		return GodState.new()
	var state := god_state(path)
	change.call(state)
	state.normalize()
	_god_states[path] = state
	_views.erase(path)
	_c.god_state_changed.emit(path)
	return state.copy()

func is_god_dead(path: String) -> bool:
	return peek(path).is_dead

func get_god_forgetting_level(path: String) -> float:
	return peek(path).forgetting_level

func get_god_level(path: String) -> int:
	return peek(path).level

func get_god_max_hp(path: String) -> int:
	var resource := character_view(path)
	if resource == null:
		return 1
	var max_value := maxi(1, resource.max_hp + int(resource.get_total_level_bonus().get("max_hp", 0)))
	if not resource.is_enemy and resource.forgetting_level > 0.0:
		max_value = maxi(1, int(float(max_value) * resource.get_forgetting_multiplier()))
	# Экипировка — как и в Combatant._init(), плюсуется после "забвения" и им не масштабируется.
	for item in [resource.equipped_weapon, resource.equipped_armor, resource.equipped_trinket]:
		if item != null:
			max_value += item.bonus_max_hp
	# Постоянный сюжетный бонус — тоже как в Combatant._init().
	max_value += int(_c.permanent_god_max_hp_bonus.get(path.strip_edges(), 0))
	return maxi(1, max_value)

func get_god_current_hp(path: String) -> int:
	var max_value := get_god_max_hp(path)
	var stored_hp := peek(path).current_hp
	if stored_hp < 0:
		return max_value
	return clampi(stored_hp, 0, max_value)

func set_god_current_hp(path: String, value: int, max_override: int = -1) -> void:
	if path.strip_edges() == "":
		return
	var max_value := max_override if max_override > 0 else get_god_max_hp(path)
	update_god_state(path, func(s: GodState): s.current_hp = clampi(value, 0, maxi(1, max_value)))
	_c.roster_changed.emit()

func set_god_level(path: String, level: int) -> void:
	update_god_state(path, func(s: GodState): s.level = level)
	_c.roster_changed.emit()

func increase_god_level(path: String, amount: int = 1) -> int:
	var new_level := clampi(get_god_level(path) + amount, MIN_GOD_LEVEL, MAX_GOD_LEVEL)
	set_god_level(path, new_level)
	return new_level

func get_god_upgrade_slots(path: String) -> int:
	return get_god_level(path)

func get_god_upgraded_abilities(path: String) -> Array[String]:
	return peek(path).upgraded_abilities.duplicate()

func set_god_creation_essences(path: String, essence_paths: Array) -> void:
	update_god_state(path, func(s: GodState): s.creation_essence_paths = GodState._unique_strings(essence_paths))

func get_god_equipment_paths(path: String) -> Array[String]:
	return peek(path).equipment_paths.duplicate()

func get_god_equipment_path(path: String, slot_type: int) -> String:
	return peek(path).equipment_path(slot_type)

func set_god_equipment_path(path: String, slot_type: int, item_path: String) -> void:
	path = path.strip_edges()
	if path == "" or slot_type < 0 or slot_type >= GodState.SLOT_COUNT:
		return
	update_god_state(path, func(s: GodState): s.equipment_paths[slot_type] = item_path.strip_edges())
	_c.roster_changed.emit()

func get_item_equipped_god_path(item_path: String) -> String:
	item_path = item_path.strip_edges()
	if item_path == "":
		return ""
	for god_path in _c.available_gods:
		var equipment_paths := get_god_equipment_paths(god_path)
		if equipment_paths.has(item_path):
			return god_path
	return ""

func get_god_upgrade_essence_paths(path: String) -> Array[String]:
	var state_paths := god_state(path).creation_essence_paths
	if not state_paths.is_empty():
		return state_paths
	var resource := load(path) as CharacterResource
	if resource == null:
		return []
	return GodState._unique_strings(resource.upgrade_essence_paths)

func get_god_ability_upgrade_error(path: String, ability_path: String, essence_path: String) -> String:
	path = path.strip_edges()
	ability_path = ability_path.strip_edges()
	essence_path = essence_path.strip_edges()
	if path == "" or not ResourceLoader.exists(path):
		return Tr.t("Бог не найден")
	if not _c.available_gods.has(path):
		return Tr.t("Бог недоступен в кампании")
	if ability_path == "" or not ResourceLoader.exists(ability_path):
		return Tr.t("Способность не найдена")
	var resource := load(path) as CharacterResource
	if resource == null:
		return Tr.t("Ресурс бога не загрузился")
	var ability := _find_base_god_ability(resource, ability_path)
	if ability == null:
		return Tr.t("Эта способность не принадлежит богу")
	if ability.upgraded_ability == null:
		return Tr.t("У способности не прописана улучшенная версия")
	var upgraded := get_god_upgraded_abilities(path)
	if upgraded.has(ability_path):
		return Tr.t("Способность уже улучшена")
	if upgraded.size() >= get_god_upgrade_slots(path):
		return Tr.t("Нет свободного улучшения на текущем уровне")
	if _is_ultimate_ability(resource, ability_path) and get_god_level(path) < ULTIMATE_UPGRADE_LEVEL:
		return Tr.t("Ультимативную способность можно улучшить только на 6-м уровне")
	var allowed_essences := get_god_upgrade_essence_paths(path)
	if allowed_essences.is_empty():
		return Tr.t("Не заданы эссенции для улучшения этого бога")
	if not allowed_essences.has(essence_path):
		return Tr.t("Этой эссенцией нельзя улучшать этого бога")
	if _c.currencies.get_currency_amount(essence_path) < 1:
		return Tr.t("Недостаточно эссенции")
	return ""

func can_upgrade_god_ability(path: String, ability_path: String, essence_path: String) -> bool:
	return get_god_ability_upgrade_error(path, ability_path, essence_path) == ""

func upgrade_god_ability(path: String, ability_path: String, essence_path: String) -> bool:
	if not can_upgrade_god_ability(path, ability_path, essence_path):
		return false
	if not _c.currencies.spend_currency_amounts({essence_path: 1}):
		return false
	update_god_state(path, func(s: GodState): s.upgraded_abilities.append(ability_path.strip_edges()))
	_c.roster_changed.emit()
	return true

func apply_god_state(resource: CharacterResource, path_override: String = "") -> CharacterResource:
	if resource == null or resource.is_enemy:
		return resource
	var state_path := path_override.strip_edges()
	if state_path == "":
		state_path = resource.resource_path
	var state := god_state(state_path)
	resource.god_level = state.level
	resource.forgetting_level = state.forgetting_level
	resource.is_dead = state.is_dead
	_apply_upgraded_abilities_to_resource(resource, state)
	_apply_equipment_to_resource(resource, state)
	return resource

const SOURCE_PATH_META := &"source_path"

## Бог для ЧТЕНИЯ (экраны, расчёт макс. HP, проверка предметов): копия ресурса с
## применённым GodState, одна на бога, пока его состояние не изменится. Не менять! Для боя
## и любых изменений — load_character_resource(), он отдаёт свою копию.
func character_view(path: String) -> CharacterResource:
	path = path.strip_edges()
	if _views.has(path):
		return _views[path]
	var view := load_character_resource(path)
	if view != null:
		_views[path] = view
	return view

func load_character_resource(path: String) -> CharacterResource:
	var loaded := load(path) as CharacterResource
	if loaded == null:
		return null
	var resource := loaded.duplicate(true) as CharacterResource
	# У дубликата resource_path пуст — запоминаем исходный путь, чтобы Combatant._init()
	# уже при создании нашёл постоянные сюжетные бонусы бога (permanent_god_*).
	resource.set_meta(SOURCE_PATH_META, path)
	return apply_god_state(resource, path)

## Есть ли у бога экипированный предмет с данным ItemResource.effect (см.
## Combatant.has_item_effect() — то же самое, но вне боя, по пути к CharacterResource,
## для немедленных эффектов сцен миссии типа "Подлатать раны").
func god_has_item_effect(path: String, code: String) -> bool:
	var res := character_view(path)
	if res == null:
		return false
	for item in [res.equipped_weapon, res.equipped_armor, res.equipped_trinket]:
		if item != null and item.effect == code:
			return true
	return false

const GOD_DIALOGUE_DIR := "res://Dialogues/Gods_dialogue"

## Путь к диалогу бога — либо явное переопределение (CharacterResource.campaign_dialogue_path),
## либо соглашение об именовании "<Папка>_dialogue_1.tres" в GOD_DIALOGUE_DIR.
func dialogue_path_for_god(god_path: String) -> String:
	if god_path.strip_edges() == "":
		return ""
	if not _dialogue_paths.has(god_path):
		_dialogue_paths[god_path] = _find_dialogue_path(god_path)
	return _dialogue_paths[god_path]

func _find_dialogue_path(god_path: String) -> String:
	var god_res := load(god_path) as CharacterResource
	if god_res != null:
		var explicit_path: String = god_res.campaign_dialogue_path.strip_edges()
		if explicit_path != "" and ResourceLoader.exists(explicit_path):
			return explicit_path
	var folder_name := god_path.get_base_dir().get_file().strip_edges()
	if folder_name == "":
		return ""
	var dialogue_candidates: Array[String] = [
		"%s/%s_dialogue_1.tres" % [GOD_DIALOGUE_DIR, folder_name],
		"%s/%s_dialogue_1.tres" % [GOD_DIALOGUE_DIR, folder_name.to_lower()],
	]
	for candidate_path in dialogue_candidates:
		if ResourceLoader.exists(candidate_path):
			return candidate_path
	return ""

## Есть ли у бога хотя бы один непрочитанный вариант диалога, который уже доступен
## (required_mission_path либо пуст, либо соответствующая миссия пройдена). Используется
## для мигания кнопки диалога на портрете бога — см. god_roster_slot.gd.
## Диалоги держим в памяти: без живой ссылки load() каждый раз заново читает и
## разбирает .tres с диска (~80 мс на бога), а проверка идёт регулярно для каждого
## слота ростера — именно это опускало экран кампании до ~3 FPS.
var _dialogue_cache: Dictionary = {}

func has_unread_dialogue(god_path: String) -> bool:
	var dialogue_path := dialogue_path_for_god(god_path)
	if dialogue_path == "" or not ResourceLoader.exists(dialogue_path):
		return false
	if not _dialogue_cache.has(dialogue_path):
		_dialogue_cache[dialogue_path] = load(dialogue_path) as DialogueResource
	var dialogue: DialogueResource = _dialogue_cache[dialogue_path]
	if dialogue == null:
		return false
	var dialogue_id: String = dialogue.dialogue_id.strip_edges()
	if dialogue_id == "":
		dialogue_id = dialogue.resource_path if dialogue.resource_path != "" else dialogue.dialogue_name
	for line in dialogue.lines:
		if line == null:
			continue
		for choice in line.choices:
			if choice == null:
				continue
			if choice.required_mission_path != "" and not _c.is_mission_completed(choice.required_mission_path):
				continue
			if not _c.is_dialogue_choice_read(dialogue_id, choice.choice_id):
				return true
	return false

## Изменить забвение бога (+ за миссию/гибель, − в Колодце). Возвращает новое состояние.
func add_god_forgetting(path: String, amount: float) -> GodState:
	var resource := load_character_resource(path)
	if resource == null:
		return GodState.new()
	resource.add_forgetting(amount)
	var state := update_god_state(path, func(s: GodState):
		s.forgetting_level = resource.forgetting_level
		s.is_dead = resource.is_dead)
	# Первое же забвение (как правило — после первой пройденной миссии) запускает
	# обучение: подсказка о забвении и колодец (правка владельца 8 декабря, К2).
	if amount > 0.0 and _c.forgetting_tutorial_stage == CampaignState.FORGETTING_TUTORIAL_NONE and resource.forgetting_level > 0.0 and not resource.is_dead:
		_c.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_PENDING
		_c.forgetting_tutorial_god_path = path
	return state

## Состояния богов для сохранения: {путь: словарь GodState.to_dict()}.
func collect_god_states(paths: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	for path in paths:
		if path.strip_edges() == "":
			continue
		result[path] = peek(path).to_dict()
	return result

## Раздел "gods" файла сохранения: состояния богов из ростера.
func to_save_dict() -> Dictionary:
	return collect_god_states(_c.available_gods)

func from_save_dict(src: Dictionary) -> void:
	apply_god_states(src)

## Восстановить состояния богов из сохранения (формат collect_god_states).
func apply_god_states(states: Dictionary) -> void:
	clear_god_states()
	for path_variant in states.keys():
		var loaded := GodState.from_dict(states[path_variant])
		update_god_state(str(path_variant), func(s: GodState):
			s.forgetting_level = loaded.forgetting_level
			s.is_dead = loaded.is_dead
			s.level = loaded.level
			s.upgraded_abilities = loaded.upgraded_abilities
			s.creation_essence_paths = loaded.creation_essence_paths
			s.current_hp = loaded.current_hp
			s.equipment_paths = loaded.equipment_paths)

func _apply_equipment_to_resource(resource: CharacterResource, state: GodState) -> void:
	resource.equipped_weapon = _load_item_or_null(state.equipment_path(0))
	resource.equipped_armor = _load_item_or_null(state.equipment_path(1))
	resource.equipped_trinket = _load_item_or_null(state.equipment_path(2))

func _load_item_or_null(path: String) -> ItemResource:
	path = path.strip_edges()
	if path == "" or not ItemRef.exists(path):
		return null
	return ItemRef.load_item(path)

func _find_base_god_ability(resource: CharacterResource, ability_path: String) -> AbilityResource:
	for ability in resource.active_abilities:
		if ability != null and ability.resource_path == ability_path:
			return ability
	if resource.ultimate_ability != null and resource.ultimate_ability.resource_path == ability_path:
		return resource.ultimate_ability
	return null

func _is_ultimate_ability(resource: CharacterResource, ability_path: String) -> bool:
	return resource.ultimate_ability != null and resource.ultimate_ability.resource_path == ability_path

func _apply_upgraded_abilities_to_resource(resource: CharacterResource, state: GodState) -> void:
	var upgraded := state.upgraded_abilities
	if upgraded.is_empty():
		return
	for i in range(resource.active_abilities.size()):
		var ability := resource.active_abilities[i]
		if ability != null and upgraded.has(ability.resource_path) and ability.upgraded_ability != null:
			resource.active_abilities[i] = ability.upgraded_ability
	if resource.ultimate_ability != null and upgraded.has(resource.ultimate_ability.resource_path) and resource.ultimate_ability.upgraded_ability != null:
		resource.ultimate_ability = resource.ultimate_ability.upgraded_ability
