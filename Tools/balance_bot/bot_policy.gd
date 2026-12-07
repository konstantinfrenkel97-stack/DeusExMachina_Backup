extends RefCounted

## Политика бота баланса: решает за богов, что делать в их ход — заклинание (или нет),
## затем способность/ульта и цель. Действует только через те же точки входа, что и клики
## игрока (BattleTargeting._on_ability_clicked/_on_ultimate_clicked/_on_unit_selected,
## BattleSpells._on_spell_clicked), поэтому все проверки и стоимость — как в игре.
##
## Выбор способности — softmax по линейной оценке w·φ, где φ — признаки ситуации
## (см. FEATURE_NAMES), а w — веса конкретной способности конкретного бога. Веса учатся
## на исходах боёв (REINFORCE с базовой линией): способности, которые чаще ведут к
## победе в похожих ситуациях, получают больший вес. Цель выбирается эвристикой
## (добить / сфокусировать самого раненого / самого опасного / вылечить самого слабого).

const FEATURE_NAMES := ["bias", "team_missing_hp", "self_missing_hp", "killable", "enemies_alive", "first_round"]
const N_FEATURES := 6
const ULT_PRIOR := 1.0
const KILL_PRIOR := 1.0
const SPELL_PRIOR := -0.5
## Суффикс ключа весов для варианта «способность на самого сильного союзника».
const STRONG_SUFFIX := "|сильнейший"
const WEIGHT_CLAMP := 8.0
const BASELINE_RATE := 0.02
## Заклинания, которые бот не применяет: «Перечитать» перезапускает сцену, а сдвиги
## союзников без планирования позиций только ломают расстановку.
const EXCLUDED_SPELL_EFFECTS := ["restart_battle", "pull_forward", "push_back"]

## "learned" — softmax по весам; "random" — случайный игрок: случайная доступная способность/
## заклинание и случайная допустимая цель.
var mode: String = "learned"
var learn: bool = false
## Температура softmax: 1 — исследование, ~0.3 — почти жадно; <= 0.05 — строго жадно.
var temperature: float = 1.0
var lr: float = 0.05
var spells_enabled: bool = true
var weights: Dictionary = {}
## Запрещённые в этом бою способности ("путь_бога|название") — для экспериментов «бог без способности».
var banned: Array = []
var baseline: float = 0.0
var episodes: int = 0

var _episode: Array = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


# ══════════════════════════════════════════════
#  Сохранение / загрузка весов
# ══════════════════════════════════════════════

func to_dict() -> Dictionary:
	return {"weights": weights, "baseline": baseline, "episodes": episodes, "features": FEATURE_NAMES}


func from_dict(data: Dictionary) -> void:
	weights.clear()
	var raw: Dictionary = data.get("weights", {})
	for key in raw.keys():
		var arr: Array = []
		for v in raw[key]:
			arr.append(float(v))
		while arr.size() < N_FEATURES:
			arr.append(0.0)
		weights[str(key)] = arr
	baseline = float(data.get("baseline", 0.0))
	episodes = int(data.get("episodes", 0))


func load_file(path: String) -> bool:
	if path == "" or not FileAccess.file_exists(path):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return false
	from_dict(parsed)
	return true


func save_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_dict(), "\t"))


# ══════════════════════════════════════════════
#  Эпизод (один бой) и обучение
# ══════════════════════════════════════════════

func begin_episode() -> void:
	_episode.clear()


## reward ∈ [-1, 1]: победа с запасом HP — ближе к 1, разгромное поражение — к -1.
func end_episode(reward: float) -> void:
	episodes += 1
	if learn and mode == "learned":
		var advantage := reward - baseline
		for decision in _episode:
			_apply_gradient(decision, advantage)
		baseline += BASELINE_RATE * (reward - baseline)
	_episode.clear()


func _apply_gradient(decision: Dictionary, advantage: float) -> void:
	var keys: Array = decision["keys"]
	var feats: Array = decision["feats"]
	var probs: Array = decision["probs"]
	var chosen: int = decision["chosen"]
	var t := maxf(temperature, 0.05)
	for j in range(keys.size()):
		var key: String = keys[j]
		if key == "" or not weights.has(key):
			continue
		var g: float = (1.0 if j == chosen else 0.0) - float(probs[j])
		var w: Array = weights[key]
		var phi: Array = feats[j]
		for f in range(N_FEATURES):
			w[f] = clampf(float(w[f]) + lr * advantage * g * float(phi[f]) / t, -WEIGHT_CLAMP, WEIGHT_CLAMP)


# ══════════════════════════════════════════════
#  Ход бога
# ══════════════════════════════════════════════

func take_turn(scene) -> void:
	var hero: Combatant = scene.state.active_unit
	if hero == null or hero.is_enemy:
		return
	scene.bot_note_hero_action(hero)
	if spells_enabled:
		_maybe_cast_spell(scene, hero)
		if not _turn_open(scene, hero):
			return
	var ctx := _context(scene, hero)
	var cands := _ability_candidates(scene, hero, ctx)
	if cands.is_empty():
		return
	var pick := _choose(cands)
	var c: Dictionary = cands[pick]
	if int(c["slot"]) < 0:
		scene._targeting.on_ultimate_clicked()
	else:
		scene._targeting.on_ability_clicked(int(c["slot"]))
	if _turn_open(scene, hero) and scene.waiting_for_target and c["target"] != null:
		# Марка на позицию ставится мимо _use_ability — отмечаем применение для статистики сами.
		var is_mark: bool = c["ability"].target_type == "Position"
		if is_mark:
			scene._bot_begin_action(hero, c["ability"])
		scene._targeting.on_unit_selected(c["target"])
		if is_mark:
			scene._bot_end_action()


func _turn_open(scene, hero: Combatant) -> bool:
	return scene.state.battle_running and scene.waiting_for_player and scene.state.active_unit == hero


func _context(scene, hero: Combatant) -> Dictionary:
	var hp := 0
	var max_hp := 0
	for h in _living_unique(scene.state.heroes_team):
		hp += h.current_hp
		max_hp += h.max_hp
	return {
		"team_missing": 1.0 - float(hp) / float(maxi(max_hp, 1)),
		"self_missing": 1.0 - float(hero.current_hp) / float(maxi(hero.max_hp, 1)),
		"enemies_alive": float(_living_unique(scene.state.enemies_team).size()) / 4.0,
		"first_round": 1.0 if scene.state.current_round <= 1 else 0.0,
	}


func _features(ctx: Dictionary, killable: bool) -> Array:
	return [1.0, ctx["team_missing"], ctx["self_missing"], 1.0 if killable else 0.0, ctx["enemies_alive"], ctx["first_round"]]


func _living_unique(team: Array) -> Array:
	var out: Array = []
	for u in team:
		if u != null and u.current_hp > 0 and not out.has(u):
			out.append(u)
	return out


# ══════════════════════════════════════════════
#  Способности
# ══════════════════════════════════════════════

func _ability_candidates(scene, hero: Combatant, ctx: Dictionary) -> Array:
	var out: Array = []
	for i in range(mini(4, hero.active_abilities.size())):
		var ab: AbilityResource = hero.active_abilities[i]
		if ab == null or not scene._targeting.is_ability_usable(hero, ab):
			continue
		_add_candidates(out, scene, hero, ab, i, ctx)
	var ult: AbilityResource = hero.ultimate_ability
	if ult != null and (hero.active_abilities.is_empty() or ult != hero.active_abilities[0]) \
			and not _ultimate_blocked(hero) and scene._targeting.is_ability_usable(hero, ult):
		_add_candidates(out, scene, hero, ult, -1, ctx)
	return out


## Способность на союзника пробуется на двух целях — самом раненом и самом сильном атакующем
## (лечение/защита нужны первому, усиление атаки — второму); какой вариант лучше, бот выучивает
## сам (у варианта «сильнейший» свой ключ весов). Если цель одна и та же — вариант один.
func _add_candidates(out: Array, scene, hero: Combatant, ab: AbilityResource, slot: int, ctx: Dictionary) -> void:
	if not banned.is_empty() and banned.has("%s|%s" % [hero.source_resource_path, ab.name]):
		return
	var target = _pick_target(scene, hero, ab, "weak")
	if _needs_manual_target(ab, slot < 0) and target == null:
		return
	out.append(_make_candidate(scene, hero, ab, slot, target, ctx))
	if _targets_ally(ab) and mode != "random":
		var strong = _pick_target(scene, hero, ab, "strong")
		if strong != null and strong != target:
			out.append(_make_candidate(scene, hero, ab, slot, strong, ctx, STRONG_SUFFIX))


func _targets_ally(ab: AbilityResource) -> bool:
	return ab.target_type == "Ally" or (ab.target_type == "Position" and ab.mark_target_team == "ally")


func _make_candidate(scene, hero: Combatant, ab: AbilityResource, slot: int, target, ctx: Dictionary, key_suffix: String = "") -> Dictionary:
	var key := "%s|%s%s" % [hero.source_resource_path, ab.name, key_suffix]
	if not weights.has(key):
		var w: Array = []
		w.resize(N_FEATURES)
		w.fill(0.0)
		w[0] = ULT_PRIOR if slot < 0 else 0.0
		w[3] = KILL_PRIOR if ab.damage_modifier > 0.0 else 0.0
		weights[key] = w
	return {"key": key, "slot": slot, "ability": ab, "target": target, "feats": _features(ctx, _is_killable(scene, hero, ab, target))}


func _needs_manual_target(ab: AbilityResource, is_ultimate: bool) -> bool:
	if ab.target_type == "Enemy" or ab.target_type == "Ally":
		return true
	return not is_ultimate and ab.target_type == "Position"


func _ultimate_blocked(hero: Combatant) -> bool:
	for e in hero.active_effects:
		if Combatant._effect_get(e, "effect_id", "") == "ultimate_blocked":
			return true
	return false


func _is_killable(scene, hero: Combatant, ab: AbilityResource, target) -> bool:
	if ab.damage_modifier <= 0.0:
		return false
	if ab.target_type == "Enemy" and target != null:
		return CombatCalculator.preview_ability_damage(hero, target, ab) >= target.current_hp
	if ab.target_type == "All_Enemies":
		for e in _living_unique(scene.state.enemies_team):
			if CombatCalculator.preview_ability_damage(hero, e, ab) >= e.current_hp:
				return true
	return false


func _pick_target(scene, hero: Combatant, ab: AbilityResource, ally_variant: String = "weak"):
	if mode == "random":
		return _random_target(scene, hero, ab)
	match ab.target_type:
		"Enemy":
			var best = null
			var best_score := -INF
			for e in _living_unique(scene.state.enemies_team):
				if not scene._targeting.can_user_target_unit(hero, e, ab):
					continue
				var s := _enemy_target_score(hero, e, ab)
				if s > best_score:
					best_score = s
					best = e
			return best
		"Ally":
			var valid: Array = []
			for a in _living_unique(scene.state.heroes_team):
				if scene._targeting.can_user_target_unit(hero, a, ab):
					valid.append(a)
			if valid.is_empty():
				return null
			return _most_dangerous(valid) if ally_variant == "strong" else _lowest_hp_frac(valid)
		"Position":
			if ab.mark_target_team == "ally":
				var allies := _living_unique(scene.state.heroes_team)
				if allies.is_empty():
					return null
				return _most_dangerous(allies) if ally_variant == "strong" else _lowest_hp_frac(allies)
			return _most_dangerous(_living_unique(scene.state.enemies_team))
	return null


## Случайный игрок: любая допустимая цель с равной вероятностью.
func _random_target(scene, hero: Combatant, ab: AbilityResource):
	var pool: Array = []
	match ab.target_type:
		"Enemy":
			for e in _living_unique(scene.state.enemies_team):
				if scene._targeting.can_user_target_unit(hero, e, ab):
					pool.append(e)
		"Ally":
			for a in _living_unique(scene.state.heroes_team):
				if scene._targeting.can_user_target_unit(hero, a, ab):
					pool.append(a)
		"Position":
			pool = _living_unique(scene.state.heroes_team if ab.mark_target_team == "ally" else scene.state.enemies_team)
	return pool[_rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else null


## Оценка цели атаки: ожидаемая доля снятого HP + большой бонус за добивание,
## для способностей без урона — самый опасный (по урону) враг с учётом шанса попасть.
func _enemy_target_score(hero: Combatant, e: Combatant, ab: AbilityResource) -> float:
	var hit := 1.0 if ab.never_miss else CombatCalculator.get_hit_chance(hero.accuracy, e.evasion)
	if ab.damage_modifier > 0.0:
		var dmg := CombatCalculator.preview_ability_damage(hero, e, ab)
		var hp := maxi(e.current_hp, 1)
		var kill := 1.5 if dmg >= e.current_hp else 0.0
		return hit * (float(mini(dmg, hp)) / float(hp) + kill) + 0.002 * e.damage
	return hit * float(e.damage) / 100.0 + 0.0001 * e.current_hp


func _lowest_hp_frac(units: Array):
	var best = null
	var best_frac := INF
	for u in units:
		var frac := float(u.current_hp) / float(maxi(u.max_hp, 1))
		if frac < best_frac:
			best_frac = frac
			best = u
	return best


func _most_dangerous(units: Array):
	var best = null
	for u in units:
		if best == null or u.damage > best.damage:
			best = u
	return best


# ══════════════════════════════════════════════
#  Заклинания
# ══════════════════════════════════════════════

func _maybe_cast_spell(scene, hero: Combatant) -> void:
	if scene.state.spells_used_this_round >= scene.state.max_spells_per_round:
		return
	var ctx := _context(scene, hero)
	var fantasy_frac := float(scene.state.current_fantasy) / float(maxi(scene.state.max_fantasy, 1))
	var cands: Array = [{"key": "", "idx": -1, "target": null, "feats": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]}]
	for i in range(scene.state.available_spells.size()):
		var sp: SpellResource = scene.state.available_spells[i]
		if _spell_excluded(sp):
			continue
		var cost := int(sp.fantasy_cost * CombatManager.get_spell_cost_multiplier())
		if scene.state.current_fantasy < cost:
			continue
		var target = _pick_spell_target(scene, hero, sp)
		if _spell_needs_target(sp) and target == null:
			continue
		var key := "spell|" + sp.spell_name
		if not weights.has(key):
			var w: Array = []
			w.resize(N_FEATURES)
			w.fill(0.0)
			w[0] = SPELL_PRIOR
			weights[key] = w
		var killable: bool = sp.flat_damage > 0 and target != null and sp.flat_damage >= target.current_hp
		cands.append({"key": key, "idx": i, "target": target,
			"feats": [1.0, ctx["team_missing"], fantasy_frac, 1.0 if killable else 0.0, ctx["enemies_alive"], ctx["first_round"]]})
	if cands.size() <= 1:
		return
	var pick := _choose(cands)
	if pick == 0:
		return
	var c: Dictionary = cands[pick]
	scene._spells.on_spell_clicked(int(c["idx"]))
	if scene._waiting_for_spell_target and c["target"] != null:
		scene._targeting.on_unit_selected(c["target"])
	# Цель не подошла (позиция и т.п.) — снимаем выбор, ход продолжается.
	if scene._waiting_for_spell_target:
		scene._waiting_for_spell_target = false
		scene._selected_spell = null


func _spell_excluded(sp: SpellResource) -> bool:
	for eff in sp.effect_types:
		if EXCLUDED_SPELL_EFFECTS.has(eff):
			return true
	return false


func _spell_needs_target(sp: SpellResource) -> bool:
	return sp.target_type == "Enemy" or sp.target_type == "Ally" or sp.target_type == "Any"


func _pick_spell_target(scene, hero: Combatant, sp: SpellResource):
	var valid: Array = []
	if mode == "random":
		var side: Array = scene.state.heroes_team if sp.target_type == "Ally" else scene.state.enemies_team
		if sp.target_type in ["Enemy", "Any", "Ally"]:
			for u in _living_unique(side):
				if scene._targeting.can_target_unit_for_spell(sp, u):
					valid.append(u)
		return valid[_rng.randi_range(0, valid.size() - 1)] if not valid.is_empty() else null
	match sp.target_type:
		"Enemy", "Any":
			for e in _living_unique(scene.state.enemies_team):
				if scene._targeting.can_target_unit_for_spell(sp, e):
					valid.append(e)
			if valid.is_empty():
				return null
			if sp.flat_damage > 0:
				var low = null
				for e in valid:
					if low == null or e.current_hp < low.current_hp:
						low = e
				return low
			if _spell_has_effect(sp, "armor"):
				var armored = null
				for e in valid:
					if armored == null or e.armor > armored.armor:
						armored = e
				return armored
			return _most_dangerous(valid)
		"Ally":
			for a in _living_unique(scene.state.heroes_team):
				if scene._targeting.can_target_unit_for_spell(sp, a):
					valid.append(a)
			if valid.is_empty():
				return null
			if _spell_has_effect(sp, "armor") or _spell_has_effect(sp, "heal"):
				return _lowest_hp_frac(valid)
			return hero if valid.has(hero) else valid[0]
	return null


func _spell_has_effect(sp: SpellResource, fragment: String) -> bool:
	for eff in sp.effect_types:
		if eff.contains(fragment):
			return true
	return false


# ══════════════════════════════════════════════
#  Выбор варианта
# ══════════════════════════════════════════════

## Каждый кандидат — {"key": ключ весов ("" — фиксированный вариант с оценкой 0), "feats": φ}.
func _choose(cands: Array) -> int:
	if cands.size() == 1:
		return 0
	if mode == "random":
		return _rng.randi_range(0, cands.size() - 1)
	var scores: Array = []
	var max_score := -INF
	for c in cands:
		var s := 0.0
		var key: String = c["key"]
		if key != "":
			var w: Array = weights[key]
			var phi: Array = c["feats"]
			for f in range(N_FEATURES):
				s += float(w[f]) * float(phi[f])
		scores.append(s)
		max_score = maxf(max_score, s)
	var chosen := 0
	var probs: Array = []
	if temperature <= 0.05:
		chosen = scores.find(max_score)
		for i in range(scores.size()):
			probs.append(1.0 if i == chosen else 0.0)
	else:
		var total := 0.0
		for s in scores:
			var e := exp((float(s) - max_score) / temperature)
			probs.append(e)
			total += e
		var r := _rng.randf() * total
		var acc := 0.0
		chosen = probs.size() - 1
		for i in range(probs.size()):
			acc += float(probs[i])
			if r <= acc:
				chosen = i
				break
		for i in range(probs.size()):
			probs[i] = float(probs[i]) / total
	if learn:
		var keys: Array = []
		var feats: Array = []
		for c in cands:
			keys.append(c["key"])
			feats.append(c["feats"])
		_episode.append({"keys": keys, "feats": feats, "probs": probs, "chosen": chosen})
	return chosen
