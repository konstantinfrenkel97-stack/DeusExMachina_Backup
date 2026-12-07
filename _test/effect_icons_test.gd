extends Node
## Реальный бой: герои применяют свои настоящие способности (тот же _use_ability, что и
## кнопка), входят в стойки; проверяем, что ряд иконок эффектов стоит НАД спрайтом (выше
## головы), и что при наведении настоящим курсором на иконку всплывает подсказка с деталями.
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
	CampaignState.first_battle_completed = true
	CombatManager.reset_mission()
	var heroes: Array[String] = ["res://Gods/Zeus/zeus.tres", "res://Gods/Thor/thor.tres", "res://Gods/Chernobog/Chernobog.tres", "res://Gods/Loki/Loki.tres"]
	for g in heroes: CampaignState.add_god(g)
	CombatManager.selected_heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""]
	CombatManager.selected_enemies = es
	get_tree().change_scene_to_file("res://Battle/battle_scene.tscn")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is BattleScene) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	var scn = get_tree().current_scene
	for k in 60: await get_tree().process_frame
	scn.state.battle_running = false
	var enemy = null
	for e in scn.state.enemies_team: if e != null: enemy = e; break
	# каждый герой применяет все свои способности (стойки/баффы/дебаффы появятся сами)
	for u in scn.state.heroes_team:
		if u == null: continue
		for ab in u.active_abilities:
			if ab == null: continue
			var tgt = u if ab.target_type == "Self" or ab.target_type == "All_Allies" or ab.target_type == "Ally" else enemy
			scn._voice_line_busy_until_msec = 1 << 40
			scn._abilities.use_ability(u, tgt, ab)
			for k in 3: await get_tree().process_frame
			if enemy.current_hp <= 0: enemy.current_hp = enemy.max_hp
			if ab.is_stance: break
	for k in 30: await get_tree().process_frame
	await RealTimeWait.wait(self, 2.5)
	var tested_tooltip := false
	for pair in [[scn.state.heroes_team, scn.hero_visuals], [scn.state.enemies_team, scn.enemy_visuals]]:
		for u in pair[0]:
			if u == null: continue
			var vis = scn._field.find_visual_for_unit(u, pair[1])
			var row = vis._effect_icon_row
			var n: int = row.get_child_count() if row else 0
			if n == 0 or not row.visible:
				print("UNIT %-10s icons=0" % u.unit_name); continue
			var row_r: Rect2 = row.get_global_rect()
			var head_global: float = (vis.get_global_transform_with_canvas() * Vector2(0, vis._get_sprite_head_y())).y
			var hp_top: float = vis.hp_bar.get_global_rect().position.y
			var tips := []
			for ic in row.get_children(): tips.append(ic.tooltip_text.replace("\n", " / ").substr(0, 70))
			print("UNIT %-10s icons=%d row_bottom=%.0f head=%.0f hp_bar_top=%.0f tips=%s" % [u.unit_name, n, row_r.end.y, head_global, hp_top, tips])
			if row_r.end.y > head_global + 1.0 and row_r.position.y > 72.0: _f("%s: иконки не над головой" % u.unit_name)
			if not tested_tooltip:
				tested_tooltip = true
				var ic: Control = row.get_child(0)
				var p: Vector2 = ic.get_global_rect().get_center()
				for k in 40:
					var ev := InputEventMouseMotion.new(); ev.position = p + Vector2(k % 2, 0); ev.global_position = ev.position
					Input.parse_input_event(ev); get_viewport().warp_mouse(ev.position)
					await get_tree().process_frame
				await RealTimeWait.wait(self, 1.2)
				var hovered = get_viewport().gui_get_hovered_control()
				var tip_shown := false; var tip_text := ""
				# Подсказка Godot — PopupPanel внутри самого элемента под курсором.
				for c in (hovered.get_children(true) if hovered else []):
					if c is Popup and c.visible:
						tip_shown = true
						for l in c.find_children("*", "Label", true, false): tip_text += l.text
				print("TOOLTIP hovered=%s shown=%s text='%s'" % [hovered, tip_shown, tip_text.replace("\n", " / ")])
				if hovered != ic: _f("курсор над иконкой, но иконка не получает наведение (hovered=%s)" % hovered)
				if not tip_shown or tip_text == "": _f("подсказка эффекта не появилась")
				get_viewport().get_texture().get_image().save_png("user://effect_icons_tooltip.png")
	get_viewport().warp_mouse(Vector2(5, 700))
	await RealTimeWait.wait(self, 0.5)
	get_viewport().get_texture().get_image().save_png("user://effect_icons.png")
	print("EFFECT ICONS TEST FAILS=", fails)
	get_tree().quit(0)
