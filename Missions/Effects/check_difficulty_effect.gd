extends MissionEffect
class_name CheckDifficultyEffect

## Одноразовое изменение сложности СЛЕДУЮЩЕЙ проверки характеристики в миссии
## (отрицательное — легче, напр. "жульничество"). Заменяет бывшее поле
## MissionOutcome.next_check_difficulty_delta.

@export var delta: int = 0


func apply() -> void:
	if delta != 0:
		MissionState.pending_check_difficulty_delta += delta


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if delta == 0: out.append_array(["нулевое изменение сложности"])
	return out

func describe() -> Array[Dictionary]:
	if delta == 0:
		return []
	return [{"icon": "", "text": Tr.t("Следующая проверка %s на %d%%") % [Tr.t("сложнее") if delta > 0 else Tr.t("легче"), absi(delta)]}]
