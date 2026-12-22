class_name AbilityTooltip
extends RefCounted
## Единый текст описания способности — и для боя (BattleUnitInfo), и для карточки бога
## в кампании (CampaignGodDetail). Формат:
##   === Название ===
##   Наносит 42 урона (100% от атаки). Описание (авторский текст: что способность делает
##   фактически, со всеми числами)       ← урон — живое значение, золотым, первой фразой
##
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
		return Tr.f("%s%% от атаки", pct_text)
	return Tr.f("%s (%s%% от атаки)", [gold(str(int(attack * percent / 100.0))), pct_text])


## Подставляет {atk:N} в описании.
static func expand_tokens(text: String, attack: int) -> String:
	var re := RegEx.new()
	re.compile("\\{atk:([0-9.]+)\\}")
	var out := text
	for m in re.search_all(text):
		out = out.replace(m.get_string(), live_value(float(m.get_string(1)), attack))
	return out


## with_positions = false — без строки позиций (карточка бойца показывает её в строке
## названия, чтобы описание помещалось в карточку).
static func build(ability: AbilityResource, attack: int, user_is_enemy: bool, with_positions: bool = true) -> String:
	var lines: Array[String] = []
	lines.append("=== %s ===" % ability.get_display_name())
	# Позиции — сверху (владелец, 17 декабря): с каких линий применяется → по каким бьёт,
	# одной строкой кружков, чтобы не отнимать место у описания.
	if with_positions:
		lines.append(StatIconFormatter.ability_position_row(ability, user_is_enemy))
	var description: String = ability.get_display_description().strip_edges()
	var has_description := not DataTables.is_placeholder_description(description)
	# Урон — первой фразой описания (владелец, 15 декабря: урон должен быть в самом описании,
	# а не отдельной строкой ниже).
	var damage := damage_sentence(ability, attack)
	if has_description:
		lines.append(expand_tokens(description, attack) if damage == "" else damage + " " + expand_tokens(description, attack))
		lines.append("")
	elif damage != "":
		lines.append(damage)
		lines.append("")
	if ability.majesty_cost > 0:
		lines.append(Tr.f("Стоимость: %d величия", ability.majesty_cost))
	if ability.majesty_gain > 0:
		lines.append(Tr.f("Величие: +%d", ability.majesty_gain))
	if ability.target_type != TargetTypes.NONE:
		lines.append(Tr.f("Цель: %s", DataTables.get_target_type_name(ability.target_type)))

	if not has_description:
		var facts := describe_from_data(ability)
		if not facts.is_empty():
			lines.append("")
			for f in facts:
				lines.append("  • %s" % f)

	return "\n".join(lines).strip_edges()


## «Наносит 36 урона (120% от атаки).» — урон способности по противнику; "" если урона нет.
## attack < 0 — атака владельца неизвестна (карточка вне боя без бога): только проценты.
static func damage_sentence(ability: AbilityResource, attack: int) -> String:
	if ability.damage_modifier <= 0 or ability.target_type in [TargetTypes.SELF, TargetTypes.ALLY, TargetTypes.ALL_ALLIES]:
		return ""
	var pct := ability.damage_modifier * 100.0
	var pct_text := ("%d" % int(pct)) if is_equal_approx(pct, roundf(pct)) else ("%.1f" % pct)
	var pure := ability.damage_type == "Pure"
	var all := ability.target_type == TargetTypes.ALL_ENEMIES
	if attack < 0:
		var t := ""
		if pure: t = Tr.t("Наносит всем противникам чистый урон: %s%% от атаки.") if all else Tr.t("Наносит чистый урон: %s%% от атаки.")
		else: t = Tr.t("Наносит всем противникам урон: %s%% от атаки.") if all else Tr.t("Наносит урон: %s%% от атаки.")
		return t % pct_text
	var amount := gold(str(int(attack * pct / 100.0)))
	var f := ""
	if pure: f = Tr.t("Наносит всем противникам %s чистого урона (%s%% от атаки).") if all else Tr.t("Наносит %s чистого урона (%s%% от атаки).")
	else: f = Tr.t("Наносит всем противникам %s урона (%s%% от атаки).") if all else Tr.t("Наносит %s урона (%s%% от атаки).")
	return f % [amount, pct_text]


## Запасной вариант для способностей без авторского описания: эффекты из данных.
static func describe_from_data(ability: AbilityResource) -> Array[String]:
	var out: Array[String] = []
	if ability.extra_targets_count > 0:
		out.append(Tr.f("Дополнительные цели: +%d", ability.extra_targets_count))
	for effect in ability.effect_types:
		var val: int = int(ability.effect_values.get(effect, 0))
		var text := DataTables.describe_effect(effect, val)
		if effect in INSTANT_EFFECTS:
			out.append(text)
		else:
			var dur: int = int(ability.effect_durations.get(effect, 1))
			out.append("%s (%s)" % [text, Tr.t("до конца боя") if dur == -1 else Tr.f("%d {ход|хода|ходов}", dur)])
	var extra: String = ability.get_display_extra_effect_description().strip_edges()
	if not DataTables.is_placeholder_description(extra):
		out.append(extra)
	if ability.has_standard_hit_dot():
		var parts: Array[String] = []
		if ability.hit_dot_attack_ratio > 0.0:
			parts.append(live_value(ability.hit_dot_attack_ratio * 100.0, -1))
		if ability.hit_dot_target_max_hp_ratio > 0.0:
			parts.append(Tr.f("%d%% макс. здоровья цели", int(round(ability.hit_dot_target_max_hp_ratio * 100.0))))
		var when := ""
		if ability.hit_dot_only_on_crit:
			when = Tr.t("При критическом ударе: ")
		elif ability.hit_dot_only_on_landed:
			when = Tr.t("При попадании: ")
		out.append(when + Tr.f("периодический урон %s на %d {ход|хода|ходов}.", [" + ".join(parts), ability.hit_dot_duration]))
	if ability.has_standard_crit_stun():
		out.append(Tr.f("При критическом ударе оглушает цель на %d {ход|хода|ходов}.", ability.crit_stun_turns))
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
			cond_text += " (%s)" % (Tr.t("до конца боя") if cdur == -1 else Tr.f("%d {ход|хода|ходов}", cdur))
		out.append("%s: %s." % [DataTables.get_condition_name(ability.condition).capitalize(), cond_text])
	if ability.mark_type != "":
		var mark := Tr.f("Ставит метку на позицию %d стороны %s", [ability.mark_position + 1,
			Tr.t("врагов") if ability.mark_target_team == "enemy" else Tr.t("союзников")])
		if ability.mark_duration > 0:
			mark += Tr.f(" на %d {ход|хода|ходов}", ability.mark_duration)
		out.append(mark + ".")
		if ability.mark_damage_percent > 0:
			out.append(Tr.f("Метка наносит урон: %s.", live_value(ability.mark_damage_percent, -1)))
		if ability.mark_effect_type != "":
			out.append(Tr.f("Метка: %s.", DataTables.describe_effect(ability.mark_effect_type, ability.mark_effect_value)))
	var marker := DataTables.get_ability_marker_description(ability.ability_marker)
	if marker != "":
		out.append(marker)
	return out
