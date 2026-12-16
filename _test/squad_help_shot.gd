extends Node
## Не тест — утилита для снимков; раннер её не запускает.
static func test_cases(_full: bool, _jobs: int) -> Array: return []
## Скриншот экрана выбора богов в отряд (mission_select, подготовка к миссии) —
## размер и положение кнопки «?».
func _ready():
	get_tree().current_scene = null
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	for g in ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres", "res://Gods/Set/Set.tres"]: CampaignState.add_god(g)
	MissionState.requested_mission_path = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://Missions/Arena/Arena_Mission_2.tres"
	get_tree().change_scene_to_file("res://Missions/mission_select.tscn")
	for k in 90: await get_tree().process_frame
	var cs = get_tree().current_scene
	var hb = cs.get("_help_button")
	if hb != null: print("SQUAD HELP size=", hb.size, " rect=", hb.get_global_rect())
	else: print("SQUAD HELP none")
	var rl = cs.get("_required_label")
	print("REQUIRED label=", rl.text if rl != null else "none", " visible=", rl.is_visible_in_tree() if rl != null else false)
	get_viewport().get_texture().get_image().save_png("user://squad_help.png")
	get_tree().quit(0)
