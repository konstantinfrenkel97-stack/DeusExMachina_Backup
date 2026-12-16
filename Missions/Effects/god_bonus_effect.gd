extends MissionEffect
class_name GodBonusEffect

## Бонус одному богу. Кому — поле target:
##   SPECIFIC      — заранее выбранный бог (god); не обязательно в отряде;
##   HIGHEST_ARMOR — бог ТЕКУЩЕГО отряда миссии с наибольшей бронёй на момент исхода
##                   (живой; при равенстве — первый по порядку в отряде).
## Что получает (поля независимы, применяются в этом порядке):
##   crit_bonus     — постоянный (до конца игры) бонус удачи, доли от 1.0 (0.02 = +2%);
##   max_hp_bonus   — постоянный бонус максимального здоровья, очки;
##   hp_percent_now — немедленное изменение текущего здоровья в % от максимума.
## Заменяет бывшие поля MissionOutcome.permanent_god_crit_bonus_*,
## permanent_god_max_hp_bonus_*, highest_armor_hero_permanent_crit_bonus,
## highest_armor_hero_hp_percent_delta.

enum Target { SPECIFIC, HIGHEST_ARMOR }

@export var target: Target = Target.SPECIFIC
@export var god: CharacterResource
@export var crit_bonus: float = 0.0
@export var max_hp_bonus: int = 0
@export var hp_percent_now: int = 0


func apply() -> void:
	if crit_bonus == 0.0 and max_hp_bonus == 0 and hp_percent_now == 0:
		return
	var path := _target_path()
	if path == "":
		return
	if crit_bonus != 0.0:
		CampaignState.add_permanent_god_crit_bonus(path, crit_bonus)
	if max_hp_bonus != 0:
		CampaignState.add_permanent_god_max_hp_bonus(path, max_hp_bonus)
	if hp_percent_now != 0:
		var max_hp: int = CampaignState.gods.get_god_max_hp(path)
		var amount: int = int(round(float(max_hp) * float(hp_percent_now) / 100.0))
		if amount == 0:
			amount = 1 if hp_percent_now > 0 else -1
		CampaignState.gods.set_god_current_hp(path, CampaignState.gods.get_god_current_hp(path) + amount, max_hp)


func _target_path() -> String:
	if target == Target.SPECIFIC:
		return god.resource_path if god != null else ""
	return hero_with_highest_armor()


## Путь бога текущего отряда миссии с наибольшей бронёй CharacterResource.armor;
## мёртвые пропускаются, при равенстве — первый по порядку. "" если живых нет.
static func hero_with_highest_armor() -> String:
	var best_path: String = ""
	var best_armor: int = -1
	for hero_path_value in MissionState.selected_heroes:
		var hero_path: String = str(hero_path_value).strip_edges()
		if hero_path == "" or CampaignState.gods.is_god_dead(hero_path):
			continue
		var res: CharacterResource = CampaignState.gods.load_character_resource(hero_path)
		if res == null:
			continue
		if res.armor > best_armor:
			best_armor = res.armor
			best_path = hero_path
	return best_path


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if target == Target.SPECIFIC and god == null: out.append("SPECIFIC без бога")
	if crit_bonus == 0.0 and max_hp_bonus == 0 and hp_percent_now == 0: out.append("все бонусы нулевые")
	return out

func describe() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var S := MissionEffect.STAT_ICONS
	if target == Target.SPECIFIC:
		if god == null:
			return out
		var who := god.get_display_name()
		if crit_bonus != 0.0:
			out.append({"icon": S.luck, "text": Tr.t("%s крит. — %s навсегда") % [signed_number(crit_bonus), who]})
		if max_hp_bonus != 0:
			out.append({"icon": S.health, "text": Tr.t("%s к макс. здоровью — %s навсегда") % [MissionEffect.signed(max_hp_bonus), who]})
		if hp_percent_now != 0:
			out.append({"icon": S.health, "text": "%s — %s" % [Tr.t("%s%% здоровья") % MissionEffect.signed(hp_percent_now), who]})
		return out
	if crit_bonus != 0.0:
		out.append({"icon": S.luck, "text": Tr.t("%s крит. — бог с наибольшей бронёй, навсегда") % signed_number(crit_bonus)})
	if max_hp_bonus != 0:
		out.append({"icon": S.health, "text": Tr.t("%s к макс. здоровью — %s навсегда") % [MissionEffect.signed(max_hp_bonus), Tr.t("бог с наибольшей бронёй")]})
	if hp_percent_now != 0:
		out.append({"icon": S.health, "text": Tr.t("%s%% здоровья — бог с наибольшей бронёй") % MissionEffect.signed(hp_percent_now)})
	return out


static func signed_number(v: float) -> String:
	var t := str(snappedf(v, 0.01)) if absf(v) < 1.0 else str(int(round(v)))
	return ("+" + t) if v > 0 else t
