extends MissionEffect
class_name RumWholeTeamEffect

## В следующем бою заклинание «Ром» бьёт не только выбранную цель, но и всю её команду
## (союзников или врагов — смотря кого выбрал игрок при касте).
## Заменяет бывшее поле MissionOutcome.rum_spell_whole_team_next_battle.


func apply() -> void:
	CombatManager.battle.rum_spell_whole_team = true


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	return []

func describe() -> Array[Dictionary]:
	return [{"icon": "", "text": Tr.t("«Ром» действует на весь отряд в следующем бою")}]
