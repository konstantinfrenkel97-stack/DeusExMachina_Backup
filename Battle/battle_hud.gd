extends RefCounted
class_name BattleHud

## Интерфейс боя: фон, нижняя панель, кнопки способностей, баннер, очередь ходов, иконки марок.
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _field: BattleField:
	get: return _scene._field
var _info: BattleUnitInfo:
	get: return _scene._info
var _marks: BattleMarks:
	get: return _scene.marks
var _menus: BattleMenus:
	get: return _scene._menus
var _spells: BattleSpells:
	get: return _scene._spells
var _targeting: BattleTargeting:
	get: return _scene._targeting
var _turns: BattleTurns:
	get: return _scene._turns

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

func create_background_node():
	if _scene.has_node("Background"):
		var existing: Node = _scene.get_node("Background")
		if existing is Sprite2D:
			_scene._bg_sprite = existing
			_scene._bg_sprite.z_index = -100
			_scene._bg_sprite.centered = false
			_create_bottom_backdrop()
			return
	_scene._bg_sprite = Sprite2D.new()
	_scene._bg_sprite.name = "Background"
	_scene._bg_sprite.z_index = -100
	_scene._bg_sprite.centered = false
	_scene._bg_sprite.position = Vector2.ZERO
	_scene.add_child(_scene._bg_sprite)
	_scene.move_child(_scene._bg_sprite, 0)
	_create_bottom_backdrop()

func _create_bottom_backdrop() -> void:
	if _scene._bottom_backdrop != null:
		position_bottom_backdrop()
		return
	if _scene.has_node("BottomBlackBackdrop"):
		var root_existing: Node = _scene.get_node("BottomBlackBackdrop")
		if root_existing is ColorRect:
			_scene._bottom_backdrop = root_existing
	elif _scene.has_node("BattleUI/BottomBlackBackdrop"):
		var ui_existing: Node = _scene.get_node("BattleUI/BottomBlackBackdrop")
		if ui_existing is ColorRect:
			_scene._bottom_backdrop = ui_existing
	else:
		_scene._bottom_backdrop = ColorRect.new()
		_scene._bottom_backdrop.name = "BottomBlackBackdrop"
	if _scene._bottom_backdrop.get_parent() != _scene:
		if _scene._bottom_backdrop.get_parent():
			_scene._bottom_backdrop.get_parent().remove_child(_scene._bottom_backdrop)
		_scene.add_child(_scene._bottom_backdrop)
	# Вместо сплошной синей плиты — продолжение земли локации (отражённый низ фона),
	# плавно уходящее в темноту: HUD лежит на сцене, а не на отдельной панели.
	_scene._bottom_backdrop.color = Color(0.03, 0.035, 0.07, 1.0)
	_scene._bottom_backdrop.material = _make_ground_material()
	_scene._bottom_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene._bottom_backdrop.z_index = -90
	position_bottom_backdrop()

func position_bottom_backdrop() -> void:
	if _scene._bottom_backdrop == null:
		return
	var vp_size: Vector2 = _scene.get_viewport_rect().size
	var frame_h: float = floor(vp_size.x * BattleScene.BACKGROUND_FRAME_RATIO)
	_scene._bottom_backdrop.position = Vector2(0.0, frame_h)
	_scene._bottom_backdrop.size = Vector2(vp_size.x, maxf(0.0, vp_size.y - frame_h))
	var mat := _scene._bottom_backdrop.material as ShaderMaterial
	if mat != null:
		var tex: Texture2D = _scene._bg_sprite.texture if _scene._bg_sprite != null else null
		mat.set_shader_parameter("bg_tex", tex)
		mat.set_shader_parameter("has_tex", tex != null)
		mat.set_shader_parameter("strip_ratio", clampf((vp_size.y - frame_h) / maxf(1.0, frame_h), 0.05, 1.0))

const GROUND_SHADER_CODE := """shader_type canvas_item;
uniform sampler2D bg_tex : filter_linear;
uniform bool has_tex = false;
uniform float strip_ratio = 0.4;
uniform vec4 shade : source_color = vec4(0.03, 0.035, 0.07, 1.0);
void fragment() {
	float t = mix(0.45, 0.93, smoothstep(0.0, 0.32, UV.y));
	vec3 c = shade.rgb;
	if (has_tex) {
		vec3 g = texture(bg_tex, vec2(UV.x, 1.0 - UV.y * strip_ratio)).rgb;
		c = mix(g, shade.rgb, t);
	}
	COLOR = vec4(c, 1.0);
}
"""

func _make_ground_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GROUND_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat

func apply_background():
	if _scene._bg_sprite == null:
		return
	var bg_path: String = _resolve_location_background_path(CombatManager.selected_background)
	if bg_path == "":
		return
	var tex = load(bg_path)
	if tex:
		_scene._bg_sprite.texture = tex
		fit_background()

func _resolve_location_background_path(path: String) -> String:
	var cleaned := path.strip_edges()
	if cleaned != "" and ResourceLoader.exists(cleaned):
		return cleaned
	match CombatManager.selected_location_id:
		"helheim": return "res://Background/Helheim.png"
		"hell": return "res://Background/Hell.png"
		"tunnels": return "res://Background/Tunnels.png"
		"clouds": return "res://Background/Clouds.png"
		"stars": return "res://Background/Stars.png"
		"mountains": return "res://Background/Peaks.png"
		"arena": return "res://Background/Arena.png"
		"castle": return "res://Background/Castle.png"
		"desert": return "res://Background/Desert.png"
		"depths": return "res://Background/Deep.png"
		"island": return "res://Background/Islands.png"
		"ships": return "res://Background/Ships.png"
		"jungle": return "res://Background/Jungle.png"
		"garden": return "res://Background/Garden.png"
		"swamp": return "res://Background/Marsh.png"
		"book": return "res://Background/Book_background.png"
		_: return ""

func swap_background(tex_path: String):
	if _scene._bg_sprite == null:
		return
	if tex_path == "":
		apply_background()
		return
	var tex = load(tex_path)
	if tex:
		_scene._bg_sprite.texture = tex
		fit_background()

func fit_background():
	if _scene._bg_sprite == null or _scene._bg_sprite.texture == null:
		return
	var vp_size: Vector2 = _scene.get_viewport_rect().size
	var tex_w: int = _scene._bg_sprite.texture.get_width()
	var tex_h: int = _scene._bg_sprite.texture.get_height()
	if tex_h <= 0 or tex_w <= 0 or vp_size.x <= 0:
		return
	var frame_w: float = vp_size.x
	var frame_h: float = frame_w * BattleScene.BACKGROUND_FRAME_RATIO
	_scene._bg_sprite.centered = false
	_scene._bg_sprite.position = Vector2.ZERO
	_scene._bg_sprite.scale = Vector2(frame_w / float(tex_w), frame_h / float(tex_h))
	position_bottom_backdrop()

# ══════════════════════════════════════════════
#  UI: КНОПКИ И СОЕДИНЕНИЯ
# ══════════════════════════════════════════════

func connect_ui_buttons():
	_setup_ability_slot_buttons()
	for i in range(_scene.slots.size()):
		_scene.slots[i].pressed.connect(_targeting.on_ability_clicked.bind(i))
	_scene.slot_ult.pressed.connect(_targeting.on_ultimate_clicked)
	_scene.tactical_button.pressed.connect(_turns.on_wait_button_pressed)
	_scene.skip_turn_button.pressed.connect(_turns.on_skip_turn_pressed)

func _setup_ability_slot_buttons() -> void:
	_scene.ability_panel.columns = 5
	_scene.ability_panel.add_theme_constant_override("h_separation", int(BattleScene.ABILITY_BUTTON_GAP))
	_scene.ability_panel.add_theme_constant_override("v_separation", int(BattleScene.ABILITY_BUTTON_GAP))
	_scene.ability_panel.position = Vector2(16.0, get_ability_row_top())
	_scene.ability_panel.size = Vector2(BattleScene.ABILITY_ICON_BUTTON_SIZE.x * 5.0 + BattleScene.ABILITY_BUTTON_GAP * 4.0, BattleScene.ABILITY_ICON_BUTTON_SIZE.y)
	for button in _scene.slots:
		_apply_ability_button_base_style(button)
	_apply_ability_button_base_style(_scene.slot_ult)
	_setup_ability_actions_row()
	_setup_active_god_label()

## Имя ходящего бога — заголовком над его способностями (в полосе статуса над кнопками).
func _setup_active_god_label() -> void:
	if _scene._active_god_label == null:
		_scene._active_god_label = UiStyle.make_title("", 24)
		_scene._active_god_label.name = "ActiveGodName"
		_scene._active_god_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scene._active_god_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_scene._active_god_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		_scene._active_god_label.add_theme_constant_override("outline_size", 4)
		_scene.get_node("BattleUI").add_child(_scene._active_god_label)
	_scene._active_god_label.position = Vector2(18.0, get_bottom_controls_top() - 2.0)
	_scene._active_god_label.size = Vector2(320.0, ACTIVE_GOD_ROW_HEIGHT)
	_scene._active_god_label.hide()

func _setup_ability_actions_row() -> void:
	if _scene._ability_actions_row == null:
		_scene._ability_actions_row = HBoxContainer.new()
		_scene._ability_actions_row.name = "AbilityActionsRow"
		_scene._ability_actions_row.add_theme_constant_override("separation", int(BattleScene.ABILITY_BUTTON_GAP))
		_scene.get_node("BattleUI").add_child(_scene._ability_actions_row)
	_move_button_to_actions_row(_scene.tactical_button)
	_move_button_to_actions_row(_scene.skip_turn_button)
	_scene._ability_actions_row.position = Vector2(16.0, get_ability_row_top() + BattleScene.ABILITY_ICON_BUTTON_SIZE.y + BattleScene.ABILITY_BUTTON_GAP)
	_scene._ability_actions_row.size = Vector2(BattleScene.ACTION_BUTTON_SIZE.x * 2.0 + BattleScene.ABILITY_BUTTON_GAP, BattleScene.ACTION_BUTTON_SIZE.y)

func _move_button_to_actions_row(button: Button) -> void:
	if button.get_parent() != _scene._ability_actions_row:
		if button.get_parent():
			button.get_parent().remove_child(button)
		_scene._ability_actions_row.add_child(button)
	button.custom_minimum_size = BattleScene.ACTION_BUTTON_SIZE
	button.size = BattleScene.ACTION_BUTTON_SIZE
	button.expand_icon = false
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_constant_override("icon_max_width", 26)
	button.add_theme_constant_override("h_separation", 8)
	button.add_theme_font_size_override("font_size", 16)
	button.clip_text = true
	UiStyle.apply_button(button, false, 8.0)
func _set_action_button_icon(button: Button, icon_path: String, fallback_text: String) -> void:
	button.tooltip_text = ""
	button.text = fallback_text
	button.icon = load(icon_path) as Texture2D if ResourceLoader.exists(icon_path) else null
func _apply_ability_button_base_style(button: Button) -> void:
	button.custom_minimum_size = BattleScene.ABILITY_ICON_BUTTON_SIZE
	button.size = BattleScene.ABILITY_ICON_BUTTON_SIZE
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.clip_text = true
	UiStyle.apply_icon_button(button)
func get_bottom_status_top() -> float:
	return floor(_scene.get_viewport_rect().size.x * BattleScene.BACKGROUND_FRAME_RATIO)

func get_bottom_controls_top() -> float:
	return get_bottom_status_top() + BattleScene.BOTTOM_STATUS_STRIP_HEIGHT

## Под полосками здоровья — имя ходящего бога, ниже его способности.
const ACTIVE_GOD_ROW_HEIGHT := 28.0

func get_ability_row_top() -> float:
	return get_bottom_controls_top() + ACTIVE_GOD_ROW_HEIGHT

func _show_ability_controls() -> void:
	_scene.ability_panel.show()
	if _scene._ability_actions_row:
		_scene._ability_actions_row.show()
	if _scene._active_god_label:
		_scene._active_god_label.show()
func hide_ability_controls() -> void:
	_scene.ability_panel.hide()
	if _scene._ability_actions_row:
		_scene._ability_actions_row.hide()
	if _scene._active_god_label:
		_scene._active_god_label.hide()
func position_bottom_ui_controls() -> void:
	var controls_top: float = get_ability_row_top()
	if _scene.ability_panel:
		_scene.ability_panel.position = Vector2(16.0, controls_top)
		_scene.ability_panel.size = Vector2(BattleScene.ABILITY_ICON_BUTTON_SIZE.x * 5.0 + BattleScene.ABILITY_BUTTON_GAP * 4.0, BattleScene.ABILITY_ICON_BUTTON_SIZE.y)
	if _scene._ability_actions_row:
		_scene._ability_actions_row.position = Vector2(16.0, controls_top + BattleScene.ABILITY_ICON_BUTTON_SIZE.y + BattleScene.ABILITY_BUTTON_GAP)
		_scene._ability_actions_row.size = Vector2(BattleScene.ACTION_BUTTON_SIZE.x * 2.0 + BattleScene.ABILITY_BUTTON_GAP, BattleScene.ACTION_BUTTON_SIZE.y)

func show_player_interface(god: Combatant):
	_scene.waiting_for_target = false
	_scene.selected_ability = null
	var pos_label = Tr.t(" (линия %d)") % (god.position_index + 1)
	_scene._log_combat(Tr.t("Ваш ход: %s%s") % [god.unit_name, pos_label])
	if _scene._active_god_label:
		_scene._active_god_label.text = god.unit_name
	_show_ability_controls()
	
	var has_usable_ability = false
	for i in range(4):
		if i < god.active_abilities.size() and god.active_abilities[i] != null:
			var ability = god.active_abilities[i]
			set_ability_button_content(_scene.slots[i], ability)
			_scene.slots[i].tooltip_text = _info.get_ability_tooltip(ability, god)
			_scene.slots[i].rich_tooltip_text = _scene.slots[i].tooltip_text
			_scene.slots[i].show()
			_scene.slots[i].disabled = not _targeting.is_ability_usable(god, ability)
			if not _scene.slots[i].disabled:
				has_usable_ability = true
		else:
			_scene.slots[i].text = "---"
			_scene.slots[i].icon = null
			_scene.slots[i].tooltip_text = ""
			_scene.slots[i].hide()
	if god.ultimate_ability and (god.active_abilities.is_empty() or god.ultimate_ability != god.active_abilities[0]):
		set_ability_button_content(_scene.slot_ult, god.ultimate_ability)
		_scene.slot_ult.tooltip_text = _info.get_ability_tooltip(god.ultimate_ability, god)
		_scene.slot_ult.rich_tooltip_text = _scene.slot_ult.tooltip_text
		_scene.slot_ult.show()
		_scene.slot_ult.disabled = not _targeting.is_ability_usable(god, god.ultimate_ability)
		if not _scene.slot_ult.disabled:
			has_usable_ability = true
	else:
		_scene.slot_ult.icon = null
		_scene.slot_ult.hide()
		_scene.slot_ult.tooltip_text = ""
	
	_scene.tactical_button.show()
	_set_action_button_icon(_scene.tactical_button, BattleScene.WAIT_ICON_PATH, Tr.t("Ждать"))
	_scene.tactical_button.disabled = false
	_scene.skip_turn_button.show()
	_set_action_button_icon(_scene.skip_turn_button, BattleScene.END_TURN_ICON_PATH, Tr.t("Пропустить ход"))
	_scene.skip_turn_button.disabled = false

	# Панель заклинаний
	if _scene._spell_panel:
		_scene._spell_panel.show()
		_spells.update_spell_ui()
	
	_scene._set_status("")

## Смена языка посреди боя: заново выставляет все тексты интерфейса (способности текущего
## бога и их подсказки, «Ждать»/«Пропустить ход», очередь, марки, заклинания, карточка
## бойца). Механика боя от языка не зависит (см. GameRegistry), поэтому достаточно
## перерисовать. Уже напечатанные строки журнала боя остаются на прежнем языке.
func refresh_texts_for_language() -> void:
	var god: Combatant = _state.active_unit
	if god != null and not god.is_enemy and _scene.ability_panel.visible:
		for i in range(4):
			if i < god.active_abilities.size() and god.active_abilities[i] != null and _scene.slots[i].visible:
				var ability: AbilityResource = god.active_abilities[i]
				set_ability_button_content(_scene.slots[i], ability)
				_scene.slots[i].tooltip_text = _info.get_ability_tooltip(ability, god)
				_scene.slots[i].rich_tooltip_text = _scene.slots[i].tooltip_text
		if god.ultimate_ability and _scene.slot_ult.visible:
			set_ability_button_content(_scene.slot_ult, god.ultimate_ability)
			_scene.slot_ult.tooltip_text = _info.get_ability_tooltip(god.ultimate_ability, god)
			_scene.slot_ult.rich_tooltip_text = _scene.slot_ult.tooltip_text
	if _scene.tactical_button:
		_set_action_button_icon(_scene.tactical_button, BattleScene.WAIT_ICON_PATH, Tr.t("Ждать"))
	if _scene.skip_turn_button:
		_set_action_button_icon(_scene.skip_turn_button, BattleScene.END_TURN_ICON_PATH, Tr.t("Пропустить ход"))
	if god != null and not god.is_enemy and _scene._active_god_label != null:
		_scene._active_god_label.text = god.unit_name
	update_turn_order_display()
	update_marks_display()
	if _scene._spell_panel:
		var caption := _scene._spell_panel.find_child("FantasyCaption", true, false) as Label
		if caption != null: caption.text = Tr.t("Фантазия")
		var icon := _scene._spell_panel.find_child("FantasyIcon", true, false) as Control
		if icon != null: icon.tooltip_text = Tr.t("Фантазия")
		_spells.update_spell_ui()
	_menus._apply_combat_log_collapsed_state()
	if _scene._pinned_hover_unit != null and is_instance_valid(_scene._pinned_hover_unit):
		_info.show_unit_info_panel(_scene._pinned_hover_unit)
	if _banner_source != null and _scene._ability_banner != null and _scene._ability_banner.visible:
		_scene._ability_banner.text = str(_banner_source.call("get_display_name"))

## Пересчёт доступности кнопок способностей по текущей позиции/величию бога.
## Вызывается при любом изменении состояния боя (движение, заклинания, величие).
func refresh_ability_buttons_availability(god: Combatant) -> void:
	if god == null or _scene.ability_panel == null:
		return
	for i in range(4):
		if i < god.active_abilities.size() and god.active_abilities[i] != null:
			var ability: AbilityResource = god.active_abilities[i]
			if _scene.slots[i].is_visible_in_tree():
				_scene.slots[i].disabled = not _targeting.is_ability_usable(god, ability)
	if god.ultimate_ability and (god.active_abilities.is_empty() or god.ultimate_ability != god.active_abilities[0]):
		if _scene.slot_ult.is_visible_in_tree():
			_scene.slot_ult.disabled = not _targeting.is_ability_usable(god, god.ultimate_ability)

func set_ability_button_content(button: Button, ability: AbilityResource) -> void:
	if button.get_script() == null:
		button.set_script(BattleScene.STAT_ICON_TOOLTIP_BUTTON_SCRIPT)
	var icon := ability.get_icon_texture()
	button.icon = icon
	button.text = "" if icon != null else ability.get_display_name()

## Создаёт крупный баннер названия способности вверху по центру экрана.
## Текст не перехватывает клики (mouse_filter = IGNORE), поверх него
## рисуется чёрная обводка для читаемости на любом фоне.
func setup_ability_banner():
	_scene._ability_banner = Label.new()
	_scene._ability_banner.name = "AbilityBanner"
	# Растягиваем на весь экран, текст центрируем по горизонтали и прижимаем к верху.
	_scene._ability_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Сдвинуто вниз, чтобы не перекрывать полосу очереди ходов в самом верху.
	_scene._ability_banner.offset_top = 38.0
	_scene._ability_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scene._ability_banner.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# Не блокируем клики по юнитам/кнопкам под баннером.
	_scene._ability_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene._ability_banner.z_index = 50
	_scene._ability_banner.theme_type_variation = &"Label46"
	_scene._ability_banner.add_theme_color_override("font_color", Color(1.0, 0.96, 0.55))
	_scene._ability_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_scene._ability_banner.add_theme_constant_override("outline_size", 10)
	_scene.get_node("BattleUI").add_child(_scene._ability_banner)
	_scene._ability_banner.hide()

## Показывает название способности крупным текстом вверху экрана.
## Текст держится дольше, затем плавно исчезает.
## Способность/заклинание на баннере (чтобы при смене языка перерисовать название).
var _banner_source: Resource = null

func show_ability_banner(source: Resource) -> void:
	var ability_name: String = source.call("get_display_name") if source != null and source.has_method("get_display_name") else ""
	if _scene._ability_banner == null or ability_name == "":
		return
	_banner_source = source
	_scene._ability_banner.text = ability_name
	_scene._ability_banner.modulate.a = 1.0
	_scene._ability_banner.show()
	if _scene._ability_banner_tween and _scene._ability_banner_tween.is_valid():
		_scene._ability_banner_tween.kill()
	_scene._ability_banner_tween = _scene.create_tween()
	_scene._ability_banner_tween.tween_interval(2.5)
	_scene._ability_banner_tween.tween_property(_scene._ability_banner, "modulate:a", 0.0, 0.5)
	_scene._ability_banner_tween.tween_callback(_scene._ability_banner.hide)

## Создаёт полосу очереди ходов в самом верху экрана: портреты-лица юнитов.
## Наведение на портрет подсвечивает соответствующего юнита на поле боя.
func setup_turn_order_display():
	_scene._turn_order_row = HBoxContainer.new()
	_scene._turn_order_row.name = "TurnOrderRow"
	_scene._turn_order_row.position = Vector2(0, 2)
	_scene._turn_order_row.size = Vector2(1280, 64)
	_scene._turn_order_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_scene._turn_order_row.theme_type_variation = &"HBox8"
	_scene._turn_order_row.add_theme_constant_override("separation", 12)
	_scene._turn_order_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_scene._turn_order_row.z_index = 60
	_scene.get_node("BattleUI").add_child(_scene._turn_order_row)

## Перерисовывает иконки активных марок — каждая ровно над своей позицией на поле.
func update_marks_display():
	for n in _scene._mark_nodes:
		if is_instance_valid(n):
			var mark_parent: Node = n.get_parent()
			if mark_parent != null:
				mark_parent.remove_child(n)
			n.queue_free()
	_scene._mark_nodes.clear()
	if _marks == null:
		return
	for m in _marks.position_marks:
		var team := str(m.get("team", ""))
		var pos := int(m.get("position", -1))
		if pos < 0 or pos > 3:
			continue
		var anchor := _scene.get_node_or_null(("HeroPositions/Pos%d" if team == "ally" else "EnemyPositions/Pos%d") % (pos + 1))
		if anchor == null:
			continue
		var icon_tex = m.get("icon", null)
		if icon_tex == null:
			icon_tex = load("res://Icons/Buff_icon.png")
		if icon_tex == null:
			continue
		var marked_unit: Combatant = null
		var marked_team: Array = _state.heroes_team if team == "ally" else _state.enemies_team
		if pos < marked_team.size():
			marked_unit = marked_team[pos]
		var marked_visual: Node2D = _field.find_visual_for_unit(marked_unit, _scene.hero_visuals if team == "ally" else _scene.enemy_visuals)
		var mark_x: float = marked_visual.global_position.x if marked_visual != null else anchor.global_position.x
		var sprite := Sprite2D.new()
		sprite.texture = icon_tex
		var tex_size: Vector2 = icon_tex.get_size()
		var icon_px := 135.0
		if tex_size.x > 0 and tex_size.y > 0:
			var k := icon_px / maxf(tex_size.x, tex_size.y)
			sprite.scale = Vector2(k, k)
		# Марка рисуется над позицией меченого юнита на поле (не в нижней панели с баффами).
		var mark_y: float = anchor.global_position.y - 260.0
		if marked_visual != null:
			mark_y = marked_visual.global_position.y - 260.0
		sprite.position = Vector2(mark_x, mark_y)
		sprite.z_index = 100
		_scene.add_child(sprite)
		_scene._mark_nodes.append(sprite)
		var rounds := int(m.get("rounds_left", 0))
		if rounds > 0:
			var lbl := Label.new()
			lbl.text = str(rounds)
			lbl.theme_type_variation = &"Label15"
			lbl.modulate = Color(1, 0.9, 0.5)
			lbl.position = sprite.position + Vector2(8, 5)
			lbl.z_index = 100
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_scene.get_node("BattleUI").add_child(lbl)
			_scene._mark_nodes.append(lbl)

## Обновляет полосу очереди: портреты юнитов; текущий ходящий — крупнее с маркером ▶.
func update_turn_order_display():
	if _scene._turn_order_row == null:
		return
	# Портреты пересоздаются — гасим возможную «залипшую» подсветку наведения на поле.
	for v in _scene.hero_visuals + _scene.enemy_visuals:
		if v:
			v.set_hover(false)
	for child in _scene._turn_order_row.get_children():
		child.queue_free()
	# Порядок: текущий ходящий первым, затем оставшиеся (живые, ещё не ходившие).
	if _state.active_unit != null and _state.active_unit.current_hp > 0 and _state.active_unit.turn_open and not _state.active_unit.has_acted_this_round:
		_add_turn_portrait(_state.active_unit, true)
	# Юнит с несколькими ходами повторяется в полосе столько раз, сколько ходов у него осталось
	# (в том числе ближайшие ходы того, кто ходит сейчас).
	for u in _state.turn_order:
		if u != null and u.current_hp > 0 and not u.has_acted_this_round:
			_add_turn_portrait(u, false)

## Добавляет один портрет юнита в полосу очереди (лицо; запасной — спрайт/имя).
## is_active — True для текущего ходящего (крупнее, подсвеченная рамка и плашка «ход»).
func _add_turn_portrait(u: Combatant, is_active: bool) -> void:
	_scene._turn_order_row.add_child(_make_turn_portrait(u, is_active))
## Создаёт узел-портрет юнита. Наведение курсора подсвечивает юнита на поле боя.
func _make_turn_portrait(u: Combatant, is_active: bool) -> Control:
	var tex: Texture2D = null
	if u.face_sprite != "":
		tex = load(u.face_sprite) as Texture2D
	if tex == null and u.sprite_path != "":
		tex = load(u.sprite_path) as Texture2D
	var psize := 58 if is_active else 46
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if tex == null:
		# Нет ни лица, ни спрайта — запасной вариант: имя.
		var lbl := Label.new()
		lbl.text = _scene._short_unit_name(u.unit_name)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		lbl.tooltip_text = u.unit_name
		lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2) if is_active else Color.WHITE)
		lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		lbl.add_theme_constant_override("outline_size", 6)
		lbl.theme_type_variation = &"Label18"
		lbl.mouse_entered.connect(_on_turn_portrait_hovered.bind(u))
		lbl.mouse_exited.connect(_on_turn_portrait_unhovered.bind(u))
		col.add_child(lbl)
	else:
		# Портрет в рамке общего стиля: у ходящего — подсвеченная рамка.
		var frame := PanelContainer.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_theme_stylebox_override("panel", UiStyle.button("hover" if is_active else "normal", 2.0))
		var portrait := TextureRect.new()
		portrait.texture = tex
		portrait.custom_minimum_size = Vector2(psize, psize)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait.mouse_filter = Control.MOUSE_FILTER_STOP
		portrait.tooltip_text = u.unit_name
		# Активный — в полный цвет; остальные слегка затемнены (чётче видно, чей ход).
		portrait.modulate = Color.WHITE if is_active else Color(0.8, 0.8, 0.8, 1.0)
		portrait.mouse_entered.connect(_on_turn_portrait_hovered.bind(u))
		portrait.mouse_exited.connect(_on_turn_portrait_unhovered.bind(u))
		frame.add_child(portrait)
		col.add_child(frame)
	# Здоровье — сразу под портретом: у своих зелёное, у врагов красное.
	var hp := UiStyle.make_bar(UiStyle.HP_ENEMY if u.is_enemy else UiStyle.HP_ALLY, Vector2(psize, 5))
	hp.value = float(u.current_hp) / float(maxi(1, u.max_hp))
	col.add_child(hp)
	if is_active:
		var turn := Label.new()
		turn.text = Tr.t("ход")
		turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		turn.theme_type_variation = &"Label16"
		turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		turn.add_theme_color_override("font_color", UiStyle.GOLD_HI)
		turn.add_theme_color_override("font_outline_color", Color.BLACK)
		turn.add_theme_constant_override("outline_size", 4)
		col.add_child(turn)
	return col
## Наведение на портрет в полосе очереди — подсветить юнита на поле боя.
func _on_turn_portrait_hovered(u: Combatant) -> void:
	var vis = _field.find_visual_for_unit(u, _scene.hero_visuals)
	if vis == null:
		vis = _field.find_visual_for_unit(u, _scene.enemy_visuals)
	if vis:
		vis.set_hover(true)

## Уход курсора с портрета — снять подсветку с юнита на поле боя.
func _on_turn_portrait_unhovered(u: Combatant) -> void:
	var vis = _field.find_visual_for_unit(u, _scene.hero_visuals)
	if vis == null:
		vis = _field.find_visual_for_unit(u, _scene.enemy_visuals)
	if vis:
		vis.set_hover(false)

## Создаёт иконку двери текущей локации (верхний правый угол) с подсказкой её правил при наведении.
func setup_location_door_icon():
	var loc_id: String = CombatManager.selected_location_id
	var icon_path: String = str(BattleScene.LOCATION_DOOR_ICON_OPEN.get(loc_id, ""))
	if icon_path == "" or not ResourceLoader.exists(icon_path):
		return
	var rule_text: String = str(BattleScene.LOCATION_RULE_TEXT.get(loc_id, ""))
	var btn := Button.new()
	btn.name = "LocationDoorIcon"
	btn.set_script(load("res://location_rule_tooltip_button.gd"))
	btn.flat = true
	btn.icon = load(icon_path) as Texture2D
	btn.expand_icon = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	var icon_size := Vector2(76, 76)
	btn.custom_minimum_size = icon_size
	btn.size = icon_size
	btn.position = Vector2(1280 - icon_size.x - 8, 4)
	btn.z_index = 200
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_HELP
	_scene.get_node("BattleUI").add_child(btn)
	if rule_text != "":
		btn.set("rule_text", rule_text)
