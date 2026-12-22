extends RefCounted
class_name MissionRun
## Всё, что живёт ОДНУ миссию: отряд, павшие,
## величие, выданные награды, текущая сцена, флаги и счётчики сцен, иммунитеты локаций и
## баффы до конца миссии, статистика боёв. Ничего не сбрасывается вручную (забытый сброс
## перенёс бы данные в следующую миссию) — объект создаётся заново: MissionState.start_mission() / clear_mission_run()
## делают MissionState.run = MissionRun.new(...). Сбрасывать поля по одному не нужно.

var mission: MissionResource = null
var scene: MissionSceneResource = null
var scene_index: int = -1
## Сцена, на которую миссия перейдёт после победы в текущем бою (null — следующая по порядку).
var next_scene_after_battle: MissionSceneResource = null

## Отряд миссии (4 бога по позициям, "" — пусто). Выбирается один раз перед первым боем;
## в следующих боях меняются только позиции, не состав.
var heroes: Array[String] = ["", "", "", ""]
var heroes_set: bool = false
## Боги, погибшие в этой миссии: до её конца в бой не идут (забвение — в CampaignState).
var dead_heroes: Array[String] = []

## Величие богов отряда в миссии (путь → 0..100).
var hero_majesty: Dictionary[String, int] = {}
## Выданные за миссию награды (для итогового экрана).
var granted_rewards: Array[Dictionary] = []
## Одноразовая скидка сложности следующей проверки характеристики.
var check_difficulty_delta: int = 0
## Флаги внутри прохождения (FlagEffect / MissionChoice.flag_outcomes).
var flags: Dictionary = {}
## Счётчик отдыха для сцен-циклов (RestCounterEffect).
var rest_counter: int = 0
## Случайные диалоги богов (RandomDialogue), уже прозвучавшие в этой миссии, — пути.
## Один и тот же диалог за миссию дважды не звучит.
var played_random_dialogues: Array[String] = []
## Взводится эффектом исхода, если миссия должна немедленно провалиться.
var forced_failure: bool = false
## Статистика за миссию по богам: путь → {"dealt", "taken", "healed", "forgetting"}.
var hero_battle_stats: Dictionary = {}

## Иммунитеты локаций, ожидающие применения: "desert"/"hell"/"island" — на следующий бой
## целиком; "helheim_fog" — пропуск одного туманного раунда, копится зарядами
## (Reward.Kind.LOCATION_IMMUNITY, battle_start.gd, battle_locations.gd).
var location_immunities: Array[String] = []
## Бонус к восстановлению фантазии в начале раунда — в каждом бою до конца миссии.
var fantasy_regen_per_turn: int = 0
## Баффы на весь отряд до конца миссии (Array[BuffEntry]).
var team_buffs: Array = []
## Баффы на конкретных богов до конца миссии: [{"resource_path", "buffs": Array[BuffEntry]}].
var target_buffs: Array = []


func _init(p_mission: MissionResource = null, p_heroes: Array[String] = []) -> void:
	mission = p_mission
	if p_mission != null and not p_mission.scenes.is_empty():
		scene_index = 0
		scene = p_mission.scenes[0] as MissionSceneResource
	if not p_heroes.is_empty():
		heroes = p_heroes.duplicate()
		for hero_path in heroes:
			var clean_path := hero_path.strip_edges()
			if clean_path != "":
				hero_majesty[clean_path] = 0


## Живые (не павшие в этой миссии) боги отряда по позициям — для следующего боя.
func battle_heroes() -> Array[String]:
	var out: Array[String] = ["", "", "", ""]
	for i in range(mini(4, heroes.size())):
		if heroes[i] != "" and not dead_heroes.has(heroes[i]):
			out[i] = heroes[i]
	return out


func set_scene(scene_res: MissionSceneResource) -> void:
	scene = scene_res
	if mission == null or scene_res == null:
		return
	var idx := mission.scenes.find(scene_res)
	if idx >= 0:
		scene_index = idx


func advance_to_next_scene() -> bool:
	if mission == null:
		return false
	scene_index += 1
	if scene_index >= 0 and scene_index < mission.scenes.size():
		scene = mission.scenes[scene_index] as MissionSceneResource
		return scene != null
	scene = null
	return false


func advance_after_battle() -> bool:
	if next_scene_after_battle != null:
		set_scene(next_scene_after_battle)
		next_scene_after_battle = null
		return scene != null
	return advance_to_next_scene()


## Раздел "mission" файла сохранения (ключи прежние — старые сохранения читаются как есть).
## Пути обычные — SaveSystem заменяет их постоянными ссылками (SaveRefs).
func to_save_dict() -> Dictionary:
	return {
		"current_mission_path": mission.resource_path if mission != null else "",
		"mission_heroes": heroes.duplicate(),
		"mission_heroes_set": heroes_set,
		"mission_dead_heroes": dead_heroes.duplicate(),
		"hero_majesty": hero_majesty.duplicate(),
		"granted_rewards": granted_rewards.duplicate(true),
		"played_random_dialogues": played_random_dialogues.duplicate(),
	}


static func from_save_dict(src: Dictionary) -> MissionRun:
	var run := MissionRun.new()
	var mission_path := str(src.get("current_mission_path", ""))
	run.mission = load(mission_path) if mission_path != "" and ResourceLoader.exists(mission_path) else null
	run.heroes.assign((src.get("mission_heroes", ["", "", "", ""]) as Array).map(func(x): return str(x)))
	run.heroes_set = bool(src.get("mission_heroes_set", false))
	run.dead_heroes.assign((src.get("mission_dead_heroes", []) as Array).map(func(x): return str(x)).filter(func(x): return x != ""))
	var majesty: Variant = src.get("hero_majesty", {})
	if majesty is Dictionary:
		for path in majesty:
			run.hero_majesty[str(path)] = int(majesty[path])
	run.played_random_dialogues.assign((src.get("played_random_dialogues", []) as Array).map(func(x): return str(x)).filter(func(x): return x != ""))
	var rewards: Variant = src.get("granted_rewards", [])
	if rewards is Array:
		for entry in rewards:
			if entry is Dictionary:
				run.granted_rewards.append((entry as Dictionary).duplicate(true))
	return run
