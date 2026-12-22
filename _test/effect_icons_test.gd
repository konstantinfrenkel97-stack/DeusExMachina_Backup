extends Node
## Двигает настоящий курсор — в общем прогоне идёт без соседей (run_all_tests._may_start).
const EXCLUSIVE := true
## Реальный бой: герои применяют свои настоящие способности (тот же _use_ability, что и
## кнопка), входят в стойки. Проверяем (правки владельца 8 декабря, Б1–Б2):
## - ряд иконок эффектов стоит сразу над полосой здоровья;
## - по слою иконки выше спрайтов всех юнитов;
## - курсор на иконке: всплывает подсказка эффекта, карточка юнита НЕ показывается;
##   курсор на спрайте того же юнита — карточка юнита показывается;
## - в подсказке у эффектов с характеристикой — точное число и иконка характеристики.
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
	MissionState.clear_mission_run()
	var heroes: Array[String] = ["res://Gods/Zeus/zeus.tres", "res://Gods/Odin/Odin.tres", "res://Gods/Thor/thor.tres", "res://Gods/Osiris/Osiris.tres"]
	for g in heroes: CampaignState.add_god(g)
	CombatManager.battle.heroes = heroes
	var es: Array[String] = ["res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "res://Enemies/Civilization/Arena/Gladiator/Gladiator.tres", "", ""]
	CombatManager.battle.enemies = es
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
	var order: Array = scn.state.heroes_team.duplicate()
	order.reverse()  # Осирис/Один (баффы характеристик) раньше Зевса
	for u in order:
		if u == null: continue
		# сначала обычные способности, стойка — последней (стойка завершает ход)
		var abs := []
		for ab in u.active_abilities: if ab != null and not ab.is_stance: abs.append(ab)
		for ab in u.active_abilities: if ab != null and ab.is_stance: abs.append(ab)
		for ab in abs:
			var tgt = u if ab.target_type == "Self" or ab.target_type == "All_Allies" or ab.target_type == "Ally" else enemy
			scn._abilities.voice_line_busy_until_msec = 1 << 40
			scn._abilities.use_ability(u, tgt, ab)
			for k in 3: await get_tree().process_frame
			if enemy.current_hp <= 0: enemy.current_hp = enemy.max_hp
			if ab.is_stance: break
	for k in 30: await get_tree().process_frame
	await RealTimeWait.wait(self, 2.5)
	for u in scn.state.heroes_team:
		if u: print("EFFECTS %s: %s" % [u.unit_name, u.active_effects.map(func(e): return [e.stat, e.value, e.effect_id])])
	var tested_tooltip := false
	var numeric_lines := 0
	for pair in [[scn.state.heroes_team, scn.hero_visuals], [scn.state.enemies_team, scn.enemy_visuals]]:
		for u in pair[0]:
			if u == null: continue
			var vis = scn._field.find_visual_for_unit(u, pair[1])
			var row = vis._effect_icon_row
			var n: int = row.get_child_count() if row else 0
			if n == 0 or not row.visible:
				print("UNIT %-10s icons=0" % u.unit_name); continue
			var row_r: Rect2 = row.get_global_rect()
			var hp_top: float = vis.hp_bar.get_global_rect().position.y
			var tips := []
			for ic in row.get_children():
				var t: String = ic.get("rich_tooltip_text")
				tips.append(t.replace("\n", " / ").substr(0, 90))
				for line in t.split("\n"):
					if line.contains("[img") and (line.contains(": +") or line.contains(": -")): numeric_lines += 1
			print("UNIT %-10s icons=%d row=%.0f..%.0f hp_bar_top=%.0f z=%d tips=%s" % [u.unit_name, n, row_r.position.y, row_r.end.y, hp_top, row.z_index, tips])
			var gap: float = hp_top - row_r.end.y
			if gap < 0.0 or gap > 8.0: _f("%s: иконки не сразу над полосой здоровья (зазор %.0f)" % [u.unit_name, gap])
			if row.z_as_relative or row.z_index <= vis.sprite.z_index or row.z_index < 50: _f("%s: иконки не поверх спрайтов (z=%d)" % [u.unit_name, row.z_index])
			if not tested_tooltip:
				tested_tooltip = true
				var ic: Control = row.get_child(0)
				# 1) курсор на иконке — подсказка эффекта, карточка юнита скрыта
				await _move(ic.get_global_rect().get_center())
				var hovered = get_viewport().gui_get_hovered_control()
				var tip := _instant_tooltip_text()
				print("ICON HOVER hovered=%s tooltip='%s' unit_card=%s" % [hovered, tip.replace("\n", " / ").left(120), scn._hover_info_panel.visible])
				if hovered != ic: _f("курсор над иконкой, но иконка не получает наведение (hovered=%s)" % hovered)
				if tip == "": _f("подсказка эффекта не появилась")
				if scn._hover_info_panel.visible: _f("курсор на иконке эффекта, но показана карточка юнита")
				get_viewport().get_texture().get_image().save_png("user://effect_icons_tooltip.png")
				# 2) курсор на теле спрайта того же юнита — карточка юнита
				var body: Vector2 = (vis.get_global_transform_with_canvas() * Vector2(0, (vis._get_sprite_head_y() + vis.SPRITE_FEET_Y) * 0.5))
				await _move(body)
				print("SPRITE HOVER unit_card=%s tooltip='%s'" % [scn._hover_info_panel.visible, _instant_tooltip_text().left(40)])
				if not scn._hover_info_panel.visible: _f("курсор на спрайте, но карточка юнита не показана")
				# 3) снова на иконку — карточка уходит
				await _move(ic.get_global_rect().get_center())
				if scn._hover_info_panel.visible: _f("вернулись на иконку, а карточка юнита осталась")
	print("NUMERIC LINES with stat icon: %d" % numeric_lines)
	if numeric_lines == 0: _f("ни в одной подсказке нет точного числа с иконкой характеристики")
	get_viewport().warp_mouse(Vector2(5, 700))
	await RealTimeWait.wait(self, 0.5)
	get_viewport().get_texture().get_image().save_png("user://effect_icons.png")
	print("EFFECT ICONS TEST FAILS=", fails)
	get_tree().quit(0)

func _move(p: Vector2) -> void:
	for k in 20:
		var ev := InputEventMouseMotion.new(); ev.position = p + Vector2(k % 2, 0); ev.global_position = ev.position
		Input.parse_input_event(ev); get_viewport().warp_mouse(ev.position)
		await get_tree().process_frame
	await RealTimeWait.wait(self, 0.6)

## Текст всплывающей подсказки иконки (stat_icon_tooltip_button.gd: CanvasLayer в корне).
func _instant_tooltip_text() -> String:
	for n in get_tree().root.find_children("InstantAbilityTooltip", "", true, false):
		if n.visible:
			for l in n.find_children("*", "RichTextLabel", true, false): return l.text
	return ""
