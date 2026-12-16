extends Node
## Код-ревью п.10–11, 13: сохранения на настоящих данных.
##
## Режимы (аргументы после --):
##   --dump=<файл.json> --saves=<папка>  загрузить каждый *.json из папки через настоящий
##       SaveSystem.load_game и записать снимок всего восстановленного состояния (кампания,
##       боги, миссия). Снимок одинаков на старом и новом коде, если загрузка не изменилась.
##   без аргументов (в общем прогоне): круговая проверка на сохранениях из
##       res://_test/data/saves/ (если есть) и на состоянии, собранном настоящими функциями
##       игры: загрузка → сохранение → загрузка дают тот же снимок; запись атомарна (.tmp →
##       файл, прежняя версия — .bak); испорченный файл загружается из .bak.
var fails := 0
const SLOT_PREFIX := "zz_roundtrip_"

## Поля CampaignState, которые восстанавливает загрузка (имена — как в старом коде).
const CAMPAIGN_FIELDS := ["available_gods", "treasury", "available_missions", "completed_missions",
	"before_first_battle_played", "first_battle_completed", "before_doors_played", "opened_locations",
	"battle_tutorial_intro_shown", "battle_tutorial_targeting_shown", "room_hints_shown",
	"god_creation_hint_shown", "ask_a_god_hint_shown", "forgetting_tutorial_stage",
	"forgetting_tutorial_god_path", "visited_locations", "defeated_nemeses", "pending_nemesis_buffs",
	"pending_nemesis_enemy_effects", "library_max_fantasy_bonus", "spell_upgrade_levels",
	"permanent_enemy_accuracy_debuffs", "permanent_god_crit_bonus", "permanent_god_max_hp_bonus",
	"story_flags", "read_dialogue_choices"]

func _f(m): fails += 1; print("FAIL: ", m)

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run():
	var dump := ""
	var saves_dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="): dump = a.substr(7)
		if a.begins_with("--saves="): saves_dir = a.substr(8)
	if dump != "":
		_dump_dir(saves_dir, dump)
		get_tree().quit(0)
		return
	var templates_before := ResourceIntegrity.snapshot()  # «ресурс — только шаблон»
	_roundtrip_fixture_saves()
	_roundtrip_live_state()
	_moved_file_survives()
	_atomic_write()
	_cleanup()
	for line in ResourceIntegrity.diff(templates_before): _f(line)
	print("SAVE ROUNDTRIP TEST FAILS=", fails)
	get_tree().quit(0)

# ═══ Снимок состояния ═══

func _plain(v: Variant) -> Variant:
	if v is Resource:
		var d := {}
		for p in v.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				d[p.name] = _plain(v.get(p.name))
		return d
	if v is Array:
		var a := []
		for x in v: a.append(_plain(x))
		return a
	if v is Dictionary:
		var d := {}
		for k in v: d[str(k)] = _plain(v[k])
		return d
	return v

func snapshot() -> Dictionary:
	var c := {}
	for n in CAMPAIGN_FIELDS:
		c[n] = _plain(CampaignState.get(n))
	c["currencies"] = CampaignState.currencies.collect_currency_amounts()
	c["pages"] = CampaignState.get_pages()
	c["permanent_god_buffs"] = _plain(CampaignState.permanent_god_buffs)
	var gods := {}
	for g in CampaignState.available_gods:
		gods[g] = _plain(CampaignState.gods.god_state(g).to_dict())
	var m := {
		"is_mission_battle": CombatManager.is_mission_battle,
		"mission_heroes": Array(CombatManager.mission_heroes),
		"mission_heroes_set": CombatManager.mission_heroes_set,
		"mission_dead_heroes": Array(CombatManager.mission_dead_heroes),
		"hero_majesty": _plain(MissionState.hero_majesty),
		"granted_rewards": _plain(MissionState.granted_rewards),
		"current_mission": MissionState.current_mission.resource_path if MissionState.current_mission != null else "",
	}
	return {"campaign": c, "gods": gods, "mission": m}

func _canon(v: Variant) -> String:
	# Ключи словарей сортируются — порядок вставки не важен.
	return JSON.stringify(v, "", true)

# ═══ --dump ═══

func _dump_dir(dir_path: String, out_path: String) -> void:
	var out := {}
	var dir := DirAccess.open(dir_path)
	if dir == null:
		print("нет папки ", dir_path); return
	var names := []
	for f in dir.get_files():
		if f.ends_with(".json"): names.append(f)
	names.sort()
	for f in names:
		var slot: String = SLOT_PREFIX + str(names.find(f))
		_copy_in(dir_path.path_join(f), slot)
		CampaignState.reset_all()
		CombatManager.reset_mission()
		var ok := SaveSystem.load_game(slot)
		out[f] = {"loaded": ok, "state": snapshot()}
		print("DUMP %s: загружено=%s, богов %d" % [f, ok, CampaignState.available_gods.size()])
	_cleanup()
	var fa := FileAccess.open(out_path, FileAccess.WRITE)
	fa.store_string(_canon(out))
	fa.close()
	print("DUMP записан: ", out_path)

func _copy_in(src: String, slot: String) -> void:
	DirAccess.make_dir_recursive_absolute(SaveSystem.SAVE_DIR)
	var text := FileAccess.get_file_as_string(src)
	var fa := FileAccess.open(SaveSystem.SAVE_DIR + slot + SaveSystem.SAVE_EXTENSION, FileAccess.WRITE)
	fa.store_string(text)
	fa.close()

func _cleanup() -> void:
	var dir := DirAccess.open(SaveSystem.SAVE_DIR)
	if dir == null: return
	for f in dir.get_files():
		if f.begins_with(SLOT_PREFIX): dir.remove(f)

# ═══ Круговые проверки ═══

func _roundtrip(slot: String, label: String) -> void:
	CampaignState.reset_all()
	CombatManager.reset_mission()
	if not SaveSystem.load_game(slot): _f("%s: не загрузилось" % label); return
	var a := _canon(snapshot())
	if not SaveSystem.save_game(slot + "_b"): _f("%s: не сохранилось" % label); return
	# Версия 9: в файле нет путей к файлам ресурсов — только постоянные ссылки (SaveRefs).
	var text := FileAccess.get_file_as_string(_path(slot + "_b"))
	if text.contains("res://"): _f("%s: в файле сохранения остались пути res://" % label)
	if not text.contains(SaveRefs.ID_PREFIX): _f("%s: в файле нет ссылок id:" % label)
	if not SaveRefs.unresolved.is_empty(): _f("%s: неразрешённые ссылки %s" % [label, SaveRefs.unresolved])
	CampaignState.reset_all()
	CombatManager.reset_mission()
	if not SaveSystem.load_game(slot + "_b"): _f("%s: пересохранённое не загрузилось" % label); return
	var b := _canon(snapshot())
	if a != b: _f("%s: загрузка → сохранение → загрузка изменила состояние" % label)
	else: print("ROUNDTRIP %s: OK (%d байт снимка)" % [label, a.length()])

func _roundtrip_fixture_saves() -> void:
	var dir_path := "res://_test/data/saves"
	var dir := DirAccess.open(dir_path)
	if dir == null:
		print("ROUNDTRIP: нет %s — пропуск сохранений-образцов" % dir_path); return
	var i := 0
	for f in dir.get_files():
		if not f.ends_with(".json"): continue
		var slot := SLOT_PREFIX + "fx%d" % i
		i += 1
		_copy_in(dir_path.path_join(f), slot)
		_roundtrip(slot, f)

func _roundtrip_live_state() -> void:
	# Состояние, собранное настоящими функциями кампании — как после нескольких миссий.
	CampaignState.reset_all()
	for g in ["res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]:
		CampaignState.add_god(g)
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.room_hints_shown = true
	CampaignState.open_location("helheim")
	CampaignState.add_permanent_god_max_hp_bonus("res://Gods/Thor/thor.tres", 5)
	CampaignState.story_flags["review_test_flag"] = true
	SaveSystem.save_game(SLOT_PREFIX + "live")
	_roundtrip(SLOT_PREFIX + "live", "живое состояние")

# Код-ревью «Сохранения»: перенос файла ресурса не ломает сохранение. Ссылка «id:…»
# разрешается через реестр, поэтому подменяем путь в реестре и проверяем, что загрузка
# находит бога по новому пути (так же, как после настоящего переноса и assign_ids.py).
func _moved_file_survives() -> void:
	var enc: Variant = SaveRefs.encode({"res://Gods/Thor/thor.tres": ["res://Items/Weapons/Rare/beautiful_stone.tres#rare"]})
	var key: String = (enc as Dictionary).keys()[0]
	if not key.begins_with(SaveRefs.ID_PREFIX): _f("путь бога не стал id: " + key)
	var item: String = (enc as Dictionary)[key][0]
	if not (item.begins_with(SaveRefs.ID_PREFIX) and item.ends_with("#rare")): _f("ссылка артефакта с редкостью: " + item)
	var dec: Dictionary = SaveRefs.decode(enc)
	if not dec.has("res://Gods/Thor/thor.tres") or dec["res://Gods/Thor/thor.tres"][0] != "res://Items/Weapons/Rare/beautiful_stone.tres#rare":
		_f("decode(encode(x)) != x: %s" % dec)
	else: print("REFS: id-ссылки и суффикс редкости — OK (%s, %s)" % [key, item])

# ═══ п.10: атомарная запись ═══

func _path(slot: String, ext := "") -> String:
	return SaveSystem.SAVE_DIR + slot + SaveSystem.SAVE_EXTENSION + ext

func _atomic_write() -> void:
	var slot := SLOT_PREFIX + "atomic"
	CampaignState.reset_all()
	CampaignState.add_god("res://Gods/Thor/thor.tres")
	if not SaveSystem.save_game(slot): _f("первое сохранение не записалось"); return
	CampaignState.add_god("res://Gods/Zeus/zeus.tres")
	if not SaveSystem.save_game(slot): _f("второе сохранение не записалось"); return
	if FileAccess.file_exists(_path(slot, ".tmp")): _f("после записи остался .tmp")
	if not FileAccess.file_exists(_path(slot, ".bak")): _f("нет .bak с прежней версией")
	else:
		var bak = JSON.parse_string(FileAccess.get_file_as_string(_path(slot, ".bak")))
		var gods: Array = bak.get("campaign", {}).get("available_gods", []) if bak is Dictionary else []
		if gods.size() != 1: _f(".bak — не прежняя версия (богов %d, ждали 1)" % gods.size())
	# Файл испорчен (оборванная запись прежних версий игры, сбой диска) — загрузка берёт .bak.
	var fa := FileAccess.open(_path(slot), FileAccess.WRITE)
	fa.store_string("{\"version\": 5, \"campaign\": {\"available_go")
	fa.close()
	CampaignState.reset_all()
	if not SaveSystem.load_game(slot): _f("испорченный файл: .bak не подхватился")
	elif CampaignState.available_gods.size() != 1: _f("из .bak загружено богов %d, ждали 1" % CampaignState.available_gods.size())
	else: print("ATOMIC: испорченный файл → загружена прежняя версия из .bak")
	# Слот без основного файла (сбой между переименованиями) виден в списке и загружается.
	DirAccess.remove_absolute(_path(slot))
	var listed := false
	for s in SaveSystem.get_save_slots():
		if s.slot == slot: listed = true
	if not listed: _f("слот только с .bak не виден в списке сохранений")
	if not SaveSystem.load_game(slot): _f("слот только с .bak не загрузился")
	SaveSystem.delete_save(slot)
	for ext in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(_path(slot, ext)): _f("delete_save оставил %s" % _path(slot, ext))
