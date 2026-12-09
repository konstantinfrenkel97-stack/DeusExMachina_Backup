class_name Locations

## Локации кампании: постоянные id и отображаемые названия (код-ревью п.14, локализация).
##
## id совпадают с CombatManager.selected_location_id и battle_setup.LOCATIONS. Логика,
## сохранения и таблицы (миссии, двери, фоны) работают только с id; русское название —
## только для показа игроку (display_name), чтобы его можно было перевести.

const NAMES := {
	"helheim": "Хельхейм",
	"hell": "Ад",
	"tunnels": "Тоннели",
	"clouds": "Облака",
	"stars": "Звезды",
	"mountains": "Горы",
	"arena": "Арена",
	"castle": "Замок",
	"desert": "Пустыня",
	"depths": "Глубина",
	"island": "Острова",
	"ships": "Корабли",
	"jungle": "Джунгли",
	"garden": "Сад",
	"swamp": "Топь",
}

## Название локации для игрока.
static func display_name(id: String) -> String:
	return str(NAMES.get(id, id))

## До SAVE_VERSION 7 открытые двери хранились русскими названиями. "Остров" —
## написание из battle_setup.LOCATIONS.
static func id_from_legacy_name(name: String) -> String:
	var clean := name.strip_edges()
	if NAMES.has(clean):
		return clean
	if clean == "Остров":
		return "island"
	for id in NAMES:
		if NAMES[id] == clean:
			return id
	return ""
