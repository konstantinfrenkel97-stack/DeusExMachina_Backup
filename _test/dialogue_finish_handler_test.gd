extends Node
## Продолжение после диалога привязано к конкретному диалогу (DialogueManager.show_dialogue
## с on_finished). Настоящие диалоги игры, закрытие — настоящей кнопкой проигрывателя.
##  1. Диалог A с продолжением → его сменяет диалог B → B закрыли: продолжение A НЕ вызвано
##     (раньше глобальный ONE_SHOT-обработчик A срабатывал на конце B).
##  2. Диалог A с продолжением → A закрыли: продолжение вызвано ровно один раз, с id A.
##  3. when_current_finished во время диалога → вызвано после его конца.
##  4. Диалог в момент смены сцены (current_scene == null) не показан — продолжение всё равно
##     вызвано, один раз (третье ревью, ошибка №4: раньше терялось, обучение застревало).
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)
const A := "res://Dialogues/Introduction/Before_doors.tres"
const B := "res://Dialogues/Introduction/After_first_battle.tres"
var calls: Array = []

func _ready():
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run():
	CampaignState.reset_all()
	CampaignState.first_battle_completed = true
	CampaignState.before_doors_played = true
	get_tree().change_scene_to_file("res://Campaign/campaign_screen.tscn")
	for k in 60: await get_tree().process_frame
	var b_path := B if ResourceLoader.exists(B) else "res://Dialogues/Introduction/Before_first_battle.tres"
	# 1
	calls.clear()
	DialogueManager.show_dialogue_path(A, "", func(id): calls.append(["A", id]))
	await _frames(5)
	DialogueManager.show_dialogue_path(b_path)
	await _frames(5)
	await _close_current()
	print("1) замена A→B, закрыт B: вызовы ", calls)
	if not calls.is_empty(): _f("продолжение A вызвано на конце другого диалога: %s" % [calls])
	# 2
	calls.clear()
	DialogueManager.show_dialogue_path(A, "", func(id): calls.append(["A", id]))
	await _frames(5)
	await _close_current()
	await _frames(3)
	print("2) A закрыт: вызовы ", calls)
	if calls.size() != 1 or not str(calls[0][1]).contains("Before_doors"): _f("продолжение A: %s" % [calls])
	# 3
	calls.clear()
	DialogueManager.show_dialogue_path(A)
	await _frames(5)
	DialogueManager.when_current_finished(func(id): calls.append(["cur", id]))
	if not calls.is_empty(): _f("when_current_finished вызван раньше конца диалога")
	await _close_current()
	await _frames(3)
	print("3) when_current_finished: вызовы ", calls)
	if calls.size() != 1: _f("when_current_finished: %s" % [calls])
	# 4
	calls.clear()
	var scn := get_tree().current_scene
	get_tree().current_scene = null
	DialogueManager.show_dialogue_path(A, "", func(id): calls.append(["A", id]))
	get_tree().current_scene = scn
	await _frames(3)
	print("4) без сцены: вызовы ", calls, " диалог открыт=", DialogueManager.is_active())
	if calls.size() != 1: _f("продолжение диалога, не показанного без сцены: %s" % [calls])
	if DialogueManager.is_active(): _f("диалог без сцены всё же открылся")
	print("DIALOGUE FINISH HANDLER TEST FAILS=%d" % fails)
	get_tree().quit(fails)

## Закрыть текущий диалог кнопкой закрытия проигрывателя (как игрок).
func _close_current() -> void:
	var player = DialogueManager._player
	if player == null or not is_instance_valid(player): _f("нет открытого диалога"); return
	player.close_button.pressed.emit()
	await _frames(5)

func _frames(n: int) -> void:
	for k in n: await get_tree().process_frame
