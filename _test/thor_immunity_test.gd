extends Node
var fails := 0
func _f(m: String) -> void:
	fails += 1; printerr("FAIL: ", m)

func _thor() -> Combatant:
	var res: CharacterResource = CampaignState.load_character_resource("res://Gods/Thor/thor.tres")
	return Combatant.new(res)

func _ready() -> void:
	# ---------- Тор: бонус всегда соответствует ТЕКУЩЕМУ HP
	var t := _thor()
	if t.special_effect_type != "thor_berserk": _f("у Тора нет special_effect_type thor_berserk: " + t.special_effect_type)
	var d0 := t.get_damage(); var a0 := t.get_armor()
	t.current_hp = t.max_hp
	if t.get_thor_berserk_bonus() != 0: _f("полное HP -> бонус должен быть 0")
	# прямая запись HP БЕЗ refresh — раньше аура не обновлялась
	t.current_hp = int(t.max_hp * 0.5)
	var exp_bonus := int(floor(((t.max_hp - t.current_hp) / float(t.max_hp)) * 10.0) * 5.0)
	if t.get_damage() != d0 + exp_bonus or t.get_armor() != a0 + exp_bonus: _f("прямая запись HP: атака/броня не соответствуют HP (бонус %d)" % exp_bonus)
	# повторные вызовы не накапливают
	for i in 5:
		t.get_damage(); t.get_armor(); t.refresh_passive_auras()
	if t.get_damage() != d0 + exp_bonus: _f("бонус накапливается при повторных вызовах")
	# лечение снижает бонус
	t.apply_stat_change("hp", int(t.max_hp * 0.4))
	var b2 := t.get_thor_berserk_bonus()
	if t.get_damage() != d0 + b2 or t.get_armor() != a0 + b2: _f("после лечения бонус не пересчитался")
	# урон повышает
	t.take_damage(int(t.max_hp * 0.6))
	var b3 := t.get_thor_berserk_bonus()
	if b3 <= b2 or t.get_damage() != d0 + b3: _f("после урона бонус не вырос")
	# перо феникса/полное восстановление прямой записью
	t.current_hp = t.max_hp
	if t.get_damage() != d0 or t.get_armor() != a0: _f("после полного HP бонус не исчез")
	# отображаемые записи синхронизируются и не дублируются
	t.current_hp = int(t.max_hp * 0.3)
	t.refresh_passive_auras(); t.refresh_passive_auras()
	var shown := 0
	for e in t.active_effects:
		if e is Dictionary and str(e.get("effect_id", "")).begins_with("thor_berserk_aura"): shown += 1
	if shown != 2: _f("записей пассивки в active_effects %d, ожидалось 2" % shown)
	# модификаторы не «залипают»
	var mod_before := t.damage_modifier_flat
	t.current_hp = t.max_hp; t.refresh_passive_auras()
	if t.damage_modifier_flat != mod_before or t.armor_modifier != 0: _f("пассивка меняет damage_modifier_flat/armor_modifier")
	# обычный бог не получает бонус
	var z := Combatant.new(CampaignState.load_character_resource("res://Gods/Zeus/zeus.tres"))
	z.current_hp = 1
	if z.get_thor_berserk_bonus() != 0: _f("бонус Тора у другого бога")
	# ---------- Иммунитеты локаций наградой
	var ms: Control = load("res://Missions/mission_scene.tscn").instantiate()
	add_child(ms)
	await get_tree().process_frame
	var cases := {
		"res://Scenes/DesertScenes/oasis_garden.tres": "desert",
		"res://Scenes/HelheimScenes/paranoia.tres": "helheim_fog",
		"res://Scenes/HellScenes/whisper.tres": "hell",
		"res://Scenes/IslandsScenes/maui.tres": "island",
	}
	for path in cases.keys():
		var sc = load(path); var tag: String = cases[path]; var found := false
		for c in sc.choices:
			for pr in ["outcome", "success_outcome", "failure_outcome"]:
				var o = c.get(pr)
				if o == null: continue
				for pn in ["skip_helheim_fog_first_round", "grant_desert_immunity_next_battle", "grant_hell_immunity_next_battle", "grant_island_immunity_next_battle"]:
					if o.get(pn) != null: _f("старое поле %s ещё есть в MissionOutcome" % pn)
				for r in o.rewards:
					if r is Reward and r.kind == Reward.Kind.LOCATION_IMMUNITY and r.location_immunity_tags.has(tag):
						found = true
						CombatManager.pending_location_immunities = []
						ms._grant_and_record_reward(r)
						ms._apply_outcome_mission_effects(o)
						if CombatManager.pending_location_immunities.count(tag) != 1: _f("%s: тег %s выдан %d раз (ожидалось 1)" % [path.get_file(), tag, CombatManager.pending_location_immunities.count(tag)])
		if not found: _f("%s: награда-иммунитет %s не найдена" % [path.get_file(), tag])
	print("thor_immunity_test FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)
