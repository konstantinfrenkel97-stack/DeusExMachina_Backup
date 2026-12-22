extends Node
## Реальный путь: экран кампании → раздел «Весы переосмысления» (тот же обработчик, что клик
## по комнате) → слот «Предмет» → карточка артефакта → «Улучшить».
## Проверяет, что улучшается ОДНА конкретная копия игрока, а шаблон .tres не меняется
## ни на диске, ни в памяти; что надетая копия обновляется у бога, свободная — остаётся;
## что улучшение переживает сохранение/загрузку и доходит до бойца в бою.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _shot(n): if DisplayServer.get_name() != "headless": get_viewport().get_texture().get_image().save_png("user://scales_%s.png" % n)
func _frames(n := 4): for k in n: await get_tree().process_frame
func _buttons(root: Node) -> Array:
	var out := []
	for b in root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree(): out.append(b)
	return out
func _button_with_text(root: Node, prefix: String) -> Button:
	for b in _buttons(root):
		if (b as Button).text.begins_with(prefix): return b
	return null

func _screen_has_text(root: Node, part: String) -> bool:
	for n in root.find_children("*", "", true, false):
		if (n is Label or n is Button or n is RichTextLabel) and n.is_visible_in_tree() and str(n.get("text")).contains(part):
			return true
	return false

func _run():
	var GLADIUS := "res://Items/Weapons/Common/Attack_item1.tres"
	var THOR := "res://Gods/Thor/thor.tres"; var ZEUS := "res://Gods/Zeus/zeus.tres"
	var file_md5_before := FileAccess.get_md5(GLADIUS)  # пусто в .pck — тогда проверяем по load()
	var template_before := load(GLADIUS) as ItemResource
	var tpl_rarity: int = template_before.rarity
	var tpl_damage: int = template_before.bonus_damage
	print("TEMPLATE ", template_before.item_name, " rarity=", tpl_rarity, " damage=", tpl_damage, " md5=", file_md5_before)

	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	CampaignState.forgetting_tutorial_stage = CampaignState.FORGETTING_TUTORIAL_DONE
	for g in [THOR, ZEUS]: CampaignState.add_god(g)
	CampaignState.open_location("helheim")
	# Две копии Гладиуса — как после двух «Случайных» созданий в Саду; одна надета на Тора.
	CampaignState.add_item(GLADIUS); CampaignState.add_item(GLADIUS)
	CampaignState.gods.set_god_equipment_path(THOR, 0, GLADIUS)

	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	await _frames(60)
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	var cs = get_tree().current_scene
	var TH: String = CampaignScreen.THOUGHTS_PATH
	CampaignState.currencies.add_currency_amount(TH, 5000)
	var ESS := "res://Essence/essence_strength.tres"
	CampaignState.currencies.add_currency_amount(ESS, 2)
	var t0: int = CampaignState.currencies.get_currency_amount(TH)
	var e0: int = CampaignState.currencies.get_currency_amount(ESS)

	# ── 1. Обычное → Редкое: надетая на Тора копия ──
	cs._on_section_button(CampaignMap.SECTION_SCALES)
	await _frames()
	var ov = cs._scales_overlay
	if ov == null: _f("Весы не открылись"); _end(); return
	await _pick_item(cs, ov, GLADIUS)
	_shot("1_selected")
	# Цена на экране берётся из данных (Campaign/scales_economy.tres), с правильной формой слова.
	var cost := CampaignScales.ECONOMY.common_to_rare_cost
	if not _screen_has_text(ov, "Стоимость улучшения: %d мыслей" % cost): _f("на Весах не видно цены улучшения %d мыслей" % cost)
	var up := _button_with_text(ov, "Улучшить")
	if up == null or up.disabled: _f("кнопка «Улучшить» недоступна: %s" % (up.tooltip_text if up else "нет кнопки")); _end(); return
	up.pressed.emit(); await _frames()
	var rare_ref := ItemRef.make(GLADIUS, ItemResource.Rarity.RARE)
	print("STEP1 treasury=", CampaignState.treasury, " thor=", CampaignState.gods.get_god_equipment_paths(THOR), " thoughts=", CampaignState.currencies.get_currency_amount(TH))
	if CampaignState.treasury.count(rare_ref) != 1 or CampaignState.treasury.count(GLADIUS) != 1: _f("в сокровищнице не одна редкая и одна обычная копия")
	if CampaignState.gods.get_god_equipment_path(THOR, 0) != rare_ref: _f("надетая на Тора копия не стала редкой")
	if CampaignState.currencies.get_currency_amount(TH) != t0 - CampaignScales.ECONOMY.common_to_rare_cost: _f("мысли списаны неверно (800)")
	_check_template(GLADIUS, tpl_rarity, tpl_damage, file_md5_before, "после улучшения до редкого")
	var thor_res = CampaignState.gods.load_character_resource(THOR)
	var w: ItemResource = thor_res.equipped_weapon
	print("STEP1 thor weapon=", w.item_name if w else null, " rarity=", w.rarity if w else -1, " source=", w.get_source_path() if w else "")
	if w == null or w.rarity != ItemResource.Rarity.RARE: _f("у Тора в ресурсе не редкий Гладиус")
	if w != null and (w.get_source_path() != GLADIUS or w.bonus_damage != tpl_damage): _f("копия потеряла шаблон или бонусы")
	_shot("2_rare")

	# ── 2. Редкое → Эпическое (с эссенцией) ──
	var ess_btn := _button_with_text(ov, (load("res://Essence/essence_strength.tres") as EssenceResource).get_short_name())
	if ess_btn == null: _f("нет выбора эссенции для эпического улучшения")
	else: ess_btn.pressed.emit(); await _frames()
	up = _button_with_text(ov, "Улучшить")
	if up == null or up.disabled: _f("«Улучшить» до эпического недоступна: %s" % (up.tooltip_text if up else "нет кнопки"))
	else: up.pressed.emit(); await _frames()
	var epic_ref := ItemRef.make(GLADIUS, ItemResource.Rarity.EPIC)
	print("STEP2 treasury=", CampaignState.treasury, " thor=", CampaignState.gods.get_god_equipment_paths(THOR), " essence=", CampaignState.currencies.get_currency_amount(ESS))
	if CampaignState.gods.get_god_equipment_path(THOR, 0) != epic_ref: _f("копия Тора не стала эпической")
	if CampaignState.currencies.get_currency_amount(ESS) != e0 - 1: _f("эссенция не списана")
	_check_template(GLADIUS, tpl_rarity, tpl_damage, file_md5_before, "после улучшения до эпического")

	# ── 3. Свободная копия улучшается отдельно, копия Тора не меняется ──
	await _pick_item(cs, ov, GLADIUS)
	up = _button_with_text(ov, "Улучшить")
	if up == null or up.disabled: _f("свободную копию нельзя улучшить")
	else: up.pressed.emit(); await _frames()
	print("STEP3 treasury=", CampaignState.treasury, " thor=", CampaignState.gods.get_god_equipment_paths(THOR))
	if CampaignState.treasury.count(rare_ref) != 1 or CampaignState.treasury.count(epic_ref) != 1 or CampaignState.treasury.has(GLADIUS): _f("свободная копия улучшена неверно")
	if CampaignState.gods.get_god_equipment_path(THOR, 0) != epic_ref: _f("улучшение свободной копии задело копию Тора")
	_shot("3_free_rare")

	# ── 4. Сохранение → новая игра → загрузка ──
	var slot := "zz_scales_upgrade_test"
	if not SaveSystem.save_game(slot): _f("сохранение не записалось")
	CampaignState.reset_all()
	if not SaveSystem.load_game(slot): _f("сохранение не загрузилось")
	print("LOAD treasury=", CampaignState.treasury, " thor=", CampaignState.gods.get_god_equipment_paths(THOR))
	if CampaignState.gods.get_god_equipment_path(THOR, 0) != epic_ref or CampaignState.treasury.count(rare_ref) != 1: _f("улучшения не пережили сохранение")
	SaveSystem.delete_save(slot)

	# ── 5. Боец в бою получает улучшенную копию ──
	var fighter := Combatant.new(CampaignState.gods.load_character_resource(THOR))
	var fw: ItemResource = fighter.equipped_weapon
	print("COMBATANT weapon rarity=", fw.rarity if fw else -1, " items=", fighter.get_equipped_items().size())
	if fw == null or fw.rarity != ItemResource.Rarity.EPIC: _f("в бою у Тора не эпический Гладиус")
	_check_template(GLADIUS, tpl_rarity, tpl_damage, file_md5_before, "в конце теста")
	_end()

## Открывает выбор предмета и жмёт карточку артефакта с этой ссылкой (как игрок).
## Карточек с одной иконкой может быть несколько (обычная и улучшенные копии) — жмём по
## очереди, пока не выбрана нужная; после каждого нажатия окно перестраивается, поэтому
## кнопки ищутся заново.
func _pick_item(cs, ov, ref: String) -> void:
	var want := ItemRef.load_item(ref)
	for attempt in range(8):
		if not cs._scales_picker_visible:
			var slot_btn: Button = null
			for b in _buttons(ov):
				if b.custom_minimum_size == CampaignScreen.SCALES_ITEM_SLOT_SIZE: slot_btn = b
			if slot_btn == null: _f("нет слота «Предмет»"); return
			slot_btn.pressed.emit(); await _frames()
		var cards := []
		for b in _buttons(ov):
			if b.custom_minimum_size == CampaignScreen.SCALES_ARTIFACT_CARD_SIZE and want != null and b.icon == want.icon: cards.append(b)
		if attempt >= cards.size(): break
		cards[attempt].pressed.emit(); await _frames()
		if cs._scales_selected_item_path == ref: return
	_f("не удалось выбрать " + ref)

func _check_template(path: String, rarity: int, damage: int, md5: String, when: String) -> void:
	var tpl := load(path) as ItemResource
	if tpl.rarity != rarity or tpl.bonus_damage != damage: _f("шаблон изменился в памяти " + when)
	if md5 != "" and FileAccess.get_md5(path) != md5: _f("файл шаблона изменился на диске " + when)

func _end():
	print("SCALES ITEM UPGRADE TEST FAILS=", fails)
	get_tree().quit(0)
