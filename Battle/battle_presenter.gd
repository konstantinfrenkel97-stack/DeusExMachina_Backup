extends RefCounted
class_name BattlePresenter

## Показ событий боя (код-ревью п.4): подписан на BattleEvents и рисует их — журнал,
## HUD, звуки и вспышки ударов, спрайты бойцов. Боевая логика о нём не знает.

var _scene: BattleScene

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _field: BattleField:
	get: return _scene._field
var _hud: BattleHud:
	get: return _scene._hud
var _info: BattleUnitInfo:
	get: return _scene._info
var _spells: BattleSpells:
	get: return _scene._spells
var _targeting: BattleTargeting:
	get: return _scene._targeting

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

## Модули сцены (_hud, _field, _info) вызываются через лямбды, а не привязанными
## Callable: так событие попадает в тот модуль, который стоит в сцене на момент события —
## бот баланса подменяет модули своими подклассами уже после _init сцены.
func connect_to(events: BattleEvents) -> void:
	events.log_line.connect(_scene._log_combat)
	events.visuals_changed.connect(func(): _field.update_all_visuals())
	events.positions_changed.connect(func(): _field.sync_visual_positions())
	events.unit_damaged.connect(_flash_damaged_unit)
	events.marks_changed.connect(_queue_marks_refresh)
	events.turn_order_changed.connect(func(): _hud.update_turn_order_display())
	events.active_highlight_changed.connect(func(): _field.update_active_highlight())
	events.ability_banner.connect(func(source: Resource): _hud.show_ability_banner(source))
	events.attack_missed.connect(func(target: Combatant): _field.show_miss_popup(target))
	events.attack_effects.connect(_play_attack_effects)
	events.attack_sfx.connect(_play_attack_sfx)
	events.attack_flash.connect(_show_attack_flash)
	events.unit_visual_removed.connect(func(unit: Combatant): _field.remove_visual_for_unit(unit))
	events.unit_visual_needed.connect(func(unit: Combatant): _field.ensure_visual_for_unit(unit))
	events.background_changed.connect(func(texture_path: String): _hud.swap_background(texture_path))
	events.unit_spawned.connect(_on_unit_spawned)
	events.status_text.connect(_scene._set_status)
	events.fantasy_changed.connect(func(): _spells.update_spell_ui())
	events.player_turn_started.connect(func(unit: Combatant): _hud.show_player_interface(unit))
	events.unit_info_cleared.connect(func(): _info.clear_pinned_unit_info())
	events.targeting_cleared.connect(_on_targeting_cleared)

## Иконки марок перерисовываются один раз в конце кадра, сколько бы изменений марок
## ни случилось за действие (раньше — сравнение «подписи» всех марок каждый кадр).
## Все изменения position_marks идут через BattleMarks и сообщают marks_changed.
var _marks_refresh_queued := false

func _queue_marks_refresh() -> void:
	if _marks_refresh_queued:
		return
	_marks_refresh_queued = true
	_flush_marks_refresh.call_deferred()

func _flush_marks_refresh() -> void:
	_marks_refresh_queued = false
	if is_instance_valid(_scene) and _scene.is_inside_tree():
		_hud.update_marks_display()

func _on_unit_spawned(unit: Combatant, position_node: String, is_hero_side: bool, index: int) -> void:
	if not _scene.has_node(position_node):
		push_error("Узел не найден: " + position_node)
		return
	_field.create_visual(unit, position_node, _scene.hero_visuals if is_hero_side else _scene.enemy_visuals, index)

func _flash_damaged_unit(unit: Combatant) -> void:
	var vis = _field.find_visual_for_unit(unit, _scene.hero_visuals)
	if vis == null:
		vis = _field.find_visual_for_unit(unit, _scene.enemy_visuals)
	if vis != null:
		vis.flash_damage()

func _on_targeting_cleared() -> void:
	_targeting.update_target_highlights()
	_info.clear_ability_target_preview()
	if _scene._spell_panel:
		_scene._spell_panel.hide()

func _ensure_attack_sfx_players() -> void:
	if not _scene._attack_sfx_players.is_empty():
		return
	for i in range(BattleScene.ATTACK_SFX_PLAYER_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		_scene.add_child(p)
		_scene._attack_sfx_players.append(p)

func _get_attack_sfx_volume_db(ability: AbilityResource) -> float:
	var scale: float = BattleScene.ATTACK_SFX_VOLUME_SCALE
	if not ability.voice_lines.is_empty():
		scale *= BattleScene.ATTACK_SFX_VOLUME_SCALE_WITH_VOICE
	return ability.attack_sfx_volume_db + linear_to_db(scale)

## Проигрывает ability.attack_sfx (звук удара) — ровно в момент, когда способность
## реально бьёт по цели, а не когда игрок нажал на неё. Небольшой пул AudioStreamPlayer
## (не один) — чтобы быстрые серии ударов (Гнев Бога Грома, Нескончаемый шторм) не
## обрывали звук друг друга. Пока звук не доиграет (с учётом attack_sfx_max_length) —
## бой на паузе, см. BattleScene._adjust_attack_effect_count()/_is_battle_paused().
func _play_attack_sfx(ability: AbilityResource) -> void:
	if ability == null or ability.attack_sfx == null:
		return
	_ensure_attack_sfx_players()
	var player: AudioStreamPlayer = _scene._attack_sfx_players[_scene._next_attack_sfx_player_idx]
	_scene._next_attack_sfx_player_idx = (_scene._next_attack_sfx_player_idx + 1) % _scene._attack_sfx_players.size()
	player.stream = ability.attack_sfx
	player.volume_db = _get_attack_sfx_volume_db(ability)
	player.play()
	var sound_length: float = ability.attack_sfx.get_length()
	var truncated: bool = ability.attack_sfx_max_length > 0.0
	if truncated:
		sound_length = minf(sound_length, ability.attack_sfx_max_length)
	_scene._adjust_attack_effect_count(1)
	# Длина звука — в реальном времени (звук не ускоряется вместе со скоростью боя).
	await RealTimeWait.wait(_scene, sound_length)
	if not is_instance_valid(_scene):
		return
	if truncated and is_instance_valid(player) and player.stream == ability.attack_sfx:
		player.stop()
	_scene._adjust_attack_effect_count(-1)

## Только вспышка (без звука) на визуале target. Каждый вызов создаёт свою независимую
## вспышку, поэтому повторные удары по одной цели и удары по разным целям одновременно
## анимируются отдельно. Пока вспышка не доиграет — бой на паузе.
func _show_attack_flash(ability: AbilityResource, target: Combatant) -> void:
	if ability == null or ability.attack_effect_texture == null or target == null:
		return
	var visual = _field.find_visual_for_unit(target, _scene.hero_visuals)
	if visual == null:
		visual = _field.find_visual_for_unit(target, _scene.enemy_visuals)
	if visual == null or not visual.has_method("show_attack_effect_flash"):
		return
	visual.show_attack_effect_flash(ability.attack_effect_texture, ability.attack_effect_scale)
	_scene._adjust_attack_effect_count(1)
	await RealTimeWait.wait(_scene, BattleScene.ATTACK_FLASH_TOTAL_DURATION)
	if not is_instance_valid(_scene):
		return
	_scene._adjust_attack_effect_count(-1)

## Звук и вспышка обычного одиночного удара.
func _play_attack_effects(ability: AbilityResource, target: Combatant) -> void:
	if ability == null:
		return
	_play_attack_sfx(ability)
	_show_attack_flash(ability, target)
