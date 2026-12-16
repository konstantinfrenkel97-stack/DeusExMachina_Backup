extends MissionEffect
class_name NemesisEnemyEffect

## Отложенные эффекты на ВРАЖЕСКУЮ сторону боя с ближайшим непобеждённым немезидом
## локации location_id (CampaignState.pending_nemesis_enemy_effects). Применяются один
## раз, сразу после появления врагов, до первого раунда.
##   nemesis_hp_percent  — сам немезид теряет столько % максимального HP;
##   others_hp_percent   — все враги, кроме немезида, теряют столько %;
##   voodoo_curse_random — случайный живой враг (не немезид) получает «Куклу вуду» на 1 ход;
##   nemesis_buffs       — баффы/дебаффы самому немезиду на этот бой.
## Заменяет бывшие поля MissionOutcome.nemesis_enemy_hp_percent, nemesis_others_hp_percent,
## nemesis_voodoo_curse_random, nemesis_enemy_buffs.

@export var location_id: String = ""
@export var nemesis_hp_percent: int = 0
@export var others_hp_percent: int = 0
@export var voodoo_curse_random: bool = false
@export var nemesis_buffs: Array[BuffEntry] = []


func apply() -> void:
	var location := location_id.strip_edges()
	if location == "":
		return
	if nemesis_hp_percent != 0:
		CampaignState.nemeses.add_pending_nemesis_enemy_effect(location, "nemesis_hp_percent", nemesis_hp_percent)
	if others_hp_percent != 0:
		CampaignState.nemeses.add_pending_nemesis_enemy_effect(location, "others_hp_percent", others_hp_percent)
	if voodoo_curse_random:
		CampaignState.nemeses.add_pending_nemesis_enemy_effect(location, "voodoo_curse_random_except_nemesis")
	for b in nemesis_buffs:
		if b != null and b.value != 0:
			CampaignState.nemeses.add_pending_nemesis_enemy_effect(location, "nemesis_stat", b.value, {"stat": int(b.stat), "duration": int(b.duration)})


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if not Locations.exists(StringName(location_id.strip_edges())): out.append("неизвестная локация «%s»" % location_id)
	if nemesis_hp_percent == 0 and others_hp_percent == 0 and not voodoo_curse_random and nemesis_buffs.is_empty():
		out.append("эффект ничего не делает")
	out.append_array(MissionEffect.validate_buffs(nemesis_buffs, "nemesis_buffs"))
	return out

func describe() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if location_id.strip_edges() == "":
		return out
	for b in nemesis_buffs:
		if b != null and b.value != 0:
			var d := MissionEffect.describe_buff(b)
			out.append({"icon": d.icon, "text": Tr.t("%s — Немезис") % d.text})
	if nemesis_hp_percent != 0:
		out.append({"icon": MissionEffect.STAT_ICONS.health, "text": Tr.t("%s%% здоровья Немезиса") % MissionEffect.signed(nemesis_hp_percent)})
	if others_hp_percent != 0:
		out.append({"icon": MissionEffect.STAT_ICONS.health, "text": Tr.t("%s%% здоровья его свиты") % MissionEffect.signed(others_hp_percent)})
	return out
