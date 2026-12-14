extends Node
## Реальный путь: экран кампании после первого боя, ни одна дверь не открыта →
## штатный обработчик нажатия на «Ворота» (CampaignStory._on_gates_clicked) → диалог
## Before_doors: фон — карта мира World с 15 дверями. Плюс экран дверей не сломан.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func _run():
	CampaignState.reset_all()
	CampaignState.battle_tutorial_intro_shown = true
	CampaignState.battle_tutorial_targeting_shown = true
	CampaignState.before_first_battle_played = true
	CampaignState.first_battle_completed = true
	for g in ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Loki/Loki.tres"]: CampaignState.add_god(g)
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	for k in 60: await get_tree().process_frame
	if DialogueManager.is_active(): DialogueManager.close_dialogue()
	for k in 5: await get_tree().process_frame
	var cs = get_tree().current_scene
	cs._story._on_gates_clicked()
	for k in 30: await get_tree().process_frame
	var bg = DialogueManager._bg_node
	var doors := 0
	if bg != null and is_instance_valid(bg):
		for c in bg.get_children():
			if c is TextureRect and c.texture != null and c.texture.resource_path.begins_with("res://Doors/"): doors += 1
	print("BEFORE_DOORS active=", DialogueManager.is_active(), " bg=", bg != null and is_instance_valid(bg), " doors=", doors)
	if not DialogueManager.is_active(): _f("диалог Before_doors не запустился")
	if doors != 15: _f("на фоне не 15 дверей: %d" % doors)
	# Карта мира должна быть ровно размером с экран, как на экране дверей, — без
	# увеличения и обрезки (была ошибка: фон выходил вдвое больше экрана).
	var vp_size := get_viewport().get_visible_rect().size
	if bg != null and is_instance_valid(bg):
		print("BG size=", bg.size, " map size=", bg.get_child(0).size, " viewport=", vp_size)
		if not bg.size.is_equal_approx(vp_size) or not bg.get_child(0).size.is_equal_approx(vp_size):
			_f("фон Before_doors не совпадает с экраном: %s, карта %s, экран %s" % [bg.size, bg.get_child(0).size, vp_size])
	get_viewport().get_texture().get_image().save_png("user://before_doors_bg.png")
	# доиграть диалог — фон должен исчезнуть вместе с ним
	var n := 0
	while DialogueManager.is_active() and n < 300:
		var p = DialogueManager._player
		var bs := []
		for b in p.choices_container.get_children(): if b is Button and not b.is_queued_for_deletion(): bs.append(b)
		if bs.size() > 0: bs[0].pressed.emit()
		else: p._advance()
		n += 1
		await get_tree().process_frame
	for k in 10: await get_tree().process_frame
	print("AFTER dialogue bg_left=", DialogueManager._bg_node != null and is_instance_valid(DialogueManager._bg_node))
	if DialogueManager._bg_node != null and is_instance_valid(DialogueManager._bg_node): _f("фон остался после диалога")
	# экран дверей
	get_tree().change_scene_to_file("res://Doors/doors.tscn")
	for k in 30: await get_tree().process_frame
	var ds = get_tree().current_scene
	var btns := 0
	for c in ds.get_children(): if c is Button and c.icon != null: btns += 1
	print("DOORS screen door buttons=", btns)
	if btns != 15: _f("на экране дверей не 15 дверей")
	get_viewport().get_texture().get_image().save_png("user://doors_screen.png")
	print("BEFORE DOORS BG TEST FAILS=", fails)
	get_tree().quit(0)
