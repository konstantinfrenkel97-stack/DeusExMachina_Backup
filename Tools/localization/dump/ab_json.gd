extends Node
const FIELDS := ["name","description","extra_effect_description","damage_modifier","damage_type","majesty_gain","majesty_cost","target_type","extra_targets_count","effect_types","effect_values","effect_durations","usable_from_positions","targetable_positions","is_stance","stance_effect_type","stance_duration_type","breaks_enemy_stances","never_miss","condition","condition_effect","condition_effect_value","condition_effect_duration","ability_marker","hit_dot_attack_ratio","hit_dot_target_max_hp_ratio","hit_dot_duration","hit_dot_only_on_landed","hit_dot_only_on_crit","crit_stun_turns","mark_type_int","mark_target_team","mark_position","mark_duration","mark_effect_type","mark_effect_value","mark_effect_duration","mark_damage_percent","mark_damage_type","grants_extra_action"]
func _walk(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null: return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		var p := dir.path_join(f)
		if d.current_is_dir():
			if not f.begins_with("."): _walk(p, out)
		elif f.ends_with(".tres"):
			var t := FileAccess.get_file_as_string(p)
			if t.contains("unit_name = ") and t.contains("active_abilities"): out.append(p)
		f = d.get_next()
func _ab(a: AbilityResource) -> Dictionary:
	var o := {"path": a.resource_path}
	for k in FIELDS:
		var v = a.get(k)
		if v is Array or v is Dictionary or v is String or v is bool or v is int or v is float:
			o[k] = v
	return o
func _ready() -> void:
	var units: Array = []
	for r in ["res://Gods", "res://Enemies", "res://Nemesis"]: _walk(r, units)
	units.sort()
	var res_out := []
	for p in units:
		var c := load(p) as CharacterResource
		var u := {"path": p, "name": c.unit_name, "damage": c.damage, "abilities": [], "passive": ""}
		for a in c.active_abilities:
			if a != null: u["abilities"].append(_ab(a))
		if c.ultimate_ability != null:
			var ua := _ab(c.ultimate_ability); ua["ult"] = true; u["abilities"].append(ua)
		for k in ["passive_ability", "passive_type", "passive_id", "passive"]:
			var pv = c.get(k)
			if pv != null and str(pv) != "": u["passive"] = str(pv)
		res_out.append(u)
	var f := FileAccess.open("/tmp/abdata.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(res_out, " "))
	print("UNITS ", res_out.size())
	get_tree().quit()
