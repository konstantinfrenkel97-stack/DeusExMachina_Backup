extends Control

@onready var title_label: Label = $Panel/Margin/Scroll/VBox/Title
@onready var image_rect: TextureRect = $Panel/Margin/Scroll/VBox/Image
@onready var body_label: RichTextLabel = $Panel/Margin/Scroll/VBox/BodyText
@onready var choices_container: VBoxContainer = $Panel/Margin/Scroll/VBox/Choices
@onready var back_button: Button = $BackButton
@onready var location_background: TextureRect = $LocationBackground

const BATTLE_SETUP_SCRIPT := preload("res://battle_setup.gd")
# location_id (MissionResource.LOCATION_IDS) → полноэкранный растянутый фон сцены,
# те же картинки, что уже использует Doors/mission_choice_screen.gd (LOCATION_BACKGROUNDS,
# только тот словарь ключуется русским названием локации, а не location_id).
const LOCATION_BACKGROUND_PATHS := {
	"helheim": "res://Mission_choice_background/Helheim_mission_choice_background.png",
	"hell": "res://Mission_choice_background/hell_mission_choice_background.png",
	"tunnels": "res://Mission_choice_background/Tunnels_mission_choice_background.png",
	"clouds": "res://Mission_choice_background/clouds_mission_choice_background.png",
	"stars": "res://Mission_choice_background/Stars_mission_choice_background.png",
	"mountains": "res://Mission_choice_background/Peaks_mission_choice_background.png",
	"arena": "res://Mission_choice_background/Arena_mission_choice_background.png",
	"castle": "res://Mission_choice_background/Castle_mission_choice_background.png",
	"desert": "res://Mission_choice_background/Desert_mission_choice_background.png",
	"depths": "res://Mission_choice_background/Deep_mission_choice_background.png",
	"island": "res://Mission_choice_background/islands_mission_choice_background.png",
	"ships": "res://Mission_choice_background/Ships_mission_choice_background.png",
	"jungle": "res://Mission_choice_background/Jungle_mission_choice_background.png",
	"garden": "res://Mission_choice_background/Garden_mission_choice_background.png",
	"swamp": "res://Mission_choice_background/Marsh_mission_choice_background.png",
}
const MISSION_HERO_PORTRAIT_SIZE := Vector2(84, 84)
const MISSION_HERO_HP_BAR_HEIGHT := 6.0
const MISSION_HERO_MAJESTY_BAR_HEIGHT := 5.0
const MISSION_HERO_BAR_GAP := 2.0

var _heroes_row: HBoxContainer = null
var _heroes_row_parent: Control = null
var _mission_hp_bars: Dictionary = {}
var _mission_majesty_bars: Dictionary = {}
var _mission_reward_overlay: Control = null
var _mission_stats_overlay: Control = null
var _mission_banner_overlay: Control = null
var _pending_finish_return_path: String = ""
## Взводится в _apply_outcome_mission_effects(), если счётчик отдыха только что
## пересёк свой порог провала — читается сразу после в _apply_outcome_effects().
var _rest_counter_forced_failure: bool = false
var help: CampaignHelp = null
var _heroes_row_wrapper: HBoxContainer = null

func _ready() -> void:
	help = CampaignHelp.new(self)
	back_button.pressed.connect(_on_back_pressed)
	body_label.bbcode_enabled = true
	_update_location_background()
	_prepare_layout()
	CampaignState.god_state_changed.connect(_queue_hero_bars_refresh)
	CampaignState.roster_changed.connect(_queue_hero_bars_refresh)
	MissionState.hero_majesty_changed.connect(_queue_hero_bars_refresh)
	Localization.language_changed.connect(_on_language_changed)
	_build_mission_heroes_row()
	# Бой (последний в миссии) только что решил её исход — сразу показываем экран
	# победы/поражения вместо обычной сцены (см. battle_scene.gd::_return_to_mission_
	# after_battle/_return_to_mission_after_defeat).
	if MissionState.pending_mission_end_kind != MissionState.MissionEndKind.NONE:
		var was_victory: bool = MissionState.pending_mission_end_kind == MissionState.MissionEndKind.VICTORY
		MissionState.pending_mission_end_kind = MissionState.MissionEndKind.NONE
		_finish_mission(was_victory, true)
		return
	if MissionState.current_scene == null and MissionState.current_mission != null and not MissionState.current_mission.scenes.is_empty():
		MissionState.set_current_scene(MissionState.current_mission.scenes[0] as MissionSceneResource)
	_load_scene(MissionState.current_scene)

func _prepare_layout() -> void:
	image_rect.custom_minimum_size = Vector2(0, 120)
	image_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# fit_content=true + scroll_active=false: раньше у BodyText было СВОЁ внутреннее
	# скроллирование (независимое от внешнего Scroll), плюс фиксированный пол высоты
	# 360px — из-за этого общее содержимое почти всегда "не помещалось" и внешний
	# скролл включался, даже когда сам текст сцены был короткий. Теперь высота
	# BodyText считается по фактическому тексту, а решение "скроллить или нет"
	# принимает только один, внешний ScrollContainer (см. SCROLL_MODE_AUTO ниже).
	body_label.custom_minimum_size = Vector2(0, 0)
	body_label.fit_content = true
	body_label.scroll_active = false
	body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	choices_container.size_flags_vertical = Control.SIZE_SHRINK_END
	# Портреты отряда раньше добавлялись последним элементом ВНУТРИ прокручиваемого
	# текста сцены — при сколько-нибудь длинном тексте/выборах их обрезало снизу
	# видимой области, пока не проскроллишь. Выносим прокрутку в обёртку и держим
	# портреты отдельным, всегда видимым элементом над ней (фиксированная «шапка»).
	var scroll: Control = $Panel/Margin/Scroll
	var margin: Control = $Panel/Margin
	margin.remove_child(scroll)
	var wrapper := VBoxContainer.new()
	wrapper.name = "MarginVBox"
	wrapper.theme_type_variation = &"VBox10"
	margin.add_child(wrapper)
	wrapper.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# AUTO — полоса прокрутки скрыта, если весь текст помещается без прокрутки,
	# и появляется сама, если текста больше, чем видно (иначе игрок не всегда
	# замечает, что текст обрезан и его нужно докрутить).
	var scroll_container := scroll as ScrollContainer
	if scroll_container != null:
		scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_heroes_row_parent = wrapper
	# Кнопки выбора точно так же обрезало прокруткой снизу при длинном тексте
	# сцены — выносим их из прокручиваемого VBox в обёртку отдельным, всегда
	# видимым нижним блоком; внутри скролла остаётся только текст сцены.
	choices_container.get_parent().remove_child(choices_container)
	wrapper.add_child(choices_container)

func _build_mission_heroes_row() -> void:
	if _heroes_row == null:
		_heroes_row_wrapper = HBoxContainer.new()
		_heroes_row_wrapper.name = "MissionHeroesWrapper"
		_heroes_row_wrapper.theme_type_variation = &"HBox12"
		_heroes_row_parent.add_child(_heroes_row_wrapper)
		_heroes_row_parent.move_child(_heroes_row_wrapper, 0)

		# Круглая золотая кнопка "?" слева от портретов богов — та же подсказка,
		# что и на других экранах (см. Campaign/campaign_help.gd).
		var help_btn := HelpButtonFactory.create()
		help_btn.pressed.connect(func(): help.show_topics())
		_heroes_row_wrapper.add_child(help_btn)

		_heroes_row = HBoxContainer.new()
		_heroes_row.name = "MissionHeroes"
		_heroes_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_heroes_row.theme_type_variation = &"HBox10"
		_heroes_row.custom_minimum_size = Vector2(0, MISSION_HERO_PORTRAIT_SIZE.y + MISSION_HERO_HP_BAR_HEIGHT + MISSION_HERO_BAR_GAP + MISSION_HERO_MAJESTY_BAR_HEIGHT + 4.0)
		_heroes_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_heroes_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_heroes_row_wrapper.add_child(_heroes_row)
	for child in _heroes_row.get_children():
		child.queue_free()
	_mission_hp_bars.clear()
	_mission_majesty_bars.clear()
	# Pos1 (индекс 0) — ближайшая к врагам позиция на поле боя, т.е. самая ПРАВАЯ.
	# Отображаем в том же порядке, что и на экране выбора отряда (mission_select.gd/
	# battle_setup.gd), иначе портреты здесь оказываются зеркально перевёрнуты.
	var selected_heroes: Array = MissionState.selected_heroes
	for visual_index in range(selected_heroes.size()):
		var hero_index: int = selected_heroes.size() - 1 - visual_index
		var hero_path = selected_heroes[hero_index]
		var clean_path: String = str(hero_path).strip_edges()
		if clean_path == "":
			continue
		var res := CampaignState.gods.load_character_resource(clean_path)
		if res == null:
			continue
		var hero_box := VBoxContainer.new()
		hero_box.custom_minimum_size = Vector2(MISSION_HERO_PORTRAIT_SIZE.x, MISSION_HERO_PORTRAIT_SIZE.y + MISSION_HERO_HP_BAR_HEIGHT + MISSION_HERO_BAR_GAP + MISSION_HERO_MAJESTY_BAR_HEIGHT + 4.0)
		hero_box.theme_type_variation = &"VBox2"
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = MISSION_HERO_PORTRAIT_SIZE
		portrait.size = MISSION_HERO_PORTRAIT_SIZE
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.tooltip_text = Localization.text_from(res, "unit_name", res.unit_name)
		portrait.mouse_filter = Control.MOUSE_FILTER_STOP
		portrait.texture = _load_face_texture(clean_path)
		hero_box.add_child(portrait)
		var hp_bar := _make_mission_hp_bar()
		hp_bar.custom_minimum_size = Vector2(MISSION_HERO_PORTRAIT_SIZE.x, MISSION_HERO_HP_BAR_HEIGHT)
		hero_box.add_child(hp_bar)
		_mission_hp_bars[clean_path] = hp_bar
		var majesty_bar := _make_mission_majesty_bar()
		majesty_bar.custom_minimum_size = Vector2(MISSION_HERO_PORTRAIT_SIZE.x, MISSION_HERO_MAJESTY_BAR_HEIGHT)
		hero_box.add_child(majesty_bar)
		_mission_majesty_bars[clean_path] = majesty_bar
		_heroes_row.add_child(hero_box)
	_refresh_mission_hero_bars()

## Полоски HP/величия отряда обновляются по сигналам, а не каждый кадр: каждое чтение
## максимума HP грузит CharacterResource с duplicate(true). Несколько сигналов подряд
## (например, урон всему отряду) сливаются в одно обновление в конце кадра.
var _hero_bars_refresh_queued := false

func _queue_hero_bars_refresh(_path: String = "") -> void:
	if _hero_bars_refresh_queued:
		return
	_hero_bars_refresh_queued = true
	_flush_hero_bars_refresh.call_deferred()

func _flush_hero_bars_refresh() -> void:
	_hero_bars_refresh_queued = false
	_refresh_mission_hero_bars()

func _make_mission_hp_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.tooltip_text = Tr.t("Здоровье")
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.08, 0.95)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.75, 0.02, 0.02, 1.0)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

func _make_mission_majesty_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.tooltip_text = Tr.t("Величие")
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.2, 0.2, 0.15, 0.6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 1.0, 0.6, 1.0)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

func _refresh_mission_hero_bars() -> void:
	_refresh_mission_hero_hp_bars()
	_refresh_mission_hero_majesty_bars()

func _refresh_mission_hero_hp_bars() -> void:
	for hero_path_variant in _mission_hp_bars.keys():
		var hero_path := str(hero_path_variant)
		var bar := _mission_hp_bars[hero_path_variant] as ProgressBar
		if bar == null:
			continue
		var max_hp := CampaignState.gods.get_god_max_hp(hero_path)
		bar.max_value = maxi(1, max_hp)
		bar.value = CampaignState.gods.get_god_current_hp(hero_path)

func _refresh_mission_hero_majesty_bars() -> void:
	for hero_path_variant in _mission_majesty_bars.keys():
		var hero_path := str(hero_path_variant)
		var bar := _mission_majesty_bars[hero_path_variant] as ProgressBar
		if bar == null:
			continue
		bar.max_value = 100.0
		bar.value = MissionState.get_hero_majesty(hero_path)

func _load_face_texture(path: String) -> Texture2D:
	var res := CampaignState.gods.load_character_resource(path)
	if res != null and res.face_sprite.strip_edges() != "" and ResourceLoader.exists(res.face_sprite):
		return load(res.face_sprite) as Texture2D
	if res != null and res.sprite_path.strip_edges() != "" and ResourceLoader.exists(res.sprite_path):
		return load(res.sprite_path) as Texture2D
	return null
## Что сейчас показано: исход выбора (для перерисовки при смене языка) или сама сцена.
var _shown_outcome = null
var _shown_outcome_choice = null
var _mission_end_shown := false

## Смена языка: текущая сцена или исход показываются заново на новом языке. Ничего не
## применяется повторно — награды и эффекты исхода применяет только «Продолжить».
func _on_language_changed(_locale: String) -> void:
	if _mission_end_shown:
		return  # экран итогов миссии строится один раз вместе с наградами — не перестраиваем
	if _shown_outcome != null:
		_present_outcome(_shown_outcome, _shown_outcome_choice)
	else:
		_load_scene(MissionState.current_scene)

func _load_scene(scene) -> void:
	_shown_outcome = null
	_shown_outcome_choice = null
	_build_mission_heroes_row()
	for child in choices_container.get_children():
		child.queue_free()
	if scene == null:
		title_label.text = Tr.t("Сцена не задана")
		body_label.text = ""
		image_rect.visible = false
		return
	title_label.text = Localization.text_from(scene, "scene_title", str(_res_prop(scene, "scene_title", "")))
	var scene_image = _res_prop(scene, "image", null)
	if scene_image != null:
		image_rect.texture = scene_image
		image_rect.visible = true
	else:
		image_rect.texture = null
		image_rect.visible = false
	body_label.text = Localization.text_from(scene, "body_text", str(_res_prop(scene, "body_text", "")))
	for choice in _array_prop(scene, "choices"):
		if choice == null:
			continue
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 54)
		btn.theme_type_variation = &"Button20"
		btn.text = _choice_display_text(choice)
		if not _is_choice_available(choice):
			btn.disabled = true
		btn.pressed.connect(_on_choice_pressed.bind(choice))
		choices_container.add_child(btn)
		_apply_stat_check_icon_label(btn, choice)

func _choice_display_text(choice) -> String:
	var base_text: String = Localization.text_from(choice, "choice_text", str(_res_prop(choice, "choice_text", "")))
	var notes: Array[String] = []
	var required_god = _res_prop(choice, "required_god", null)
	if required_god != null:
		var god_name: String = Localization.text_from(required_god, "unit_name", str(_res_prop(required_god, "unit_name", "")))
		if god_name.strip_edges() != "":
			notes.append(Tr.t("нужен %s") % god_name)
	var stat_check: StatCheck = _res_prop(choice, "stat_check", null) as StatCheck
	if stat_check != null:
		notes.append(Tr.t("проверка: %s %d%%") % [stat_check.display_stat(), _stat_check_success_percent(stat_check)])
	if notes.is_empty():
		return base_text
	return "%s (%s)" % [base_text, "; ".join(notes)]


## Характеристика проверки → значок из Icons/Stats (тот же набор, что в бою и тултипах).
const STAT_CHECK_ICON_KEYS := {
	StatCheck.Stat.ATTACK: "attack",
	StatCheck.Stat.INITIATIVE: "initiative",
	StatCheck.Stat.ARMOR: "armor",
	StatCheck.Stat.EVASION: "evasion",
	StatCheck.Stat.ACCURACY: "accuracy",
	StatCheck.Stat.CRIT: "luck",
	StatCheck.Stat.MAX_HP: "health",
}
const STAT_CHECK_LABEL_ICON_KEYS := {
	"Атака": "attack", "Инициатива": "initiative", "Броня": "armor", "Уклонение": "evasion",
	"Точность": "accuracy", "Удача": "luck", "Здоровье": "health", "Макс. HP": "health",
	"Величие": "glory",
}
const STAT_CHECK_ICON_SIZE := 26

func _stat_check_icon_bbcode(stat_check: StatCheck) -> String:
	var key := str(STAT_CHECK_ICON_KEYS.get(stat_check.stat, ""))
	# Подпись, заданная в сцене, важнее типа проверки: «Величие» рисуется значком величия.
	var label_key := str(STAT_CHECK_LABEL_ICON_KEYS.get(stat_check.stat_label.strip_edges(), ""))
	if label_key != "":
		key = label_key
	var path := str(StatIconFormatter.STAT_ICON_PATHS.get(key, ""))
	if path == "" or not ResourceLoader.exists(path):
		return ""
	return "[img width=%d height=%d]%s[/img]" % [STAT_CHECK_ICON_SIZE, STAT_CHECK_ICON_SIZE, path]

## В кнопке выбора с проверкой вместо названия характеристики рисуется её значок:
## «Текст (проверка: [значок] 63%)». Сам Button не умеет картинки посреди текста,
## поэтому поверх него кладётся RichTextLabel, а собственный текст кнопки (полный,
## со словом — по нему кнопка считает размер, его же читают тесты) делается прозрачным.
## Название характеристики остаётся во всплывающей подсказке кнопки.
func _apply_stat_check_icon_label(btn: Button, choice) -> void:
	var stat_check: StatCheck = _res_prop(choice, "stat_check", null) as StatCheck
	if stat_check == null:
		return
	var icon := _stat_check_icon_bbcode(stat_check)
	if icon == "":
		return
	var plain := btn.text
	var word := Tr.t("проверка: %s ") % stat_check.display_stat()
	var at := plain.rfind(word)
	if at < 0:
		return
	var esc := func(t: String) -> String: return t.replace("[", "[lb]")
	var rich: String = esc.call(plain.substr(0, at)) + Tr.t("проверка: ") + icon + " " + esc.call(plain.substr(at + word.length()))
	var text_color: Color = btn.get_theme_color("font_disabled_color" if btn.disabled else "font_color")
	var hover_color: Color = btn.get_theme_color("font_hover_color")
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color", "font_outline_color"]:
		btn.add_theme_color_override(color_name, Color(0, 0, 0, 0))
	var label := RichTextLabel.new()
	label.name = "ChoiceRichText"
	label.bbcode_enabled = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("normal_font_size", btn.get_theme_font_size("font_size"))
	label.add_theme_font_override("normal_font", btn.get_theme_font("font"))
	label.add_theme_color_override("default_color", text_color)
	label.text = "[center]%s[/center]" % rich
	btn.add_child(label)
	btn.tooltip_text = Tr.t("Проверка: %s") % stat_check.display_stat()
	# Цвет текста при наведении — как у обычных кнопок выбора.
	if not btn.disabled:
		btn.mouse_entered.connect(func(): label.add_theme_color_override("default_color", hover_color))
		btn.mouse_exited.connect(func(): label.add_theme_color_override("default_color", text_color))


func _stat_check_success_percent(stat_check: StatCheck) -> int:
	var chance: float = stat_check.success_chance_percent(MissionState.selected_heroes, MissionState.pending_check_difficulty_delta)
	return int(round(chance))


## Бог, нужный для этого выбора, должен быть В ОТРЯДЕ ЭТОЙ МИССИИ (MissionState.selected_heroes),
## а не просто где-то открыт в общем ростере игрока — иначе "уникальные" варианты оставались бы
## доступны, даже если игрок не взял нужного бога на задание.
func _is_choice_available(choice) -> bool:
	var required_god = _res_prop(choice, "required_god", null)
	if required_god == null:
		return true
	var god_path := str(_res_prop(required_god, "resource_path", ""))
	if god_path == "":
		return true
	for hero_path in MissionState.selected_heroes:
		if str(hero_path).strip_edges() == god_path:
			return true
	return false

func _on_choice_pressed(choice) -> void:
	if _res_prop(choice, "stat_check", null) != null or _res_prop(choice, "outcome", null) != null or _res_prop(choice, "success_outcome", null) != null or _res_prop(choice, "failure_outcome", null) != null:
		var outcome = _pick_outcome(choice)
		_present_outcome(outcome, choice)
		return
	_handle_legacy(choice)

func _pick_outcome(choice):
	var stat_check = _res_prop(choice, "stat_check", null)
	if stat_check != null:
		var difficulty_delta: int = MissionState.pending_check_difficulty_delta
		MissionState.pending_check_difficulty_delta = 0
		# Именно отряд ЭТОЙ миссии (MissionState.selected_heroes), а не весь открытый ростер —
		# иначе шанс считался бы по богам, которых игрок с собой даже не взял.
		var chance: float = stat_check.success_chance_percent(MissionState.selected_heroes, difficulty_delta)
		var success: bool = randf() * 100.0 < chance
		print("[Миссия] Проверка %s: шанс %.0f%% -> %s" % [stat_check.display_stat(), chance, "УСПЕХ" if success else "ПРОВАЛ"])
		return _res_prop(choice, "success_outcome", null) if success else _res_prop(choice, "failure_outcome", null)
	var flag_outcomes = _res_prop(choice, "flag_outcomes", null)
	if flag_outcomes is Dictionary and not flag_outcomes.is_empty():
		for flag_name in flag_outcomes.keys():
			if MissionState.mission_flags.get(str(flag_name), false):
				return flag_outcomes[flag_name]
	return _res_prop(choice, "outcome", null)

func _present_outcome(outcome, choice) -> void:
	var lines: Array[String] = []
	var stat_check = _res_prop(choice, "stat_check", null)
	if stat_check != null:
		lines.append(Tr.t("[b]Проверка: %s[/b]") % stat_check.display_stat())
	var result_text: String = Localization.text_from(outcome, "result_text", str(_res_prop(outcome, "result_text", "")))
	if result_text != "":
		lines.append(result_text)
	# Награды и прочие не художественные последствия — не в тексте исхода, а отдельной
	# строкой внизу, с иконками (правка владельца 8 декабря, М2).
	var summary := _outcome_summary_entries(outcome)
	if lines.is_empty() and summary.is_empty():
		_apply_outcome_effects(outcome)
		return
	_shown_outcome = outcome
	_shown_outcome_choice = choice
	for child in choices_container.get_children():
		child.queue_free()
	body_label.text = "\n".join(lines)
	if not summary.is_empty():
		choices_container.add_child(_build_outcome_summary_row(summary))
	var cont := Button.new()
	cont.text = Tr.t("Продолжить")
	cont.custom_minimum_size = Vector2(0, 54)
	cont.theme_type_variation = &"Button20"
	cont.pressed.connect(_apply_outcome_effects.bind(outcome))
	choices_container.add_child(cont)

const OUTCOME_SUMMARY_ICON := 34

## Строки итога исхода: сначала награды (иконка самого ресурса, название, подсказка
## с эффектами артефакта), затем механические последствия (здоровье, величие, баффы,
## фантазия, забвение…) — каждая {icon: Texture2D|путь|null, text, tooltip}.
func _outcome_summary_entries(outcome) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if outcome == null:
		return out
	for reward_value in _array_prop(outcome, "rewards"):
		var reward := reward_value as Reward
		if reward == null:
			continue
		var res: Resource = reward.resource
		var name := reward.display_name() if res == null else _reward_display_name(res)
		var amount := int(reward.amount)
		var text := name
		if reward.kind == Reward.Kind.ESSENCE or reward.kind == Reward.Kind.CURRENCY or amount > 1:
			text = ("%s ×%d" % [name, amount]) if amount > 0 else ("%s −%d" % [name, -amount])
		if reward.title != "":
			text = "%s (%s)" % [reward.title, _amount_with_unit(res, amount)]
		out.append({"icon": _reward_icon_from_resource(res), "text": text, "tooltip": _reward_tooltip(res)})
	var S := MissionEffect.STAT_ICONS
	var fantasy_delta: int = int(_res_prop(outcome, "fantasy_delta", 0))
	if fantasy_delta != 0:
		out.append({"icon": S.fantasy, "text": Tr.t("%s фантазии в следующем бою") % MissionEffect.signed(fantasy_delta)})
	var thoughts_delta: int = int(_res_prop(outcome, "thoughts_delta", 0))
	if thoughts_delta != 0:
		var thoughts := load(CampaignState.THOUGHTS_PATH) as Resource
		out.append({"icon": _reward_icon_from_resource(thoughts), "text": Tr.t("%s мыслей") % MissionEffect.signed(thoughts_delta)})
	var forgetting: float = float(_res_prop(outcome, "hero_forgetting_delta", 0.0))
	if forgetting != 0.0:
		out.append({"icon": null, "text": Tr.t("Забвение отряда %s%s") % ["+" if forgetting > 0 else "", str(snappedf(forgetting, 0.01))]})
	if bool(_res_prop(outcome, "rum_spell_whole_team_next_battle", false)):
		out.append({"icon": null, "text": Tr.t("«Ром» действует на весь отряд в следующем бою")})
	var max_fantasy: int = int(_res_prop(outcome, "max_fantasy_bonus_delta", 0))
	if max_fantasy != 0:
		out.append({"icon": S.fantasy, "text": Tr.t("%s к максимуму фантазии") % MissionEffect.signed(max_fantasy)})
	var perm_debuff_unit := _res_prop(outcome, "permanent_enemy_debuff_unit", null) as CharacterResource
	var perm_debuff_accuracy: int = int(_res_prop(outcome, "permanent_enemy_debuff_accuracy", 0))
	if perm_debuff_unit != null and perm_debuff_accuracy != 0:
		out.append({"icon": S.accuracy, "text": Tr.t("%s — %s навсегда") % [MissionEffect.signed(perm_debuff_accuracy), perm_debuff_unit.get_display_name()]})
	var perm_crit_target = _res_prop(outcome, "permanent_god_crit_bonus_target", null)
	var perm_crit_amount: float = float(_res_prop(outcome, "permanent_god_crit_bonus_amount", 0.0))
	if perm_crit_target != null and perm_crit_amount != 0.0:
		out.append({"icon": S.luck, "text": Tr.t("%s крит. — %s навсегда") % [_signed_number(perm_crit_amount), _god_name_of(perm_crit_target)]})
	var perm_hp_target = _res_prop(outcome, "permanent_god_max_hp_bonus_target", null)
	var perm_hp_amount: int = int(_res_prop(outcome, "permanent_god_max_hp_bonus_amount", 0))
	if perm_hp_target != null and perm_hp_amount != 0:
		out.append({"icon": S.health, "text": Tr.t("%s к макс. здоровью — %s навсегда") % [MissionEffect.signed(perm_hp_amount), _god_name_of(perm_hp_target)]})
	var ha_crit: float = float(_res_prop(outcome, "highest_armor_hero_permanent_crit_bonus", 0.0))
	if ha_crit != 0.0:
		out.append({"icon": S.luck, "text": Tr.t("%s крит. — бог с наибольшей бронёй, навсегда") % _signed_number(ha_crit)})
	var ha_hp: int = int(_res_prop(outcome, "highest_armor_hero_hp_percent_delta", 0))
	if ha_hp != 0:
		out.append({"icon": S.health, "text": Tr.t("%s%% здоровья — бог с наибольшей бронёй") % MissionEffect.signed(ha_hp)})
	var regen: int = int(_res_prop(outcome, "mission_fantasy_regen_per_turn_bonus", 0))
	if regen != 0:
		out.append({"icon": S.fantasy, "text": Tr.t("%s фантазии за ход до конца миссии") % MissionEffect.signed(regen)})
	var check_delta: int = int(_res_prop(outcome, "next_check_difficulty_delta", 0))
	if check_delta != 0:
		out.append({"icon": null, "text": Tr.t("Следующая проверка %s на %d%%") % [Tr.t("сложнее") if check_delta > 0 else Tr.t("легче"), absi(check_delta)]})
	var nemesis_location: String = str(_res_prop(outcome, "nemesis_buff_location_id", "")).strip_edges()
	if nemesis_location != "":
		var who := Tr.t("весь отряд") if bool(_res_prop(outcome, "nemesis_buff_all_heroes", false)) else _god_name_of(_res_prop(outcome, "nemesis_buff_god", null))
		var nm: int = int(_res_prop(outcome, "nemesis_buff_majesty", 0))
		if nm != 0:
			out.append({"icon": S.glory, "text": Tr.t("%s величия — %s в бою с Немезисом") % [MissionEffect.signed(nm), who]})
		var stats: Array = []
		var main_stat = _res_prop(outcome, "nemesis_buff_stat", null)
		if main_stat != null: stats.append(main_stat)
		stats.append_array(_array_prop(outcome, "nemesis_buff_extra_stats"))
		for st in stats:
			if st is BuffEntry:
				var d := MissionEffect.describe_buff(st)
				out.append({"icon": d.icon, "text": Tr.t("%s — %s в бою с Немезисом") % [d.text, who]})
		for eb in _array_prop(outcome, "nemesis_enemy_buffs"):
			if eb is BuffEntry and eb.value != 0:
				var d2 := MissionEffect.describe_buff(eb)
				out.append({"icon": d2.icon, "text": Tr.t("%s — Немезис") % d2.text})
		var nhp: int = int(_res_prop(outcome, "nemesis_enemy_hp_percent", 0))
		if nhp != 0:
			out.append({"icon": S.health, "text": Tr.t("%s%% здоровья Немезиса") % MissionEffect.signed(nhp)})
		var ohp: int = int(_res_prop(outcome, "nemesis_others_hp_percent", 0))
		if ohp != 0:
			out.append({"icon": S.health, "text": Tr.t("%s%% здоровья его свиты") % MissionEffect.signed(ohp)})
	for effect in _array_prop(outcome, "effects"):
		if effect is MissionEffect:
			for d in effect.describe():
				out.append({"icon": d.get("icon", ""), "text": d.get("text", "")})
	return out

## «250 мыслей», «1 мысль», «3 мысли»; для прочих ресурсов — «Название ×N».
func _amount_with_unit(res: Resource, amount: int) -> String:
	if res != null and res.resource_path == CampaignState.THOUGHTS_PATH:
		var n := absi(amount) % 100
		var word := Tr.t("мыслей")
		if n < 11 or n > 14:
			match n % 10:
				1: word = Tr.t("мысль")
				2, 3, 4: word = Tr.t("мысли")
		return "%d %s" % [amount, word]
	return "%s ×%d" % [_reward_display_name(res), amount]

func _signed_number(v: float) -> String:
	var t := str(snappedf(v, 0.01)) if absf(v) < 1.0 else str(int(round(v)))
	return ("+" + t) if v > 0 else t

func _god_name_of(god) -> String:
	if god is CharacterResource:
		return (god as CharacterResource).get_display_name()
	return Tr.t("бог")

## Нижняя строка исхода: «Получено / Последствия» — плашки «иконка + текст», при
## наведении на награду (иконку или название) — подсказка с её эффектами и бонусами.
func _build_outcome_summary_row(entries: Array[Dictionary]) -> Control:
	var flow := HFlowContainer.new()
	flow.name = "OutcomeSummary"
	flow.add_theme_constant_override("h_separation", 22)
	flow.add_theme_constant_override("v_separation", 6)
	for e in entries:
		var chip := HBoxContainer.new()
		chip.theme_type_variation = &"HBox6"
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		var tip: String = str(e.get("tooltip", ""))
		var icon_value = e.get("icon", null)
		var tex: Texture2D = null
		if icon_value is Texture2D:
			tex = icon_value
		elif icon_value is String and icon_value != "" and ResourceLoader.exists(icon_value):
			tex = load(icon_value) as Texture2D
		if tex != null:
			var ir := TextureRect.new()
			ir.texture = tex
			ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ir.custom_minimum_size = Vector2(OUTCOME_SUMMARY_ICON, OUTCOME_SUMMARY_ICON)
			ir.tooltip_text = tip
			ir.mouse_filter = Control.MOUSE_FILTER_STOP if tip != "" else Control.MOUSE_FILTER_IGNORE
			chip.add_child(ir)
		var lbl := Label.new()
		lbl.text = str(e.get("text", ""))
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.theme_type_variation = &"Label19"
		lbl.add_theme_color_override("font_color", CampaignTheme.ACCENT)
		lbl.tooltip_text = tip
		lbl.mouse_filter = Control.MOUSE_FILTER_STOP if tip != "" else Control.MOUSE_FILTER_IGNORE
		chip.add_child(lbl)
		flow.add_child(chip)
	return flow


func _apply_outcome_effects(outcome) -> void:
	if outcome == null:
		_advance_or_finish_mission()
		return
	for reward in _array_prop(outcome, "rewards"):
		_grant_and_record_reward(reward)
	_rest_counter_forced_failure = false
	_apply_outcome_mission_effects(outcome)
	_apply_effects(outcome)
	if bool(_res_prop(outcome, "end_mission_as_failure", false)) or _rest_counter_forced_failure:
		_finish_mission(false, true)
		return
	# Перезапустить текущую сцену (циклы вроде "Отдохнуть ещё немного" → та же сцена
	# заново). MissionState.current_scene уже указывает на эту сцену — Godot не
	# позволяет .tres ссылаться на самого себя через ext_resource (next_scene), поэтому
	# цикл реализован кодом, а не данными: просто не меняем current_scene и перезагружаем.
	if bool(_res_prop(outcome, "restart_current_scene", false)):
		get_tree().reload_current_scene()
		return
	var next_scene = _res_prop(outcome, "next_scene", null) as MissionSceneResource
	var battle = _res_prop(outcome, "battle", null)
	if battle != null:
		MissionState.next_scene_after_battle = next_scene
		_launch_battle(battle, outcome)
		return
	if next_scene != null:
		MissionState.set_current_scene(next_scene)
		get_tree().reload_current_scene()
		return
	_advance_or_finish_mission()
## Новая структурированная система эффектов (см. Missions/Effects/mission_effect.gd).
## Применяется ПОСЛЕ всех legacy-полей (_apply_outcome_mission_effects выше) — порядок не
## важен на практике (эффекты не читают состояние друг друга), но так новые эффекты видно
## последними в редакторе/логах при отладке. Сам диспетчер не знает НИЧЕГО о конкретных видах
## эффектов — каждый сам решает, что ему делать, в своём apply(). Добавление нового вида
## эффекта НЕ требует правки этой функции.
func _apply_effects(outcome) -> void:
	var effect_list: Array = _array_prop(outcome, "effects")
	for effect in effect_list:
		if effect is MissionEffect:
			effect.apply()

func _apply_outcome_mission_effects(outcome) -> void:
	var set_flag: String = str(_res_prop(outcome, "set_mission_flag", ""))
	if set_flag != "":
		MissionState.mission_flags[set_flag] = true
	var forgetting_delta: float = float(_res_prop(outcome, "hero_forgetting_delta", 0.0))
	if forgetting_delta != 0.0:
		_apply_forgetting_to_mission_heroes(forgetting_delta)
	if bool(_res_prop(outcome, "rum_spell_whole_team_next_battle", false)):
		CombatManager.battle.rum_spell_whole_team = true
	var fantasy_delta: int = int(_res_prop(outcome, "fantasy_delta", 0))
	if fantasy_delta != 0:
		CombatManager.battle.fantasy_delta += fantasy_delta
	var thoughts_delta: int = int(_res_prop(outcome, "thoughts_delta", 0))
	if thoughts_delta != 0:
		CampaignState.currencies.add_currency_amount(CampaignState.THOUGHTS_PATH, thoughts_delta)
	var max_fantasy_bonus_delta: int = int(_res_prop(outcome, "max_fantasy_bonus_delta", 0))
	if max_fantasy_bonus_delta != 0:
		CampaignState.library_max_fantasy_bonus = maxi(0, CampaignState.library_max_fantasy_bonus + max_fantasy_bonus_delta)
	var perm_debuff_unit := _res_prop(outcome, "permanent_enemy_debuff_unit", null) as CharacterResource
	var perm_debuff_accuracy: int = int(_res_prop(outcome, "permanent_enemy_debuff_accuracy", 0))
	if perm_debuff_unit != null and perm_debuff_accuracy != 0:
		CampaignState.add_permanent_enemy_accuracy_debuff(perm_debuff_unit.id, perm_debuff_accuracy)
	var perm_crit_target: Resource = _res_prop(outcome, "permanent_god_crit_bonus_target", null) as Resource
	var perm_crit_amount: float = float(_res_prop(outcome, "permanent_god_crit_bonus_amount", 0.0))
	if perm_crit_target != null and perm_crit_amount != 0.0:
		var perm_crit_path: String = str(_res_prop(perm_crit_target, "resource_path", ""))
		if perm_crit_path != "":
			CampaignState.add_permanent_god_crit_bonus(perm_crit_path, perm_crit_amount)
	var perm_hp_target: Resource = _res_prop(outcome, "permanent_god_max_hp_bonus_target", null) as Resource
	var perm_hp_amount: int = int(_res_prop(outcome, "permanent_god_max_hp_bonus_amount", 0))
	if perm_hp_target != null and perm_hp_amount != 0:
		var perm_hp_path: String = str(_res_prop(perm_hp_target, "resource_path", ""))
		if perm_hp_path != "":
			CampaignState.add_permanent_god_max_hp_bonus(perm_hp_path, perm_hp_amount)
	var story_flag_name: String = str(_res_prop(outcome, "set_story_flag", "")).strip_edges()
	if story_flag_name != "":
		CampaignState.set_story_flag(story_flag_name)
	var ha_crit_bonus: float = float(_res_prop(outcome, "highest_armor_hero_permanent_crit_bonus", 0.0))
	if ha_crit_bonus != 0.0:
		var ha_path_1: String = _hero_with_highest_armor()
		if ha_path_1 != "":
			CampaignState.add_permanent_god_crit_bonus(ha_path_1, ha_crit_bonus)
	var ha_hp_delta: int = int(_res_prop(outcome, "highest_armor_hero_hp_percent_delta", 0))
	if ha_hp_delta != 0:
		var ha_path_2: String = _hero_with_highest_armor()
		if ha_path_2 != "":
			var ha_max_hp: int = CampaignState.gods.get_god_max_hp(ha_path_2)
			var ha_hp_amount: int = int(round(float(ha_max_hp) * float(ha_hp_delta) / 100.0))
			if ha_hp_amount == 0:
				ha_hp_amount = 1 if ha_hp_delta > 0 else -1
			CampaignState.gods.set_god_current_hp(ha_path_2, CampaignState.gods.get_god_current_hp(ha_path_2) + ha_hp_amount, ha_max_hp)
	var fantasy_regen_bonus: int = int(_res_prop(outcome, "mission_fantasy_regen_per_turn_bonus", 0))
	if fantasy_regen_bonus != 0:
		CombatManager.mission_fantasy_regen_per_turn += fantasy_regen_bonus
	var check_difficulty_delta: int = int(_res_prop(outcome, "next_check_difficulty_delta", 0))
	if check_difficulty_delta != 0:
		MissionState.pending_check_difficulty_delta += check_difficulty_delta
	var nemesis_god: Resource = _res_prop(outcome, "nemesis_buff_god", null) as Resource
	var nemesis_majesty: int = int(_res_prop(outcome, "nemesis_buff_majesty", 0))
	var nemesis_stat_entry: Resource = _res_prop(outcome, "nemesis_buff_stat", null) as Resource
	var nemesis_location_id: String = str(_res_prop(outcome, "nemesis_buff_location_id", "")).strip_edges()
	var nemesis_all_heroes: bool = bool(_res_prop(outcome, "nemesis_buff_all_heroes", false))
	var nemesis_extra_stats: Array = _array_prop(outcome, "nemesis_buff_extra_stats")
	if nemesis_location_id != "" and (nemesis_majesty != 0 or nemesis_stat_entry != null or not nemesis_extra_stats.is_empty()):
		var nemesis_targets: Array[String] = []
		if nemesis_all_heroes:
			for hero_path_value in MissionState.selected_heroes:
				var hero_path: String = str(hero_path_value).strip_edges()
				if hero_path != "":
					nemesis_targets.append(hero_path)
		elif nemesis_god != null:
			var nemesis_god_path: String = str(_res_prop(nemesis_god, "resource_path", ""))
			if nemesis_god_path != "":
				nemesis_targets.append(nemesis_god_path)
		var nemesis_buff_stat: int = int(nemesis_stat_entry.stat) if nemesis_stat_entry != null else -1
		var nemesis_buff_value: int = int(nemesis_stat_entry.value) if nemesis_stat_entry != null else 0
		var nemesis_buff_duration: int = int(nemesis_stat_entry.duration) if nemesis_stat_entry != null else -1
		for target_path in nemesis_targets:
			CampaignState.nemeses.add_pending_nemesis_buff(nemesis_location_id, target_path, nemesis_majesty, nemesis_buff_stat, nemesis_buff_value, nemesis_buff_duration)
			for extra_value in nemesis_extra_stats:
				var extra := extra_value as BuffEntry
				if extra != null:
					CampaignState.nemeses.add_pending_nemesis_buff(nemesis_location_id, target_path, 0, int(extra.stat), int(extra.value), int(extra.duration))
	var nemesis_enemy_hp_pct: int = int(_res_prop(outcome, "nemesis_enemy_hp_percent", 0))
	var nemesis_others_hp_pct: int = int(_res_prop(outcome, "nemesis_others_hp_percent", 0))
	var nemesis_voodoo_curse: bool = bool(_res_prop(outcome, "nemesis_voodoo_curse_random", false))
	if nemesis_location_id != "":
		if nemesis_enemy_hp_pct != 0:
			CampaignState.nemeses.add_pending_nemesis_enemy_effect(nemesis_location_id, "nemesis_hp_percent", nemesis_enemy_hp_pct)
		if nemesis_others_hp_pct != 0:
			CampaignState.nemeses.add_pending_nemesis_enemy_effect(nemesis_location_id, "others_hp_percent", nemesis_others_hp_pct)
		if nemesis_voodoo_curse:
			CampaignState.nemeses.add_pending_nemesis_enemy_effect(nemesis_location_id, "voodoo_curse_random_except_nemesis")
		for enemy_buff_value in _array_prop(outcome, "nemesis_enemy_buffs"):
			var enemy_buff := enemy_buff_value as BuffEntry
			if enemy_buff != null and enemy_buff.value != 0:
				CampaignState.nemeses.add_pending_nemesis_enemy_effect(nemesis_location_id, "nemesis_stat", enemy_buff.value, {"stat": int(enemy_buff.stat), "duration": int(enemy_buff.duration)})
	_apply_rest_counter_effects(outcome)

## Счётчик отдыха (см. MissionOutcome — поля rest_counter_*). Порядок важен: сперва
## прибавляем delta, потом проверяем порог провала, и только если он НЕ сработал —
## учитываем reset/штраф инициативы (провал сам всё равно "сбрасывает" миссию).
func _apply_rest_counter_effects(outcome) -> void:
	var delta: int = int(_res_prop(outcome, "rest_counter_delta", 0))
	if delta != 0:
		MissionState.rest_counter += delta
	var threshold: int = int(_res_prop(outcome, "rest_counter_fail_threshold", 0))
	if threshold > 0 and MissionState.rest_counter >= threshold:
		var fail_dialogue: String = str(_res_prop(outcome, "rest_counter_fail_dialogue_path", "")).strip_edges()
		if fail_dialogue != "":
			MissionState.pending_campaign_dialogue_path = fail_dialogue
		_rest_counter_forced_failure = true
		return
	if bool(_res_prop(outcome, "apply_rest_counter_initiative_penalty", false)):
		var penalty := MissionState.rest_counter
		if penalty > 0:
			var initiative_debuff := BuffEntry.new()
			initiative_debuff.stat = BuffEntry.Stat.INITIATIVE
			initiative_debuff.value = -penalty
			initiative_debuff.duration = 1
			CombatManager.battle.hero_buffs.append(initiative_debuff)
		MissionState.rest_counter = 0
	elif bool(_res_prop(outcome, "rest_counter_reset", false)):
		MissionState.rest_counter = 0

## Путь бога ТЕКУЩЕГО отряда миссии с наибольшей ТЕКУЩЕЙ бронёй (с учётом уровня,
## экипировки и забвения — как она была бы у него в бою прямо сейчас). При равенстве —
## первый по порядку в MissionState.selected_heroes. "" если в отряде никого живого нет.
## См. MissionOutcome.highest_armor_hero_*.
func _hero_with_highest_armor() -> String:
	var best_path: String = ""
	var best_armor: int = -1
	for hero_path_value in MissionState.selected_heroes:
		var hero_path: String = str(hero_path_value).strip_edges()
		if hero_path == "" or CampaignState.gods.is_god_dead(hero_path):
			continue
		var res: CharacterResource = CampaignState.gods.load_character_resource(hero_path)
		if res == null:
			continue
		if res.armor > best_armor:
			best_armor = res.armor
			best_path = hero_path
	return best_path

## Немедленно меняет уровень забвения у всех живых богов миссии (см.
## MissionOutcome.hero_forgetting_delta). Не привязано к следующему бою —
## применяется сразу, чтобы работать и когда миссия оканчивается поражением.
func _apply_forgetting_to_mission_heroes(amount: float) -> void:
	for hero_path in MissionState.selected_heroes:
		var clean_path: String = str(hero_path).strip_edges()
		if clean_path == "" or CampaignState.gods.is_god_dead(clean_path):
			continue
		CampaignState.gods.add_god_forgetting(clean_path, amount)
		MissionState.add_hero_forgetting_gained(clean_path, amount)

func _launch_battle(battle, outcome = null) -> void:
	_prepare_direct_battle(battle)
	_arm_post_battle_effects(outcome)
	SceneTransition.change_scene_with_fade("res://Battle/battle_scene.tscn")

## Постбоевые эффекты ИМЕННО этого боя (см. MissionOutcome.zero_hero_majesty_after_battle /
## restore_hero_hp_to_pre_battle_after_battle, battle_scene.gd::_return_to_mission_after_battle).
## Снимок HP снимается уже ПОСЛЕ _prepare_direct_battle(), когда CombatManager.battle.heroes
## точно заполнен реальным отрядом этого боя. Отдельная функция (не инлайн в _launch_battle) —
## чтобы её можно было проверить без реального перехода на сцену боя.
func _arm_post_battle_effects(outcome) -> void:
	CombatManager.battle.zero_hero_majesty_after = bool(_res_prop(outcome, "zero_hero_majesty_after_battle", false))
	var restore_hp: bool = bool(_res_prop(outcome, "restore_hero_hp_to_pre_battle_after_battle", false))
	CombatManager.battle.restore_hero_hp_after = restore_hp
	CombatManager.battle.hero_hp_snapshot = {}
	if restore_hp:
		for hero_path_value in CombatManager.battle.heroes:
			var hero_path: String = str(hero_path_value).strip_edges()
			if hero_path != "":
				CombatManager.battle.hero_hp_snapshot[hero_path] = CampaignState.gods.get_god_current_hp(hero_path)

func _prepare_direct_battle(battle) -> void:
	CombatManager.battle.heroes = ["", "", "", ""]
	for i in range(min(4, CombatManager.mission_heroes.size())):
		var hero_path: String = CombatManager.mission_heroes[i]
		if hero_path != "" and not CombatManager.mission_dead_heroes.has(hero_path):
			CombatManager.battle.heroes[i] = hero_path
	CombatManager.battle.enemies = ["", "", "", ""]
	var formation = _res_prop(battle, "formation", null)
	if formation != null:
		var enemies: Array[String] = formation.get_enemy_paths()
		for i in range(min(4, enemies.size())):
			CombatManager.battle.enemies[i] = enemies[i]
		CombatManager.battle.formation_enemies = enemies
	CombatManager.battle.enemy_modifiers = _array_prop(battle, "enemy_modifiers")
	CombatManager.battle.hero_modifiers = _array_prop(battle, "hero_modifiers")
	var location_id := str(_res_prop(battle, "location_id", ""))
	if location_id == "":
		_apply_mission_location()
		location_id = CombatManager.battle.location_id
	else:
		CombatManager.battle.location_id = location_id
	BATTLE_SETUP_SCRIPT.apply_location_to_combat_manager(location_id)
	CombatManager.is_mission_battle = true

## Забвение за миссию: +MISSION_FORGETTING каждому богу отряда ОДИН раз — когда миссия
## заканчивается (победой, поражением или уходом), а не за каждый бой: «растёт на 0.5 за
## каждую миссию» (character_resource.gd). Павшие в этой миссии (CombatManager.mission_dead_heroes)
## его не получают — им уже начислено 2 за гибель (battle_outcome.gd::_apply_death_fading), и
## миссию они заканчивают ровно с +2. Вступительная миссия — ознакомительная, без забвения.
const MISSION_FORGETTING := 0.5
const _FIRST_BATTLE_MISSION_PATH := "res://Missions/First_battle.tres"
var _mission_end_forgetting_applied := false

func _apply_mission_end_forgetting() -> void:
	if _mission_end_forgetting_applied:
		return
	_mission_end_forgetting_applied = true
	if MissionState.current_mission == null or MissionState.current_mission.resource_path == _FIRST_BATTLE_MISSION_PATH:
		return
	for hero_path in MissionState.selected_heroes:
		var clean_path: String = str(hero_path).strip_edges()
		if clean_path == "" or CampaignState.gods.is_god_dead(clean_path) or CombatManager.mission_dead_heroes.has(clean_path):
			continue
		CampaignState.gods.add_god_forgetting(clean_path, MISSION_FORGETTING)
		MissionState.add_hero_forgetting_gained(clean_path, MISSION_FORGETTING)

func _prepare_legacy_direct_battle(formation) -> void:
	CombatManager.battle.heroes = ["", "", "", ""]
	for i in range(min(4, CombatManager.mission_heroes.size())):
		var hero_path: String = CombatManager.mission_heroes[i]
		if hero_path != "" and not CombatManager.mission_dead_heroes.has(hero_path):
			CombatManager.battle.heroes[i] = hero_path
	if formation != null:
		var enemies: Array[String] = formation.get_enemy_paths()
		CombatManager.battle.enemies = ["", "", "", ""]
		for i in range(min(4, enemies.size())):
			CombatManager.battle.enemies[i] = enemies[i]
	BATTLE_SETUP_SCRIPT.apply_location_to_combat_manager(CombatManager.battle.location_id)
func _handle_legacy(choice) -> void:
	var effects := str(_res_prop(choice, "effects", ""))
	if effects.strip_edges() != "":
		print("[Миссия] Эффект «%s»:\n%s" % [str(_res_prop(choice, "choice_text", "Вариант")), effects])
	var next_scene = _res_prop(choice, "next_scene", null) as MissionSceneResource
	var formation = _res_prop(choice, "formation", null)
	if formation != null:
		MissionState.next_scene_after_battle = next_scene
		CombatManager.battle.formation_enemies = formation.get_enemy_paths()
		_apply_mission_location()
		CombatManager.is_mission_battle = true
		_prepare_legacy_direct_battle(formation)
		SceneTransition.change_scene_with_fade("res://Battle/battle_scene.tscn")
		return
	if bool(_res_prop(choice, "launch_battle", false)):
		MissionState.next_scene_after_battle = next_scene
		_apply_mission_location()
		CombatManager.is_mission_battle = true
		_prepare_legacy_direct_battle(formation)
		SceneTransition.change_scene_with_fade("res://Battle/battle_scene.tscn")
		return
	if next_scene != null:
		MissionState.set_current_scene(next_scene)
		get_tree().reload_current_scene()
		return
	_advance_or_finish_mission()
## Полноэкранный растянутый фон текущей локации миссии — виден на протяжении всей
## сцены (текст, выборы), не только конкретной картинки внутри панели. Пусто/
## неизвестная локация ("home"/"book"/"") — фон-картинки нет, остаётся тёмная
## подложка Background (ColorRect) как и раньше.
func _update_location_background() -> void:
	var location_id := ""
	if MissionState.current_mission != null:
		location_id = MissionState.current_mission.get_location_id()
	var bg_path: String = str(LOCATION_BACKGROUND_PATHS.get(location_id, ""))
	if bg_path != "" and ResourceLoader.exists(bg_path):
		location_background.texture = load(bg_path)
		location_background.visible = true
	else:
		location_background.visible = false

func _apply_mission_location() -> void:
	if MissionState.current_mission != null:
		CombatManager.battle.location_id = MissionState.current_mission.get_location_id()

func _advance_or_finish_mission() -> void:
	if MissionState.advance_to_next_scene():
		get_tree().reload_current_scene()
		return
	_finish_mission()

## victory — исход миссии (влияет на надпись «Победа»/«Поражение» и на бонус
## завершения). show_summary=false — тихий выход без итоговых экранов (сейчас
## только при добровольном выходе из миссии кнопкой «Назад»).
func _finish_mission(victory: bool = true, show_summary: bool = true) -> void:
	_mission_end_shown = true
	_apply_mission_end_forgetting()
	var return_path := MissionState.return_scene_path.strip_edges()
	if return_path == "":
		return_path = "res://Campaign/campaign_screen.tscn"
	_pending_finish_return_path = return_path
	if MissionState.current_mission != null:
		var finished_mission_path := MissionState.current_mission.resource_path
		MusicManager.on_mission_finished(finished_mission_path, victory)
		MissionState.last_completed_mission_path = finished_mission_path
		if victory and CampaignState.complete_mission(finished_mission_path):
			MissionState.granted_rewards.append({
				"kind": Reward.Kind.CURRENCY,
				"resource_path": CampaignState.THOUGHTS_PATH,
				"amount": CampaignState.MISSION_COMPLETION_THOUGHTS_REWARD,
			})
	if show_summary:
		_show_mission_result_banner(victory)
		return
	_complete_mission_return()
func _grant_and_record_reward(reward_value) -> void:
	var reward := reward_value as Reward
	if reward == null:
		return
	var resolved_resource := reward.resolve_resource()
	if resolved_resource == null:
		return
	reward.grant_resolved(resolved_resource)
	MissionState.record_resolved_reward(reward, resolved_resource)

## Экран-заставка «Победа»/«Поражение» при завершении миссии (см. _finish_mission) —
## первый из итоговых экранов. Клик/тап где угодно закрывает и открывает награды.
func _show_mission_result_banner(victory: bool) -> void:
	if _mission_banner_overlay != null and is_instance_valid(_mission_banner_overlay):
		return
	var overlay := ColorRect.new()
	overlay.name = "MissionResultBanner"
	overlay.color = Color(0.0, 0.0, 0.0, 0.8)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.gui_input.connect(_on_mission_banner_input)
	add_child(overlay)
	_mission_banner_overlay = overlay

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.theme_type_variation = &"VBox28"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(col)

	var banner_path := "res://UI/Victory_Russian.png" if victory else "res://UI/Defeat_Russian.png"
	var img := TextureRect.new()
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(banner_path):
		img.texture = load(banner_path) as Texture2D
	img.custom_minimum_size = Vector2(760, 500) / 1.5
	img.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(img)

	var hint := Label.new()
	hint.text = Tr.t("Нажмите, чтобы продолжить")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.theme_type_variation = &"Label22"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(hint)

func _on_mission_banner_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _mission_banner_overlay != null and is_instance_valid(_mission_banner_overlay):
		_mission_banner_overlay.queue_free()
		_mission_banner_overlay = null
	_show_mission_reward_summary()

## Экран статистики миссии — урон нанесён/получен/исцелён за всю миссию по каждому
## богу отряда (MissionState.hero_battle_stats). Последний из итоговых экранов, после
## наград (см. _finish_mission).
func _show_mission_stats_summary() -> void:
	if _mission_stats_overlay != null and is_instance_valid(_mission_stats_overlay):
		return
	var overlay := ColorRect.new()
	overlay.name = "MissionStatsSummary"
	overlay.color = Color(0.0, 0.0, 0.0, 0.72)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_mission_stats_overlay = overlay

	var panel := PanelContainer.new()
	# Высота 520 (было) оставляла на скролл ~340px — этого едва хватало на 3 из
	# 4 героев (каждая строка ~90-100px), и четвёртый обрезался без видимого
	# скроллбара. 640 (почти весь экран 720 по высоте, с запасом по 40px сверху/
	# снизу) даёт скроллу ~460px — с запасом хватает на всех 4 без скролла.
	panel.custom_minimum_size = Vector2(760, 640)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -380
	panel.offset_top = -320
	panel.offset_right = 380
	panel.offset_bottom = 320
	overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.theme_type_variation = &"VBox14"
	margin.add_child(root)

	var title := Label.new()
	title.text = Tr.t("Статистика миссии")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"Label34"
	root.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(700, 460)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	var content := VBoxContainer.new()
	content.theme_type_variation = &"VBox16"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_populate_mission_stats_summary(content)

	var ok_button := Button.new()
	ok_button.text = Tr.t("Далее")
	ok_button.custom_minimum_size = Vector2(0, 58)
	ok_button.theme_type_variation = &"Button24"
	ok_button.pressed.connect(_on_mission_stats_continue_pressed)
	root.add_child(ok_button)

func _on_mission_stats_continue_pressed() -> void:
	if _mission_stats_overlay != null and is_instance_valid(_mission_stats_overlay):
		_mission_stats_overlay.queue_free()
		_mission_stats_overlay = null
	_complete_mission_return()

func _populate_mission_stats_summary(content: VBoxContainer) -> void:
	var hero_paths: Array[String] = []
	for hero_path_value in MissionState.selected_heroes:
		var clean_path: String = str(hero_path_value).strip_edges()
		if clean_path != "" and not hero_paths.has(clean_path):
			hero_paths.append(clean_path)
	if hero_paths.is_empty():
		var empty_label := Label.new()
		empty_label.text = Tr.t("Нет данных")
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.theme_type_variation = &"Label24"
		content.add_child(empty_label)
		return

	# Максимумы по каждой категории — чтобы полоски были сопоставимы между богами
	# (у кого больше всех урона нанёс — у того полоска полная).
	var max_dealt := 1
	var max_taken := 1
	var max_healed := 1
	for hero_path in hero_paths:
		var entry: Dictionary = MissionState.hero_battle_stats.get(hero_path, {})
		max_dealt = maxi(max_dealt, int(entry.get("dealt", 0)))
		max_taken = maxi(max_taken, int(entry.get("taken", 0)))
		max_healed = maxi(max_healed, int(entry.get("healed", 0)))

	for hero_path in hero_paths:
		var entry: Dictionary = MissionState.hero_battle_stats.get(hero_path, {})
		_add_hero_stats_row(content, hero_path, int(entry.get("dealt", 0)), int(entry.get("taken", 0)), int(entry.get("healed", 0)), max_dealt, max_taken, max_healed, float(entry.get("forgetting", 0.0)))

func _add_hero_stats_row(content: VBoxContainer, hero_path: String, dealt: int, taken: int, healed: int, max_dealt: int, max_taken: int, max_healed: int, forgetting_gained: float = 0.0) -> void:
	var god := CampaignState.gods.load_character_resource(hero_path)

	var row := HBoxContainer.new()
	row.theme_type_variation = &"HBox14"
	content.add_child(row)

	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(72, 72)
	portrait.size = Vector2(72, 72)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if god != null:
		var face_path: String = str(_res_prop(god, "face_sprite", "")).strip_edges()
		if face_path != "" and ResourceLoader.exists(face_path):
			portrait.texture = load(face_path) as Texture2D
	row.add_child(portrait)

	var bars_col := VBoxContainer.new()
	bars_col.theme_type_variation = &"VBox4"
	bars_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bars_col)

	var name_label := Label.new()
	name_label.text = str(_res_prop(god, "unit_name", "?")) if god != null else "?"
	name_label.theme_type_variation = &"Label20"
	bars_col.add_child(name_label)

	_add_stat_bar(bars_col, Tr.t("Урон нанесён"), dealt, max_dealt, Color(0.95, 0.72, 0.15))
	_add_stat_bar(bars_col, Tr.t("Урон получен"), taken, max_taken, Color(0.85, 0.25, 0.2))
	_add_stat_bar(bars_col, Tr.t("Исцелено"), healed, max_healed, Color(0.3, 0.8, 0.35))
	if forgetting_gained > 0.0:
		var forgetting_label := Label.new()
		forgetting_label.text = Tr.t("Забвение: +%s") % _format_forgetting_amount(forgetting_gained)
		forgetting_label.theme_type_variation = &"Label14"
		forgetting_label.add_theme_color_override("font_color", Color(0.85, 0.55, 0.55))
		bars_col.add_child(forgetting_label)

## "2" вместо "2.0", "2.5" как есть — забвение копится и полуцелыми шагами (0.5 за
## миссию), и целыми (2.0 за смерть/сдачу), незачем всегда показывать ".0".
func _format_forgetting_amount(amount: float) -> String:
	if is_equal_approx(amount, roundf(amount)):
		return str(int(round(amount)))
	return "%.1f" % amount

func _add_stat_bar(parent: VBoxContainer, label_text: String, value: int, max_value: int, fill_color: Color) -> void:
	var row := HBoxContainer.new()
	row.theme_type_variation = &"HBox8"
	parent.add_child(row)

	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(110, 0)
	label.add_theme_font_size_override("font_size", 14)
	row.add_child(label)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 16)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.max_value = max_value
	bar.value = value
	bar.show_percentage = false
	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill_color
	fill_style.corner_radius_top_left = 3
	fill_style.corner_radius_top_right = 3
	fill_style.corner_radius_bottom_left = 3
	fill_style.corner_radius_bottom_right = 3
	bar.add_theme_stylebox_override("fill", fill_style)
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.15, 0.15, 0.17, 0.8)
	bg_style.corner_radius_top_left = 3
	bg_style.corner_radius_top_right = 3
	bg_style.corner_radius_bottom_left = 3
	bg_style.corner_radius_bottom_right = 3
	bar.add_theme_stylebox_override("background", bg_style)
	row.add_child(bar)

	var value_label := Label.new()
	value_label.text = str(value)
	value_label.custom_minimum_size = Vector2(56, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.theme_type_variation = &"Label14"
	row.add_child(value_label)

func _show_mission_reward_summary() -> void:
	if _mission_reward_overlay != null and is_instance_valid(_mission_reward_overlay):
		return
	var overlay := ColorRect.new()
	overlay.name = "MissionRewardSummary"
	overlay.color = Color(0.0, 0.0, 0.0, 0.72)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_mission_reward_overlay = overlay

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 520)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -380
	panel.offset_top = -260
	panel.offset_right = 380
	panel.offset_bottom = 260
	overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.theme_type_variation = &"VBox14"
	margin.add_child(root)

	var title := Label.new()
	title.text = Tr.t("Награды миссии")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"Label34"
	root.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(700, 340)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	var content := VBoxContainer.new()
	content.theme_type_variation = &"VBox12"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_populate_reward_summary(content)

	var ok_button := Button.new()
	ok_button.text = Tr.t("Продолжить")
	ok_button.custom_minimum_size = Vector2(0, 58)
	ok_button.theme_type_variation = &"Button24"
	ok_button.pressed.connect(_on_mission_reward_continue_pressed)
	root.add_child(ok_button)

func _on_mission_reward_continue_pressed() -> void:
	if _mission_reward_overlay != null and is_instance_valid(_mission_reward_overlay):
		_mission_reward_overlay.queue_free()
		_mission_reward_overlay = null
	_show_mission_stats_summary()

func _populate_reward_summary(content: VBoxContainer) -> void:
	var currency_totals: Dictionary = {}
	var titled: Array[Dictionary] = []  # награды со своим названием (Осколок истины …) — отдельной строкой
	var item_paths: Array[String] = []
	var item_counts: Dictionary = {}
	var god_paths: Array[String] = []
	for entry_value in MissionState.granted_rewards:
		var entry := entry_value as Dictionary
		if entry == null:
			continue
		var kind: int = int(entry.get("kind", -1))
		var resource_path: String = str(entry.get("resource_path", "")).strip_edges()
		var amount: int = int(entry.get("amount", 1))
		if resource_path == "":
			continue
		if str(entry.get("title", "")) != "":
			titled.append(entry)
			continue
		match kind:
			Reward.Kind.ESSENCE, Reward.Kind.CURRENCY:
				currency_totals[resource_path] = int(currency_totals.get(resource_path, 0)) + amount
			Reward.Kind.ITEM:
				if not item_counts.has(resource_path):
					item_paths.append(resource_path)
				item_counts[resource_path] = int(item_counts.get(resource_path, 0)) + maxi(amount, 1)
			Reward.Kind.GOD:
				god_paths.append(resource_path)
	if currency_totals.is_empty() and item_paths.is_empty() and god_paths.is_empty() and titled.is_empty():
		var empty_label := Label.new()
		empty_label.text = Tr.t("Наград нет")
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.theme_type_variation = &"Label24"
		content.add_child(empty_label)
		return
	for t_entry in titled:
		var t_res := load(str(t_entry.resource_path)) as Resource
		_add_reward_row(content, t_res, int(t_entry.amount), true, str(t_entry.title))
	for path_value in currency_totals.keys():
		var resource_path: String = str(path_value)
		var resource := load(resource_path) as Resource
		_add_reward_row(content, resource, int(currency_totals[path_value]), true)
	for item_path in item_paths:
		var item := load(item_path) as Resource
		var item_count: int = int(item_counts[item_path])
		_add_reward_row(content, item, item_count, item_count > 1)
	for god_path in god_paths:
		var god := CampaignState.gods.load_character_resource(god_path)
		_add_reward_row(content, god, 1, false)

func _add_reward_row(content: VBoxContainer, resource: Resource, amount: int, show_amount: bool, title: String = "") -> void:
	var row := HBoxContainer.new()
	row.theme_type_variation = &"HBox14"
	row.custom_minimum_size = Vector2(0, 84)
	content.add_child(row)

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(72, 72)
	icon_rect.size = Vector2(72, 72)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = _reward_icon_from_resource(resource)
	icon_rect.tooltip_text = _reward_tooltip(resource)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(icon_rect)

	var text_label := Label.new()
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text_label.theme_type_variation = &"Label24"
	var display_name := _reward_display_name(resource)
	text_label.text = "%s x%d" % [display_name, amount] if show_amount else display_name
	if title != "":
		text_label.text = "%s (%s)" % [title, _amount_with_unit(resource, amount)]
	# Наведение на название — те же эффекты и бонусы, что и на иконке (М3).
	text_label.tooltip_text = icon_rect.tooltip_text
	text_label.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(text_label)

func _reward_icon_from_resource(resource: Resource) -> Texture2D:
	if resource == null:
		return null
	var icon_value = _res_prop(resource, "icon", null)
	if icon_value is Texture2D:
		return icon_value
	for prop in ["icon_path", "face_sprite", "sprite_path"]:
		var image_path: String = str(_res_prop(resource, prop, "")).strip_edges()
		if image_path != "" and ResourceLoader.exists(image_path):
			return load(image_path) as Texture2D
	return null

## BBCode-иконка ресурса (эссенция/мысли) для текста итога вместо текстового названия.
## Пусто, если у ресурса нет иконки — тогда вызывающий код показывает текст как раньше.
func _reward_icon_bbcode(resource: Resource) -> String:
	if resource == null:
		return ""
	var icon_value = _res_prop(resource, "icon", null)
	if icon_value is Texture2D:
		var icon_path: String = (icon_value as Texture2D).resource_path
		if icon_path != "" and ResourceLoader.exists(icon_path):
			return "[img width=24 height=24]%s[/img]" % icon_path
	return ""

func _reward_display_name(resource: Resource) -> String:
	if resource == null:
		return Tr.t("Награда")
	for prop in ["name", "item_name", "unit_name", "display_name"]:
		var value: String = str(_res_prop(resource, prop, "")).strip_edges()
		if value != "":
			return value
	var path := resource.resource_path
	if path != "":
		return path.get_file().get_basename()
	return Tr.t("Награда")

func _reward_tooltip(resource: Resource) -> String:
	if resource == null:
		return ""
	var lines: Array[String] = []
	var display_name := _reward_display_name(resource)
	if display_name != "":
		lines.append(display_name)
	var type_name: String = ""
	if resource.has_method("get_type_name"):
		type_name = str(resource.call("get_type_name"))
	if type_name != "":
		lines.append(type_name)
	var description: String = str(_res_prop(resource, "description", "")).strip_edges()
	if description != "":
		lines.append(description)
	if resource.has_method("get_bonuses_text"):
		var bonuses: String = str(resource.call("get_bonuses_text")).strip_edges()
		if bonuses != "":
			lines.append(bonuses)
	return "\n".join(lines)

func _complete_mission_return() -> void:
	if _mission_banner_overlay != null and is_instance_valid(_mission_banner_overlay):
		_mission_banner_overlay.queue_free()
		_mission_banner_overlay = null
	if _mission_reward_overlay != null and is_instance_valid(_mission_reward_overlay):
		_mission_reward_overlay.queue_free()
		_mission_reward_overlay = null
	if _mission_stats_overlay != null and is_instance_valid(_mission_stats_overlay):
		_mission_stats_overlay.queue_free()
		_mission_stats_overlay = null
	var return_path := _pending_finish_return_path.strip_edges()
	if return_path == "":
		return_path = "res://Campaign/campaign_screen.tscn"
	MusicManager.stop_mission()
	# Расходуемые артефакты (Бочка пороха) сгорают у всех богов, отыгравших миссию.
	for hero_path in MissionState.selected_heroes:
		CampaignState.consume_single_mission_items(hero_path)
	MissionState.clear_mission_run()
	CombatManager.reset_mission()
	get_tree().change_scene_to_file(return_path)
func _res_prop(resource, prop: String, default_value = null):
	if resource == null:
		return default_value
	var value = resource.get(prop)
	return default_value if value == null else value

func _array_prop(resource, prop: String) -> Array:
	var value = _res_prop(resource, prop, [])
	return value if value is Array else []

func _on_back_pressed() -> void:
	_finish_mission(false, false)
