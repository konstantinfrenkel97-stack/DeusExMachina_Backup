extends Node

## Текущая миссия — один объект на одно прохождение (Missions/mission_run.gd): отряд,
## сцена, величие, награды, флаги, иммунитеты, баффы до конца миссии. Создаётся заново в
## start_mission()/clear_mission_run() — данные прошлой миссии не перетекают в следующую.
var run: MissionRun = MissionRun.new()

var requested_mission_path: String = ""
var return_scene_path: String = ""
## Локация (русское имя, как в Doors/doors.gd), выбранная на экране «Ворота» —
## читается экраном Doors/mission_choice_screen.gd для показа её фона.
var pending_location: String = ""
## Путь к миссии, которая только что была завершена (для одноразовых реакций
## на экране кампании — например, диалог после конкретной миссии).
## Устанавливается в mission_scene.gd перед clear_mission_run(), читается и
## сбрасывается тем экраном, который на это реагирует.
var last_completed_mission_path: String = ""
## Путь к диалогу, который надо показать на экране кампании один раз после
## возврата туда (напр. реплика Мифа при провале миссии из-за пересыпа на пляже).
## Тем же приёмом, что last_completed_mission_path — намеренно НЕ сбрасывается в
## clear_mission_run(), читается и сбрасывается экраном кампании.
var pending_campaign_dialogue_path: String = ""
## Величие героя в текущей миссии изменилось (path == "" — сброшено у всех).
signal hero_majesty_changed(hero_path: String)

## Взводится battle_scene.gd перед возвратом на mission_scene.tscn, когда бой был
## ПОСЛЕДНИМ действием миссии (победа без дальнейших сцен, или поражение — после
## поражения дальше сцены миссии не идут). mission_scene.gd::_ready() проверяет этот
## флаг первым делом и, если он взведён, сразу показывает итоговый экран победы/
## поражения вместо обычной сцены — не переживает сохранение, одноразовый сигнал.
enum MissionEndKind { NONE, VICTORY, DEFEAT }
var pending_mission_end_kind: int = MissionEndKind.NONE

func start_mission(mission_res: MissionResource, heroes: Array[String]) -> bool:
	if mission_res == null or mission_res.scenes.is_empty():
		return false
	run = MissionRun.new(mission_res, heroes)
	run.heroes_set = true
	pending_mission_end_kind = MissionEndKind.NONE
	hero_majesty_changed.emit("")
	requested_mission_path = mission_res.resource_path
	return run.scene != null

func record_reward(reward: Reward) -> void:
	if reward == null or reward.resource == null:
		return
	run.granted_rewards.append({
		"kind": int(reward.kind),
		"resource_path": reward.resource.resource_path,
		"amount": int(reward.amount)
	})

func record_resolved_reward(reward: Reward, resolved_resource: Resource) -> void:
	if reward == null or resolved_resource == null:
		return
	run.granted_rewards.append({
		"kind": int(reward.kind),
		"resource_path": resolved_resource.resource_path,
		"amount": int(reward.amount),
		"title": reward.title,
	})

func get_hero_majesty(hero_path: String) -> int:
	var clean_path: String = hero_path.strip_edges()
	if clean_path == "":
		return 0
	return clampi(int(run.hero_majesty.get(clean_path, 0)), 0, 100)

func set_hero_majesty(hero_path: String, value: int) -> void:
	var clean_path: String = hero_path.strip_edges()
	if clean_path == "":
		return
	run.hero_majesty[clean_path] = clampi(value, 0, 100)
	hero_majesty_changed.emit(clean_path)

func add_hero_majesty(hero_path: String, delta: int) -> void:
	set_hero_majesty(hero_path, get_hero_majesty(hero_path) + delta)

func add_majesty_to_selected_heroes(delta: int) -> void:
	for hero_path in run.heroes:
		var clean_path: String = str(hero_path).strip_edges()
		if clean_path != "":
			add_hero_majesty(clean_path, delta)

## Возвращает (создавая при необходимости) запись статистики бога hero_path.
## Словарь — по ссылке, поэтому правки через возвращённый объект сохраняются в run.hero_battle_stats.
func _hero_stats_entry(hero_path: String) -> Dictionary:
	var clean_path: String = hero_path.strip_edges()
	if clean_path == "":
		return {}
	if not run.hero_battle_stats.has(clean_path):
		run.hero_battle_stats[clean_path] = {"dealt": 0, "taken": 0, "healed": 0, "forgetting": 0.0}
	return run.hero_battle_stats[clean_path]

func add_hero_damage_dealt(hero_path: String, amount: int) -> void:
	if amount <= 0:
		return
	var entry := _hero_stats_entry(hero_path)
	if entry.is_empty():
		return
	entry["dealt"] = int(entry.get("dealt", 0)) + amount

func add_hero_damage_taken(hero_path: String, amount: int) -> void:
	if amount <= 0:
		return
	var entry := _hero_stats_entry(hero_path)
	if entry.is_empty():
		return
	entry["taken"] = int(entry.get("taken", 0)) + amount

func add_hero_damage_healed(hero_path: String, amount: int) -> void:
	if amount <= 0:
		return
	var entry := _hero_stats_entry(hero_path)
	if entry.is_empty():
		return
	entry["healed"] = int(entry.get("healed", 0)) + amount

## Прирост забвения за миссию, по каждому богу (для итогового экрана статистики —
## см. mission_scene.gd::_add_hero_stats_row()). Копится из всех источников: 0.5 за
## саму миссию (в её конце), ForgettingDeltaEffect исходов, смерть в бою
## (battle_scene.gd::_apply_death_fading), сдача (battle_scene.gd::_do_surrender).
func add_hero_forgetting_gained(hero_path: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var entry := _hero_stats_entry(hero_path)
	if entry.is_empty():
		return
	entry["forgetting"] = float(entry.get("forgetting", 0.0)) + amount

func set_current_scene(scene_res: MissionSceneResource) -> void:
	run.set_scene(scene_res)

func advance_to_next_scene() -> bool:
	return run.advance_to_next_scene()

func advance_after_battle() -> bool:
	return run.advance_after_battle()

## Раздел "mission" файла сохранения.
func to_save_dict() -> Dictionary:
	return run.to_save_dict()

func from_save_dict(src: Dictionary) -> void:
	run = MissionRun.from_save_dict(src)
	hero_majesty_changed.emit("")

## Конец миссии (или выход из неё): новая пустая миссия вместо поштучного сброса полей.
func clear_mission_run() -> void:
	run = MissionRun.new()
	requested_mission_path = ""
	pending_mission_end_kind = MissionEndKind.NONE
	hero_majesty_changed.emit("")
