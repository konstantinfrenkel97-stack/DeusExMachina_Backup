extends "res://Missions/mission_scene.gd"

## Сцена миссии для бота баланса (см. Tools/balance_bot/README.md, раздел «Миссии»).
##
## Та же логика Missions/mission_scene.gd — выбор исхода (проверки характеристик, флаги),
## все эффекты исходов, подготовка боя (_prepare_direct_battle, забвение за бой и т.д.).
## Подменено только то, что в игре делает переходы между экранами: reload_current_scene(),
## change_scene и экран исхода с кнопкой «Продолжить». Вместо них — bot_action, а цикл
## миссии (выбор варианта, бой, возврат в миссию) ведёт balance_bot.gd::_run_mission().
##
## Узел создаётся через new() и НЕ добавляется в дерево: интерфейс сцены не нужен.

## "choose" — показать текущую сцену (MissionState.current_scene) и выбрать вариант;
## "battle" — бой подготовлен (CombatManager заполнен), его нужно сыграть;
## "finish" — миссия окончена, исход в bot_victory / bot_end_reason.
var bot_action: String = ""
var bot_victory: bool = false
## victory / battle_loss / scripted_failure (исход с end_mission_as_failure) / rest_counter
## (счётчик отдыха перешёл порог) — причина конца миссии.
var bot_end_reason: String = ""
## Проверка характеристики последнего выбора: {"stat", "chance", "success"} или пусто.
var bot_last_check: Dictionary = {}


## То, что делает _ready() после построения интерфейса: итог последнего боя миссии
## (MissionState.pending_mission_end_kind) или первая сцена.
func bot_enter() -> void:
	bot_action = ""
	if MissionState.pending_mission_end_kind != MissionState.MissionEndKind.NONE:
		var was_victory: bool = MissionState.pending_mission_end_kind == MissionState.MissionEndKind.VICTORY
		MissionState.pending_mission_end_kind = MissionState.MissionEndKind.NONE
		if bot_end_reason == "":
			bot_end_reason = "victory" if was_victory else "battle_loss"
		_finish_mission(was_victory, true)
		return
	if MissionState.current_scene == null and MissionState.current_mission != null and not MissionState.current_mission.scenes.is_empty():
		MissionState.set_current_scene(MissionState.current_mission.scenes[0] as MissionSceneResource)
	bot_action = "choose"


## Клик по варианту (как кнопка сцены): дальше — исход и его эффекты.
func bot_choose(choice) -> void:
	bot_action = ""
	bot_last_check = {}
	_on_choice_pressed(choice)


func bot_is_choice_available(choice) -> bool:
	return _is_choice_available(choice)


func _pick_outcome(choice):
	var stat_check = _res_prop(choice, "stat_check", null)
	if stat_check == null:
		return super(choice)
	var chance: float = stat_check.success_chance_percent(MissionState.selected_heroes, MissionState.pending_check_difficulty_delta)
	var picked = super(choice)
	bot_last_check = {
		"stat": stat_check.display_stat(),
		"chance": chance,
		"success": picked == _res_prop(choice, "success_outcome", null),
	}
	return picked


## В игре — текст исхода и кнопка «Продолжить»; здесь сразу применяем исход.
func _present_outcome(outcome, _choice) -> void:
	_apply_outcome_effects(outcome)


## Как в mission_scene.gd, только переходы — через bot_action.
func _apply_outcome_effects(outcome) -> void:
	if outcome == null:
		_advance_or_finish_mission()
		return
	for reward in _array_prop(outcome, "rewards"):
		_grant_and_record_reward(reward)
	_rest_counter_forced_failure = false
	_apply_outcome_mission_effects(outcome)
	if bool(_res_prop(outcome, "end_mission_as_failure", false)) or _rest_counter_forced_failure:
		bot_end_reason = "rest_counter" if _rest_counter_forced_failure else "scripted_failure"
		_finish_mission(false, true)
		return
	if bool(_res_prop(outcome, "restart_current_scene", false)):
		bot_action = "choose"
		return
	var next_scene = _res_prop(outcome, "next_scene", null) as MissionSceneResource
	var battle = _res_prop(outcome, "battle", null)
	if battle != null:
		MissionState.next_scene_after_battle = next_scene
		_launch_battle(battle, outcome)
		return
	if next_scene != null:
		MissionState.set_current_scene(next_scene)
		bot_action = "choose"
		return
	_advance_or_finish_mission()


func _launch_battle(battle, outcome = null) -> void:
	_prepare_direct_battle(battle)
	_arm_post_battle_effects(outcome)
	bot_action = "battle"


func _handle_legacy(choice) -> void:
	var next_scene = _res_prop(choice, "next_scene", null) as MissionSceneResource
	var formation = _res_prop(choice, "formation", null)
	if formation != null or bool(_res_prop(choice, "launch_battle", false)):
		MissionState.next_scene_after_battle = next_scene
		if formation != null:
			CombatManager.pending_formation_enemies = formation.get_enemy_paths()
		_apply_mission_location()
		CombatManager.is_mission_battle = true
		_prepare_legacy_direct_battle(formation)
		bot_action = "battle"
		return
	if next_scene != null:
		MissionState.set_current_scene(next_scene)
		bot_action = "choose"
		return
	_advance_or_finish_mission()


func _advance_or_finish_mission() -> void:
	if MissionState.advance_to_next_scene():
		bot_action = "choose"
		return
	_finish_mission()


## Без экранов итога и без CampaignState.complete_mission() — та сохраняет игру
## в слот «Автосохранение», а бот не должен трогать сохранения игрока.
func _finish_mission(victory: bool = true, _show_summary: bool = true) -> void:
	_apply_mission_end_forgetting()
	bot_action = "finish"
	bot_victory = victory
	if bot_end_reason == "":
		bot_end_reason = "victory" if victory else "failure"
