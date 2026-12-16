extends Resource
class_name MissionResource

## Неизменяемый id (выдаёт Tools/ids/assign_ids.py, см. GameRegistry). Сохранения ссылаются
## на миссию по нему, а не по пути к файлу: перенос файла не ломает сохранения.
@export var id: StringName = &""

enum RequiredGod {
	NONE,
	CHERNOBOG,
	DANU,
	HADES,
	KOSCHEI,
	LOKI,
	MORGAN,
	ODIN,
	OSIRIS,
	POSEIDON,
	SAMDI,
	SET,
	SHIVA,
	SUSANOO,
	THOR,
	ZEUS
}

const REQUIRED_GOD_PATHS: Array[String] = [
	"",
	"res://Gods/Chernobog/Chernobog.tres",
	"res://Gods/Danu/Danu.tres",
	"res://Gods/Hades/Hades.tres",
	"res://Gods/Koschei/Koschei.tres",
	"res://Gods/Loki/Loki.tres",
	"res://Gods/Morgan/Morgan.tres",
	"res://Gods/Odin/Odin.tres",
	"res://Gods/Osiris/Osiris.tres",
	"res://Gods/Poseidon/Poseidon.tres",
	"res://Gods/Samdi/Samdi.tres",
	"res://Gods/Set/Set.tres",
	"res://Gods/Shiva/Shiva.tres",
	"res://Gods/Susanoo/Susanoo.tres",
	"res://Gods/Thor/thor.tres",
	"res://Gods/Zeus/zeus.tres"
]

@export var mission_name: String = "Миссия"
@export_group("Localization")
@export_group("")
@export var scenes: Array[MissionSceneResource] = []
## Локация миссии (ресурс Locations/<id>.tres); null — без локации.
@export var location: LocationResource = null
@export var required_god: RequiredGod = RequiredGod.NONE

func get_location_id() -> String:
	return String(location.id) if location != null else ""

func get_required_god_path() -> String:
	var idx := required_god as int
	if idx >= 0 and idx < REQUIRED_GOD_PATHS.size():
		return REQUIRED_GOD_PATHS[idx]
	return ""
