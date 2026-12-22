extends RefCounted
class_name BattleSpells

## Заклинания: загрузка, панель, выбор и применение, списание фантазии/лимитов.
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _abilities: BattleAbilities:
	get: return _scene._abilities
var _effects: BattleEffects:
	get: return _scene.effects
var _events: BattleEvents:
	get: return _scene.events
var _formation: BattleFormation:
	get: return _scene.formation
var _hud: BattleHud:
	get: return _scene._hud
var _outcome: BattleOutcome:
	get: return _scene._outcome
var _passives: BattlePassives:
	get: return _scene._passives
var _targeting: BattleTargeting:
	get: return _scene._targeting
var _unit_events: BattleUnitEvents:
	get: return _scene._unit_events

var _fantasy_bar: ProgressBar = null

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

func _sort_spells_for_battle_ui() -> void:
	_state.available_spells.sort_custom(func(a: SpellResource, b: SpellResource) -> bool:
		if GameIds.is_spell(a, GameIds.RUM_SPELL) and not GameIds.is_spell(b, GameIds.RUM_SPELL):
			return true
		if GameIds.is_spell(b, GameIds.RUM_SPELL) and not GameIds.is_spell(a, GameIds.RUM_SPELL):
			return false
		return a.resource_path < b.resource_path
	)

func load_spells() -> void:
	_state.available_spells.clear()
	_collect_spells_from_dir("res://Spells")
	_sort_spells_for_battle_ui()
	_setup_spell_panel()
	update_spell_ui()

func _collect_spells_from_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name == "." or file_name == "..":
			file_name = dir.get_next()
			continue
		var path := dir_path.path_join(file_name)
		if dir.current_is_dir():
			_collect_spells_from_dir(path)
		elif file_name.ends_with(".tres") or file_name.ends_with(".res"):
			var spell := load(path) as SpellResource
			if spell != null and _is_spell_available_for_location(spell):
				_state.available_spells.append(_apply_spell_upgrade_discount(spell))
		file_name = dir.get_next()
	dir.list_dir_end()

func _is_spell_available_for_location(spell: SpellResource) -> bool:
	var required_location := spell.required_location_id.strip_edges()
	if required_location == "" or required_location == CombatManager.selected_location_id:
		return true
	# Чарка вечного рома: позволяет использовать заклинание «Ром» в любой локации.
	for _rum_hero in _state.heroes_team:
		if _rum_hero and _rum_hero.current_hp > 0 and _rum_hero.has_item_effect("eternal_rum_cup_anywhere"):
			return true
	return false

## Бесконечная библиотека — "Осмыслять сюжет": применяет уровень улучшения заклинания
## (стоимость + эффект целиком заменяются по SpellUpgradeData, см. Spells/spell_upgrade_data.gd).
## Дублирует ресурс перед изменением — load() возвращает общий закэшированный
## инстанс, менять его напрямую было бы накопительным багом между боями.
func _apply_spell_upgrade_discount(spell: SpellResource) -> SpellResource:
	var level := CampaignState.spells.get_spell_upgrade_level(spell.resource_path)
	if level <= 0:
		return spell
	var data := SpellUpgradeData.get_level_data(spell.resource_path, level)
	if data.is_empty():
		return spell
	var upgraded := spell.duplicate() as SpellResource
	upgraded.origin_path = spell.get_source_path()
	upgraded.fantasy_cost = int(data.get("fantasy_cost", upgraded.fantasy_cost))
	upgraded.description = str(data.get("description", upgraded.description))
	if data.has("effect_types"):
		var new_effect_types: Array[String] = []
		for e in data["effect_types"]:
			new_effect_types.append(str(e))
		upgraded.effect_types = new_effect_types
		upgraded.effect_values = (data.get("effect_values", {}) as Dictionary).duplicate()
		upgraded.effect_durations = (data.get("effect_durations", {}) as Dictionary).duplicate()
	if data.has("flat_damage"):
		upgraded.flat_damage = int(data["flat_damage"])
	upgraded.upgrade_level = level
	upgraded.refund_on_kill = bool(data.get("refund_on_kill", false))
	return upgraded

## Создание панели заклинаний в правом нижнем углу
func _setup_spell_panel():
	var ui_layer = _scene.get_node("BattleUI")
	if not ui_layer:
		return

	var spell_content := VBoxContainer.new()
	spell_content.name = "SpellPanel"
	spell_content.add_theme_constant_override("separation", 4)

	# Заголовок: очки фантазии (иконка + значение), по аналогии со строками характеристик.
	var fantasy_row := HBoxContainer.new()
	fantasy_row.name = "FantasyRow"
	fantasy_row.theme_type_variation = &"HBox6"
	var spells_gap := Control.new()
	spells_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fantasy_row.add_child(spells_gap)
	var fantasy_icon := TextureRect.new()
	fantasy_icon.name = "FantasyIcon"
	fantasy_icon.custom_minimum_size = Vector2(BattleScene.STAT_ICON_BBCODE_SIZE, BattleScene.STAT_ICON_BBCODE_SIZE)
	fantasy_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fantasy_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fantasy_icon.texture = load("res://Icons/fantasy_icon.png") as Texture2D
	fantasy_icon.tooltip_text = Tr.t("Фантазия")
	fantasy_row.add_child(fantasy_icon)
	var fantasy_caption := Label.new()
	fantasy_caption.name = "FantasyCaption"
	fantasy_caption.text = Tr.t("Фантазия")
	fantasy_caption.theme_type_variation = &"Label16"
	fantasy_caption.add_theme_color_override("font_color", UiStyle.MUTED)
	fantasy_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fantasy_row.add_child(fantasy_caption)
	_scene._fantasy_label = Label.new()
	_scene._fantasy_label.name = "FantasyLabel"
	_scene._fantasy_label.theme_type_variation = &"Label16"
	_scene._fantasy_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fantasy_row.add_child(_scene._fantasy_label)
	spell_content.add_child(fantasy_row)
	# Запас фантазии — плоской синей полоской под заголовком.
	_fantasy_bar = UiStyle.make_bar(UiStyle.FANTASY, Vector2(0, 6))
	_fantasy_bar.name = "FantasyBar"
	spell_content.add_child(_fantasy_bar)

	var spell_buttons_area := HBoxContainer.new()
	spell_buttons_area.name = "SpellButtonsArea"
	spell_buttons_area.add_theme_constant_override("separation", int(BattleScene.ABILITY_BUTTON_GAP))
	spell_content.add_child(spell_buttons_area)

	var rum_column := VBoxContainer.new()
	rum_column.name = "RumColumn"
	spell_buttons_area.add_child(rum_column)

	var spell_grid := GridContainer.new()
	spell_grid.name = "SpellButtonsGrid"
	spell_grid.columns = 4
	spell_grid.add_theme_constant_override("h_separation", int(BattleScene.ABILITY_BUTTON_GAP))
	spell_grid.add_theme_constant_override("v_separation", int(BattleScene.ABILITY_BUTTON_GAP))
	spell_buttons_area.add_child(spell_grid)

	# Кнопки заклинаний: Ром отдельно слева, остальные справа в сетке 4 колонки.
	_scene._spell_buttons.clear()
	for i in range(_state.available_spells.size()):
		# Та же кнопка с мгновенной подсказкой, что у способностей: характеристики в описании
		# заклинания — иконками, а не словами (владелец, 15 декабря).
		var btn: Button = SPELL_BUTTON_SCRIPT.new()
		var spell: SpellResource = _state.available_spells[i]
		var cost := int(spell.fantasy_cost * CombatManager.get_spell_cost_multiplier())
		_apply_spell_button_base_style(btn)
		_set_spell_button_content(btn, spell, cost, false)
		btn.set("rich_tooltip_text", spell_tooltip(spell, cost))
		btn.pressed.connect(on_spell_clicked.bind(i))
		if GameIds.is_spell(spell, GameIds.RUM_SPELL):
			rum_column.add_child(btn)
		else:
			spell_grid.add_child(btn)
		_scene._spell_buttons.append(btn)
	if rum_column.get_child_count() == 0:
		rum_column.queue_free()

	# Обёртка-панель с фоном
	var panel_bg := PanelContainer.new()
	panel_bg.name = "SpellPanelBG"
	UiStyle.apply_panel(panel_bg, true, 10.0)
	panel_bg.add_child(spell_content)
	ui_layer.add_child(panel_bg)

	# Позиционирование: Ром отдельной кнопкой слева, остальные заклинания в 2 ряда по 4.
	var spell_top := _hud.get_bottom_controls_top() - 10.0
	var columns := 4
	var has_rum := false
	for spell in _state.available_spells:
		if GameIds.is_spell(spell, GameIds.RUM_SPELL):
			has_rum = true
			break
	var grid_count := _state.available_spells.size() - (1 if has_rum else 0)
	var rows := int(ceil(float(maxi(grid_count, 1)) / float(columns)))
	var grid_width := BattleScene.ABILITY_ICON_BUTTON_SIZE.x * float(columns) + BattleScene.ABILITY_BUTTON_GAP * float(columns - 1)
	var rum_width := BattleScene.ABILITY_ICON_BUTTON_SIZE.x + BattleScene.ABILITY_BUTTON_GAP if has_rum else 0.0
	# + внутренние поля рамки панели (UiStyle.panel, 10 px с каждой стороны)
	var panel_width := grid_width + rum_width + 20.0
	var grid_height := BattleScene.ABILITY_ICON_BUTTON_SIZE.y * float(rows) + BattleScene.ABILITY_BUTTON_GAP * float(maxi(rows - 1, 0))
	var panel_height := 26.0 + 6.0 + 4.0 * 2.0 + 16.0 + maxf(BattleScene.ABILITY_ICON_BUTTON_SIZE.y, grid_height)
	var viewport_width := _scene.get_viewport_rect().size.x
	var panel_left := maxf(16.0, viewport_width - panel_width - 16.0)
	panel_bg.offset_left = panel_left
	panel_bg.offset_top = spell_top
	panel_bg.offset_right = panel_left + panel_width
	panel_bg.offset_bottom = spell_top + panel_height
	panel_bg.hide()

	# Привязываем _spell_panel к bg-контейнеру.
	_scene._spell_panel = panel_bg

const SPELL_BUTTON_SCRIPT := preload("res://stat_icon_tooltip_button.gd")

## Подсказка заклинания: описание (слова характеристик → иконки делает сама кнопка,
## StatIconFormatter), стоимость и цель.
func spell_tooltip(spell: SpellResource, cost: int) -> String:
	return Tr.f("%s\nСтоимость: %d фантазии\nТип цели: %s", [spell.get_display_description(), cost, DataTables.get_target_type_name(spell.target_type)])


func _apply_spell_button_base_style(button: Button) -> void:
	button.custom_minimum_size = BattleScene.ABILITY_ICON_BUTTON_SIZE
	button.size = BattleScene.ABILITY_ICON_BUTTON_SIZE
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.clip_text = true
	UiStyle.apply_icon_button(button)
func _set_spell_button_content(button: Button, spell: SpellResource, cost: int, used: bool) -> void:
	var icon := spell.get_icon_texture()
	button.icon = icon
	if icon != null:
		button.text = ""
	elif used:
		button.text = Tr.f("%s (исп.)", spell.get_display_name())
	else:
		button.text = "%s (%d)" % [spell.get_display_name(), cost]

## Обновление состояния UI заклинаний
func update_spell_ui():
	if not _scene._fantasy_label:
		return
	_scene._fantasy_label.text = "%d / %d" % [_state.current_fantasy, _state.max_fantasy]
	if _fantasy_bar != null:
		_fantasy_bar.value = float(_state.current_fantasy) / float(maxi(1, _state.max_fantasy))
	for i in range(_scene._spell_buttons.size()):
		if i >= _state.available_spells.size():
			break
		var spell: SpellResource = _state.available_spells[i]
		var btn: Button = _scene._spell_buttons[i]
		var cost := int(spell.fantasy_cost * CombatManager.get_spell_cost_multiplier())
		var not_enough: bool = _state.current_fantasy < cost
		btn.disabled = _state.spells_used_this_round >= _state.max_spells_per_round or not_enough
		_set_spell_button_content(btn, spell, cost, _state.spells_used_this_round >= _state.max_spells_per_round)
		btn.set("rich_tooltip_text", spell_tooltip(spell, cost))

## Обработка клика по кнопке заклинания
func on_spell_clicked(spell_index: int):
	if _scene._is_battle_paused():
		return
	if spell_index < 0 or spell_index >= _state.available_spells.size():
		return
	var spell: SpellResource = _state.available_spells[spell_index]

	# Сброс режима выбора цели для способности (игрок переключился на заклинание)
	_scene.waiting_for_target = false
	_scene.selected_ability = null

	if _state.spells_used_this_round >= _state.max_spells_per_round:
		_scene._set_status(Tr.t("Заклинание уже использовано максимальное число раз в этом раунде."))
		return
	var cost = int(spell.fantasy_cost * CombatManager.get_spell_cost_multiplier())
	# ═══ Замок — Рыцарь: все заклинания стоят +2 за каждого живого Рыцаря ═══
	var _knight_extra := 0
	for _ke in _state.enemies_team:
		if _ke and _ke.current_hp > 0 and _ke.special_effect_type == Mechanics.KNIGHT_SPELL_COST_INCREASE:
			_knight_extra += 2
			# Стойка «Сила превыше магии»: ещё +2 дополнительно
			for _keff in _ke.active_effects:
				if _keff.effect_id == "knight_magic_supremacy_cost":
					_knight_extra += 2
					break
	if _knight_extra > 0:
		cost += _knight_extra
	if _state.current_fantasy < cost:
		_scene._set_status(Tr.f("Недостаточно очков фантазии для %s (нужно: %d⚛).", [spell.get_display_name(), cost]))
		return

	# Self-заклинание применяется мгновенно
	if spell.target_type == TargetTypes.SELF:
		apply_spell_to_target(_state.active_unit, spell)
		deduct_spell(spell)
		update_spell_ui()
		return

	# All_Enemies / All_Allies — применяем ко всем
	if spell.target_type == TargetTypes.ALL_ENEMIES or spell.target_type == TargetTypes.ALL_ALLIES:
		var team = _state.enemies_team if spell.target_type == TargetTypes.ALL_ENEMIES else _state.heroes_team
		for unit in team:
			if unit and unit.current_hp > 0:
				apply_spell_to_target(unit, spell)
		deduct_spell(spell)
		update_spell_ui()
		_scene.notify_units_changed()
		return

	# Для одиночных целей (включая "Any") — ожидаем выбора
	_scene._waiting_for_spell_target = true
	_scene._selected_spell = spell
	_scene._set_status(Tr.f("Выберите цель для заклинания: %s", spell.get_display_name()))
	_targeting.update_target_highlights()

## Применение эффектов заклинания к одной цели
func apply_spell_to_target(target: Combatant, spell: SpellResource):
	# ═══ Замок — Инквизитор: иммунитет к заклинаниям ═══
	if target.special_effect_type == Mechanics.INQUISITOR_SPELL_IMMUNE:
		_events.add_log(Tr.f("🛡️ %s: иммунитет к заклинаниям — «%s» рассеян!", [target.unit_name, spell.get_display_name()]))
		return
	var voodoo_effect_snapshot: Array = _passives.snapshot_active_effects()
	# Обработка эффектов заклинания
	for effect in spell.effect_types:
		var val: int = spell.effect_values.get(effect, 0)
		var duration: int = spell.effect_durations.get(effect, 1)
		
		if effect == "restart_battle":
			_events.add_log(Tr.t("⚡ Перечитать: битва начнётся заново в тех же условиях."))
			_restart_battle_from_spell.call_deferred()
		elif effect == "periodic_damage":
			var _spell_dot_duration = _abilities.compute_effect_duration(_state.active_unit, target, duration, true)
			var _spell_dot_val := int(round(val * (1.0 + _state.active_unit.get_periodic_damage_bonus_percent() / 100.0)))
			_effects.add_debuff(target, BattleEffect.make("periodic_damage", _spell_dot_val, _spell_dot_duration).with_source(spell.id))
			_events.add_log(Tr.f("⚡ %s: %s получает %d периодического урона на %d {ход|хода|ходов}.", [spell.get_display_name(), target.unit_name, _spell_dot_val, _spell_dot_duration]))
		elif effect == "periodic_damage_percent":
			var _pct_dot_val := int(round(int(target.max_hp * val / 100.0) * (1.0 + _state.active_unit.get_periodic_damage_bonus_percent() / 100.0)))
			var _pct_dot_duration = _abilities.compute_effect_duration(_state.active_unit, target, duration, true)
			if _pct_dot_val > 0:
				_effects.add_debuff(target, BattleEffect.make("periodic_damage", _pct_dot_val, _pct_dot_duration).with_source(spell.id))
				_events.add_log(Tr.f("⚡ %s: %s получает %d периодического урона (%d%% от макс. HP) на %d {ход|хода|ходов}.", [spell.get_display_name(), target.unit_name, _pct_dot_val, val, _pct_dot_duration]))
		elif effect == "target_heal_percent":
			var _heal_amount := int(target.max_hp * val / 100.0)
			if _heal_amount > 0:
				var _heal_hp_before = target.current_hp
				target.apply_stat_change("hp", _heal_amount)
				_events.add_log(Tr.f("⚡ %s: %s восстанавливает %d HP (%d%% от макс). HP: %d → %d", [spell.get_display_name(), target.unit_name, _heal_amount, val, _heal_hp_before, target.current_hp]))
		elif effect == "pull_forward":
			var old_pos = target.position_index
			_formation.apply_shift_effect(target, -val, _state.is_player_hero(target))
			_events.add_log(Tr.f("⚡ %s: %s притягивается вперёд (линия %d → %d).", [spell.get_display_name(), target.unit_name, old_pos + 1, target.position_index + 1]))
		elif effect == "push_back":
			var old_pos = target.position_index
			_formation.apply_shift_effect(target, val, _state.is_player_hero(target))
			_events.add_log(Tr.f("⚡ %s: %s отталкивается назад (линия %d → %d).", [spell.get_display_name(), target.unit_name, old_pos + 1, target.position_index + 1]))
		elif effect.contains("buff") or effect.contains("debuff"):
			# Общий обработчик баффов/дебаффов для заклинаний
			var stat = _effects.extract_stat_name(effect)
			if effect.contains("debuff"):
				var spell_debuff_duration = _abilities.compute_effect_duration(_state.active_unit, target, duration, true)
				_effects.add_debuff(target, BattleEffect.make(stat, -val, spell_debuff_duration).with_source(spell.id))
				# Локация: Сад — при дебаффе на союзника
				if CombatManager.selected_location_id == Locations.GARDEN and not target.is_enemy and target.current_hp > 0:
					var hp_before_g = target.current_hp
					target.take_damage(15)
					_events.add_log(Tr.f("  → [Сад] +15 чистого урона при дебаффе. HP: %d → %d", [hp_before_g, target.current_hp]))
				_events.add_log(Tr.f("⚡ %s: %s: -%d к %s на %d {ход|хода|ходов}.", [spell.get_display_name(), target.unit_name, val, DataTables._effect_stat_name(stat), spell_debuff_duration]))
			elif effect.contains("buff"):
				if _effects.block_buff_for_hopeless_stance(target):
					return
				var spell_buff_duration = _abilities.compute_effect_duration(_state.active_unit, target, duration, false)
				target.apply_stat_change(stat, val)
				target.active_effects.append(BattleEffect.make(stat, val, spell_buff_duration).with_source(spell.id))
				_events.add_log(Tr.f("⚡ %s: %s: +%d к %s на %d {ход|хода|ходов}.", [spell.get_display_name(), target.unit_name, val, DataTables._effect_stat_name(stat), spell_buff_duration]))
				_effects.check_pegasus_ally_buff(target)
	
	# Матрос: пассивка sailor_rum_heal — восстанавливает 10% HP при получении заклинания «Ром»
	if GameIds.is_spell(spell, GameIds.RUM_SPELL) and target.special_effect_type == Mechanics.SAILOR_RUM_HEAL:
		var heal_amount := int(target.max_hp * 0.10)
		if heal_amount > 0:
			var hp_before = target.current_hp
			target.apply_stat_change("hp", heal_amount)
			_events.add_log(Tr.f("🍺 [Матрос] %s восстанавливает %d HP от Рома! HP: %d → %d", [
				target.unit_name, heal_amount, hp_before, target.current_hp]))

	# Моргана: пассивка — при использовании заклинания на врага, наложить 10% периодического урона на 2 хода
	if target.is_enemy:
		for hero in _state.heroes_team:
			if hero and hero.current_hp > 0 and hero.special_effect_type == Mechanics.MORGAN_SPELL_PERIODIC:
				# Жезл тьмы: удваивает урон от пассивки Морганы.
				var _mp_pct = 0.20 if hero.has_item_effect("morgan_double_passive_dot") else 0.10
				var mp_dmg := int(target.max_hp * _mp_pct)
				if mp_dmg > 0:
					var _mp_duration = _abilities.compute_effect_duration(hero, target, 2, true)
					_effects.add_debuff(target, BattleEffect.make("periodic_damage", mp_dmg, _mp_duration, "", &"passive.morgan"))
					_events.add_log(Tr.f("🌙 [Моргана] %s получает %d периодического урона на %d хода от пассивки.", [target.unit_name, mp_dmg, _mp_duration]))
				break
	
	# Прямой урон
	if spell.flat_damage > 0:
		if not _scene._is_unit_invulnerable(target):
			target.take_damage(spell.flat_damage)
			_events.add_log(Tr.f("⚡ %s: %s получает %d урона (%s).", [spell.get_display_name(), target.unit_name, spell.flat_damage, spell.damage_type]))
			if target.current_hp <= 0:
				_events.add_log(Tr.f("☠ %s погибает от заклинания %s!", [target.unit_name, spell.get_display_name()]))
				_unit_events.on_unit_killed(target)
				_formation.compact_team(_state.heroes_team if not target.is_enemy else _state.enemies_team)
				if spell.refund_on_kill:
					_state.pending_spell_refund = true
					_events.add_log(Tr.f("⚡ %s: враг повержен — можно применить ещё одно заклинание в этот ход!", spell.get_display_name()))
				_outcome.check_battle_end()
		else:
			_events.add_log(Tr.f("⚡ %s: %s неуязвим — урон поглощён.", [spell.get_display_name(), target.unit_name]))

	var voodoo_log: Array = []
	_passives.propagate_new_voodoo_debuffs(voodoo_effect_snapshot, voodoo_log)
	for line in voodoo_log:
		_events.add_log(line)
	_scene.notify_units_changed()

## Списание очков фантазии и отметка использования
func _restart_battle_from_spell() -> void:
	_scene.get_tree().reload_current_scene()

func deduct_spell(spell: SpellResource):
	_events.unit_info_cleared.emit()
	_events.ability_banner.emit(spell)
	var cost := int(spell.fantasy_cost * CombatManager.get_spell_cost_multiplier())
	_state.current_fantasy = maxi(_state.current_fantasy - cost, 0)
	_state.spells_used_this_round += 1
	if _state.pending_spell_refund:
		_state.pending_spell_refund = false
		_state.spells_used_this_round = maxi(0, _state.spells_used_this_round - 1)
	_events.add_log(Tr.f("⚡ Заклинание «%s» использовано (стоимость: %d⚛). Фантазия: %d/%d.", [spell.get_display_name(), cost, _state.current_fantasy, _state.max_fantasy]))
	# ═══ Экскалибур: +1 к атаке до конца боя за каждую единицу потраченной фантазии ═══
	if cost > 0:
		for _exc_hero in _state.heroes_team:
			if _exc_hero and _exc_hero.current_hp > 0 and _exc_hero.has_item_effect("excalibur_fantasy_spent_damage"):
				_exc_hero.apply_stat_change("damage", cost)
				_events.add_log(Tr.f("⚔ [Экскалибур] %s: +%d урона (потрачена фантазия).", [_exc_hero.unit_name, cost]))
	# ═══ Маска шута: +1% удачи до конца боя за каждую единицу потраченной фантазии ═══
	if cost > 0:
		for _jm_hero in _state.heroes_team:
			if _jm_hero and _jm_hero.current_hp > 0 and _jm_hero.has_item_effect("jesters_mask_fantasy_spent_luck"):
				_jm_hero.apply_stat_change("crit", cost)
				_events.add_log(Tr.f("🎭 [Маска шута] %s: +%d%% удачи (потрачена фантазия).", [_jm_hero.unit_name, cost]))
	# ═══ Замок — Волшебник: восстановление HP = потраченной фантазии ═══
	if _state.active_unit and _state.active_unit.current_hp > 0 and _state.active_unit.special_effect_type == Mechanics.WIZARD_FANTASY_HEAL:
		var _wh_hp_b = _state.active_unit.current_hp
		_state.active_unit.apply_stat_change("hp", cost)
		_events.add_log(Tr.f("  → [Волшебник] %s восстанавливает %d HP за потраченную фантазию (%d → %d).", [_state.active_unit.unit_name, cost, _wh_hp_b, _state.active_unit.current_hp]))
		_scene.notify_units_changed()

# ══════════════════════════════════════════════════════════════
#  ЭФФЕКТЫ ЛОКАЦИЙ — вынесены в battle_locations.gd (класс BattleLocations,
#  объект `locations`, инициализируется в _ready()). Хельхейм/Ад/Тоннели/Звёзды/
#  Горы/Пустыня/Глубина/Остров/Топь — там; Облака/Арена/Замок/Корабли/Джунгли/Сад
#  без выделенной функции (комментарии-указатели остались в battle_locations.gd).
# ══════════════════════════════════════════════════════════════
