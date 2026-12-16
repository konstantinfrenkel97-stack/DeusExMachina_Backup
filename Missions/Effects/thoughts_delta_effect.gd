extends MissionEffect
class_name ThoughtsDeltaEffect

## Немедленное изменение мыслей игрока в кампании (отрицательное — цена выбора).
## Заменяет бывшее поле MissionOutcome.thoughts_delta.

@export var amount: int = 0


func apply() -> void:
	if amount != 0:
		CampaignState.currencies.add_currency_amount(CampaignState.THOUGHTS_PATH, amount)


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if amount == 0: out.append_array(["нулевое изменение мыслей"])
	return out

func describe() -> Array[Dictionary]:
	if amount == 0:
		return []
	var icon: Variant = ""
	var thoughts := load(CampaignState.THOUGHTS_PATH) as Resource
	if thoughts != null and thoughts.get("icon") is Texture2D:
		icon = thoughts.get("icon")
	return [{"icon": icon, "text": Tr.t("%s мыслей") % MissionEffect.signed(amount)}]
