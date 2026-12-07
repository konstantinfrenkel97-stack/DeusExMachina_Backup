extends Node
## Эффекты атаки при промахе. Для каждой способности из списка: настоящий владелец (ресурс
## персонажа, в котором способность прописана), настоящий battle_scene.tscn, настоящий
## BattleAbilities._use_ability(). Каждое применение — из одного и того же сохранённого
## состояния боя с seed = номер применения; печатается состояние ВСЕХ бойцов до/после.
## Старое поведение — копия кода до правки (_test/old_battle_abilities.gd), подставляемая в
## тот же бой: оба варианта стартуют из одного сохранённого состояния с одним seed.

var OLD_IMPL: GDScript = preload("res://_test/old_battle_abilities.gd")
const HEROES := ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Poseidon/Poseidon.tres"]
const ENEMIES_FOR_GODS := ["res://Enemies/Dungeon/Hell/Hellhound/hellhound.tres", "res://Enemies/Civilization/Castle/Jester/Jester.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Sky/Stars/Scorpio/scorpio.tres"]
const MARKERS := ["orochi_snake_bite", "osiris_scorching_light", "thor_hammer_strike", "set_tear_apart", "set_sarcophagus", "set_usurp",
	"hades_death_touch", "morgan_sleep", "morgan_dark_dominion", "oni_head_blow", "oni_fiery_palms", "anubis_scarab_wave",
	"mummy_ancient_curse", "mummy_death_aura", "sphinx_riddle", "hellhound_teeth", "dwarf_smith_forge_flame", "tormentor_trident",
	"tormentor_chains", "succubus_kiss", "succubus_choose_you", "devil_guillotine", "saru_tricks", "naga_cobra_throw",
	"asura_chaos_strike", "nanau_flesh_tear", "nanau_consume", "seawitch_curse", "seawitch_dark_deal", "eel_double_bite",
	"poseidon_trident_strike", "samdi_drink_with_death", "samdi_voodoo", "chernobog_i_am_pain", "duna_plant_poison",
	"eel_entangle", "knight_banish_evil", "jester_poison_dagger", "wizard_cold_ring", "inquisitor_auto_da_fe",
	"inquisitor_holy_judgment", "scorpio_poison_sting", "libra_imbalance", "thorn_itching_powder", "druid_natures_wrath",
	"unicorn_cleansing_horn", "alraune_life_drain", "coatl_acid_breath", "bird_armor_shred", "bird_feather_mark", "cupid_innocence", "pegasus_judgment", "griffin_dive", "griffin_sky_spear", "hades_soul_catcher", "anubis_death_delay", "duna_life_celebration",
	"odin_father_of_gods", "duna_root_protection", "inquisitor_confession", "thorn_bush", "druid_stimulate_growth"]

var casts := 40
var _any_miss := false
var only: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--casts="): casts = int(a.trim_prefix("--casts="))
		if a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
		if a.begins_with("--old="): OLD_IMPL = load(a.trim_prefix("--old="))
	get_tree().current_scene = null
	call_deferred("_run")

func _run() -> void:
	var abilities := {}  # marker -> path
	var owners := {}     # ability path -> owner path
	for root in ["res://Gods", "res://Enemies", "res://Nemesis"]:
		for f in _list(root):
			var txt := FileAccess.get_file_as_string(f)
			var m := RegEx.create_from_string('ability_marker = "([a-z0-9_]+)"').search(txt)
			if m != null and MARKERS.has(m.get_string(1)) and txt.find("script_class=\"AbilityResource\"") >= 0:
				abilities[m.get_string(1)] = f
	for root in ["res://Gods", "res://Enemies", "res://Nemesis"]:
		for f in _list(root):
			var txt := FileAccess.get_file_as_string(f)
			if txt.find("script_class=\"CharacterResource\"") < 0: continue
			for ap in abilities.values():
				if not owners.has(ap) and txt.find('path="%s"' % ap) >= 0: owners[ap] = f
	for mk in (only if not only.is_empty() else MARKERS):
		if not abilities.has(mk):
			print("NOABILITY ", mk); continue
		var ap: String = abilities[mk]
		if not owners.has(ap):
			print("NOOWNER ", mk, " ", ap); continue
		await _case(mk, ap, owners[ap])
	print("DONE")
	get_tree().quit(0)

func _case(mk: String, ap: String, op: String) -> void:
	var owner_res: CharacterResource = load(op)
	var hero_side: bool = op.begins_with("res://Gods")
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array = HEROES.duplicate()
	var enemies: Array = []
	if hero_side:
		heroes = [op] + HEROES.filter(func(x): return x != op).slice(0, 3)
		enemies = ENEMIES_FOR_GODS.filter(func(x): return ResourceLoader.exists(x))
	else:
		enemies = [op]
	for g in heroes: CampaignState.add_god(g)
	var hs: Array[String] = []
	for g in heroes: hs.append(g)
	CombatManager.selected_heroes = hs
	var es: Array[String] = ["", "", "", ""]
	for i in enemies.size(): es[i] = enemies[i]
	CombatManager.selected_enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	if not (scn is BattleScene):
		print("NOBATTLE ", mk); return
	var ab: AbilityResource = load(ap)
	var owner: Combatant = null
	for u in scn.state.heroes_team + scn.state.enemies_team:
		if u != null and u.source_resource_path == op: owner = u; break
	if owner == null:
		print("NOOWNERINBATTLE ", mk); return
	var tt := str(ab.target_type).to_lower()
	var ally_target := tt.find("ally") >= 0 or tt.find("allies") >= 0 or tt.find("self") >= 0 or tt.find("союз") >= 0
	var pool: Array = (scn.state.heroes_team if owner.is_enemy else scn.state.enemies_team) if not ally_target else (scn.state.enemies_team if owner.is_enemy else scn.state.heroes_team)
	var targets: Array = []
	for u in pool: if u != null and u.current_hp > 0 and (u != owner or ally_target): targets.append(u)
	if targets.is_empty():
		print("NOTARGET ", mk); return
	print("CASE %s owner=%s target_type=%s ally=%s" % [mk, op.get_file(), ab.target_type, ally_target])
	var saved := _save(scn)
	var new_impl = scn._abilities
	var old_impl = OLD_IMPL.new(scn)
	var st := {"hits": 0, "misses": 0, "hit_diff": 0, "old_changed_on_miss": 0, "new_changed_on_miss": 0}
	var old_landed: bool = ab.hit_dot_only_on_landed
	for k in casts:
		var target: Combatant = targets[k % targets.size()]
		# старое поведение: старый код и прежние данные (hit_dot_only_on_landed = false)
		_restore(scn, saved)
		var before := _unit(target)
		ab.hit_dot_only_on_landed = false
		scn._abilities = old_impl
		seed(9000 + k)
		var miss_o := _cast_missed(scn, owner, target, ab)
		var o_after := _unit(target); var o_state := _state(scn)
		# новое поведение
		_restore(scn, saved)
		ab.hit_dot_only_on_landed = old_landed
		scn._abilities = new_impl
		seed(9000 + k)
		var miss_n := _cast_missed(scn, owner, target, ab)
		var n_after := _unit(target); var n_state := _state(scn)
		if miss_o != miss_n: print("FAIL %s %d: промах в старом=%s, в новом=%s" % [mk, k, miss_o, miss_n])
		if not miss_n:
			st.hits += 1
			var cmp_o: String = o_state if not _any_miss else o_after
			var cmp_n: String = n_state if not _any_miss else n_after
			if cmp_o != cmp_n:
				st.hit_diff += 1
				print("FAIL %s %d: попадание, но результат разный\n  old: %s\n  new: %s" % [mk, k, o_state.left(600), n_state.left(600)])
		else:
			st.misses += 1
			if o_after != before: st.old_changed_on_miss += 1
			if n_after != before:
				st.new_changed_on_miss += 1
				print("FAIL %s %d: промах, но цель изменилась\n  до:    %s\n  после: %s" % [mk, k, before.left(500), n_after.left(500)])
	ab.hit_dot_only_on_landed = old_landed
	_restore(scn, saved)
	print("RESULT %-26s hits=%2d misses=%2d | попадания совпали: %s | цель менялась при промахе: было %2d, стало %d" % [
		mk, st.hits, st.misses, "да" if st.hit_diff == 0 else "НЕТ (%d)" % st.hit_diff, st.old_changed_on_miss, st.new_changed_on_miss])
	scn.state.battle_running = false
	await get_tree().process_frame

## Применение через настоящий _use_ability; промах определяется по журналу боя
## (строка «промахивается» после метки ##CAST##), который _use_ability пишет через _log_combat.
func _cast_missed(scn, owner: Combatant, target: Combatant, ab: AbilityResource) -> bool:
	scn._log_combat("##CAST##")
	scn._abilities.use_ability(owner, target, ab)
	var lines: Array = scn._combat_log_lines
	var i: int = lines.size() - 1
	_any_miss = false
	for j in range(lines.size() - 1, -1, -1):
		if str(lines[j]) == "##CAST##": break
		if str(lines[j]).find("промахивается") >= 0: _any_miss = true
	while i >= 0 and str(lines[i]) != "##CAST##":
		var ln := str(lines[i])
		if ln.find("промахивается мимо %s." % target.unit_name) >= 0 or ln.find("промахивается по %s." % target.unit_name) >= 0: return true
		i -= 1
	return false

func _list(root: String) -> Array:
	var out := []
	var d := DirAccess.open(root)
	if d == null: return out
	for f in d.get_files():
		if f.ends_with(".tres"): out.append(root + "/" + f)
	for sub in d.get_directories():
		out += _list(root + "/" + sub)
	return out

func _save(scn) -> Dictionary:
	var units := {}
	for u in scn.state.heroes_team + scn.state.enemies_team:
		if u != null and not units.has(u): units[u] = _props(u)
	return {"scene": _props(scn), "marks": _props(scn.marks), "units": units}

func _props(o: Object) -> Dictionary:
	var d := {}
	for p in o.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
		var v = o.get(p.name)
		d[p.name] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	return d

func _restore(scn, saved: Dictionary) -> void:
	for k in saved.scene: _assign(scn, k, saved.scene[k])
	for u in saved.units:
		for k in saved.units[u]: _assign(u, k, saved.units[u][k])
	for k in saved.marks: _assign(scn.marks, k, saved.marks[k])

func _assign(o: Object, k: String, v) -> void:
	o.set(k, v.duplicate(true) if (v is Array or v is Dictionary) else v)

func _unit(u: Combatant) -> String:
	var effs: Array = []
	for e in u.active_effects:
		if e is Dictionary:
			var d := {}
			for key in e.keys():
				var v = e[key]
				d[key] = (v.unit_name if v is Combatant else str(v)) if v is Object else v
			effs.append(d)
		else: effs.append(str(e))
	return var_to_str([u.unit_name, u.position_index, u.current_hp, u.damage, u.armor, u.accuracy, u.evasion, u.is_stunned, effs, u.get_meta_list()]).replace("\n", " ")

func _state(scn) -> String:
	var parts: Array = []
	for side in [scn.state.heroes_team, scn.state.enemies_team]:
		for u in side:
			parts.append("-" if u == null else _unit(u))
	var marks: Array = []
	for m in scn.marks.position_marks:
		marks.append("%s@%s:%s:%s%%" % [m.get("team"), m.get("position"), m.get("type"), m.get("damage_percent")])
	return " # ".join(parts) + " # MARKS " + str(marks)
