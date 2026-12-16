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
## записи идут через update_god_state(). path == "" — сброшены состояния всех богов.
## Слоты ростера обновляют полоску HP по нему, а не опросом каждый кадр.
signal god_state_changed(path: String)

## Боги кампании: состояние (GodState), HP, уровень, экипировка, улучшения, забвение,
## загрузка CharacterResource с учётом состояния, диалоги богов (Scripts/campaign/campaign_gods.gd).
var gods: CampaignGods
## Валюты и эссенции: количество, траты, сохранение (Scripts/campaign/campaign_currencies.gd).
var currencies: CampaignCurrencies
## Немезиды локаций (Scripts/campaign/campaign_nemeses.gd).
var nemeses: CampaignNemeses
## Библиотека и улучшение заклинаний (Scripts/campaign/campaign_spell_upgrades.gd).
var spells: CampaignSpellUpgrades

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
var milestones: Dictionary[String, bool] = {}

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
## локацию). opened_locations хранит те же id (до SAVE_VERSION 7 — русские названия),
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
var read_dialogue_choices: Dictionary[String, bool] = {}

func is_dialogue_choice_read(dialogue_id: String, choice_id: String) -> bool:
	return read_dialogue_choices.has(dialogue_id + ":" + choice_id)

func mark_dialogue_choice_read(dialogue_id: String, choice_id: String) -> void:
	read_dialogue_choices[dialogue_id + ":" + choice_id] = true

## Папка бога (Gods/<Folder>/...) → id локации (Locations), которую он открывает.
const GOD_FOLDER_TO_LOCATION := {
	"Loki": "helheim",
	"Hades": "hell",
	"Thor": "tunnels",
	"Chernobog": "clouds",
	"Odin": "stars",
	"Zeus": "mountains",
	"Koschei": "swamp",
	"Danu": "garden",
	"Shiva": "jungle",
	"Osiris": "desert",
	"Set": "arena",
	"Morgan": "castle",
	"Samdi": "ships",
	"Poseidon": "depths",
	"Susanoo": "island",
}

## Локация → путь к её миссии "Welcome_to_<локация>". Локации без записи здесь
## ещё не имеют авторизованной миссии — дверь всё равно откроется, но входа
## пока не будет (см. Doors/doors.gd::_on_location_selected).
const LOCATION_TO_WELCOME_MISSION := {
	"helheim": "res://Missions/Helheim/welcome_to_helheim_mission.tres",
	"hell": "res://Missions/Hell/welcome_to_hell.tres",
	"tunnels": "res://Missions/Tunnels/welcome_to_tunnels.tres",
	"clouds": "res://Missions/Clouds/welcome_to_clouds.tres",
	"island": "res://Missions/Islands/welcome_to_islands.tres",
	"stars": "res://Missions/Stars/welcome_to_stars.tres",
	"desert": "res://Missions/Desert/welcome_to_desert.tres",
	"arena": "res://Missions/Arena/welcome_to_arena.tres",
	"castle": "res://Missions/Castle/welcome_to_castle.tres",
	"ships": "res://Missions/Ships/welcome_to_ships.tres",
	"mountains": "res://Missions/Mountains/welcome_to_mountains.tres",
	"swamp": "res://Missions/Marsh/welcome_to_marsh.tres",
	"garden": "res://Missions/Garden/welcome_to_garden.tres",
	"depths": "res://Missions/Depths/welcome_to_depths.tres",
	"jungle": "res://Missions/Jungle/welcome_to_jungle.tres",
}

## Локация → путь ко второй миссии локации (см. Doors/mission_choice_screen.gd —
## привязывается ко второму трафарету по пути от нижнего левого угла к верхнему правому).
const LOCATION_TO_MISSION_2 := {
	"helheim": "res://Missions/Helheim/helheim_mission_2.tres",
	"hell": "res://Missions/Hell/hell_mission_2.tres",
	"tunnels": "res://Missions/Tunnels/tunnels_mission_2.tres",
	"clouds": "res://Missions/Clouds/clouds_mission_2.tres",
	"island": "res://Missions/Islands/islands_mission_2.tres",
	"stars": "res://Missions/Stars/stars_mission_2.tres",
	"desert": "res://Missions/Desert/desert_mission_2.tres",
	"arena": "res://Missions/Arena/Arena_Mission_2.tres",
	"castle": "res://Missions/Castle/castle_mission_2.tres",
	"ships": "res://Missions/Ships/ships_mission_2.tres",
	"mountains": "res://Missions/Mountains/mountains_mission_2.tres",
	"swamp": "res://Missions/Marsh/marsh_mission_2.tres",
	"garden": "res://Missions/Garden/garden_mission_2.tres",
	"depths": "res://Missions/Depths/depths_mission_2.tres",
	"jungle": "res://Missions/Jungle/jungle_mission_2.tres",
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

## Пути к CharacterResource побеждённых немезидов (бой выигран с ними во вражеской команде).
var defeated_nemeses: Array[String] = []

## Постоянные (на весь остаток игры, во всех локациях) дебаффы точности врагам по
## unit_name — напр. {"Кобольд": -3}. Применяется при спавне вражеского юнита в бою
## (см. battle_scene.gd::_spawn_teams_from_resources). Копится, если один и тот же
## unit_name получает дебафф несколько раз за игру.
var permanent_enemy_accuracy_debuffs: Dictionary[String, int] = {}

## Добавляет постоянный дебафф точности всем врагам с этим id (CharacterResource.id), сложение
## с уже накопленным. amount обычно отрицательный (напр. -3). Ключ — строка id (так и в JSON).
func add_permanent_enemy_accuracy_debuff(unit_id: StringName, amount: int) -> void:
	if unit_id == &"" or amount == 0:
		return
	var key := String(unit_id)
	permanent_enemy_accuracy_debuffs[key] = int(permanent_enemy_accuracy_debuffs.get(key, 0)) + amount

## Накопленный постоянный дебафф точности врага (0 — нет).
func permanent_enemy_accuracy_debuff(unit_id: StringName) -> int:
	return int(permanent_enemy_accuracy_debuffs.get(String(unit_id), 0))

## Постоянный (на весь остаток игры) бонус удачи (crit_chance, доли от 1.0) конкретному
## богу по его resource_path — напр. {"res://Gods/Zeus/zeus.tres": 0.02}. Применяется при
## создании Combatant для этого бога (см. combatant.gd::_init), так же, как бонусы
## экипировки — не зависит от забвения. Копится при повторных наградах одному и тому же богу.
var permanent_god_crit_bonus: Dictionary[String, float] = {}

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
var permanent_god_max_hp_bonus: Dictionary[String, int] = {}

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
## миссии): имя флага -> true. Выставляются через FlagEffect (scope = STORY), читаются
## через has_story_flag (напр. "Откровенность Локи" для будущих реплик/диалогов).
var story_flags: Dictionary[String, bool] = {}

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

func open_location(location: String) -> void:
	var clean := location.strip_edges()
	if clean != "" and not opened_locations.has(clean):
		opened_locations.append(clean)

func is_location_opened(location: String) -> bool:
	return opened_locations.has(location.strip_edges())

# ════════════════════════════════════════════════════════════
#  Бесконечная библиотека
# ════════════════════════════════════════════════════════════

const THOUGHTS_PATH := "res://Essence/thoughts.tres"

## "Читать книги" — постоянный бонус к максимальной фантазии (не сбрасывается
## между боями, копится на всю игру; можно покупать многократно).
var library_max_fantasy_bonus: int = 0

## "Осмыслять сюжет" — уровень улучшения заклинания (путь к SpellResource -> сколько
## раз улучшено). 2 уровня: 1-й — 700 мыслей, 2-й — 1500 мыслей + 1 эссенция (любая).
var spell_upgrade_levels: Dictionary[String, int] = {}

func _ready() -> void:
	currencies.reset_currency_amounts()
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
	"opened_locations", "forgetting_tutorial_stage", "forgetting_tutorial_god_path",
	"visited_locations", "defeated_nemeses", "pending_nemesis_buffs", "pending_nemesis_enemy_effects",
	"library_max_fantasy_bonus", "spell_upgrade_levels", "permanent_enemy_accuracy_debuffs",
	"permanent_god_crit_bonus", "permanent_god_max_hp_bonus", "story_flags", "read_dialogue_choices"]
## Значения по умолчанию — снимаются при создании синглтона, до любых изменений.
var _saved_field_defaults: Dictionary = {}

func _init() -> void:
	gods = CampaignGods.new(self)
	currencies = CampaignCurrencies.new(self)
	nemeses = CampaignNemeses.new(self)
	spells = CampaignSpellUpgrades.new(self)
	for field in SAVED_FIELDS:
		# Переименовали поле, а список не поправили — раньше поле молча пропадало из
		# сохранений. Теперь — ошибка при запуске (и провал save_roundtrip_test).
		if not (field in self):
			push_error("CampaignState.SAVED_FIELDS: поля «%s» нет — сохранения его потеряют" % field)
			continue
		var v: Variant = get(field)
		_saved_field_defaults[field] = v.duplicate(true) if (v is Array or v is Dictionary) else v

## Состояние кампании для файла сохранения (раздел "campaign"). Пути к ресурсам здесь
## обычные — SaveSystem заменяет их постоянными ссылками (SaveRefs) при записи.
## Формат ключей прежний — старые сохранения читаются без миграции.
func to_save_dict() -> Dictionary:
	var out := {}
	for field in SAVED_FIELDS:
		var v: Variant = get(field)
		out[field] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	# Пройденные этапы — множество; в файле — отсортированный список id.
	var ids: Array = milestones.keys()
	ids.sort()
	out["milestones"] = ids
	out["currencies"] = currencies.collect_currency_amounts()
	out["pages"] = get_pages()
	out["permanent_god_buffs"] = _serialize_permanent_god_buffs(permanent_god_buffs)
	return out

## Обратное к to_save_dict(): отсутствующее или неверного типа — значение по умолчанию.
func from_save_dict(src: Dictionary) -> void:
	for field in SAVED_FIELDS:
		if field in self:
			_set_saved_field(field, src.get(field, null))
	milestones.clear()
	var ids: Variant = src.get("milestones", [])
	if ids is Array:
		for id in ids:
			milestones[str(id)] = true
	currencies.apply_currency_amounts(src.get("currencies", {}))
	set_pages(int(src.get("pages", 0)))
	permanent_god_buffs = _deserialize_permanent_god_buffs(src.get("permanent_god_buffs", {}))

func _reset_saved_fields() -> void:
	for field in SAVED_FIELDS:
		if field in self:
			_set_saved_field(field, null)
	milestones.clear()

## Одно поле из JSON: массивы и словари приводятся к объявленным типам (JSON отдаёт числа
## как float — в Dictionary[String, int] они становятся int).
func _set_saved_field(field: String, value: Variant) -> void:
	var default: Variant = _saved_field_defaults[field]
	var current: Variant = get(field)
	if current is Array:
		var items: Array = (value as Array).duplicate(true) if value is Array else (default as Array).duplicate(true)
		if (current as Array).get_typed_builtin() == TYPE_STRING:
			items = items.map(func(x): return str(x))
		(current as Array).assign(items)
	elif current is Dictionary:
		var target: Dictionary = current
		var source: Dictionary = value if value is Dictionary else default
		target.clear()
		var vt := target.get_typed_value_builtin()
		for k in source:
			var v: Variant = source[k]
			match vt:
				TYPE_INT: v = int(v)
				TYPE_FLOAT: v = float(v)
				TYPE_BOOL: v = bool(v)
				TYPE_STRING: v = str(v)
			target[str(k) if target.get_typed_key_builtin() == TYPE_STRING else k] = v
	elif default is int:
		set(field, int(value) if (value is int or value is float) else default)
	elif default is String:
		set(field, str(value) if value != null else default)
	else:
		set(field, value if value != null else default)

## CampaignState.permanent_god_buffs — Dictionary[path, Array[BuffEntry]]. BuffEntry — Resource,
## в файл идут простые словари его полей.
static func _serialize_permanent_god_buffs(source: Dictionary) -> Dictionary:
	var result := {}
	for god_path in source.keys():
		var buffs_out: Array = []
		var buffs_in: Variant = source[god_path]
		if buffs_in is Array:
			for buff in buffs_in:
				if buff is BuffEntry:
					buffs_out.append({"stat": int(buff.stat), "value": int(buff.value),
						"duration": int(buff.duration), "percent_of_max_hp": bool(buff.percent_of_max_hp)})
		result[str(god_path)] = buffs_out
	return result

static func _deserialize_permanent_god_buffs(source: Variant) -> Dictionary:
	var result := {}
	if not (source is Dictionary):
		return result
	for god_path in (source as Dictionary).keys():
		var buffs_out: Array = []
		var buffs_in: Variant = source[god_path]
		if buffs_in is Array:
			for entry_value in buffs_in:
				if entry_value is Dictionary:
					var entry: Dictionary = entry_value
					var buff := BuffEntry.new()
					buff.stat = int(entry.get("stat", 0)) as BuffEntry.Stat
					buff.value = int(entry.get("value", 0))
					buff.duration = int(entry.get("duration", -1))
					buff.percent_of_max_hp = bool(entry.get("percent_of_max_hp", false))
					buffs_out.append(buff)
		result[str(god_path)] = buffs_out
	return result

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

## Есть ли в сокровищнице хоть одна копия шаблона (обычная или улучшенная, см. ItemRef).
func has_item_template(template_path: String) -> bool:
	template_path = ItemRef.template_path(template_path)
	for ref in treasury:
		if ItemRef.template_path(ref) == template_path:
			return true
	return false

## Превращает ОДНУ копию артефакта old_ref в new_ref (улучшение на Весах): в сокровищнице
## и — если эта копия надета на бога — в его слоте. Надетая копия меняется первой: на Весах
## у артефакта показан его владелец. Шаблон .tres не трогается. Возвращает путь бога, чей
## слот изменился, или "" (улучшена свободная копия или old_ref нет в сокровищнице).
func replace_item_copy(old_ref: String, new_ref: String) -> String:
	old_ref = old_ref.strip_edges()
	new_ref = new_ref.strip_edges()
	var index := treasury.find(old_ref)
	if old_ref == "" or new_ref == "" or index < 0:
		return ""
	treasury[index] = new_ref
	var owner := gods.get_item_equipped_god_path(old_ref)
	if owner != "":
		var slots := gods.get_god_equipment_paths(owner)
		gods.set_god_equipment_path(owner, slots.find(old_ref), new_ref)
	return owner

## Сжигает расходуемые артефакты (ItemResource.single_mission_use), надетые на бога:
## снимает со слота и убирает одну копию из сокровищницы. Вызывается в конце миссии
## для всех богов отряда и при смерти бога в бою миссии. Возвращает названия сгоревших.
func consume_single_mission_items(god_path: String) -> Array[String]:
	var consumed: Array[String] = []
	god_path = god_path.strip_edges()
	if god_path == "":
		return consumed
	var equipment_paths := gods.get_god_equipment_paths(god_path)
	for slot in range(equipment_paths.size()):
		var item_path: String = equipment_paths[slot]
		if item_path == "" or not ItemRef.exists(item_path):
			continue
		var item := ItemRef.load_item(item_path)
		if item == null or not item.single_mission_use:
			continue
		gods.set_god_equipment_path(god_path, slot, "")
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
	gods.clear_god_states()
	currencies.reset_currency_amounts()
	permanent_god_buffs.clear()
	roster_changed.emit()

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
	currencies.add_currency_amount(THOUGHTS_PATH, MISSION_COMPLETION_THOUGHTS_REWARD)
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
		if clean_hero_path == "" or gods.is_god_dead(clean_hero_path):
			continue
		var max_hp := gods.get_god_max_hp(clean_hero_path)
		var heal_amount := int(round(float(max_hp) * float(heal_percent) / 100.0))
		if heal_amount <= 0:
			continue
		gods.set_god_current_hp(clean_hero_path, gods.get_god_current_hp(clean_hero_path) + heal_amount, max_hp)

