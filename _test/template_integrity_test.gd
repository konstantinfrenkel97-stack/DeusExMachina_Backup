extends Node
## Правило «ресурс — только шаблон»: ни одно изменение бога, врага, способности, заклинания,
## артефакта, эссенции или миссии во время игры не должно менять исходный .tres
## (тот объект, что отдаёт load() всей игре). Изменения живут в копиях и в состоянии.
##
## На настоящих данных:
##   1. Снимок всех ресурсов из реестра id (ResourceIntegrity.snapshot).
##   2. Настоящее сохранение владельца (_test/data/saves/owner_autosave.json) загружается через
##      SaveSystem.load_game.
##   3. Настоящими функциями кампании: каждый бог ростера — максимальный уровень, улучшены все
##      способности, где есть улучшение (upgrade_god_ability, с расходом эссенций), надеты
##      артефакты, улучшенные до легендарных (ItemRef), все заклинания улучшены до 2 уровня
##      (upgrade_spell). Затем всё сохраняется и загружается заново.
##   4. Настоящий battle_scene с этим отрядом против врагов; каждый боец обеих сторон
##      применяет все свои способности и ульту (BattleAbilities.use_ability), разыгрываются
##      все доступные заклинания (on_spell_clicked → apply_spell_to_target), срабатывают
##      эффекты начала хода.
##   5. Снимок сравнивается с исходным: любое расхождение — провал с указанием поля.
## Остальные прогоны на настоящих данных (real_flow_test, ability_golden_test,
## ai_golden_test, save_roundtrip_test) делают ту же проверку в конце.

const SAVE_FIXTURE := "res://_test/data/saves/owner_autosave.json"
const SLOT := "zz_template_integrity"
const ENEMIES := ["res://Enemies/Sea/Islands/Medusa/medusa.tres", "res://Enemies/Civilization/Desert/Mummy/Mummy.tres",
	"res://Enemies/Civilization/Castle/Jester/Jester.tres"]

var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	var before := ResourceIntegrity.snapshot()
	print("снимок: %d ресурсов" % before.size())
	if not await _campaign_upgrades(): _end(before); return
	await _battle()
	_end(before)

func _end(before: Dictionary) -> void:
	var changes := ResourceIntegrity.diff(before)
	for line in changes: _f(line)
	for f in [SLOT, SLOT + "_b"]: SaveSystem.delete_save(f)
	print("TEMPLATE INTEGRITY FAILS=", fails)
	get_tree().quit(1 if fails > 0 else 0)

func _campaign_upgrades() -> bool:
	DirAccess.make_dir_recursive_absolute(SaveSystem.SAVE_DIR)
	var fa := FileAccess.open(SaveSystem.SAVE_DIR + SLOT + SaveSystem.SAVE_EXTENSION, FileAccess.WRITE)
	fa.store_string(FileAccess.get_file_as_string(SAVE_FIXTURE)); fa.close()
	if not SaveSystem.load_game(SLOT): _f("сохранение владельца не загрузилось"); return false
	var gods: Array[String] = CampaignState.available_gods.duplicate()
	print("ростер из сохранения: ", gods)
	var essences: Array[String] = []
	for p in CampaignState.currencies.CURRENCY_RESOURCE_PATHS:
		CampaignState.currencies.add_currency_amount(p, 100000)
		if p != CampaignState.THOUGHTS_PATH: essences.append(p)
	var upgraded_abilities := 0
	var items: Array[String] = []
	for id in GameRegistry.ids_of_kind(&"item"): items.append(GameRegistry.path_of(id))
	items.sort()
	for gi in gods.size():
		var god := gods[gi]
		CampaignState.gods.set_god_level(god, CampaignGods.MAX_GOD_LEVEL)
		var res := load(god) as CharacterResource
		var abilities: Array = res.active_abilities.duplicate()
		abilities.append(res.ultimate_ability)
		for ab in abilities:
			if ab == null or ab.upgraded_ability == null: continue
			var ok := false
			for e in essences:
				if CampaignState.gods.upgrade_god_ability(god, ab.resource_path, e):
					upgraded_abilities += 1; ok = true
					break
			if not ok:
				print("  не улучшилась %s / %s: %s" % [god.get_file(), ab.resource_path.get_file(),
					CampaignState.gods.get_god_ability_upgrade_error(god, ab.resource_path, essences[0])])
		# По артефакту каждого типа, улучшенному до легендарного (копия в памяти, ItemRef).
		for slot in 3:
			for k in items.size():
				var item := load(items[(k + gi * 7) % items.size()]) as ItemResource
				if item == null or int(item.item_type) != slot: continue
				var ref := ItemRef.make(item.resource_path, ItemResource.Rarity.LEGENDARY)
				CampaignState.add_item(ref)
				CampaignState.gods.set_god_equipment_path(god, slot, ref)
				break
	var upgraded_spells := 0
	for f in DirAccess.get_files_at("res://Spells"):
		if not f.ends_with(".tres"): continue
		for _lvl in 2:
			if CampaignState.spells.upgrade_spell("res://Spells/" + f): upgraded_spells += 1
	print("улучшено способностей: %d, уровней заклинаний: %d" % [upgraded_abilities, upgraded_spells])
	# Улучшения способностей за эссенции пока не заданы ни у одного бога в данных
	# (upgraded_ability пуст во всех .tres) — тогда проверять нечего, это не ошибка.
	if upgraded_abilities == 0: print("ЗАМЕТКА: в данных нет улучшаемых способностей — эта часть не проверена")
	if upgraded_spells == 0: _f("ни одно заклинание не улучшилось — проверка неполная")
	# Сохранение и загрузка — состояние богов собирается заново из шаблонов.
	if not SaveSystem.save_game(SLOT + "_b") or not SaveSystem.load_game(SLOT + "_b"):
		_f("сохранение улучшенного состояния не прошло"); return false
	# То же, что делает экран кампании/подготовки: копии богов с применённым состоянием.
	for god in gods:
		var copy := CampaignState.gods.load_character_resource(god)
		if copy == null: _f("бог не загрузился: " + god)
	return true

func _battle() -> void:
	Engine.time_scale = 1.0
	seed(777)
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	var hs: Array[String] = ["", "", "", ""]
	for i in mini(4, CampaignState.available_gods.size()): hs[i] = CampaignState.available_gods[i]
	CombatManager.battle.heroes = hs
	var es: Array[String] = ["", "", "", ""]
	for i in ENEMIES.size(): es[i] = ENEMIES[i] if ResourceLoader.exists(ENEMIES[i]) else ""
	CombatManager.battle.enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	if not (scn is BattleScene): _f("battle_scene не загрузился"); return
	await get_tree().process_frame
	scn.state.battle_running = false
	var casts := 0
	for round_i in 2:
		for side in [scn.state.heroes_team, scn.state.enemies_team]:
			var other: Array = scn.state.enemies_team if side == scn.state.heroes_team else scn.state.heroes_team
			for u in side:
				if u == null: continue
				var list: Array = u.active_abilities.duplicate()
				list.append(u.ultimate_ability)
				for ab in list:
					if ab == null: continue
					for x in scn.state.heroes_team + scn.state.enemies_team:
						if x != null: x.current_hp = x.max_hp; x.is_stunned = false
					u.current_majesty = 100
					# 2-й круг — у применяющего меньше половины HP (ветки «в отчаянии», напр.
					# «Ужасный конец» Чернобога, где раньше менялся сам ресурс способности).
					if round_i == 1: u.current_hp = maxi(1, u.max_hp / 3)
					scn._abilities.use_ability(u, _target(ab, u, side, other), ab)
					casts += 1
		for x in scn.state.heroes_team + scn.state.enemies_team:
			if x != null and x.current_hp > 0: x.trigger_periodic_damage_now()
	# Заклинания — настоящий путь кнопки: выбор заклинания, затем цель.
	var spells_cast := 0
	for i in scn.state.available_spells.size():
		scn.state.current_fantasy = 1000
		scn.state.spells_used_this_round = 0
		for x in scn.state.heroes_team:
			if x != null: scn.state.active_unit = x; break
		var spell: SpellResource = scn.state.available_spells[i]
		scn._spells.on_spell_clicked(i)
		if scn._waiting_for_spell_target:
			# одиночная цель — первый живой боец (как клик по нему)
			for x in scn.state.enemies_team + scn.state.heroes_team:
				if x != null and x.current_hp > 0:
					scn._spells.apply_spell_to_target(x, spell); scn._spells.deduct_spell(spell); break
			scn._waiting_for_spell_target = false
		spells_cast += 1
	print("бой: применений способностей %d, заклинаний %d" % [casts, spells_cast])
	scn.state.battle_running = false

func _target(ab: AbilityResource, owner: Combatant, own: Array, other: Array) -> Combatant:
	var pool: Array = own if ab.target_type in ["Self", "Ally", "All_Allies"] else other
	if ab.target_type == "Self": return owner
	for u in pool:
		if u != null and u.current_hp > 0: return u
	return owner
