extends Resource
class_name GodComboList
## Список комбинаций богов (Missions/Combos/combo_list.tres).

const LIST_PATH := "res://Missions/Combos/combo_list.tres"

@export var combos: Array[GodCombo] = []

static func load_list() -> GodComboList:
	if not ResourceLoader.exists(LIST_PATH):
		return null
	return load(LIST_PATH) as GodComboList

## Комбинации, все боги которых есть в отряде squad (пути; пустые строки игнорируются).
static func active_for(squad: Array) -> Array[GodCombo]:
	var out: Array[GodCombo] = []
	var list := load_list()
	if list == null:
		return out
	var clean: Array[String] = []
	for p in squad:
		var s := str(p).strip_edges()
		if s != "":
			clean.append(s)
	for c in list.combos:
		if c != null and c.is_active_for(clean):
			out.append(c)
	return out
