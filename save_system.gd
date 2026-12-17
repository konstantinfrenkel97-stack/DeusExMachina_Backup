extends Node
## Автозагружаемый синглтон (SaveSystem).
## Сохраняет и загружает состояние кампании в формате JSON.
## Файлы сохранений хранятся в user://saves/.
##
## Сохраняемое состояние:
## SaveSystem только собирает файл из разделов и разбирает его обратно; что сохраняет каждый
## модуль — решает сам модуль (to_save_dict / from_save_dict):
##   "campaign" — CampaignState.to_save_dict()   (поля SAVED_FIELDS, валюты, страницы, баффы)
##   "mission"  — CombatManager.to_save_dict() + MissionState.to_save_dict()
##   "gods"     — CampaignState.gods.to_save_dict()
## Пути к ресурсам в файл не пишутся: SaveRefs заменяет их на id ресурса («id:odin») или uid,
## при загрузке — обратно на текущий путь (версия 9).

const SAVE_DIR := "user://saves/"
const SAVE_EXTENSION := ".json"
## Запись идёт во временный файл «<слот>.json.tmp»; только когда он целиком записан и
## читается как JSON, прежнее сохранение становится «<слот>.json.bak», а временный файл —
## основным. Обрыв записи (вылет, выключение) портит только .tmp; если основной файл всё же
## испорчен или пропал, загрузка берёт .bak.
const TMP_SUFFIX := ".tmp"
const BACKUP_SUFFIX := ".bak"
const SAVE_VERSION := 9


# ════════════════════════════════════════════════════════════
#  Публичный API
# ════════════════════════════════════════════════════════════

## Сохраняет текущее состояние игры в указанный слот.
func save_game(slot_name: String) -> bool:
	_ensure_dir()
	var safe_name := _sanitize_slot_name(slot_name)
	if safe_name == "":
		push_error("SaveSystem: пустое имя слота")
		return false
	var data := _collect_state()
	var path := SAVE_DIR + safe_name + SAVE_EXTENSION
	return _write_atomic(path, JSON.stringify(data, "\t"))


## Записывает text в path через временный файл; прежняя версия остаётся в path.bak.
func _write_atomic(path: String, text: String) -> bool:
	var tmp_path := path + TMP_SUFFIX
	var bak_path := path + BACKUP_SUFFIX
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveSystem: не удалось открыть файл для записи: " + tmp_path)
		return false
	file.store_string(text)
	file.flush()
	var write_error := file.get_error()
	file.close()
	# Проверка: временный файл целиком на диске (text — результат JSON.stringify, он всегда
	# валидный JSON, повторно разбирать его незачем).
	if write_error != OK or FileAccess.get_file_as_string(tmp_path) != text:
		push_error("SaveSystem: запись сохранения не удалась (%s), прежнее сохранение не тронуто." % error_string(write_error))
		DirAccess.remove_absolute(tmp_path)
		return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(bak_path)
		var bak_err := DirAccess.rename_absolute(path, bak_path)
		if bak_err != OK:
			push_error("SaveSystem: не удалось сохранить прежнюю версию в .bak: " + error_string(bak_err))
			DirAccess.remove_absolute(tmp_path)
			return false
	var err := DirAccess.rename_absolute(tmp_path, path)
	if err != OK:
		push_error("SaveSystem: не удалось заменить сохранение: " + error_string(err))
		return false
	return true


## Загружает состояние игры из указанного слота.
func load_game(slot_name: String) -> bool:
	_read_skipped = []
	var data: Variant = _read_save(_sanitize_slot_name(slot_name))
	if data == null:
		push_error("SaveSystem: не удалось прочитать сохранение: " + slot_name)
		return false
	_apply_state(data)
	skipped_on_last_load = _read_skipped
	return true


## Ссылки последней загрузки, которые не разрешились (ресурс удалён из игры) и пропущены.
## Экран кампании после загрузки один раз сообщает об этом игроку и очищает список.
var skipped_on_last_load: Array[String] = []
var _read_skipped: Array[String] = []


## Название слота для показа: имя файла автосохранения переводится, имя, данное игроком, —
## как есть.
func slot_display_name(slot: String) -> String:
	return Tr.t(slot) if slot == CampaignState.AUTOSAVE_SLOT_NAME else slot


## Возвращает список сохранений с метаданными.
## Каждый элемент: { "slot": String, "timestamp": String, "gods_count": int }
func get_save_slots() -> Array:
	var result: Array = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return result
	# Слот — по основному файлу или, если его нет (сбой между переименованиями), по .bak.
	var slots: Array[String] = []
	for file_name in dir.get_files():
		var slot := ""
		if file_name.ends_with(SAVE_EXTENSION):
			slot = file_name.trim_suffix(SAVE_EXTENSION)
		elif file_name.ends_with(SAVE_EXTENSION + BACKUP_SUFFIX):
			slot = file_name.trim_suffix(SAVE_EXTENSION + BACKUP_SUFFIX)
		if slot != "" and not slots.has(slot):
			slots.append(slot)
	for slot in slots:
		var data: Variant = _read_save(slot)
		if data is Dictionary:
			result.append({
				"slot": slot,
				"timestamp": data.get("timestamp", "—"),
				"gods_count": data.get("campaign", {}).get("available_gods", []).size()
			})
	result.sort_custom(func(a, b): return a["timestamp"] > b["timestamp"])
	return result


## Проверяет, есть ли хотя бы одно сохранение.
func has_saves() -> bool:
	return get_save_slots().size() > 0


## Удаляет сохранение.
func delete_save(slot_name: String) -> void:
	var path := SAVE_DIR + _sanitize_slot_name(slot_name) + SAVE_EXTENSION
	for p in [path, path + BACKUP_SUFFIX, path + TMP_SUFFIX]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


# ════════════════════════════════════════════════════════════
#  Внутренняя логика
# ════════════════════════════════════════════════════════════

## Собирает всё состояние игры в словарь для сериализации.
func _collect_state() -> Dictionary:
	var mission := CombatManager.to_save_dict()
	mission.merge(MissionState.to_save_dict())
	var data := {
		"campaign": CampaignState.to_save_dict(),
		"mission": mission,
		"gods": CampaignState.gods.to_save_dict(),
	}
	data = SaveRefs.encode(data)
	data["version"] = SAVE_VERSION
	data["timestamp"] = Time.get_datetime_string_from_system(false, true)
	return data


## Применяет загруженное (уже мигрированное и раскодированное) состояние к модулям.
func _apply_state(data: Dictionary) -> void:
	CampaignState.gods.clear_god_states()
	CampaignState.currencies.reset_currency_amounts()
	CampaignState.from_save_dict(_section(data, "campaign"))
	var mission := _section(data, "mission")
	CombatManager.from_save_dict(mission)
	MissionState.from_save_dict(mission)
	CampaignState.gods.from_save_dict(_section(data, "gods"))


static func _section(data: Dictionary, key: String) -> Dictionary:
	var v: Variant = data.get(key, {})
	return v if v is Dictionary else {}


## Читает и парсит файл сохранения; если основной файл пропал или испорчен — его .bak.
func _read_save(slot_name: String) -> Variant:
	var path := SAVE_DIR + slot_name + SAVE_EXTENSION
	var data: Variant = _read_save_file(path)
	if data == null:
		data = _read_save_file(path + BACKUP_SUFFIX)
		if data != null:
			push_warning("SaveSystem: сохранение «%s» повреждено или отсутствует — загружена предыдущая версия (.bak)." % slot_name)
	return data


func _read_save_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("SaveSystem: ошибка парсинга JSON в " + path + ": " + json.get_error_message())
		return null
	var migrated: Variant = _migrate_save_data(json.data)
	if migrated == null:
		return null
	var decoded := SaveRefs.decode(migrated)
	_read_skipped = decoded.unresolved
	return decoded.data


## Создаёт директорию для сохранений, если её нет.
func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


## Очищает имя слота: убирает недопустимые символы для файловой системы.
func _sanitize_slot_name(slot_name: String) -> String:
	var safe := slot_name.strip_edges()
	# Заменяем недопустимые символы на подчёркивание.
	safe = safe.replace("/", "_").replace("\\", "_").replace(":", "_")
	safe = safe.replace("*", "_").replace("?", "_").replace("\"", "_")
	safe = safe.replace("<", "_").replace(">", "_").replace("|", "_")
	return safe


func _migrate_save_data(data: Variant) -> Variant:
	if not (data is Dictionary):
		return null
	var normalized: Dictionary = data.duplicate(true)
	var version := int(normalized.get("version", 1))
	if version > SAVE_VERSION:
		push_error("SaveSystem: сохранение версии %d новее текущей версии %d." % [version, SAVE_VERSION])
		return null
	if version < 2:
		normalized["version"] = 2
		var campaign: Dictionary = normalized.get("campaign", {})
		if not campaign.has("currencies"):
			campaign["currencies"] = {}
		normalized["campaign"] = campaign
	if version < 3:
		normalized["version"] = 3
	if version < 4:
		normalized["version"] = 4
		var campaign4: Dictionary = normalized.get("campaign", {})
		if not campaign4.has("permanent_god_buffs"):
			campaign4["permanent_god_buffs"] = {}
		normalized["campaign"] = campaign4
	if version < 5:
		# папки переименованы (Peaks→Mountains, Depth→Depths, Hellheim→Helheim,
		# пробелы в именах → «_», battle_scene перенесён в Battle/, tests/ → _test/).
		# Сохранения хранят res://-пути богов/миссий/предметов — переводим их на новые.
		normalized["version"] = 5
		normalized = _rewrite_moved_paths(normalized)
	if version < 6:
		# восемь bool-флагов сюжета/подсказок → множество milestones.
		normalized["version"] = 6
		var campaign6: Dictionary = normalized.get("campaign", {})
		var ids: Array = []
		for id in CampaignState.MILESTONES:
			if bool(campaign6.get(id, false)):
				ids.append(id)
			campaign6.erase(id)
		campaign6["milestones"] = ids
		normalized["campaign"] = campaign6
	if version < 7:
		# открытые двери хранились русскими названиями
		# локаций («Хельхейм») — теперь постоянными id (helheim), см. Scripts/locations.gd.
		normalized["version"] = 7
		var campaign7: Dictionary = normalized.get("campaign", {})
		var opened: Array = []
		for name in campaign7.get("opened_locations", []):
			var id := Locations.id_from_legacy_name(str(name))
			if id == "":
				push_warning("SaveSystem: неизвестная локация в сохранении: " + str(name))
			elif not opened.has(id):
				opened.append(id)
		campaign7["opened_locations"] = opened
		normalized["campaign"] = campaign7
	if version < 8:
		# Постоянный дебафф точности врагов хранился по русскому имени врага («Кобольд») —
		# теперь по неизменяемому id ресурса (kobold), см. GameRegistry.
		normalized["version"] = 8
		var campaign8: Dictionary = normalized.get("campaign", {})
		var by_id: Dictionary = {}
		var old_debuffs: Variant = campaign8.get("permanent_enemy_accuracy_debuffs", {})
		if old_debuffs is Dictionary:
			for key in old_debuffs:
				var unit_id := _character_id_from_legacy_name(str(key))
				if unit_id == &"":
					push_warning("SaveSystem: неизвестный враг в сохранении: " + str(key))
					continue
				by_id[String(unit_id)] = int(by_id.get(String(unit_id), 0)) + int(old_debuffs[key])
		campaign8["permanent_enemy_accuracy_debuffs"] = by_id
		normalized["campaign"] = campaign8
	if version < 9:
		# Пути res:// заменены постоянными ссылками (SaveRefs: «id:…» или uid). Старые пути
		# в файле остаются читаемыми как есть — decode() их не трогает, — так что миграции
		# данных не нужно; при следующем сохранении файл запишется уже со ссылками.
		normalized["version"] = 9
	return normalized


## Старое (до версии 8) имя бойца в сохранении → id ресурса. Уже id — возвращается как есть.
static func _character_id_from_legacy_name(name: String) -> StringName:
	if GameRegistry.kind_of(StringName(name)) == &"character":
		return StringName(name)
	for id in GameRegistry.ids_of_kind(&"character"):
		var res := GameRegistry.get_resource(id) as CharacterResource
		if res != null and res.unit_name_ru == name:
			return id
	return &""


## Старые → новые префиксы путей. Старые пути собраны из частей
## специально: скрипт переноса файлов заменяет пути во всех файлах проекта, и цельная
## строка старого пути здесь тоже была бы заменена — миграция перестала бы работать.
static func _moved_path_prefixes() -> Array:
	var r := "res:/" + "/"
	return [
		[r + "Missions/" + "Peaks/", r + "Missions/Mountains/"],
		[r + "Missions/" + "Depth/", r + "Missions/Depths/"],
		[r + "Missions/Marsh/" + "welcome_to_swamp.tres", r + "Missions/Marsh/welcome_to_marsh.tres"],
		[r + "Enemies/Sky/" + "Peaks/", r + "Enemies/Sky/Mountains/"],
		[r + "Enemies/Sea/" + "Depth/", r + "Enemies/Sea/Depths/"],
		[r + "Enemies/Dungeon/" + "Hellheim/", r + "Enemies/Dungeon/Helheim/"],
		[r + "Nemesis/Sky/" + "Peaks/", r + "Nemesis/Sky/Mountains/"],
		[r + "Nemesis/Sea/" + "Depth/", r + "Nemesis/Sea/Depths/"],
		[r + "Scenes/" + "DepthScenes/", r + "Scenes/DepthsScenes/"],
		[r + "Mission_choice_background" + " - White/", r + "Mission_choice_background_White/"],
		[r + "Nemesis/Sea/Islands/Yamatano" + " Orochi/", r + "Nemesis/Sea/Islands/Yamatano_Orochi/"],
		[r + "Enemies/Sky/Clouds/Golden" + " Valkerie/", r + "Enemies/Sky/Clouds/Golden_Valkerie/"],
		[r + "Enemies/Sky/Clouds/Silver" + " Valkerie/", r + "Enemies/Sky/Clouds/Silver_Valkerie/"],
		[r + "battle" + "_scene.tscn", r + "Battle/battle_scene.tscn"],
		[r + "battle" + "_scene.gd", r + "Battle/battle_scene.gd"],
		[r + "tests" + "/", r + "_test/"],
	]


static func _rewrite_moved_path_string(s: String) -> String:
	if not s.begins_with("res:/" + "/"):
		return s
	for pair in _moved_path_prefixes():
		if s.begins_with(pair[0]):
			return pair[1] + s.substr(str(pair[0]).length())
	return s


## Рекурсивно проходит по словарям/массивам сохранения и переписывает и значения, и ключи.
static func _rewrite_moved_paths(v: Variant) -> Variant:
	if v is String:
		return _rewrite_moved_path_string(v)
	if v is Array:
		var out_arr: Array = []
		for item in v:
			out_arr.append(_rewrite_moved_paths(item))
		return out_arr
	if v is Dictionary:
		var out_dict: Dictionary = {}
		for key in v.keys():
			var new_key: Variant = _rewrite_moved_paths(key) if key is String else key
			out_dict[new_key] = _rewrite_moved_paths(v[key])
		return out_dict
	return v
