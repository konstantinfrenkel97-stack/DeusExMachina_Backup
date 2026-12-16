extends MissionEffect
class_name ForgettingDeltaEffect

## Немедленно меняет уровень забвения у всех живых богов отряда миссии (не привязано к
## следующему бою — работает и когда миссия оканчивается поражением). Положительное
## значение усиливает забвение. Заменяет бывшее поле MissionOutcome.hero_forgetting_delta.

@export var amount: float = 0.0


func apply() -> void:
	if amount == 0.0:
		return
	for hero_path in MissionState.selected_heroes:
		var clean_path: String = str(hero_path).strip_edges()
		if clean_path == "" or CampaignState.gods.is_god_dead(clean_path):
			continue
		CampaignState.gods.add_god_forgetting(clean_path, amount)
		MissionState.add_hero_forgetting_gained(clean_path, amount)


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if amount == 0.0: out.append_array(["нулевое изменение забвения"])
	return out

func describe() -> Array[Dictionary]:
	if amount == 0.0:
		return []
	return [{"icon": "", "text": Tr.t("Забвение отряда %s%s") % ["+" if amount > 0 else "", str(snappedf(amount, 0.01))]}]
