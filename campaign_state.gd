extends Node
## Автозагружаемый синглтон (CampaignState).
## Хранит глобальное состояние кампании: доступных богов,
## сокровищницу (артефакты) и доступные миссии.
##
## Все массивы — пути к .tres файлам, чтобы любой экран мог загрузить
## ресурс по необходимости. Содержимое меняется по ходу игры
## (открытие новых богов, получение трофеев, разблокировка миссий).

# ════════════════════════════════════════════════════════════
#  Ростер кампании
# ════════════════════════════════════════════════════════════

## Доступные боги (пути к CharacterResource .tres).
## Сигнал: состав ростера изменился (добавлен/удалён бог).
## Экран кампании слушает его и автоматически обновляет сетку портретов.
signal roster_changed

## Сигнал: количество какой-то валюты/эссенции изменилось (награда за миссию,
## трата в Саду/Весах и т.д.). Экран кампании слушает его и обновляет полосу
## ресурсов сразу, а не только как побочный эффект других локальных действий.
signal currency_changed

## Сигнал: состояние бога (HP, забвение, уровень, экипировка...) изменилось — все
## записи идут через set_god_state(). path == "" — сброшены состояния всех богов.
## Слоты ростера обновляют полоску HP по нему, а не опросом каждый кадр.
signal god_state_changed(path: String)

var available_gods: Array[String] = []

## Сокровищница — собранные артефакты (пути к ItemResource .tres).
var treasury: Array[String] = []

## Доступные миссии (пути к MissionResource .tres).
var available_missions: Array[String] = []
## Пройденные миссии (пути к MissionResource .tres). Повторное прохождение
## награду за завершение миссии не даёт — см. complete_mission().
var completed_missions: Array[String] = []
var pages: int = 0

## ═══ Пройденные этапы (код-ревью п.11) ═══
## Одноразовые сюжетные события и показанные подсказки обучения хранятся одним множеством
## id → true: сохраняются, загружаются и сбрасываются целиком, новый этап не надо
## прописывать в трёх местах. Ниже — id и свойства-обёртки с прежними именами.
## Сюжет вступления:
const MILESTONE_BEFORE_FIRST_BATTLE := "before_first_battle_played"
const MILESTONE_FIRST_BATTLE := "first_battle_completed"
const MILESTONE_BEFORE_DOORS := "before_doors_played"
## Подсказки обучения (см. Battle/battle_menus.gd, Campaign/*):
const MILESTONE_BATTLE_INTRO := "battle_tutorial_intro_shown"
const MILESTONE_BATTLE_TARGETING := "battle_tutorial_targeting_shown"
const MILESTONE_ROOM_HINTS := "room_hints_shown"
const MILESTONE_GOD_CREATION_HINT := "god_creation_hint_shown"
## Подсказка "поговорите с богом" показана (после диалога Before_doors) — ворота перестают
## мигать, хотя формально остаются заблокированы (клик всё ещё не ведёт на экран дверей),
## пока какой-то бог реально не откроет дверь — см. opened_locations.
const MILESTONE_ASK_A_GOD_HINT := "ask_a_god_hint_shown"
## Все известные id — для миграции старых сохранений, где это были отдельные bool-поля.
const MILESTONES := [MILESTONE_BEFORE_FIRST_BATTLE, MILESTONE_FIRST_BATTLE, MILESTONE_BEFORE_DOORS,
	MILESTONE_BATTLE_INTRO, MILESTONE_BATTLE_TARGETING, MILESTONE_ROOM_HINTS,
	MILESTONE_GOD_CREATION_HINT, MILESTONE_ASK_A_GOD_HINT]
var milestones: Dictionary = {}

func has_milestone(id: String) -> bool:
	return milestones.has(id)

func set_milestone(id: String, reached: bool = true) -> void:
	if reached:
		milestones[id] = true
	else:
		milestones.erase(id)

var before_first_battle_played: bool:
	get: return has_milestone(MILESTONE_BEFORE_FIRST_BATTLE)
	set(v): set_milestone(MILESTONE_BEFORE_FIRST_BATTLE, v)
var first_battle_completed: bool:
	get: return has_milestone(MILESTONE_FIRST_BATTLE)
	set(v): set_milestone(MILESTONE_FIRST_BATTLE, v)
var before_doors_played: bool:
	get: return has_milestone(MILESTONE_BEFORE_DOORS)
	set(v): set_milestone(MILESTONE_BEFORE_DOORS, v)
var battle_tutorial_intro_shown: bool:
	get: return has_milestone(MILESTONE_BATTLE_INTRO)
	set(v): set_milestone(MILESTONE_BATTLE_INTRO, v)
var battle_tutorial_targeting_shown: bool:
	get: return has_milestone(MILESTONE_BATTLE_TARGETING)
	set(v): set_milestone(MILESTONE_BATTLE_TARGETING, v)
var room_hints_shown: bool:
	get: return has_milestone(MILESTONE_ROOM_HINTS)
	set(v): set_milestone(MILESTONE_ROOM_HINTS, v)
var god_creation_hint_shown: bool:
	get: return has_milestone(MILESTONE_GOD_CREATION_HINT)
	set(v): set_milestone(MILESTONE_GOD_CREATION_HINT, v)
var ask_a_god_hint_shown: bool:
	get: return has_milestone(MILESTONE_ASK_A_GOD_HINT)
	set(v): set_milestone(MILESTONE_ASK_A_GOD_HINT, v)
## Обучение забвению (см. CampaignStory._check_forgetting_tutorial()):
## 0 — ещё не было; 1 — какой-то бог впервые получил забвение (первая миссия), ждём
## экрана кампании; 2 — диалог показан, всё кроме Колодца памяти заблокировано;
## 3 — пройдено (игрок снял забвение в колодце). forgetting_tutorial_god_path — бог,
## на котором оно сработало (его колодец выбирает сразу).
const FORGETTING_TUTORIAL_NONE := 0
const FORGETTING_TUTORIAL_PENDING := 1
const FORGETTING_TUTORIAL_ACTIVE := 2
const FORGETTING_TUTORIAL_DONE := 3
const FORGETTING_TUTORIAL_THOUGHTS := 500
var forgetting_tutorial_stage: int = FORGETTING_TUTORIAL_NONE
var forgetting_tutorial_god_path: String = ""
## Кнопка "Отключить обучение" на любой подсказке — полностью выключает всю
## обучающую систему (см. TutorialHint.present()). Это глобальная настройка игрока
## (GameSettings.tutorial_hints_enabled, переключается и в «Настройках»), поэтому здесь
## только инвертированный вид без собственного хранилища: не сбрасывается «Новой игрой»
## и не зависит от того, какое сохранение загружено.
var tutorial_disabled: bool:
	get:
		return not GameSettings.tutorial_hints_enabled
	set(value):
		GameSettings.set_tutorial_hints_enabled(not value)
## Локации (CombatManager.selected_location_id), в которых игрок уже бывал хотя
## бы раз — для подсказки "у этой локации есть особые свойства" (один раз на
## локацию). Не путать с opened_locations — там отображаемые имена локаций,
## открытых через диалог с богом ("Открыть дверь"), а не факт визита.
var visited_locations: Array[String] = []

## Локации, чью дверь уже открыл соответствующий бог (выбор "Открыть дверь" в его
## диалоге). Хранится как отображаемое имя локации — то же, что в
## Doors/doors.gd::LOCATIONS_CLOCKWISE / LOCATION_DOORS.
var opened_locations: Array[String] = []

## Прочитанные варианты диалога — ключ "<dialogue_id>:<choice_id>" (см.
## DialoguePlayer._get_dialogue_id()). Наличие ключа = прочитано. Используется, чтобы
## притушить уже прочитанный вариант в списке тем и погасить мигание кнопки диалога
## бога (god_roster_slot.gd), когда для него не осталось непрочитанных доступных тем.
var read_dialogue_choices: Dictionary = {}

func is_dialogue_choice_read(dialogue_id: String, choice_id: String) -> bool:
	return read_dialogue_choices.has(dialogue_id + ":" + choice_id)

func mark_dialogue_choice_read(dialogue_id: String, choice_id: String) -> void:
	read_dialogue_choices[dialogue_id + ":" + choice_id] = true

## Папка бога (Gods/<Folder>/...) → локация, которую он открывает.
const GOD_FOLDER_TO_LOCATION := {
	"Loki": "Хельхейм",
	"Hades": "Ад",
	"Thor": "Тоннели",
	"Chernobog": "Облака",
	"Odin": "Звезды",
	"Zeus": "Горы",
	"Koschei": "Топь",
	"Danu": "Сад",
	"Shiva": "Джунгли",
	"Osiris": "Пустыня",
	"Set": "Арена",
	"Morgan": "Замок",
	"Samdi": "Корабли",
	"Poseidon": "Глубина",
	"Susanoo": "Острова",
}

## Локация → путь к её миссии "Welcome_to_<локация>". Локации без записи здесь
## ещё не имеют авторизованной миссии — дверь всё равно откроется, но входа
## пока не будет (см. Doors/doors.gd::_on_location_selected).
const LOCATION_TO_WELCOME_MISSION := {
	"Хельхейм": "res://Missions/Helheim/welcome_to_helheim_mission.tres",
	"Ад": "res://Missions/Hell/welcome_to_hell.tres",
	"Тоннели": "res://Missions/Tunnels/welcome_to_tunnels.tres",
	"Облака": "res://Missions/Clouds/welcome_to_clouds.tres",
	"Острова": "res://Missions/Islands/welcome_to_islands.tres",
	"Звезды": "res://Missions/Stars/welcome_to_stars.tres",
	"Пустыня": "res://Missions/Desert/welcome_to_desert.tres",
	"Арена": "res://Missions/Arena/welcome_to_arena.tres",
	"Замок": "res://Missions/Castle/welcome_to_castle.tres",
	"Корабли": "res://Missions/Ships/welcome_to_ships.tres",
	"Горы": "res://Missions/Mountains/welcome_to_mountains.tres",
	"Топь": "res://Missions/Marsh/welcome_to_marsh.tres",
	"Сад": "res://Missions/Garden/welcome_to_garden.tres",
	"Глубина": "res://Missions/Depths/welcome_to_depths.tres",
	"Джунгли": "res://Missions/Jungle/welcome_to_jungle.tres",
}

## Локация → путь ко второй миссии локации (см. Doors/mission_choice_screen.gd —
## привязывается ко второму трафарету по пути от нижнего левого угла к верхнему правому).
const LOCATION_TO_MISSION_2 := {
	"Хельхейм": "res://Missions/Helheim/helheim_mission_2.tres",
	"Ад": "res://Missions/Hell/hell_mission_2.tres",
	"Тоннели": "res://Missions/Tunnels/tunnels_mission_2.tres",
	"Облака": "res://Missions/Clouds/clouds_mission_2.tres",
	"Острова": "res://Missions/Islands/islands_mission_2.tres",
	"Звезды": "res://Missions/Stars/stars_mission_2.tres",
	"Пустыня": "res://Missions/Desert/desert_mission_2.tres",
	"Арена": "res://Missions/Arena/Arena_Mission_2.tres",
	"Замок": "res://Missions/Castle/castle_mission_2.tres",
	"Корабли": "res://Missions/Ships/ships_mission_2.tres",
	"Горы": "res://Missions/Mountains/mountains_mission_2.tres",
	"Топь": "res://Missions/Marsh/marsh_mission_2.tres",
	"Сад": "res://Missions/Garden/garden_mission_2.tres",
	"Глубина": "res://Missions/Depths/depths_mission_2.tres",
	"Джунгли": "res://Missions/Jungle/jungle_mission_2.tres",
}

## Сколько миссий у каждой локации (линейка кнопок внизу экрана выбора миссии,
## Doors/mission_choice_screen.gd): четыре обычных + пятая — бой с немезидом.
const LOCATION_MISSION_COUNT := 5

## Пути всех миссий локации по порядку: приветственная, вторая, третья и четвёртая
## (по образцу второй: <…>_3.tres / <…>_4.tres) и бой с немезидом (<…>_nemesis.tres).
## Миссий, которых ещё нет в проекте, путь всё равно возвращается — их создают под этим
## именем; существование проверяет вызывающий (ResourceLoader.exists).
func location_mission_paths(location: String) -> Array[String]:
	var out: Array[String] = []
	var welcome: String = str(LOCATION_TO_WELCOME_MISSION.get(location, ""))
	var second: String = str(LOCATION_TO_MISSION_2.get(location, ""))
	out.append(welcome)
	out.append(second)
	var base := second.trim_suffix("2.tres") if second.ends_with("2.tres") else ""
	for suffix in ["3.tres", "4.tres", "nemesis.tres"]:
		out.append(base + suffix if base != "" else "")
	return out

# ════════════════════════════════════════════════════════════
#  Немезиды локаций
# ════════════════════════════════════════════════════════════

## location_id (как в CombatManager.selected_location_id / battle_setup.gd::LOCATIONS)
## → папка с врагами этой локации. Нужна, чтобы найти немезидов данной локации
## (CharacterResource.is_nemesis) без обращения к battle_setup.gd (сценовый скрипт).
const LOCATION_ENEMY_DIRS := {
	"helheim": "res://Enemies/Dungeon/Helheim/",
	"hell": "res://Enemies/Dungeon/Hell/",
	"tunnels": "res://Enemies/Dungeon/Tunnels/",
	"clouds": "res://Enemies/Sky/Clouds/",
	"stars": "res://Enemies/Sky/Stars/",
	"mountains": "res://Enemies/Sky/Mountains/",
	"arena": "res://Enemies/Civilization/Arena/",
	"castle": "res://Enemies/Civilization/Castle/",
	"desert": "res://Enemies/Civilization/Desert/",
	"depths": "res://Enemies/Sea/Depths/",
	"island": "res://Enemies/Sea/Islands/",
	"ships": "res://Enemies/Sea/Ships/",
	"jungle": "res://Enemies/Forest/Jungle/",
	"garden": "res://Enemies/Forest/Garden/",
	"swamp": "res://Enemies/Forest/Marsh/",
}

## location_id → отдельная папка с немезидами этой локации (заведена отдельно от
## LOCATION_ENEMY_DIRS/Enemies — так их проще держать обособленно от обычных врагов;
## названия и написание локаций здесь могут отличаться от Enemies, папки уже расставлены
## художником). Локация без записи здесь просто не сканируется — не ошибка.
const LOCATION_NEMESIS_DIRS := {
	"helheim": "res://Nemesis/Dungeon/Helheim/",
	"castle": "res://Nemesis/Civilization/Castle/",
	"desert": "res://Nemesis/Civilization/Desert/",
	"ships": "res://Nemesis/Sea/Ships/",
	"depths": "res://Nemesis/Sea/Depths/",
	"island": "res://Nemesis/Sea/Islands/",
	"mountains": "res://Nemesis/Sky/Mountains/",
}

## Пути к CharacterResource побеждённых немезидов (бой выигран с ними во вражеской команде).
var defeated_nemeses: Array[String] = []

## Постоянные (на весь остаток игры, во всех локациях) дебаффы точности врагам по
## unit_name — напр. {"Кобольд": -3}. Применяется при спавне вражеского юнита в бою
## (см. battle_scene.gd::_spawn_teams_from_resources). Копится, если один и тот же
## unit_name получает дебафф несколько раз за игру.
var permanent_enemy_accuracy_debuffs: Dictionary = {}

## Добавляет постоянный дебафф точности всем врагам с этим unit_name (сложение с уже
## накопленным). amount обычно отрицательный (напр. -3).
func add_permanent_enemy_accuracy_debuff(unit_name: String, amount: int) -> void:
	if unit_name == "" or amount == 0:
		return
	permanent_enemy_accuracy_debuffs[unit_name] = int(permanent_enemy_accuracy_debuffs.get(unit_name, 0)) + amount

## Постоянный (на весь остаток игры) бонус удачи (crit_chance, доли от 1.0) конкретному
## богу по его resource_path — напр. {"res://Gods/Zeus/zeus.tres": 0.02}. Применяется при
## создании Combatant для этого бога (см. combatant.gd::_init), так же, как бонусы
## экипировки — не зависит от забвения. Копится при повторных наградах одному и тому же богу.
var permanent_god_crit_bonus: Dictionary = {}

## Добавляет постоянный бонус удачи конкретному богу (сложение с уже накопленным).
## amount — доля от 1.0 (напр. 0.02 = +2% удачи).
func add_permanent_god_crit_bonus(god_path: String, amount: float) -> void:
	var clean_path: String = god_path.strip_edges()
	if clean_path == "" or amount == 0.0:
		return
	permanent_god_crit_bonus[clean_path] = float(permanent_god_crit_bonus.get(clean_path, 0.0)) + amount

## Постоянный (на весь остаток игры) бонус максимального здоровья конкретному богу по его
## resource_path — напр. {"res://Gods/Osiris/Osiris.tres": 5}. Применяется при создании
## Combatant для этого бога (см. combatant.gd::_init). Копится при повторных наградах.
var permanent_god_max_hp_bonus: Dictionary = {}

func add_permanent_god_max_hp_bonus(god_path: String, amount: int) -> void:
	var clean_path: String = god_path.strip_edges()
	if clean_path == "" or amount == 0:
		return
	permanent_god_max_hp_bonus[clean_path] = int(permanent_god_max_hp_bonus.get(clean_path, 0)) + amount
	god_state_changed.emit(clean_path)

## Постоянные (на весь остаток игры) баффы произвольного стата конкретному богу по его
## resource_path — напр. {"res://Gods/Zeus/zeus.tres": [BuffEntry(DAMAGE,+5,-1), ...]}.
## В отличие от permanent_god_crit_bonus/permanent_god_max_hp_bonus выше (которые умеют
## только крит и макс. HP и встроены прямо в combatant.gd::_init), это ОБЩИЙ канал для
## любого BuffEntry.Stat — применяется в КАЖДОМ бою этого бога через тот же механизм
## баффов миссии, что и mission_target_buffs (см. Battle/battle_start.gd
## ::_apply_pending_mission_party_effects), только навсегда и не в CombatManager, а здесь,
## в сохраняемом состоянии кампании. Источник: HeroBuffEffect с duration=PERMANENT
## (см. Missions/Effects/hero_buff_effect.gd). Сохраняется/загружается через SaveSystem
## как обычные словари (BuffEntry — Resource, напрямую в JSON не кладём, см. save_system.gd).
var permanent_god_buffs: Dictionary = {}

## Добавляет постоянные баффы конкретному богу (копится списком — повторная награда не
## заменяет старые баффы, а добавляет новые к уже имеющимся).
func add_permanent_god_buffs(god_path: String, buffs: Array) -> void:
	var clean_path: String = god_path.strip_edges()
	if clean_path == "" or buffs.is_empty():
		return
	var list: Array = permanent_god_buffs.get(clean_path, [])
	for buff in buffs:
		if buff != null:
			list.append(buff)
	permanent_god_buffs[clean_path] = list

## Постоянные сюжетные флаги кампании (в отличие от mission_flags не сбрасываются в конце
## миссии): имя флага -> true. Выставляются через MissionOutcome.set_story_flag, читаются
## через has_story_flag (напр. "Откровенность Локи" для будущих реплик/диалогов).
var story_flags: Dictionary = {}

func set_story_flag(flag_name: String) -> void:
	var clean_name: String = flag_name.strip_edges()
	if clean_name != "":
		story_flags[clean_name] = true

func has_story_flag(flag_name: String) -> bool:
	return bool(story_flags.get(flag_name.strip_edges(), false))

## Отложенные баффы "на бой с немезисом": срабатывают автоматически, когда отряд в
## следующий раз сразится с ближайшим непобеждённым немезидом указанной локации — не
## привязаны к конкретному следующему бою, ждут сколько нужно и переживают сохранение.
## Запись: {"location_id": String, "god_path": String, "majesty_delta": int,
##          "buff_stat": int (BuffEntry.Stat, -1 = нет), "buff_value": int,
##          "buff_duration": int (BuffEntry.duration, -1 = до конца боя, N = N ходов)}.
var pending_nemesis_buffs: Array = []

func is_nemesis_defeated(path: String) -> bool:
	return defeated_nemeses.has(path.strip_edges())

## Отмечает немезида побеждённым (не повторяется, если уже отмечен).
func mark_nemesis_defeated(path: String) -> void:
	var clean := path.strip_edges()
	if clean != "" and not defeated_nemeses.has(clean):
		defeated_nemeses.append(clean)

## Пути ко всем немезидам локации, отсортированные по nemesis_order (по возрастанию).
func get_location_nemesis_paths(location_id: String) -> Array[String]:
	var out: Array[String] = []
	var found: Array = []
	var enemy_dir: String = str(LOCATION_ENEMY_DIRS.get(location_id, ""))
	if enemy_dir != "":
		_collect_nemesis_entries(enemy_dir, found)
	var nemesis_dir: String = str(LOCATION_NEMESIS_DIRS.get(location_id, ""))
	if nemesis_dir != "":
		_collect_nemesis_entries(nemesis_dir, found)
	found.sort_custom(func(a, b): return int(a["order"]) < int(b["order"]))
	for entry in found:
		out.append(str(entry["path"]))
	return out

func _collect_nemesis_entries(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not file_name.begins_with("."):
			var child_path := dir_path.path_join(file_name)
			if dir.current_is_dir():
				_collect_nemesis_entries(child_path, out)
			elif file_name.get_extension().to_lower() == "tres":
				var res = load(child_path)
				if res is CharacterResource and res.is_nemesis:
					out.append({"path": child_path, "order": res.nemesis_order})
		file_name = dir.get_next()
	dir.list_dir_end()

## Путь к ближайшему непобеждённому немезиду локации ("" если все побеждены или их нет).
func get_next_nemesis_path(location_id: String) -> String:
	for path in get_location_nemesis_paths(location_id):
		if not is_nemesis_defeated(path):
			return path
	return ""

## Регистрирует отложенный бафф (величие и/или характеристика по BuffEntry.Stat) для
## бога god_path на бой с ближайшим непобеждённым немезидом локации location_id
## (см. pending_nemesis_buffs). buff_stat = -1, если баффа характеристики нет.
func add_pending_nemesis_buff(location_id: String, god_path: String, majesty_delta: int, buff_stat: int = -1, buff_value: int = 0, buff_duration: int = -1) -> void:
	if location_id.strip_edges() == "" or god_path.strip_edges() == "":
		return
	if majesty_delta == 0 and buff_stat < 0:
		return
	pending_nemesis_buffs.append({
		"location_id": location_id.strip_edges(),
		"god_path": god_path.strip_edges(),
		"majesty_delta": majesty_delta,
		"buff_stat": buff_stat,
		"buff_value": buff_value,
		"buff_duration": buff_duration,
	})

## Отложенные эффекты на ВРАЖЕСКУЮ сторону боя с немезисом (в отличие от pending_nemesis_buffs
## выше, которые баффают своего бога) — применяются ОДИН раз в начале боя с ближайшим
## непобеждённым немезидом указанной локации (см. battle_scene.gd::_apply_pending_nemesis_enemy_effects),
## сразу после спавна врагов, и снимаются из очереди. Ждут сколько нужно, переживают сохранение —
## как и pending_nemesis_buffs.
## Запись: {"location_id": String, "kind": String, "value": float}.
## kind:
##  - "nemesis_hp_percent": сам немезид теряет value% максимального HP перед боем (чистый урон).
##  - "others_hp_percent": все враги КРОМЕ немезида теряют value% максимального HP перед боем.
##  - "voodoo_curse_random_except_nemesis": случайный живой враг (не немезид) получает метку
##    «Кукла вуду» на 1 ход (см. battle_marks.gd::apply_voodoo_mark). Если в очереди несколько
##    таких записей для одного боя, каждая выбирает СВОЮ, ещё не выбранную цель.
##  - "nemesis_stat": сам немезид получает бафф характеристики (поля "stat"/"duration" —
##    как в BuffEntry, value — величина; отрицательная = дебафф).
var pending_nemesis_enemy_effects: Array = []

func add_pending_nemesis_enemy_effect(location_id: String, kind: String, value: float = 0.0, extra: Dictionary = {}) -> void:
	if location_id.strip_edges() == "" or kind == "":
		return
	var entry := {
		"location_id": location_id.strip_edges(),
		"kind": kind,
		"value": value,
	}
	entry.merge(extra)
	pending_nemesis_enemy_effects.append(entry)

func open_location(location: String) -> void:
	var clean := location.strip_edges()
	if clean != "" and not opened_locations.has(clean):
		opened_locations.append(clean)

func is_location_opened(location: String) -> bool:
	return opened_locations.has(location.strip_edges())

const MIN_GOD_LEVEL := 1
const MAX_GOD_LEVEL := 6
const ULTIMATE_UPGRADE_LEVEL := 6

const CURRENCY_RESOURCE_PATHS: Array[String] = [
	"res://Essence/essence_power.tres",
	"res://Essence/essence_death.tres",
	"res://Essence/essence_nature.tres",
	"res://Essence/essence_chaos.tres",
	"res://Essence/essence_strength.tres",
	"res://Essence/thoughts.tres",
]

# ════════════════════════════════════════════════════════════
#  Бесконечная библиотека
# ════════════════════════════════════════════════════════════

const THOUGHTS_PATH := "res://Essence/thoughts.tres"

## "Читать книги" — постоянный бонус к максимальной фантазии (не сбрасывается
## между боями, копится на всю игру; можно покупать многократно).
var library_max_fantasy_bonus: int = 0
const LIBRARY_READ_COST := 1000
const LIBRARY_READ_FANTASY_BONUS := 5

## "Осмыслять сюжет" — уровень улучшения заклинания (путь к SpellResource -> сколько
## раз улучшено). 2 уровня: 1-й — 700 мыслей, 2-й — 1500 мыслей + 1 эссенция (любая).
var spell_upgrade_levels: Dictionary = {}
const SPELL_UPGRADE_LEVEL_1_COST := 700
const SPELL_UPGRADE_LEVEL_2_COST := 1500
const MAX_SPELL_UPGRADE_LEVEL := 2
const SPELL_UPGRADE_ESSENCE_PATHS := [
	"res://Essence/essence_strength.tres",
	"res://Essence/essence_nature.tres",
	"res://Essence/essence_power.tres",
	"res://Essence/essence_chaos.tres",
	"res://Essence/essence_death.tres",
]

## Покупает том книг: -1000 мыслей, +5 к максимальной фантазии до конца игры.
func read_library_books() -> bool:
	if not spend_currency_amounts({THOUGHTS_PATH: LIBRARY_READ_COST}):
		return false
	library_max_fantasy_bonus += LIBRARY_READ_FANTASY_BONUS
	return true

func get_spell_upgrade_level(spell_path: String) -> int:
	return int(spell_upgrade_levels.get(spell_path, 0))

func can_upgrade_spell(spell_path: String) -> bool:
	return get_spell_upgrade_level(spell_path) < MAX_SPELL_UPGRADE_LEVEL

## Первая эссенция (любого типа), которой у игрока есть хотя бы 1 штука. "" если нет ни одной.
func _pick_available_essence_path() -> String:
	for path in SPELL_UPGRADE_ESSENCE_PATHS:
		if get_currency_amount(path) >= 1:
			return path
	return ""

## Стоимость СЛЕДУЮЩЕГО уровня улучшения: {"thoughts": int, "essence_path": String}.
## essence_path == "" — эссенция не нужна (1-й уровень) или её вообще нет в наличии (2-й).
func get_spell_upgrade_next_cost(spell_path: String) -> Dictionary:
	var next_level := get_spell_upgrade_level(spell_path) + 1
	if next_level == 1:
		return {"thoughts": SPELL_UPGRADE_LEVEL_1_COST, "essence_path": ""}
	return {"thoughts": SPELL_UPGRADE_LEVEL_2_COST, "essence_path": _pick_available_essence_path()}

## Улучшает заклинание на 1 уровень. Возвращает false, если уже на максимуме или не
## хватает ресурсов (мыслей и/или эссенции) — тогда ничего не списывается.
func upgrade_spell(spell_path: String) -> bool:
	if spell_path.strip_edges() == "" or not can_upgrade_spell(spell_path):
		return false
	var next_level := get_spell_upgrade_level(spell_path) + 1
	var costs: Dictionary = {THOUGHTS_PATH: SPELL_UPGRADE_LEVEL_1_COST if next_level == 1 else SPELL_UPGRADE_LEVEL_2_COST}
	if next_level == 2:
		var essence_path := _pick_available_essence_path()
		if essence_path == "":
			return false
		costs[essence_path] = 1
	if not spend_currency_amounts(costs):
		return false
	spell_upgrade_levels[spell_path] = next_level
	return true

var _god_state_overrides: Dictionary = {}
var _default_currency_amounts: Dictionary = {}
var _currency_amounts: Dictionary = {}

func _ready() -> void:
	_capture_default_currency_amounts()
	reset_currency_amounts()
	# Код-ревью п.12: ресурсы, на которые код ссылается по пути (GameIds), на месте.
	if OS.is_debug_build():
		GameIds.validate()

# ════════════════════════════════════════════════════════════
#  Сохраняемые поля кампании (код-ревью п.11)
# ════════════════════════════════════════════════════════════

## Поля, которые сохраняются, загружаются и сбрасываются «Новой игрой» одинаково — по этому
## списку (SaveSystem и reset_all() ничего не перечисляют сами). Имя поля = ключ в JSON
## сохранения. Новое простое поле кампании (массив путей, словарь, число, строка) — добавить
## сюда. Особые поля — валюты, страницы, постоянные баффы богов (ресурсы BuffEntry),
## состояния богов — сохраняются отдельно (SaveSystem._collect_state()).
const SAVED_FIELDS := ["available_gods", "treasury", "available_missions", "completed_missions",
	"milestones", "opened_locations", "forgetting_tutorial_stage", "forgetting_tutorial_god_path",
	"visited_locations", "defeated_nemeses", "pending_nemesis_buffs", "pending_nemesis_enemy_effects",
	"library_max_fantasy_bonus", "spell_upgrade_levels", "permanent_enemy_accuracy_debuffs",
	"permanent_god_crit_bonus", "permanent_god_max_hp_bonus", "story_flags", "read_dialogue_choices"]
## Значения по умолчанию — снимаются при создании синглтона, до любых изменений.
var _saved_field_defaults: Dictionary = {}

func _init() -> void:
	for field in SAVED_FIELDS:
		var v: Variant = get(field)
		_saved_field_defaults[field] = v.duplicate(true) if (v is Array or v is Dictionary) else v

## Копия сохраняемых полей для записи в JSON (milestones — отсортированный список id).
func saved_fields_to_dict() -> Dictionary:
	var out := {}
	for field in SAVED_FIELDS:
		var v: Variant = get(field)
		if field == "milestones":
			var ids: Array = (v as Dictionary).keys()
			ids.sort()
			out[field] = ids
		else:
			out[field] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	return out

## Восстанавливает сохраняемые поля из словаря сохранения; отсутствующие или неверного
## типа — значение по умолчанию. Массивы путей (Array[String]) заполняются строками.
func saved_fields_from_dict(src: Dictionary) -> void:
	for field in SAVED_FIELDS:
		_set_saved_field(field, src.get(field, null) if src.has(field) else null)

func _reset_saved_fields() -> void:
	for field in SAVED_FIELDS:
		_set_saved_field(field, null)

func _set_saved_field(field: String, value: Variant) -> void:
	var default: Variant = _saved_field_defaults[field]
	var current: Variant = get(field)
	if field == "milestones":
		milestones.clear()
		if value is Array:
			for id in value:
				milestones[str(id)] = true
		return
	if current is Array:
		var items: Array = (value as Array).duplicate(true) if value is Array else (default as Array).duplicate(true)
		if (current as Array).get_typed_builtin() == TYPE_STRING:
			items = items.map(func(x): return str(x))
		(current as Array).assign(items)
	elif current is Dictionary:
		set(field, (value as Dictionary).duplicate(true) if value is Dictionary else (default as Dictionary).duplicate(true))
	elif default is int:
		set(field, int(value) if (value is int or value is float) else default)
	elif default is String:
		set(field, str(value) if value != null else default)
	else:
		set(field, value if value != null else default)

# ════════════════════════════════════════════════════════════
#  API для управления ростером
# ════════════════════════════════════════════════════════════

## Добавить бога в ростер кампании (без дубликатов).
func add_god(path: String) -> void:
	if path.strip_edges() != "" and not available_gods.has(path):
		available_gods.append(path)
		roster_changed.emit()

## Убрать бога из ростера.
func remove_god(path: String) -> void:
	available_gods.erase(path)
	roster_changed.emit()

## Добавить артефакт в сокровищницу. Один и тот же путь можно добавить несколько
## раз — treasury допускает дубликаты (количество копий = сколько раз путь встречается);
## см. Campaign/campaign_screen.gd::_populate_treasury для группировки по количеству.
func add_item(path: String) -> void:
	if path.strip_edges() != "":
		treasury.append(path)

## Убрать одну копию артефакта из сокровищницы (если их несколько — убирается одна).
func remove_item(path: String) -> void:
	treasury.erase(path)

## Сжигает расходуемые артефакты (ItemResource.single_mission_use), надетые на бога:
## снимает со слота и убирает одну копию из сокровищницы. Вызывается в конце миссии
## для всех богов отряда и при смерти бога в бою миссии. Возвращает названия сгоревших.
func consume_single_mission_items(god_path: String) -> Array[String]:
	var consumed: Array[String] = []
	god_path = god_path.strip_edges()
	if god_path == "":
		return consumed
	var equipment_paths := get_god_equipment_paths(god_path)
	for slot in range(equipment_paths.size()):
		var item_path: String = equipment_paths[slot]
		if item_path == "" or not ResourceLoader.exists(item_path):
			continue
		var item := load(item_path) as ItemResource
		if item == null or not item.single_mission_use:
			continue
		set_god_equipment_path(god_path, slot, "")
		remove_item(item_path)
		consumed.append(item.item_name)
	return consumed

## Добавить миссию в список доступных (без дубликатов).
func add_mission(path: String) -> void:
	if path.strip_edges() != "" and not available_missions.has(path):
		available_missions.append(path)

## Убрать миссию из списка доступных.
func remove_mission(path: String) -> void:
	available_missions.erase(path)


func get_pages() -> int:
	return pages


func set_pages(value: int) -> void:
	pages = maxi(0, value)


func add_pages(amount: int) -> void:
	pages = maxi(0, pages + amount)

## Очищает всё состояние кампании (новая игра).
func reset_all() -> void:
	_reset_saved_fields()
	pages = 0
	clear_god_state_overrides()
	reset_currency_amounts()
	permanent_god_buffs.clear()
	roster_changed.emit()

func clear_god_state_overrides() -> void:
	_god_state_overrides.clear()
	god_state_changed.emit("")

func get_god_state(path: String) -> Dictionary:
	if path.strip_edges() == "":
		return _default_god_state()
	return _normalize_god_state(_god_state_overrides.get(path, {}))

func set_god_state(path: String, forgetting_level: float, is_dead: bool, level: int = 1, upgraded_abilities: Array = [], creation_essence_paths: Array = [], current_hp: int = -1, equipment_paths: Array = []) -> void:
	if path.strip_edges() == "":
		return
	var previous_state := _normalize_god_state(_god_state_overrides.get(path, {}))
	var stored_hp := current_hp
	if stored_hp < 0:
		stored_hp = int(previous_state.get("current_hp", -1))
	var stored_equipment_paths := _normalize_equipment_paths(equipment_paths)
	if equipment_paths.is_empty():
		stored_equipment_paths = _normalize_equipment_paths(previous_state.get("equipment_paths", []))
	_god_state_overrides[path] = {
		"forgetting_level": clampf(forgetting_level, 0.0, 5.0),
		"is_dead": is_dead,
		"level": clampi(level, MIN_GOD_LEVEL, MAX_GOD_LEVEL),
		"upgraded_abilities": _to_string_array(upgraded_abilities),
		"creation_essence_paths": _unique_string_array(creation_essence_paths),
		"current_hp": stored_hp,
		"equipment_paths": stored_equipment_paths,
	}
	god_state_changed.emit(path)

func is_god_dead(path: String) -> bool:
	return bool(get_god_state(path).get("is_dead", false))

func get_god_forgetting_level(path: String) -> float:
	return float(get_god_state(path).get("forgetting_level", 0.0))

func get_god_level(path: String) -> int:
	return int(get_god_state(path).get("level", MIN_GOD_LEVEL))

func get_god_max_hp(path: String) -> int:
	var resource := load_character_resource(path)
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
	max_value += int(permanent_god_max_hp_bonus.get(path.strip_edges(), 0))
	return maxi(1, max_value)

func get_god_current_hp(path: String) -> int:
	var max_value := get_god_max_hp(path)
	var stored_hp := int(get_god_state(path).get("current_hp", -1))
	if stored_hp < 0:
		return max_value
	return clampi(stored_hp, 0, max_value)

func set_god_current_hp(path: String, value: int, max_override: int = -1) -> void:
	if path.strip_edges() == "":
		return
	var state := get_god_state(path)
	var max_value := max_override if max_override > 0 else get_god_max_hp(path)
	set_god_state(
		path,
		float(state.get("forgetting_level", 0.0)),
		bool(state.get("is_dead", false)),
		int(state.get("level", MIN_GOD_LEVEL)),
		_to_string_array(state.get("upgraded_abilities", [])),
		_to_string_array(state.get("creation_essence_paths", [])),
		clampi(value, 0, maxi(1, max_value)),
		_to_string_array(state.get("equipment_paths", []))
	)
	roster_changed.emit()

func set_god_level(path: String, level: int) -> void:
	var state := get_god_state(path)
	set_god_state(
		path,
		float(state.get("forgetting_level", 0.0)),
		bool(state.get("is_dead", false)),
		level,
		_to_string_array(state.get("upgraded_abilities", [])),
		_to_string_array(state.get("creation_essence_paths", [])),
		int(state.get("current_hp", -1)),
		_to_string_array(state.get("equipment_paths", []))
	)
	roster_changed.emit()

func increase_god_level(path: String, amount: int = 1) -> int:
	var new_level := clampi(get_god_level(path) + amount, MIN_GOD_LEVEL, MAX_GOD_LEVEL)
	set_god_level(path, new_level)
	return new_level

func get_god_upgrade_slots(path: String) -> int:
	return get_god_level(path)

func get_god_upgraded_abilities(path: String) -> Array[String]:
	return _to_string_array(get_god_state(path).get("upgraded_abilities", []))

func set_god_creation_essences(path: String, essence_paths: Array) -> void:
	var state := get_god_state(path)
	set_god_state(
		path,
		float(state.get("forgetting_level", 0.0)),
		bool(state.get("is_dead", false)),
		int(state.get("level", MIN_GOD_LEVEL)),
		_to_string_array(state.get("upgraded_abilities", [])),
		_unique_string_array(essence_paths),
		int(state.get("current_hp", -1)),
		_to_string_array(state.get("equipment_paths", []))
	)

func get_god_equipment_paths(path: String) -> Array[String]:
	return _normalize_equipment_paths(get_god_state(path).get("equipment_paths", []))

func get_god_equipment_path(path: String, slot_type: int) -> String:
	var equipment_paths := get_god_equipment_paths(path)
	if slot_type < 0 or slot_type >= equipment_paths.size():
		return ""
	return equipment_paths[slot_type]

func set_god_equipment_path(path: String, slot_type: int, item_path: String) -> void:
	path = path.strip_edges()
	if path == "" or slot_type < 0 or slot_type > 2:
		return
	var state := get_god_state(path)
	var equipment_paths := _normalize_equipment_paths(state.get("equipment_paths", []))
	equipment_paths[slot_type] = item_path.strip_edges()
	set_god_state(
		path,
		float(state.get("forgetting_level", 0.0)),
		bool(state.get("is_dead", false)),
		int(state.get("level", MIN_GOD_LEVEL)),
		_to_string_array(state.get("upgraded_abilities", [])),
		_to_string_array(state.get("creation_essence_paths", [])),
		int(state.get("current_hp", -1)),
		equipment_paths
	)
	roster_changed.emit()

func get_item_equipped_god_path(item_path: String) -> String:
	item_path = item_path.strip_edges()
	if item_path == "":
		return ""
	for god_path in available_gods:
		var equipment_paths := get_god_equipment_paths(god_path)
		if equipment_paths.has(item_path):
			return god_path
	return ""

func get_god_upgrade_essence_paths(path: String) -> Array[String]:
	var state_paths := _to_string_array(get_god_state(path).get("creation_essence_paths", []))
	if not state_paths.is_empty():
		return state_paths
	var resource := load(path) as CharacterResource
	if resource == null:
		return []
	return _unique_string_array(resource.upgrade_essence_paths)

func get_god_ability_upgrade_error(path: String, ability_path: String, essence_path: String) -> String:
	path = path.strip_edges()
	ability_path = ability_path.strip_edges()
	essence_path = essence_path.strip_edges()
	if path == "" or not ResourceLoader.exists(path):
		return "Бог не найден"
	if not available_gods.has(path):
		return "Бог недоступен в кампании"
	if ability_path == "" or not ResourceLoader.exists(ability_path):
		return "Способность не найдена"
	var resource := load(path) as CharacterResource
	if resource == null:
		return "Ресурс бога не загрузился"
	var ability := _find_base_god_ability(resource, ability_path)
	if ability == null:
		return "Эта способность не принадлежит богу"
	if ability.upgraded_ability == null:
		return "У способности не прописана улучшенная версия"
	var upgraded := get_god_upgraded_abilities(path)
	if upgraded.has(ability_path):
		return "Способность уже улучшена"
	if upgraded.size() >= get_god_upgrade_slots(path):
		return "Нет свободного улучшения на текущем уровне"
	if _is_ultimate_ability(resource, ability_path) and get_god_level(path) < ULTIMATE_UPGRADE_LEVEL:
		return "Ультимативную способность можно улучшить только на 6-м уровне"
	var allowed_essences := get_god_upgrade_essence_paths(path)
	if allowed_essences.is_empty():
		return "Не заданы эссенции для улучшения этого бога"
	if not allowed_essences.has(essence_path):
		return "Этой эссенцией нельзя улучшать этого бога"
	if get_currency_amount(essence_path) < 1:
		return "Недостаточно эссенции"
	return ""

func can_upgrade_god_ability(path: String, ability_path: String, essence_path: String) -> bool:
	return get_god_ability_upgrade_error(path, ability_path, essence_path) == ""

func upgrade_god_ability(path: String, ability_path: String, essence_path: String) -> bool:
	if not can_upgrade_god_ability(path, ability_path, essence_path):
		return false
	if not spend_currency_amounts({essence_path: 1}):
		return false
	var state := get_god_state(path)
	var upgraded := get_god_upgraded_abilities(path)
	upgraded.append(ability_path.strip_edges())
	set_god_state(
		path,
		float(state.get("forgetting_level", 0.0)),
		bool(state.get("is_dead", false)),
		int(state.get("level", MIN_GOD_LEVEL)),
		upgraded,
		_to_string_array(state.get("creation_essence_paths", []))
	)
	roster_changed.emit()
	return true

func apply_god_state(resource: CharacterResource, path_override: String = "") -> CharacterResource:
	if resource == null or resource.is_enemy:
		return resource
	var state_path := path_override.strip_edges()
	if state_path == "":
		state_path = resource.resource_path
	var state := get_god_state(state_path)
	resource.god_level = int(state.get("level", MIN_GOD_LEVEL))
	resource.forgetting_level = float(state.get("forgetting_level", 0.0))
	resource.is_dead = bool(state.get("is_dead", false))
	_apply_upgraded_abilities_to_resource(resource, state)
	_apply_equipment_to_resource(resource, state)
	return resource

const SOURCE_PATH_META := &"source_path"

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
	var res := load_character_resource(path)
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
	var god_res := load_character_resource(god_path)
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
			if choice.required_mission_path != "" and not is_mission_completed(choice.required_mission_path):
				continue
			if not is_dialogue_choice_read(dialogue_id, choice.choice_id):
				return true
	return false

func add_god_forgetting(path: String, amount: float) -> Dictionary:
	var resource := load_character_resource(path)
	if resource == null:
		return {}
	var state := get_god_state(path)
	resource.add_forgetting(amount)
	set_god_state(
		path,
		resource.forgetting_level,
		resource.is_dead,
		int(state.get("level", MIN_GOD_LEVEL)),
		_to_string_array(state.get("upgraded_abilities", [])),
		_to_string_array(state.get("creation_essence_paths", []))
	)
	# Первое же забвение (как правило — после первой пройденной миссии) запускает
	# обучение: подсказка о забвении и колодец (правка владельца 8 декабря, К2).
	if amount > 0.0 and forgetting_tutorial_stage == FORGETTING_TUTORIAL_NONE and resource.forgetting_level > 0.0 and not resource.is_dead:
		forgetting_tutorial_stage = FORGETTING_TUTORIAL_PENDING
		forgetting_tutorial_god_path = path
	return get_god_state(path)

func collect_god_states(paths: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	for path in paths:
		if path.strip_edges() == "":
			continue
		result[path] = get_god_state(path)
	return result

func apply_god_states(states: Dictionary) -> void:
	clear_god_state_overrides()
	for path_variant in states.keys():
		var path := str(path_variant)
		var state: Dictionary = _normalize_god_state(states[path_variant])
		set_god_state(
			path,
			float(state.get("forgetting_level", 0.0)),
			bool(state.get("is_dead", false)),
			int(state.get("level", MIN_GOD_LEVEL)),
			_to_string_array(state.get("upgraded_abilities", [])),
			_to_string_array(state.get("creation_essence_paths", [])),
			int(state.get("current_hp", -1)),
			_to_string_array(state.get("equipment_paths", []))
		)

func _default_god_state() -> Dictionary:
	return {
		"forgetting_level": 0.0,
		"is_dead": false,
		"level": MIN_GOD_LEVEL,
		"upgraded_abilities": [],
		"creation_essence_paths": [],
		"current_hp": -1,
		"equipment_paths": ["", "", ""],
	}

func _normalize_god_state(state_variant: Variant) -> Dictionary:
	var state: Dictionary = state_variant if state_variant is Dictionary else {}
	return {
		"forgetting_level": float(state.get("forgetting_level", 0.0)),
		"is_dead": bool(state.get("is_dead", false)),
		"level": clampi(int(state.get("level", MIN_GOD_LEVEL)), MIN_GOD_LEVEL, MAX_GOD_LEVEL),
		"upgraded_abilities": _to_string_array(state.get("upgraded_abilities", [])),
		"creation_essence_paths": _unique_string_array(state.get("creation_essence_paths", [])),
		"current_hp": int(state.get("current_hp", -1)),
		"equipment_paths": _normalize_equipment_paths(state.get("equipment_paths", [])),
	}

func _normalize_equipment_paths(value: Variant) -> Array[String]:
	var result: Array[String] = ["", "", ""]
	var raw_paths := _to_string_array(value)
	for i in range(mini(result.size(), raw_paths.size())):
		result[i] = raw_paths[i].strip_edges()
	return result

func _apply_equipment_to_resource(resource: CharacterResource, state: Dictionary) -> void:
	var equipment_paths := _normalize_equipment_paths(state.get("equipment_paths", []))
	resource.equipped_weapon = _load_item_or_null(equipment_paths[0])
	resource.equipped_armor = _load_item_or_null(equipment_paths[1])
	resource.equipped_trinket = _load_item_or_null(equipment_paths[2])

func _load_item_or_null(path: String) -> ItemResource:
	path = path.strip_edges()
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as ItemResource

func _to_string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item in value:
			result.append(str(item))
	return result

func _unique_string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	for item in _to_string_array(value):
		var clean := item.strip_edges()
		if clean != "" and not result.has(clean):
			result.append(clean)
	return result

func _find_base_god_ability(resource: CharacterResource, ability_path: String) -> AbilityResource:
	for ability in resource.active_abilities:
		if ability != null and ability.resource_path == ability_path:
			return ability
	if resource.ultimate_ability != null and resource.ultimate_ability.resource_path == ability_path:
		return resource.ultimate_ability
	return null

func _is_ultimate_ability(resource: CharacterResource, ability_path: String) -> bool:
	return resource.ultimate_ability != null and resource.ultimate_ability.resource_path == ability_path

func _apply_upgraded_abilities_to_resource(resource: CharacterResource, state: Dictionary) -> void:
	var upgraded := _to_string_array(state.get("upgraded_abilities", []))
	if upgraded.is_empty():
		return
	for i in range(resource.active_abilities.size()):
		var ability := resource.active_abilities[i]
		if ability != null and upgraded.has(ability.resource_path) and ability.upgraded_ability != null:
			resource.active_abilities[i] = ability.upgraded_ability
	if resource.ultimate_ability != null and upgraded.has(resource.ultimate_ability.resource_path) and resource.ultimate_ability.upgraded_ability != null:
		resource.ultimate_ability = resource.ultimate_ability.upgraded_ability
func _capture_default_currency_amounts() -> void:
	if not _default_currency_amounts.is_empty():
		return
	for path in CURRENCY_RESOURCE_PATHS:
		var resource := load(path)
		if resource != null:
			_default_currency_amounts[path] = int(resource.get("amount"))

func get_currency_amount(path: String) -> int:
	_capture_default_currency_amounts()
	if not _currency_amounts.has(path):
		_currency_amounts[path] = int(_default_currency_amounts.get(path, 0))
	return int(_currency_amounts.get(path, 0))

func add_currency_amount(path: String, amount: int) -> void:
	if path.strip_edges() == "" or amount == 0:
		return
	_capture_default_currency_amounts()
	_currency_amounts[path] = maxi(0, get_currency_amount(path) + amount)
	_sync_currency_resource(path)
	currency_changed.emit()

# ════════════════════════════════════════════════════════════
#  Прохождение миссий
# ════════════════════════════════════════════════════════════

## Разовая награда мыслями за завершение ЛЮБОЙ миссии (только при первом прохождении).
const MISSION_COMPLETION_THOUGHTS_REWARD := 700
# Должно совпадать с Campaign/campaign_screen.gd::FIRST_BATTLE_MISSION_PATH.
const _FIRST_BATTLE_MISSION_PATH := "res://Missions/First_battle.tres"
const _AUTOSAVE_SLOT_NAME := "Автосохранение"

func is_mission_completed(path: String) -> bool:
	return completed_missions.has(path.strip_edges())

## Отмечает миссию пройденной. При первом прохождении выдаёт разовую награду
## в MISSION_COMPLETION_THOUGHTS_REWARD мыслей, увеличивает счётчик страниц на 1
## и возвращает true; при повторном прохождении ничего не делает и возвращает false.
func complete_mission(path: String) -> bool:
	var clean_path := path.strip_edges()
	if clean_path == "" or completed_missions.has(clean_path):
		return false
	completed_missions.append(clean_path)
	add_currency_amount(THOUGHTS_PATH, MISSION_COMPLETION_THOUGHTS_REWARD)
	add_pages(1)
	var heal_percent := 100 if clean_path == _FIRST_BATTLE_MISSION_PATH else 10
	_heal_mission_team(heal_percent)
	SaveSystem.save_game(_AUTOSAVE_SLOT_NAME)
	return true

## Лечит отряд миссии (MissionState.selected_heroes) на heal_percent % от максимального
## HP каждого живого бога — часть завершения миссии (100% только после вступительной,
## 10% после любой другой, см. complete_mission).
func _heal_mission_team(heal_percent: int) -> void:
	if heal_percent <= 0:
		return
	for hero_path in MissionState.selected_heroes:
		var clean_hero_path: String = str(hero_path).strip_edges()
		if clean_hero_path == "" or is_god_dead(clean_hero_path):
			continue
		var max_hp := get_god_max_hp(clean_hero_path)
		var heal_amount := int(round(float(max_hp) * float(heal_percent) / 100.0))
		if heal_amount <= 0:
			continue
		set_god_current_hp(clean_hero_path, get_god_current_hp(clean_hero_path) + heal_amount, max_hp)

func spend_currency_amounts(costs: Dictionary) -> bool:
	for path_variant in costs.keys():
		var path := str(path_variant)
		var cost := int(costs[path_variant])
		if cost <= 0:
			continue
		if get_currency_amount(path) < cost:
			return false
	for path_variant in costs.keys():
		var path := str(path_variant)
		var cost := int(costs[path_variant])
		if cost <= 0:
			continue
		_currency_amounts[path] = get_currency_amount(path) - cost
		_sync_currency_resource(path)
	currency_changed.emit()
	return true

func collect_currency_amounts() -> Dictionary:
	var amounts: Dictionary = {}
	for path in CURRENCY_RESOURCE_PATHS:
		amounts[path] = get_currency_amount(path)
	return amounts

func apply_currency_amounts(amounts: Dictionary) -> void:
	_capture_default_currency_amounts()
	for path in CURRENCY_RESOURCE_PATHS:
		_currency_amounts[path] = int(amounts.get(path, _default_currency_amounts.get(path, 0)))
		_sync_currency_resource(path)

func reset_currency_amounts() -> void:
	_capture_default_currency_amounts()
	_currency_amounts = _default_currency_amounts.duplicate(true)
	for path in CURRENCY_RESOURCE_PATHS:
		_sync_currency_resource(path)

func _sync_currency_resource(path: String) -> void:
	var resource := load(path)
	if resource != null:
		resource.set("amount", get_currency_amount(path))


