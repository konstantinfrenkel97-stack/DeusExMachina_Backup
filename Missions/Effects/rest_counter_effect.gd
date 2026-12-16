extends MissionEffect
class_name RestCounterEffect

## Счётчик отдыха миссии (MissionState.run.rest_counter) — для циклов вроде
## "Отдохнуть ещё немного". Порядок: сперва прибавляется delta; если задан
## fail_threshold и счётчик его достиг — миссия проваливается (MissionState.
## outcome_forced_failure), а на экране кампании один раз проигрывается fail_dialogue_path;
## иначе — штраф инициативы (initiative_penalty: герои получают в следующем бою дебафф
## инициативы, равный счётчику, после чего он обнуляется) или просто reset.
## Заменяет бывшие поля MissionOutcome.rest_counter_* и apply_rest_counter_initiative_penalty.

@export var delta: int = 0
@export var reset: bool = false
@export var fail_threshold: int = 0
@export_file("*.tres") var fail_dialogue_path: String = ""
@export var initiative_penalty: bool = false


func apply() -> void:
	if delta != 0:
		MissionState.run.rest_counter += delta
	if fail_threshold > 0 and MissionState.run.rest_counter >= fail_threshold:
		var fail_dialogue: String = fail_dialogue_path.strip_edges()
		if fail_dialogue != "":
			MissionState.pending_campaign_dialogue_path = fail_dialogue
		MissionState.run.forced_failure = true
		return
	if initiative_penalty:
		var penalty := MissionState.run.rest_counter
		if penalty > 0:
			var initiative_debuff := BuffEntry.new()
			initiative_debuff.stat = BuffEntry.Stat.INITIATIVE
			initiative_debuff.value = -penalty
			initiative_debuff.duration = 1
			CombatManager.battle.hero_buffs.append(initiative_debuff)
		MissionState.run.rest_counter = 0
	elif reset:
		MissionState.run.rest_counter = 0


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if delta == 0 and not reset and fail_threshold <= 0 and not initiative_penalty: out.append("эффект ничего не делает")
	if fail_dialogue_path.strip_edges() != "" and not ResourceLoader.exists(fail_dialogue_path.strip_edges()):
		out.append("нет диалога %s" % fail_dialogue_path)
	return out
