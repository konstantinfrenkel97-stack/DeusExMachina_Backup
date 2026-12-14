extends Node
## Проверка правок владельца от 2026-12-14 в настоящей battle_scene с настоящими
## ресурсами; способности применяются исполнителем боя (BattleAbilities.use_ability).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ab(u, n: String) -> AbilityResource:
	for a in u.active_abilities: if a.name == n: return a
	if u.ultimate_ability and u.ultimate_ability.name == n: return u.ultimate_ability
	return null
func _eff(u, id: String) -> Array:
	return u.active_effects.filter(func(e): return Combatant._effect_get(e, "effect_id", "") == id)
func _ready():
	get_tree().current_scene = null
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Danu/Danu.tres", "res://Gods/Odin/Odin.tres", ""]
	for g in heroes: if g != "": CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Dungeon/Helheim/Draugr_Juggernaut/Draugr_Juggernaut.tres",
		"res://Enemies/Dungeon/Helheim/Indigo/indigo.tres", "res://Enemies/Forest/Marsh/Vodyanoy/vodyanoy.tres", ""]
	if "--leshy" in OS.get_cmdline_user_args():
		es = ["res://Enemies/Forest/Marsh/Leshy/leshy.tres", "res://Enemies/Sea/Ships/Sailor/sailor.tres", "", ""]
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	for k in 10: await get_tree().process_frame
	var scn = get_tree().current_scene
	scn._voice_line_busy_until_msec = 1 << 40
	var by := {}
	for u in scn.state.enemies_team + scn.state.heroes_team: if u: by[u.unit_name] = u
	for u in by.values(): u.max_hp = 2000; u.current_hp = 1800; u.accuracy_modifier += 300
	var log := []
	scn.events.log_line.connect(func(t): log.append(t))
	if "--leshy" in OS.get_cmdline_user_args():
		var lsh = by.get("Леший"); var th = by["Тор"]
		var n0: int = lsh.active_effects.size(); var t0e: int = th.active_effects.size()
		scn._abilities.use_ability(lsh, lsh, _ab(lsh, "Ужас"))
		var others = scn.state.heroes_team.filter(func(h): return h != null).map(func(h): return "%s:%s" % [h.unit_name, h.active_effects.filter(func(e): return int(e.get("value",0)) == -10).size()])
		print("LESHY heroes ", others)
		await RealTimeWait.wait(self, 1.0)
		print("LESHY self=", lsh.active_effects.slice(n0).map(func(e): return "%s %s" % [e.get("stat"), e.get("value")]), " thor=", th.active_effects.slice(t0e).map(func(e): return "%s %s" % [e.get("stat"), e.get("value")]))
		var sl = by.get("Матрос"); sl.accuracy_modifier -= 1000
		var s0: int = sl.active_effects.size()
		scn._abilities.use_ability(sl, th, _ab(sl, "Подлая заточка"))
		await RealTimeWait.wait(self, 1.0)
		print("SAILOR miss effects=", sl.active_effects.slice(s0))
		get_tree().quit(0)
		return
	var thor = by["Тор"]; var danu = by["Дану"]; var odin = by["Один"]
	var jug = by["Драугр-джаггернаут"]; var indigo = by["Индиго"]; var vod = by["Водяной"]
	print("POS thor=%d danu=%d odin=%d" % [thor.position_index, danu.position_index, odin.position_index])
	# 1) Молот молний 17%
	scn._abilities.use_ability(thor, thor, _ab(thor, "Молот молний"))
	await RealTimeWait.wait(self, 0.5)
	var lb := log.size()
	scn._abilities.use_ability(thor, jug, _ab(thor, "Удар молота"))
	await RealTimeWait.wait(self, 1.0)
	var exp_hol: int = maxi(1, int(thor.damage * 0.17))
	var hol := log.slice(lb).filter(func(t): return t.contains("[Молот молний]") and t.contains("чистого урона"))
	print("HOL thor.damage=%d expected=%d lines=%s" % [thor.damage, exp_hol, hol])
	if hol.is_empty() or not hol[0].contains(" %d чистого урона" % exp_hol): _f("урон молота молний не 17%")
	# 2) Стая воронов 30%
	lb = log.size()
	var ihp: int = indigo.current_hp
	scn._abilities.use_ability(odin, indigo, _ab(odin, "Стая воронов"))
	await RealTimeWait.wait(self, 1.0)
	print("RAVENS odin.damage=%d indigo hp %d -> %d log=%s" % [odin.damage, ihp, indigo.current_hp, log.slice(lb)])
	# 3) Рассекающий удар 4 хода
	scn._abilities.use_ability(jug, thor, _ab(jug, "Рассекающий удар"))
	await RealTimeWait.wait(self, 1.0)
	var arm = thor.active_effects.filter(func(e): return Combatant._effect_get(e, "stat", "") == "armor" and int(Combatant._effect_get(e, "value", 0)) == -10)
	print("SHRED effects=", arm)
	if arm.is_empty() or int(arm[0]["duration"]) != 4: _f("рассекающий удар не 4 хода")
	# 4) Дары водяного 3 хода
	var before: int = odin.active_effects.size()
	scn._abilities.use_ability(vod, odin, _ab(vod, "Дары водяного"))
	await RealTimeWait.wait(self, 1.0)
	var new_eff = odin.active_effects.slice(before)
	print("GIFTS ", new_eff.map(func(e): return "%s %s %s" % [e.get("stat"), e.get("value"), e.get("duration")]))
	if new_eff.size() < 6: _f("дары: эффектов меньше 6")
	for e in new_eff:
		if int(e.get("duration", 0)) != 3: _f("дары: длительность не 3: %s" % e)
	# 5) Охота: без урона при входе в стойку
	var hps := {}
	for h in scn.state.heroes_team: if h: hps[h] = h.current_hp
	lb = log.size()
	scn._abilities.use_ability(indigo, danu, _ab(indigo, "Охота"))
	await RealTimeWait.wait(self, 1.0)
	for h in hps:
		if h.current_hp < hps[h]: _f("Охота нанесла урон %s при входе в стойку" % h.unit_name)
	print("HUNT stance=%s" % (indigo.active_stance.name if indigo.active_stance else null))
	if indigo.active_stance == null: _f("Индиго не встал в стойку")
	# 6) Защита из корней — на позиции
	
	scn._abilities.use_ability(danu, thor, _ab(danu, "Защита из корней"))
	await RealTimeWait.wait(self, 1.0)
	print("ROOT thor effects root=%d thorns=%d armor_mod %d" % [_eff(thor, "root_protection").size(), _eff(thor, "root_thorns").size(), thor.armor_modifier])
	if _eff(thor, "root_protection").is_empty() or _eff(thor, "root_thorns").is_empty(): _f("корни не дали защиту стоящему под меткой")
	var jhp: int = jug.current_hp
	lb = log.size()
	var thp: int = thor.current_hp
	scn._abilities.use_ability(jug, thor, _ab(jug, "Рассекающий удар"))
	await RealTimeWait.wait(self, 1.0)
	var dealt: int = thp - thor.current_hp
	print("THORNS dealt=%d jug hp %d -> %d log=%s" % [dealt, jhp, jug.current_hp, log.slice(lb).filter(func(t): return t.contains("Защита из корней"))])
	if dealt > 0 and jhp - jug.current_hp != int(dealt * 0.4): _f("шипы не 40%% (%d из %d)" % [jhp - jug.current_hp, dealt])
	# Тор уходит с позиции: защита переходит к тому, кто встал на неё
	var amod: int = thor.armor_modifier
	scn.formation.apply_shift_effect(thor, 1, true)
	await RealTimeWait.wait(self, 1.0)
	var now_on = scn.state.heroes_team[0]
	print("MOVE thor pos=%d root=%d armor %d->%d; on pos1=%s root=%d" % [thor.position_index, _eff(thor, "root_protection").size(), amod, thor.armor_modifier, now_on.unit_name, _eff(now_on, "root_protection").size()])
	if not _eff(thor, "root_protection").is_empty() or thor.armor_modifier != amod - 20: _f("ушедший не потерял защиту")
	if now_on != thor and _eff(now_on, "root_protection").is_empty(): _f("вставший на позицию не получил защиту")
	print("D14 PROBE FAILS=", fails)
	get_tree().quit(0)
