extends MissionEffect
class_name FlagEffect

## Ставит флаг: флаг МИССИИ (MissionState.mission_flags, сбрасывается при старте и конце
## миссии, его читает MissionChoice.flag_outcomes) или сюжетный флаг КАМПАНИИ
## (CampaignState.story_flags, навсегда — напр. "Откровенность Локи").
## Заменяет бывшие поля MissionOutcome.set_mission_flag / set_story_flag.

enum Scope { MISSION, STORY }

@export var flag: String = ""
@export var scope: Scope = Scope.MISSION


func apply() -> void:
	var name := flag.strip_edges() if scope == Scope.STORY else flag
	if name == "":
		return
	if scope == Scope.STORY:
		CampaignState.set_story_flag(name)
	else:
		MissionState.mission_flags[name] = true


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if flag.strip_edges() == "": out.append_array(["пустое имя флага"])
	return out
