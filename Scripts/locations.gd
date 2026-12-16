class_name Locations

## Локации: доступ к ресурсам Locations/<id>.tres (LocationResource) — единственному
## источнику данных о локации (название, фоны, двери, музыка, папки врагов, миссии, хозяин).
##
## В коде id локации пишется только константой отсюда (Locations.GARDEN), а не строкой:
## опечатка — ошибка компиляции, а language_independence_test ищет строковые id в коде.

const HELHEIM := &"helheim"
const HELL := &"hell"
const TUNNELS := &"tunnels"
const CLOUDS := &"clouds"
const STARS := &"stars"
const MOUNTAINS := &"mountains"
const ARENA := &"arena"
const CASTLE := &"castle"
const DESERT := &"desert"
const DEPTHS := &"depths"
const ISLAND := &"island"
const SHIPS := &"ships"
const JUNGLE := &"jungle"
const GARDEN := &"garden"
const SWAMP := &"swamp"
## Особая локация «Книга» (стартовая битва) — нет двери и нет в списке выбора боя.
const BOOK := &"book"

static var _all: Array[LocationResource] = []


## Локация по id; null — нет такой.
static func find(id: StringName) -> LocationResource:
	if id == &"" or GameRegistry.kind_of(id) != &"location":
		return null
	return GameRegistry.get_resource(id) as LocationResource


static func exists(id: StringName) -> bool:
	return find(id) != null


## Все локации (вместе с особыми), по порядку списка выбора боя.
static func all() -> Array[LocationResource]:
	if _all.is_empty():
		for id in GameRegistry.ids_of_kind(&"location"):
			var loc := find(id)
			if loc != null:
				_all.append(loc)
		_all.sort_custom(func(a: LocationResource, b: LocationResource) -> bool:
			var ka := a.battle_list_order if a.battle_list_order >= 0 else 1000
			var kb := b.battle_list_order if b.battle_list_order >= 0 else 1000
			return ka < kb if ka != kb else String(a.id) < String(b.id))
	return _all


## Локации экрана выбора боя (без особых), по порядку.
static func battle_list() -> Array[LocationResource]:
	return all().filter(func(l: LocationResource) -> bool: return l.battle_list_order >= 0)


## Локации с дверью на экране Ворот — по часовой, начиная с верхней.
static func doors_clockwise() -> Array[LocationResource]:
	var out: Array[LocationResource] = all().filter(func(l: LocationResource) -> bool: return l.door_order >= 0)
	out.sort_custom(func(a: LocationResource, b: LocationResource) -> bool: return a.door_order < b.door_order)
	return out


## Пути к .tres богов — хозяев локаций (по алфавиту пути).
static func host_god_paths() -> Array[String]:
	var out: Array[String] = []
	for loc in all():
		if loc.host_god_id != &"" and not out.has(loc.host_god_path()):
			out.append(loc.host_god_path())
	out.sort()
	return out


## Локация, хозяином которой является бог (путь к .tres бога); null — ни одной.
static func hosted_by(god_path: String) -> LocationResource:
	for loc in all():
		if loc.host_god_id != &"" and loc.host_god_path() == god_path:
			return loc
	return null


## Локация, хозяин которой лежит в папке Gods/<folder>/ (диалоги бога — в папке с тем же
## именем); null — ни одной.
static func hosted_by_folder(folder: String) -> LocationResource:
	for loc in all():
		if loc.host_god_id != &"" and loc.host_god_path().get_base_dir().get_file() == folder:
			return loc
	return null


## Название локации для игрока.
static func display_name(id: String) -> String:
	var loc := find(StringName(id))
	return loc.get_display_name() if loc != null else id


## До SAVE_VERSION 7 открытые двери хранились русскими названиями ("Остров" — старое
## написание экрана выбора боя).
static func id_from_legacy_name(name: String) -> String:
	var clean := name.strip_edges()
	if exists(StringName(clean)):
		return clean
	if clean == "Остров":
		return String(ISLAND)
	for loc in all():
		if loc.location_name == clean:
			return String(loc.id)
	return ""
