extends MissionEffect
class_name NemesisHeroBuffEffect

## Отложенный бафф богам на бой с ближайшим непобеждённым немезидом локации location_id
## (см. CampaignState.pending_nemesis_buffs; id локации — как в CombatManager.
## selected_location_id, напр. "clouds"). Ждёт сколько потребуется — не обязательно
## следующий бой — и переживает сохранение.
## Кому: all_heroes = true — каждому богу ТЕКУЩЕГО отряда миссии по отдельности,
## иначе — богу god. Что: величие majesty и/или баффы характеристик buffs.
## Заменяет бывшие поля MissionOutcome.nemesis_buff_god/_majesty/_stat/_extra_stats/
## _location_id/_all_heroes (бывший nemesis_buff_stat — первый элемент buffs).

@export var location_id: String = ""
@export var all_heroes: bool = false
@export var god: CharacterResource
@export var majesty: int = 0
@export var buffs: Array[BuffEntry] = []


func apply() -> void:
	var location := location_id.strip_edges()
	if location == "" or (majesty == 0 and buffs.is_empty()):
		return
	var targets: Array[String] = []
	if all_heroes:
		for hero_path_value in MissionState.selected_heroes:
			var hero_path: String = str(hero_path_value).strip_edges()
			if hero_path != "":
				targets.append(hero_path)
	elif god != null and god.resource_path != "":
		targets.append(god.resource_path)
	var first: BuffEntry = buffs[0] if not buffs.is_empty() else null
	for target_path in targets:
		# Величие идёт одной записью вместе с первым баффом (как было в старом поле).
		CampaignState.nemeses.add_pending_nemesis_buff(location, target_path, majesty,
			int(first.stat) if first != null else -1,
			int(first.value) if first != null else 0,
			int(first.duration) if first != null else -1)
		for i in range(1, buffs.size()):
			var extra := buffs[i]
			if extra != null:
				CampaignState.nemeses.add_pending_nemesis_buff(location, target_path, 0, int(extra.stat), int(extra.value), int(extra.duration))


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if not Locations.exists(StringName(location_id.strip_edges())): out.append("неизвестная локация «%s»" % location_id)
	if not all_heroes and god == null: out.append("не указан бог и не all_heroes")
	if majesty == 0 and buffs.is_empty(): out.append("ни величия, ни баффов")
	out.append_array(MissionEffect.validate_buffs(buffs, "buffs"))
	return out

func describe() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if location_id.strip_edges() == "":
		return out
	var who := Tr.t("весь отряд") if all_heroes else (god.get_display_name() if god != null else Tr.t("бог"))
	if majesty != 0:
		out.append({"icon": MissionEffect.STAT_ICONS.glory, "text": Tr.t("%s величия — %s в бою с Немезисом") % [MissionEffect.signed(majesty), who]})
	for b in buffs:
		if b != null:
			var d := MissionEffect.describe_buff(b)
			out.append({"icon": d.icon, "text": Tr.t("%s — %s в бою с Немезисом") % [d.text, who]})
	return out
