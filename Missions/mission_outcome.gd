extends Resource
class_name MissionOutcome

## Итог выбора в миссии — что происходит при разрешении варианта.
##
## Здесь только СТРУКТУРА исхода: текст, куда идти дальше (сцена / та же сцена заново /
## бой / провал миссии), награды и постбоевые флаги ИМЕННО этого боя. Вся механика
## («+15 фантазии», «бафф Одину в бою с Немезисом», «−3 точности Кобольдам навсегда»…) —
## в списке effects: каждый эффект — отдельный под-ресурс MissionEffect, который сам себя
## применяет и описывает (см. Missions/Effects/README.md). Плоских полей-эффектов больше нет.

# Текст-итог (показывается игроку после разрешения выбора).
@export_multiline var result_text: String = ""
@export_group("Localization")
@export_group("")
# Перейти к другому диалогу (null = завершить сцену/вернуться к списку миссии).
@export var next_scene: MissionSceneResource
# Перезапустить ТЕКУЩУЮ сцену заново (для циклов вроде "отдохнуть ещё немного").
# Godot не поддерживает self-reference .tres через ext_resource, поэтому цикл на ту
# же сцену выражается этим флагом, а не next_scene. Если true — next_scene/battle
# игнорируются.
@export var restart_current_scene: bool = false
# Запустить бой (null = без боя).
@export var battle: BattleConfig
# Награды: Array[Reward].
@export var rewards: Array[Reward] = []
# Механика исхода — применяются по порядку при нажатии «Продолжить» (см. apply_effects()).
@export var effects: Array[MissionEffect] = []
# Если true — миссия немедленно считается проваленной (без боя и наград), игрок
# возвращается на экран кампании. Для сценариев мгновенного поражения ("вас удалили с арены").
# Это переход (куда идти после исхода), а не эффект, поэтому поле, а не MissionEffect.
@export var end_mission_as_failure: bool = false

@export_group("После этого боя")
# Постбоевые флаги ЭТОГО конкретного боя (поле battle выше) — срабатывают один раз сразу
# после ПОБЕДЫ в нём, до перехода на next_scene (CombatManager.battle.zero_hero_majesty_after/
# restore_hero_hp_after, battle_scene.gd::_return_to_mission_after_battle). При поражении не
# применяются. Это настройки боя, а не эффекты исхода: в момент исхода им нечего делать.
# Обнуляет банк величия (MissionState.run.hero_majesty) всех героев отряда после победы.
@export var zero_hero_majesty_after_battle: bool = false
# Возвращает HP каждого героя к значению, которое было ПЕРЕД началом именно этого боя.
@export var restore_hero_hp_to_pre_battle_after_battle: bool = false
@export_group("")


## Применяет все эффекты исхода по порядку. Если какой-то эффект требует немедленно
## провалить миссию (RestCounterEffect), он взводит MissionState.run.forced_failure —
## вызывающий сбрасывает флаг перед вызовом и читает после.
func apply_effects() -> void:
	for effect in effects:
		if effect != null:
			effect.apply()


## Строки «последствий» под текстом исхода — от всех эффектов, по порядку.
func describe_effects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for effect in effects:
		if effect != null:
			out.append_array(effect.describe())
	return out
