extends MissionEffect
class_name PermanentEnemyAccuracyEffect

## Постоянный (на весь остаток игры, все локации) штраф точности всем врагам этого вида —
## напр. Кобольд получает -5 точности навсегда. Враг указывается ресурсом и хранится по его
## id (CampaignState.permanent_enemy_accuracy_debuffs), а не по имени: имя переводится, id — нет.
## Заменяет бывшие поля MissionOutcome.permanent_enemy_debuff_unit/_accuracy.

@export var enemy: CharacterResource
@export var amount: int = 0


func apply() -> void:
	if enemy != null and amount != 0:
		CampaignState.add_permanent_enemy_accuracy_debuff(enemy.id, amount)


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if enemy == null: out.append("не указан враг")
	elif enemy.id == &"" or not GameRegistry.has(enemy.id): out.append("у врага нет id в реестре")
	if amount == 0: out.append("нулевой штраф")
	return out

func describe() -> Array[Dictionary]:
	if enemy == null or amount == 0:
		return []
	return [{"icon": MissionEffect.STAT_ICONS.accuracy, "text": Tr.t("%s — %s навсегда") % [MissionEffect.signed(amount), enemy.get_display_name()]}]
