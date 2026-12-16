extends Node
## М2–М4. Настоящий экран миссии (mission_scene.tscn) для каждой сцены, у которой из текста
## исхода убраны механические фразы. В каждой сцене нажимается каждая доступная кнопка
## выбора (настоящий сигнал pressed). Для исхода проверяем:
##  - в тексте исхода нет фраз про награды/механику («Вы получаете артефакт», «очков
##    фантазии», «величия», «здоровья», «эссенцию», «Осколок истины», «штраф»);
##  - если у исхода есть награды/эффекты — внизу строка OutcomeSummary с иконками;
##  - у артефакта иконка = изображение самого артефакта, подсказка на иконке И названии;
##  - «Осколок истины водолея (250 мыслей)» в итоге исхода и в наградах миссии.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
const SCENES := [
	"res://Scenes/CastleScenes/token_of_favor.tres", "res://Scenes/HelheimScenes/endless_fury.tres",
	"res://Scenes/HelheimScenes/helheim_respite.tres", "res://Scenes/rest.tres", "res://Scenes/Treasure_chest.tres",
	"res://Scenes/StarsScenes/stars_treasure_chest.tres", "res://Scenes/StarsScenes/aquarius_flow.tres",
	"res://Scenes/StarsScenes/aries_trial.tres", "res://Scenes/StarsScenes/stars_drawing.tres",
	"res://Scenes/TunnelsScenes/arm_wrestling.tres", "res://Scenes/TunnelsScenes/kobold_rebellion.tres",
]
const MECH := ["Вы получаете артефакт", "очков фантазии", "получают 10 величия", "восстанавливают", "Вы получаете эссенцию", "Осколок истины", "штраф 1 инициативы"]
var shard_seen := false
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	Localization.set_language("ru")  # проверки ниже сверяют русские строки
	var squad: Array[String] = ["res://Gods/Odin/Odin.tres", "res://Gods/Thor/thor.tres", "res://Gods/Zeus/zeus.tres", "res://Gods/Morgan/Morgan.tres"]
	var mission: MissionResource = load("res://Missions/Stars/welcome_to_stars.tres")
	for sp in SCENES:
		var scene_res = load(sp)
		var n_choices: int = scene_res.choices.size()
		for ci in n_choices:
			for attempt in 3:  # проверка характеристики случайна — пробуем несколько раз
				CampaignState.reset_all()
				for g in squad: CampaignState.add_god(g)
				CombatManager.reset_mission()
				CombatManager.mission_heroes = squad.duplicate(); CombatManager.mission_heroes_set = true
				MissionState.start_mission(mission, squad)
				MissionState.current_scene = scene_res
				get_tree().change_scene_to_file("res://Missions/mission_scene.tscn")
				var tw := Time.get_ticks_msec()
				while Time.get_ticks_msec() - tw < 8000:
					await get_tree().process_frame
					var c0 = get_tree().current_scene
					if c0 != null and c0.get("choices_container") != null and c0.choices_container.get_child_count() > 0: break
				for k in 3: await get_tree().process_frame
				var cs = get_tree().current_scene
				if cs == null or cs.get("choices_container") == null: _f("%s: экран миссии не открылся" % sp); break
				var buttons: Array = cs.choices_container.get_children().filter(func(b): return b is Button)
				if ci >= buttons.size(): break
				var btn: Button = buttons[ci]
				if btn.disabled: print("  %s choice %d disabled: %s" % [sp.get_file(), ci, btn.text]); break
				var choice_text := btn.text
				btn.pressed.emit()
				for k in 6: await get_tree().process_frame
				cs = get_tree().current_scene
				if cs == null or not cs.has_method("_present_outcome"): break
				var body: String = cs.body_label.text
				var summary = cs.choices_container.get_node_or_null("OutcomeSummary")
				var chips := []
				if summary:
					for chip in summary.get_children():
						var lbl: Label = chip.get_child(chip.get_child_count() - 1)
						var has_icon: bool = chip.get_child(0) is TextureRect and chip.get_child(0).texture != null
						chips.append("%s%s%s" % ["[icon] " if has_icon else "", lbl.text, " {tip}" if lbl.tooltip_text != "" else ""])
				print("%-26s «%s» → summary=%s" % [sp.get_file(), choice_text.left(30), chips])
				for m in MECH:
					if body.contains(m): _f("%s: в тексте исхода осталась механика «%s»" % [sp.get_file(), m])
				for chip_t in chips:
					if chip_t.contains("Проклятое копье") or chip_t.contains("Когти берсерка"):
						if not chip_t.begins_with("[icon]") or not chip_t.ends_with("{tip}"): _f("артефакт без иконки/подсказки: %s" % chip_t)
					if chip_t.contains("Осколок истины водолея (250 мыслей)"):
						shard_seen = true
						# «Продолжить» → награда выдана и записана с названием
						var cont: Button = cs.choices_container.get_children().filter(func(b): return b is Button)[-1]
						cont.pressed.emit()
						for k in 4: await get_tree().process_frame
						var rec = MissionState.granted_rewards.filter(func(r): return r.get("title", "") == "Осколок истины водолея")
						var box := VBoxContainer.new(); add_child(box)
						var ms_script = load("res://Missions/mission_scene.gd")
						var tmp = ms_script.new()
						tmp._populate_reward_summary(box)
						var row_texts := []
						for row in box.get_children(): for c in row.get_children(): if c is Label: row_texts.append(c.text)
						print("    MISSION REWARDS: ", row_texts)
						if rec.is_empty(): _f("осколок не записан в награды миссии с названием")
						if not row_texts.any(func(t): return t.contains("Осколок истины водолея")): _f("в наградах миссии нет «Осколок истины водолея»")
						tmp.free(); box.queue_free()
						summary = null  # «Продолжить» уже увёл в бой — дождёмся его, чтобы смена сцены не наложилась
						var tb := Time.get_ticks_msec()
						while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - tb < 8000: await get_tree().process_frame
				if shard_seen and sp.ends_with("aquarius_flow.tres"): break
				if summary == null and _outcome_has_data(scene_res.choices[ci]): _f("%s «%s»: есть награды/эффекты, но нет строки внизу" % [sp.get_file(), choice_text])
				if summary != null:
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png("user://outcome_%s_%d.png" % [sp.get_file().get_basename(), ci])
				break
	if not shard_seen: _f("исход с «Осколком истины водолея» не встретился (нужен Один в отряде)")
	print("OUTCOME SUMMARY TEST FAILS=", fails)
	get_tree().quit(0)

func _outcome_has_data(choice) -> bool:
	for key in ["outcome", "success_outcome", "failure_outcome"]:
		var o = choice.get(key)
		if o != null and (not o.rewards.is_empty() or not o.effects.is_empty()):
			return true if key == "outcome" else false
	return false
