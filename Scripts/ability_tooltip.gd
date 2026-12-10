class_name AbilityTooltip
extends RefCounted
## Единый текст описания способности — и для боя (BattleUnitInfo), и для карточки бога
## в кампании (CampaignGodDetail). Формат:
##   === Название ===
##   Описание (авторский текст: что способность делает фактически, со всеми числами)
##
##   Урон: 42 (100% от атаки)          ← живое значение, золотым; «Чистый урон», если урон чистый
##   Стоимость / Величие / Цель
##
##   кружки позиций
## Если у способности нет авторского описания, вместо него перечисляются эффекты из данных
## (без заголовка «Дополнительно» и без длительности у мгновенных перемещений).
##
## В описании можно писать живые значения от атаки владельца: {atk:15} → «5 (15% от атаки)»,
## где 5 — 15% текущей атаки, выделенные золотым. Без владельца (например, вне боя
## без бога) остаётся «15% от атаки».

## Мгновенные эффекты: у них нет длительности, и в списке она не пишется.
const INSTANT_EFFECTS := [
	"target_push_forward", "target_pull_forward", "target_push_back", "self_push_forward",
	"self_push_back", "self_pull_forward", "push_forward", "push_back", "pull_forward",
	"enemy_push_back", "ally_pull_forward", "target_lose_majesty", "target_heal_percent",
	"self_heal_percent", "heal_flat", "dispel_buffs", "dispel_debuffs", "self_dispel_debuffs",
	"cleanse_all", "all_allies_dispel_debuffs", "dispel_accuracy_debuffs", "steal_buffs",
	"restart_battle", "self_damage_hp_percent", "self_damage_dealt_percent",
]


static func gold(text: String) -> String:
	# Токены, а не [color]: квадратные скобки экранирует StatIconFormatter.escape_bbcode_text.
	return "{gold}%s{/gold}" % text


## attack < 0 — значение атаки неизвестно (показываем только проценты).
static func live_value(percent: float, attack: int) -> String:
	var pct_text := ("%d" % int(percent)) if is_equal_approx(percent, roundf(percent)) else ("%.1f" % percent)
	if attack < 0:
		return Tr.t("%s%% от атаки") % pct_text
	return Tr.t("%s (%s%% от атаки)") % [gold(str(int(attack * percent / 100.0))), pct_text]


## Подставляет {atk:N} в описании.
static func expand_tokens(text: String, attack: int) -> String:
	var re := RegEx.new()
	re.compile("\\{atk:([0-9.]+)\\}")
	var out := text
	for m in re.search_all(text):
		out = out.replace(m.get_string(), live_value(float(m.get_string(1)), attack))
	return out


static func build(ability: AbilityResource, attack: int, user_is_enemy: bool) -> String:
	var lines: Array[String] = []
	lines.append("=== %s ===" % ability.get_display_name())
	var description: String = ability.get_display_description().strip_edges()
	var has_description := not DataTables.is_placeholder_description(description)
	if has_description:
		lines.append(expand_tokens(description, attack))
		lines.append("")

	if ability.damage_modifier > 0:
		var label := Tr.t("Чистый урон: %s") if ability.damage_type == "Pure" else Tr.t("Урон: %s")
		lines.append(label % live_value(ability.damage_modifier * 100.0, attack))
	if ability.majesty_cost > 0:
		lines.append(Tr.t("Стоимость: %d величия") % ability.majesty_cost)
	if ability.majesty_gain > 0:
		lines.append(Tr.t("Величие: +%d") % ability.majesty_gain)
	if ability.target_type != "":
		lines.append(Tr.t("Цель: %s") % DataTables.get_target_type_name(ability.target_type))

	if not has_description:
		var facts := describe_from_data(ability)
		if not facts.is_empty():
			lines.append("")
			for f in facts:
				lines.append("  • %s" % f)

	lines.append("")
	lines.append_array(StatIconFormatter.ability_position_lines(ability, user_is_enemy))
	return "\n".join(lines)


## Запасной вариант для способностей без авторского описания: эффекты из данных.
static func describe_from_data(ability: AbilityResource) -> Array[String]:
	var out: Array[String] = []
	if ability.extra_targets_count > 0:
		out.append(Tr.t("Дополнительные цели: +%d") % ability.extra_targets_count)
	for effect in ability.effect_types:
		var val: int = int(ability.effect_values.get(effect, 0))
		var text := DataTables.describe_effect(effect, val)
		if effect in INSTANT_EFFECTS:
			out.append(text)
		else:
			var dur: int = int(ability.effect_durations.get(effect, 1))
			out.append("%s (%s)" % [text, Tr.t("до конца боя") if dur == -1 else Tr.t("%d ход(ов)") % dur])
	var extra: String = ability.get_display_extra_effect_description().strip_edges()
	if not DataTables.is_placeholder_description(extra):
		out.append(extra)
	if ability.has_standard_hit_dot():
		var parts: Array[String] = []
		if ability.hit_dot_attack_ratio > 0.0:
			parts.append(live_value(ability.hit_dot_attack_ratio * 100.0, -1))
		if ability.hit_dot_target_max_hp_ratio > 0.0:
			parts.append(Tr.t("%d%% макс. здоровья цели") % int(round(ability.hit_dot_target_max_hp_ratio * 100.0)))
		var when := ""
		if ability.hit_dot_only_on_crit:
			when = Tr.t("При критическом ударе: ")
		elif ability.hit_dot_only_on_landed:
			when = Tr.t("При попадании: ")
		out.append(when + Tr.t("периодический урон %s на %d ход(ов).") % [" + ".join(parts), ability.hit_dot_duration])
	if ability.has_standard_crit_stun():
		out.append(Tr.t("При критическом ударе оглушает цель на %d ход(ов).") % ability.crit_stun_turns)
	if ability.never_miss:
		out.append(Tr.t("Не может промахнуться."))
	if ability.breaks_enemy_stances:
		out.append(Tr.t("Сбивает стойку цели."))
	if ability.is_stance:
		var stance := DataTables.get_stance_effect_description(ability.stance_effect_type)
		out.append(Tr.t("Стойка.") + ((" " + stance) if stance != "" else ""))
	if ability.condition != "" and ability.condition_effect != "":
		var cond_text := DataTables.describe_effect(ability.condition_effect, ability.condition_effect_value)
		var cdur: int = ability.condition_effect_duration
		if not (ability.condition_effect in INSTANT_EFFECTS):
			cond_text += " (%s)" % (Tr.t("до конца боя") if cdur == -1 else Tr.t("%d ход(ов)") % cdur)
		out.append("%s: %s." % [DataTables.get_condition_name(ability.condition).capitalize(), cond_text])
	if ability.mark_type != "":
		var mark := Tr.t("Ставит метку на позицию %d стороны %s") % [ability.mark_position + 1,
			Tr.t("врагов") if ability.mark_target_team == "enemy" else Tr.t("союзников")]
		if ability.mark_duration > 0:
			mark += Tr.t(" на %d ход(ов)") % ability.mark_duration
		out.append(mark + ".")
		if ability.mark_damage_percent > 0:
			out.append(Tr.t("Метка наносит урон: %s.") % live_value(ability.mark_damage_percent, -1))
		if ability.mark_effect_type != "":
			out.append(Tr.t("Метка: %s.") % DataTables.describe_effect(ability.mark_effect_type, ability.mark_effect_value))
	var marker := DataTables.get_ability_marker_description(ability.ability_marker)
	if marker != "":
		out.append(marker)
	return out
