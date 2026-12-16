extends RefCounted
class_name BattleOutcome

## Конец боя: проверка победы/поражения, синхронизация HP/величия с кампанией, забвение, возврат в миссию.
##
## Выделено из battle_scene.gd. Другие модули боя — только через зависимости, объявленные
## ниже явно; границы логики и экрана проверяет _test/module_dependencies_test.

var _scene: BattleScene
## Состояние партии боя (команды, очередь, раунд, фантазия, счётчики) — Battle/battle_state.gd.
var _state: BattleState:
	get: return _scene.state

# ── Зависимости модуля: объявлены здесь явно, вне этого списка модуль к сцене не обращается.
# Берутся из сцены в момент обращения — бот баланса подменяет модули своими подклассами.
var _events: BattleEvents:
	get: return _scene.events

func _init(owner_scene: BattleScene) -> void:
	_scene = owner_scene

func check_battle_end() -> bool:
	var heroes_alive = false
	var enemies_alive = false
	
	for h in _state.heroes_team:
		if h and h.current_hp > 0:
			heroes_alive = true
			break
			
	for e in _state.enemies_team:
		if e and e.current_hp > 0:
			enemies_alive = true
			break
			
	if not heroes_alive:
		_state.battle_running = false
		_state.waiting_for_player = false
		_state.active_unit = null
		_events.active_highlight_changed.emit()
		if CombatManager.is_mission_battle:
			_events.status_text.emit(Tr.t("Поражение! Миссия провалена. Возврат в главное меню..."))
		else:
			_events.status_text.emit(Tr.t("Поражение! Все герои мертвы. Возврат в главное меню..."))
		_events.add_log(Tr.t("Поражение: все герои мертвы."))
		end_battle(false)
		return true

	if not enemies_alive:
		_state.battle_running = false
		_state.waiting_for_player = false
		_state.active_unit = null
		_events.active_highlight_changed.emit()
		if CombatManager.is_mission_battle:
			_events.status_text.emit(Tr.t("Победа! Все враги повержены. Переход к следующей сцене миссии..."))
		else:
			_events.status_text.emit(Tr.t("Победа! Все враги повержены. Возврат в главное меню..."))
		_events.add_log(Tr.t("Победа: все враги повержены."))
		end_battle(true)
		return true
		
	return false

## Завершает бой: короткая пауза (чтобы игрок увидел результат) и возврат в главное меню.
## Предохранитель _battle_ending гарантирует, что переход запланирован ровно один раз.
func end_battle(victory: bool = false) -> void:
	if _state.battle_ending:
		return
	_state.battle_ending = true
	_sync_campaign_hero_health()
	_sync_mission_hero_majesty()
	if victory:
		_mark_defeated_nemeses()
	# Забвение: боги, погибшие в бою миссии, получают +2.5 усталости.
	if CombatManager.is_mission_battle:
		_apply_death_fading()
	# 2,5 с после последнего удара — время боя: на паузе (доигрывает звук/вспышка
	# последнего удара) не идёт, со скоростью боя ускоряется.
	await _scene.battle_wait(2.5)
	if not _scene.is_inside_tree():
		return
	if CombatManager.is_mission_battle:
		if victory:
			_return_to_mission_after_battle()
		else:
			_return_to_mission_after_defeat()
	else:
		CombatManager.is_mission_battle = false
		_scene.get_tree().change_scene_to_file("res://main_menu.tscn")

## Все боги отряда этого боя по пути .tres: и живые (heroes_team), и павшие (_hero_graveyard).
## heroes_team НЕЛЬЗЯ сопоставлять с CombatManager.battle.heroes по индексу: погибшие из него
## убираются (_compact_team), живые сдвигаются вперёд и меняются местами (толчки, рывки), на
## освободившиеся клетки встают призванные юниты (Валун) — иначе HP/величие одного бога
## записывались другому, а павшие не получали забвения.
func _battle_heroes_by_path() -> Dictionary:
	var out := {}
	for unit in _state.heroes_team + _state.hero_graveyard:
		var hero: Combatant = unit as Combatant
		if hero == null or hero.is_enemy:
			continue
		var hero_path: String = hero.source_resource_path.strip_edges()
		if hero_path == "" or not CombatManager.battle.heroes.has(hero_path):
			continue
		out[hero_path] = hero
	return out

func _sync_campaign_hero_health() -> void:
	var heroes := _battle_heroes_by_path()
	for hero_path in heroes:
		var hero: Combatant = heroes[hero_path]
		CampaignState.gods.set_god_current_hp(hero_path, hero.current_hp, hero.max_hp)

func _sync_mission_hero_majesty() -> void:
	if not CombatManager.is_mission_battle:
		return
	var heroes := _battle_heroes_by_path()
	for hero_path in heroes:
		var hero: Combatant = heroes[hero_path]
		MissionState.set_hero_majesty(hero_path, hero.current_majesty)

## Отмечает побеждённым любого немезида (CharacterResource.is_nemesis), который был
## в команде врагов этого выигранного боя.
func _mark_defeated_nemeses() -> void:
	for enemy_value in _state.enemies_team:
		var enemy: Combatant = enemy_value as Combatant
		if enemy != null and enemy.is_nemesis and enemy.source_resource_path != "":
			CampaignState.nemeses.mark_nemesis_defeated(enemy.source_resource_path)

func _return_to_mission_after_battle() -> void:
	CombatManager.is_mission_battle = false
	_apply_post_battle_outcome_effects()
	if MissionState.advance_after_battle():
		SceneTransition.change_scene_with_fade("res://Missions/mission_scene.tscn")
		return
	# Бой был последним действием миссии — экран победы/наград/статистики покажет
	# сама mission_scene.gd (см. MissionState.pending_mission_end_kind), она же и
	# завершит миссию (CampaignState.complete_mission и т.д.) в _finish_mission().
	MissionState.pending_mission_end_kind = MissionState.MissionEndKind.VICTORY
	SceneTransition.change_scene_with_fade("res://Missions/mission_scene.tscn")

## Постбоевые эффекты ИМЕННО этого боя (см. MissionOutcome.zero_hero_majesty_after_battle /
## restore_hero_hp_to_pre_battle_after_battle, mission_scene.gd::_arm_post_battle_effects) —
## только при победе (вызывается из _return_to_mission_after_battle), до перехода на next_scene.
## Отдельная функция — чтобы её можно было проверить без реального перехода на сцену миссии.
func _apply_post_battle_outcome_effects() -> void:
	if CombatManager.battle.zero_hero_majesty_after:
		for hero_path_value in CombatManager.battle.heroes:
			var hero_path: String = str(hero_path_value).strip_edges()
			if hero_path != "":
				MissionState.set_hero_majesty(hero_path, 0)
		CombatManager.battle.zero_hero_majesty_after = false
	if CombatManager.battle.restore_hero_hp_after:
		for hero_path_value in CombatManager.battle.heroes:
			var hero_path: String = str(hero_path_value).strip_edges()
			if hero_path == "" or CampaignState.gods.is_god_dead(hero_path):
				continue
			if CombatManager.battle.hero_hp_snapshot.has(hero_path):
				CampaignState.gods.set_god_current_hp(hero_path, int(CombatManager.battle.hero_hp_snapshot[hero_path]))
		CombatManager.battle.restore_hero_hp_after = false
		CombatManager.battle.hero_hp_snapshot = {}

## Поражение в бою миссии: дальше сцены миссии не идут, независимо от того, был ли
## у боя next_scene_after_battle — экран поражения/наград/статистики покажет
## mission_scene.gd (см. MissionState.pending_mission_end_kind).
func _return_to_mission_after_defeat() -> void:
	CombatManager.is_mission_battle = false
	_clear_post_battle_outcome_effects()
	MissionState.pending_mission_end_kind = MissionState.MissionEndKind.DEFEAT
	SceneTransition.change_scene_with_fade("res://Missions/mission_scene.tscn")

## Поражение не должно оставлять постбоевые эффекты ИМЕННО ЭТОГО боя (см.
## _apply_post_battle_outcome_effects()) взведёнными — они относились к бою, который
## теперь уже никогда не "выиграется". Отдельная функция — чтобы её можно было
## проверить без реального перехода на сцену миссии.
func _clear_post_battle_outcome_effects() -> void:
	MissionState.next_scene_after_battle = null
	CombatManager.battle.zero_hero_majesty_after = false
	CombatManager.battle.restore_hero_hp_after = false
	CombatManager.battle.hero_hp_snapshot = {}

## Начисляет ровно 2 полных уровня забвения каждому богу, погибшему в текущем
## бою миссии, и в ЛЮБОМ случае делает его недоступным до конца этой миссии
## (CombatManager.mission_dead_heroes — несмотря на название, функционально это
## список "не участвует в ОСТАВШИХСЯ боях текущей миссии", читается везде, где
## собирается отряд на следующий бой — mission_scene.gd/battle_setup.gd).
## Если добавленное забвение НЕ привело к окончательной смерти (5.0 — is_dead),
## бог всё равно восстанавливает здоровье (чтобы не висеть "недобитым" до конца
## кампании) — но в следующих боях ЭТОЙ миссии участвовать уже не будет, только
## со следующей миссии. Если же добило до 5.0 — окончательно погиб, недоступен
## и в будущих миссиях тоже (CampaignState.gods.is_god_dead()), пока не воскрешён
## отдельной механикой.
## Хранится ИСКЛЮЧИТЕЛЬНО в CampaignState (GodState, см.
## CampaignState.gods.add_god_forgetting) — то же хранилище, что и SaveSystem, а не запись
## поверх исходного .tres бога: тот файл — общий шаблон для ВСЕХ партий этого бога
## в игре, и `ResourceSaver.save()` в экспортированной сборке по res:// либо не
## сработает (packed pck на большинстве платформ доступен только на чтение), либо в
## редакторе необратимо испортит сам ассет забвением одной случайной партии.
func _apply_death_fading() -> void:
	var heroes := _battle_heroes_by_path()
	for hero_path in heroes:
		var hero: Combatant = heroes[hero_path]
		if hero.current_hp > 0 or CampaignState.gods.is_god_dead(hero_path):
			continue
		var state: GodState = CampaignState.gods.add_god_forgetting(hero_path, 2.0)
		MissionState.add_hero_forgetting_gained(hero_path, 2.0)
		var is_dead: bool = state.is_dead
		if not CombatManager.mission_dead_heroes.has(hero_path):
			CombatManager.mission_dead_heroes.append(hero_path)
		# Расходуемые артефакты сгорают сразу при смерти владельца в миссии.
		for item_name in CampaignState.consume_single_mission_items(hero_path):
			_events.add_log(Tr.t("%s: «%s» сгорает вместе с гибелью владельца.") % [hero.unit_name, item_name])
		if not is_dead:
			CampaignState.gods.set_god_current_hp(hero_path, CampaignState.gods.get_god_max_hp(hero_path))
		print("[Смерть] %s → забвение %.1f%s" % [
			hero.unit_name, state.forgetting_level,
			Tr.t(" (МЁРТВ)") if is_dead else ""
		])

## _dispel_effects/_dispel_stat_debuffs перенесены в battle_effects.gd
## (см. effects._dispel_effects()/effects._dispel_stat_debuffs()).
