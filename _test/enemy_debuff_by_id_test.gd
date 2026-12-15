extends Node
## Постоянный штраф к точности врага хранится по id врага (kobold), а не по имени: игра
## ведёт себя одинаково на любом языке.
##
## Настоящий путь, игра на английском: миссия Тоннелей 2 → сцена «Землетрясение»
## (earth_tremor.tres) → настоящие кнопки выбора в mission_scene, пока не выпадет исход со
## штрафом Кобольду. Затем язык переключается на испанский и в настоящем бою в Тоннелях
## проверяется, что у Кобольда точность снижена. Плюс перевод старого сохранения
## (ключ «Кобольд») на id.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

const MISSION := "res://Missions/Tunnels/tunnels_mission_2.tres"
const SCENE := "res://Scenes/TunnelsScenes/earth_tremor.tres"
const KOBOLD := "res://Enemies/Dungeon/Tunnels/Kobold/kobold.tres"

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run():
	Localization.set_language("en")
	var squad: Array[String] = ["res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Loki/Loki.tres"]
	var debuff := 0
	for attempt in 12:
		CampaignState.reset_all()
		for g in squad: CampaignState.add_god(g)
		CombatManager.reset_mission()
		CombatManager.mission_heroes = squad.duplicate(); CombatManager.mission_heroes_set = true
		MissionState.start_mission(load(MISSION), squad)
		MissionState.current_scene = load(SCENE)
		get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
		var tw := Time.get_ticks_msec()
		while Time.get_ticks_msec() - tw < 8000:
			await get_tree().process_frame
			var c0 = get_tree().current_scene
			if c0 != null and c0.scene_file_path.ends_with("mission_scene.tscn") and c0.choices_container.get_child_count() > 0: break
		for k in 3: await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs == null or not cs.scene_file_path.ends_with("mission_scene.tscn"):
			_f("экран миссии не открылся"); break
		var buttons: Array = cs.choices_container.get_children().filter(func(b): return b is Button and not b.disabled)
		var btn: Button = buttons[attempt % buttons.size()]
		print("попытка %d: «%s»" % [attempt + 1, btn.text])
		btn.pressed.emit()
		for k in 6: await get_tree().process_frame
		# «Продолжить» под исходом — им игра применяет награды и эффекты исхода.
		cs = get_tree().current_scene
		if cs != null and cs.scene_file_path.ends_with("mission_scene.tscn"):
			for b in cs.choices_container.get_children():
				if b is Button and not b.disabled:
					b.pressed.emit(); break
		for k in 60: await get_tree().process_frame  # исход мог отправить в бой — дать сцене загрузиться
		var after = get_tree().current_scene
		print("  после «Продолжить»: ", after.scene_file_path.get_file() if after else "нет сцены")
		if CampaignState.permanent_enemy_accuracy_debuffs.size() > 0:
			print("  штрафы после исхода: ", CampaignState.permanent_enemy_accuracy_debuffs)
			if CampaignState.permanent_enemy_accuracy_debuffs.keys() != ["kobold"]:
				_f("штраф записан не по id: %s" % CampaignState.permanent_enemy_accuracy_debuffs)
			debuff = CampaignState.permanent_enemy_accuracy_debuff(&"kobold")
			break
	if debuff == 0:
		_f("за 12 попыток не выпал исход со штрафом Кобольду")
	else:
		await _battle_check(debuff)
	_migration_check()
	Localization.set_language("ru")
	print("ENEMY DEBUFF BY ID TEST FAILS=%d" % fails)
	get_tree().quit(fails)


## Настоящий бой в Тоннелях на испанском: точность Кобольда снижена на debuff.
func _battle_check(debuff: int) -> void:
	Localization.set_language("es")
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.first_battle_completed = true
	var heroes: Array[String] = ["res://Gods/Thor/thor.tres", "", "", ""]
	CombatManager.battle.heroes = heroes
	var es: Array[String] = [KOBOLD, KOBOLD, "", ""]
	CombatManager.battle.enemies = es
	load("res://battle_setup.gd").apply_location_to_combat_manager("tunnels")
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	for k in 60: await get_tree().process_frame
	var scn = get_tree().current_scene
	scn.state.battle_running = false
	var base := (load(KOBOLD) as CharacterResource).accuracy
	for e in scn.state.enemies_team:
		if e == null: continue
		print("  %s (id %s): точность %d, в ресурсе %d" % [e.unit_name, e.unit_id, e.accuracy, base])
		if e.accuracy != base + debuff:
			_f("у Кобольда точность %d, ожидалось %d" % [e.accuracy, base + debuff])


## Старое сохранение (до версии 8) хранило штраф по русскому имени.
func _migration_check() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://_test/data/saves/owner_autosave_v5.json"))
	data["campaign"]["permanent_enemy_accuracy_debuffs"] = {"Кобольд": -3}  # подставлено для проверки
	var migrated: Dictionary = SaveSystem._migrate_save_data(data)
	var got = migrated["campaign"]["permanent_enemy_accuracy_debuffs"]
	print("  миграция: {\"Кобольд\": -3} → ", got, ", версия ", migrated["version"])
	if got != {"kobold": -3}: _f("миграция штрафа: %s" % got)
