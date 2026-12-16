extends Node2D
class_name BattleScene

const COMBATANT_VISUAL = preload("res://combatant_visual.tscn")
const STAT_ICON_TOOLTIP_BUTTON_SCRIPT := preload("res://stat_icon_tooltip_button.gd")
const ENEMY_TURN_DELAY_SEC = 1.2
const HERO_TO_ENEMY_TURN_DELAY_SEC = 0.5
## Пауза после действия бога перед следующим ходом (поверх звука/вспышки удара): чтобы
## успеть прочитать цифры урона и лечения. Время боя — ускоряется скоростью боя.
const HERO_AFTER_ACTION_DELAY_SEC = 0.8
## Базовый шанс, что при ОБЫЧНОМ (не первом, не ультимативном) применении способности
## прозвучит одна из AbilityResource.voice_lines — настраивается игроком, см.
## GameSettings.voice_line_base_chance()/voice_line_frequency и _maybe_play_ability_voice_line().
const VOICE_LINE_REPEAT_COOLDOWN_ROUNDS := 2
const MAX_LOG_LINES = 80
const ABILITY_ICON_BUTTON_SIZE := Vector2(58.0, 58.0)
const BOTTOM_STATUS_STRIP_HEIGHT := 28.0
const ABILITY_BUTTON_GAP := 8.0
## «Ждать» и «Пропустить ход» — маленькие кнопки с иконкой и подписью.
const ACTION_BUTTON_SIZE := Vector2(190.0, 38.0)
const HOVER_ABILITY_BUTTON_SIZE := Vector2(44.0, 44.0)
const ENEMY_ABILITY_ICON_PATHS := [
	"res://Icons/Enemy_ability_1.png",
	"res://Icons/Enemy_ability_2.png",
	"res://Icons/Enemy_ability_3.png",
	"res://Icons/Enemy_ability_4.png",
	"res://Icons/Enemy_ability_5.png",
]
const WAIT_ICON_PATH := "res://Icons/Wait.png"
const END_TURN_ICON_PATH := "res://Icons/End_turn.png"
const STAT_ICON_BBCODE_SIZE := 22
const STAT_ICON_PATHS := {
	"health": "res://Icons/Stats/Health.png",
	"attack": "res://Icons/Stats/Attack.png",
	"armor": "res://Icons/Stats/Armor.png",
	"initiative": "res://Icons/Stats/Initiative.png",
	"accuracy": "res://Icons/Stats/Accuracy.png",
	"evasion": "res://Icons/Stats/Evasion.png",
	"luck": "res://Icons/Stats/Luck.png",
	"glory": "res://Icons/Stats/Glory.png",
	"fantasy": "res://Icons/fantasy_icon.png",
}
const STAT_ICON_TOOLTIPS := {
	"health": "Здоровье",
	"attack": "Атака",
	"armor": "Броня",
	"initiative": "Инициатива",
	"accuracy": "Точность",
	"evasion": "Уклонение",
	"luck": "Удача",
	"glory": "Величие",
	"fantasy": "Фантазия",
}
@onready var ability_panel = $BattleUI/AbilityPanel
@onready var slots = [
	$BattleUI/AbilityPanel/Slot1,
	$BattleUI/AbilityPanel/Slot2,
	$BattleUI/AbilityPanel/Slot3,
	$BattleUI/AbilityPanel/Slot4
]
@onready var slot_ult = $BattleUI/AbilityPanel/SlotUlt
@onready var tactical_button = $BattleUI/AbilityPanel/TacticalButton
@onready var skip_turn_button = $BattleUI/AbilityPanel/SkipTurnButton
@onready var status_label = $BattleUI/StatusLabel
@onready var combat_log_panel: PanelContainer = $BattleUI/CombatLogPanel
@onready var combat_log = $BattleUI/CombatLogPanel/CombatLog


## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики локаций) —
## Battle/battle_state.gd. Внешний код обращается к нему как scene.state.<поле>.
var state: BattleState = BattleState.new()
var hero_visuals = [null, null, null, null]
var enemy_visuals = [null, null, null, null]

var waiting_for_target: bool = false
var _waiting_for_ultimate_target: bool = false
var selected_ability: AbilityResource = null
var selected_mark_position: int = -1  # позиция выбранная для марки
# Визуалы, на которых сейчас показан предпросмотр цели способности (шанс
# попадания + мигание HP) — см. _update_ability_target_preview().
var _preview_active_visuals: Array = []
# Подсказки обучения показываются только в кампании (Campaign/campaign_screen.gd),
# не в бою — см. _show_blocking_tutorial_hint()/_show_blocking_tutorial_sequence()
# ниже, единственные две точки входа в TutorialHint из этого файла.
const BATTLE_TUTORIALS_ENABLED := false
# Обучающая система: пока > 0, любое игровое действие (выбор способности/цели,
# ждать/пропустить ход, заклинания, отмена ПКМ) блокируется — см. TutorialHint
# (сам оверлей уже блокирует клики визуально, это — защита от _input()/правого
# клика, который идёт мимо обычной GUI-системы кликов Control).
var _active_tutorial_hints: int = 0

var waiting_for_player: bool = false

# Панель информации при наведении на юнита
var _hover_info_panel: PanelContainer
var _hover_label: RichTextLabel
var _hover_label_scroll: ScrollContainer
var _hover_content: HBoxContainer
var _hover_ability_grid: GridContainer
var _pinned_hover_unit: Combatant = null

# ═══ Система заклинаний (очки фантазии) ═══
var _spell_panel: Control
var _fantasy_label: Label
var _spell_buttons: Array[Button] = []
var _waiting_for_spell_target: bool = false
var _selected_spell: SpellResource = null

# ═══ Баннер названия способности/заклинания (крупный текст сверху экрана) ═══
var _ability_banner: Label
var _ability_banner_tween: Tween

# ═══ Полоса очереди ходов вверху экрана (над баннером способности) ═══
var _turn_order_row: HBoxContainer
var _mark_nodes: Array = []
var _ability_actions_row: HBoxContainer
var _combat_log_lines: Array[String] = []
var _combat_log_collapsed: bool = true
var _combat_log_toggle_button: Button = null
var _help_overlay: HelpWindow = null

# Позиционные марки вынесены в battle_marks.gd (класс BattleMarks).
# Состояние и логика доступны через объект `marks` (инициализируется в _ready()).
var marks: BattleMarks
# Эффекты локаций вынесены в battle_locations.gd (класс BattleLocations), тем же приёмом.
var locations: BattleLocations
# Общая система баффов/дебаффов (_apply_effect_to_target и т.п.) вынесена в
# battle_effects.gd (класс BattleEffects), тем же приёмом.
var effects: BattleEffects

# ═══ Модули боя (Battle/*.gd) ═══
# Логика разнесена по делегатам с типизированной обратной ссылкой на сцену: сцена хранит
# состояние боя и общие хелперы, модули — поведение. Создаются в _init(), до _ready().
var _menus: BattleMenus
var _start: BattleStart
var _hud: BattleHud
var _info: BattleUnitInfo
var _turns: BattleTurns
var _targeting: BattleTargeting
var _ai: BattleAI
var _abilities: BattleAbilities
var _passives: BattlePassives
var _field: BattleField
## Построение команд (сдвиги, уплотнение) — логика; _field только рисует спрайты.
var formation: BattleFormation
var _unit_events: BattleUnitEvents
var _outcome: BattleOutcome
var _spells: BattleSpells
## Шина событий боя: логика сообщает, презентер показывает (код-ревью п.4).
var events: BattleEvents
var _presenter: BattlePresenter

# ═══ Состояние локационных эффектов ═══
var _bg_sprite: Sprite2D = null                  # Узел бэкграунда (самый нижний слой)
var _active_god_label: Label = null                 # Имя ходящего бога над его способностями
var _bottom_backdrop: ColorRect = null              # Область под полем боя (в цвет интерфейса)


func _init() -> void:
	_menus = BattleMenus.new(self)
	_start = BattleStart.new(self)
	_hud = BattleHud.new(self)
	_info = BattleUnitInfo.new(self)
	_turns = BattleTurns.new(self)
	_targeting = BattleTargeting.new(self)
	_ai = BattleAI.new(self)
	_abilities = BattleAbilities.new(self)
	_passives = BattlePassives.new(self)
	_field = BattleField.new(self)
	formation = BattleFormation.new(self)
	_unit_events = BattleUnitEvents.new(self)
	_outcome = BattleOutcome.new(self)
	_spells = BattleSpells.new(self)
	events = BattleEvents.new()
	_presenter = BattlePresenter.new(self)
	_presenter.connect_to(events)

## Состояние бойцов изменилось (HP, позиции, эффекты): пересчитать пассивные ауры —
## это логика боя, она идёт и без экрана (бот баланса), — и сообщить презентеру.
func notify_units_changed() -> void:
	_passives.refresh_passive_auras_for_all_units()
	events.visuals_changed.emit()

func _ready():
	randomize()
	_apply_battle_speed()
	# Смена скорости боя через «Настройки» прямо во время боя применяется сразу.
	GameSettings.settings_changed.connect(_apply_battle_speed)
	# Язык можно сменить в настройках прямо в бою — интерфейс перерисовывается на месте.
	Localization.language_changed.connect(_on_language_changed)
	_combat_log_collapsed = not GameSettings.combat_log_expanded_default
	# Бесконечная библиотека — "Читать книги" даёт постоянный бонус к максимальной фантазии.
	state.max_fantasy += CampaignState.library_max_fantasy_bonus
	state.current_fantasy = state.max_fantasy
	marks = BattleMarks.new(self)
	locations = BattleLocations.new(self)
	effects = BattleEffects.new(self)
	_hud.create_background_node()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_hud.apply_background()
	_start.spawn_teams_from_resources()
	_hud.connect_ui_buttons()
	_spells.load_spells()
	_info.setup_hover_info_panel()
	_hud.setup_ability_banner()
	_hud.setup_turn_order_display()
	_menus.setup_settings_button()
	_menus.setup_combat_log_toggle_button()
	_menus.setup_help_button()
	# Добавляется последней, чтобы гарантированно оказаться выше полосы очереди ходов
	# и прочих элементов верхней панели при наведении мыши (порядок узлов = порядок хит-теста).
	_hud.setup_location_door_icon()
	if ability_panel:
		_hud.hide_ability_controls()
	state.current_round = 0
	# Инициализация лимита заклинаний для локации
	state.max_spells_per_round = 2 if CombatManager.can_cast_two_spells() else 1
	_log_combat(Tr.t("Бой начался!"))
	if CombatManager.selected_location_id != "":
		var effect_name = DataTables.get_battle_effect_name(CombatManager.selected_location_id)
		_log_combat(Tr.t("⚔ Локация: %s") % effect_name)
		_menus.show_location_visited_hint_if_needed(CombatManager.selected_location_id)
		# Боевая музыка локации — только для боёв внутри миссии (см. MusicManager);
		# возврат к non_battle треку миссии — в _exit_tree() ниже.
		if CombatManager.is_mission_battle:
			MusicManager.play_battle(CombatManager.selected_location_id)
	locations.location_mountains_label()
	_start.apply_pending_mission_modifiers()
	_passives.init_orochi_pool()
	Combatant.shared_death_shield_provider = _passives.try_shared_death_shield
	_turns.start_new_round()
	_menus.show_battle_intro_tutorial_if_needed()

## Пауза боя: пока хотя бы одна подсказка на экране ИЛИ доигрывает звук/вспышка
## способности, бой не идёт дальше — иначе враги ходили бы под затемнённым экраном, пока
## игрок не может ничего сделать, или следующий удар перекрывал ещё не доигравший предыдущий.
##
## Код-ревью («новые замечания»): раньше пауза делалась Engine.time_scale = 0 — это
## замораживало ВСЁ в игре, и каждую вещь, которая должна идти и на паузе (вспышка удара,
## отсчёт длины звука, затемнение перехода сцены, удары «Гнева Бога Грома»), приходилось
## отдельно выводить из-под заморозки. Теперь пауза — состояние самого боя: её ждут только
## те места, где бой продвигается во времени, — battle_wait() (задержки между ходами) и
## wait_while_paused() (конец хода врага), а ввод игрока проверяет _is_battle_paused().
## Engine.time_scale в бою — только скорость боя из настроек и никогда не 0.
var _active_attack_effects: int = 0

func _is_battle_paused() -> bool:
	return _active_tutorial_hints > 0 or _active_attack_effects > 0

func _on_language_changed(_locale: String) -> void:
	_hud.refresh_texts_for_language()

func _apply_battle_speed() -> void:
	Engine.time_scale = GameSettings.battle_speed

func _adjust_tutorial_hint_count(delta: int) -> void:
	_active_tutorial_hints = maxi(0, _active_tutorial_hints + delta)

func _adjust_attack_effect_count(delta: int) -> void:
	_active_attack_effects = maxi(0, _active_attack_effects + delta)

## Ждёт, пока пауза боя закончится. Бот баланса и golden-тест ИИ (INSTANT_META) паузу не
## ждут — у них нет ни подсказок, ни звука.
func wait_while_paused() -> void:
	while _is_battle_paused() and is_inside_tree() and not Engine.has_meta(RealTimeWait.INSTANT_META):
		await get_tree().process_frame

## Задержка боя в секундах игрового времени (масштабируется скоростью боя). Время на паузе
## не считается — как и раньше, когда таймер замерзал вместе с time_scale = 0.
func battle_wait(seconds: float) -> void:
	if not is_inside_tree():
		return
	if Engine.has_meta(RealTimeWait.INSTANT_META) or Engine.has_meta(RealTimeWait.DETERMINISTIC_META):
		await get_tree().create_timer(seconds).timeout
		return
	var left := seconds
	while left > 0.0 and is_inside_tree():
		await get_tree().process_frame
		if not _is_battle_paused():
			left -= get_process_delta_time()


## Возвращает глобальную скорость движка к норме при выходе из боя (см. GameSettings.battle_speed
## в _ready()) — иначе она "утекала" бы в меню и другие экраны после боя/сдачи.
func _exit_tree() -> void:
	Combatant.shared_death_shield_provider = Callable()
	if GameSettings.settings_changed.is_connected(_apply_battle_speed):
		GameSettings.settings_changed.disconnect(_apply_battle_speed)
	Engine.time_scale = 1.0
	# Безусловно (не только для миссий) — если это был не миссионный бой, у
	# MusicManager просто нечего возобновлять, вызов тогда ничего не делает.
	MusicManager.resume_mission_non_battle()


## Обработка правого клика: ВСЕГДА отменяет текущее выделение (способность / заклинание / марка).
func _input(event: InputEvent):
	if _is_battle_paused():
		return
	if DialogueManager.is_active():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if _menus.handle_help_back():
			get_viewport().set_input_as_handled()
			return
		_targeting.cancel_selection()

func _on_viewport_size_changed() -> void:
	_hud.fit_background()
	_hud.position_bottom_backdrop()
	_hud.position_bottom_ui_controls()
	_field.sync_status_bar_positions()
	_info.position_hover_info_panel()
	_menus.position_combat_log_toggle_button()

const BACKGROUND_FRAME_RATIO := 798.0 / 1972.0

func _is_player_hero(unit: Combatant) -> bool:
	return state.is_player_hero(unit)

func _set_status(text: String):
	if status_label:
		status_label.text = text

## Сокращает имя юнита до 12 символов (для компактной полосы очереди ходов).
func _short_unit_name(full_name: String) -> String:
	if full_name.length() > 12:
		return full_name.substr(0, 11) + "…"
	return full_name

func _stat_icon_bbcode(stat_key: String, size: int = STAT_ICON_BBCODE_SIZE) -> String:
	var path: String = str(STAT_ICON_PATHS.get(stat_key, ""))
	if path == "" or not ResourceLoader.exists(path):
		return ""
	var hint := str(STAT_ICON_TOOLTIPS.get(stat_key, ""))
	var img := "[img width=%d height=%d]%s[/img]" % [size, size, path]
	return "[hint=%s]%s[/hint]" % [hint, img] if hint != "" else img

func _stat_icon_or_text(stat_key: String, fallback: String) -> String:
	var icon := _stat_icon_bbcode(stat_key)
	return icon if icon != "" else fallback

func _escape_bbcode_text(text: String) -> String:
	return text.replace("[", "[lb]").replace("]", "[rb]")

func _replace_stat_words_with_icons(text: String) -> String:
	var result := text
	# Иконки вместо слов — только в русском логе: в EN/ES «damage», «attack» и т.п. —
	# обычные слова фраз (и части других слов), замена ломала бы текст.
	if not String(TranslationServer.get_locale()).begins_with("ru"):
		return result
	# Русские слова (функция работает только в русском логе) — не переводятся.
	var replacements := [
		["Крит. шанс", "luck"],
		["Фантазии", "fantasy"], ["фантазии", "fantasy"], ["Фантазия", "fantasy"], ["фантазия", "fantasy"], ["фантазию", "fantasy"], ["фантазией", "fantasy"],
		["Здоровье", "health"], ["здоровья", "health"], ["здоровье", "health"], ["HP", "health"],
		["Инициатива", "initiative"], ["инициативы", "initiative"], ["инициативе", "initiative"], ["инициатива", "initiative"],
		["Точность", "accuracy"], ["точности", "accuracy"], ["точность", "accuracy"],
		["Уклонение", "evasion"], ["уклонения", "evasion"], ["уклонению", "evasion"], ["уклонение", "evasion"],
		["Величие", "glory"], ["величия", "glory"], ["величие", "glory"],
		["Броня", "armor"], ["брони", "armor"], ["броне", "armor"], ["броня", "armor"],
		["Крит", "luck"], ["криту", "luck"], ["удачи", "luck"], ["Удача", "luck"], ["удача", "luck"],
		["Урон", "attack"], ["урона", "attack"], ["урон", "attack"],
	]
	for item in replacements:
		var word := str(item[0])
		var key := str(item[1])
		var icon := _stat_icon_bbcode(key)
		if icon != "":
			result = result.replace(word, icon)
	return result

func _format_stat_icons_for_log(message: String) -> String:
	return _replace_stat_words_with_icons(_escape_bbcode_text(message))

func _log_combat(message: String):
	print(message)
	if combat_log == null:
		return
	combat_log.bbcode_enabled = true
	combat_log.hint_underlined = false
	combat_log.mouse_filter = Control.MOUSE_FILTER_STOP
	_combat_log_lines.append(_format_stat_icons_for_log(message))
	while _combat_log_lines.size() > MAX_LOG_LINES:
		_combat_log_lines.pop_front()
	combat_log.clear()
	combat_log.append_text("\n".join(_combat_log_lines) + "\n")

# Состояние анти-повтора реплик — живёт только на время этого боя (сцена пересоздаётся
# на каждый бой), см. _maybe_play_ability_voice_line().
var _voice_line_first_cast_seen: Dictionary = {}
var _voice_line_last_round: Dictionary = {}
var _voice_line_busy_until_msec: int = 0

const ATTACK_SFX_PLAYER_POOL_SIZE := 6
var _attack_sfx_players: Array[AudioStreamPlayer] = []
var _next_attack_sfx_player_idx: int = 0

## Длительность вспышки способности (см. CombatantVisual.ATTACK_FLASH_FADE_DURATION:
## 0.25 проявление + 0.25 исчезание) — держим отдельной константой здесь, т.к.
## combatant_visual.gd не объявляет class_name и её нельзя прочитать напрямую.
const ATTACK_FLASH_TOTAL_DURATION := 0.5

## Звук анимации способности (attack_sfx) раньше почти всегда играл на полной
## громкости (0 dB) — заметно перекрывал озвученную реплику. ATTACK_SFX_VOLUME_SCALE
## снижает его примерно до громкости речи (голос играет как есть, без затухания —
## см. CombatantVisual._voice_audio_player). Если у способности есть озвученные
## фразы — звук анимации приглушается ещё на 30% (линейно) сверху, на случай если
## реплика сейчас прозвучит (см. _maybe_play_ability_voice_line; шанс настраивается
## игроком через GameSettings.voice_line_base_chance() — приглушение приблизительное,
## не привязано к результату конкретного броска).
const ATTACK_SFX_VOLUME_SCALE := 0.5
const ATTACK_SFX_VOLUME_SCALE_WITH_VOICE := 0.7

## Async: пауза THUNDER_WRATH_HIT_GAP_SEC между каждым из 5 ударов, чтобы они били
## по очереди, а не все разом одним кадром — каждый удар получает свою собственную
## анимацию (см. CombatantVisual.show_attack_effect_flash), но без паузы все 5
## отрисовывались бы визуально в один и тот же момент времени.
const THUNDER_WRATH_HIT_GAP_SEC := 0.5

# ═══ Яматано Орочи: общий пул щитов смерти команды (счётчик — state.orochi_death_shields) ═══
const OROCHI_MAX_SHIELDS := 8

# ══════════════════════════════════════════════
#  ЭФФЕКТЫ СПОСОБНОСТЕЙ НА ЦЕЛЯХ
# ══════════════════════════════════════════════


## Проверяет, есть ли на юните эффект неуязвимости.
func _is_unit_invulnerable(unit: Combatant) -> bool:
	for eff in unit.active_effects:
		if Combatant._effect_get(eff, "stat", "") == "invulnerable":
			return true
	return false

## _steal_buffs_from_to перенесена в battle_effects.gd (см. effects.steal_buffs_from_to()).

## Иконка открытой двери локации для верхнего правого угла экрана боя.
const LOCATION_DOOR_ICON_OPEN := {
	"helheim": "res://Doors/Helheim_door_open.png",
	"hell": "res://Doors/Hell_door_Open (1).png",
	"tunnels": "res://Doors/tunnels_door_open.png",
	"clouds": "res://Doors/Clouds_door_open.png",
	"stars": "res://Doors/Starts_door_open.png",
	"mountains": "res://Doors/Peaks_door_open.png",
	"arena": "res://Doors/Arena_door_open.png",
	"castle": "res://Doors/Castle_door_open.png",
	"desert": "res://Doors/Desert_door_open.png",
	"depths": "res://Doors/Depth_door_open.png",
	"island": "res://Doors/Islands_door_open.png",
	"ships": "res://Doors/Ships_door_open.png",
	"jungle": "res://Doors/Jungle_door_open.png",
	"garden": "res://Doors/Garden_door_open.png",
	"swamp": "res://Doors/Marsh_door_open.png",
}

## Текст уникальных правил локации — показывается во всплывающей подсказке
## над иконкой двери (верхний правый угол).
const LOCATION_RULE_TEXT := {
	"helheim": "30% шанс туманного раунда (60%, пока жив Йотун): у всех героев -20 к урону (атаке) на 1 ход.",
	"hell": "Каждый раунд все боги теряют 5 величия, игрок теряет 5 фантазии.",
	"tunnels": "Юнит с бронёй выше 50 получает регенерацию 7% HP на 1 ход.",
	"clouds": "Враг (не бог), получивший урон и оставшийся в живых, получает +10 уклонения на 1 ход (стакается; у Купидона — +20).",
	"stars": "Враги на позициях 1-4 получают фиксированные бонусы клетки: +10 брони / регенерация 10% / +10% удачи / +10 урона.",
	"mountains": "Уникальных боевых правил нет — только флейвор-текст в начале боя.",
	"arena": "Урон от способностей увеличен на 20% (не действует на периодический урон).",
	"castle": "Заклинания стоят x1.5 фантазии; всего до 2 заклинаний за раунд на всю команду.",
	"desert": "В начале раунда все юниты получают 5 чистого урона, но не ниже 1 HP (герои — до 10 при «Славе солнцу»). Жрец Ра защищает своих союзников от этого урона.",
	"depths": "Смена позиции наносит 20 чистого урона в нечётные раунды («Бурные потоки») или лечит на 10% HP в чётные («Спокойные воды»).",
	"island": "Каждый раунд инициатива героев снижается на 1 (до 0).",
	"ships": "Героям доступно уникальное заклинание «Ром».",
	"jungle": "Критический удар наносит x3 урона вместо обычного x2.",
	"garden": "Если бог (герой) получает дебафф — он получает ещё 15 чистого урона.",
	"swamp": "Бог на первой позиции копит дебафф (-1 инициатива, -5 брони и -5 уклонения за ход, суммируется, пока стоит). Утопленница «Вниз» может продлить дебафф на 1 ход после ухода с позиции — стек сохранится, если бог вернётся.",
}
