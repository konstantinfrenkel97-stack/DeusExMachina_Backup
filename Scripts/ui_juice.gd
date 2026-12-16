extends Node
## UIJuice — автолоад: «оживляет» интерфейс без правки экранов.
##
## • Каждая кнопка (Button и наследники, кроме помеченных метой "no_juice"):
##   наведение — мягкое увеличение до 1.04 (без звука), нажатие — мгновенное сжатие
##   до 0.96 и тихий щелчок, отпускание — возврат. Pivot всегда в центре кнопки.
## • Модальные окна: когда в дерево добавляется подложка UiStyle.make_backdrop()
##   (узел "Backdrop"), подложка плавно проявляется, а окно над ней «выпрыгивает»
##   (масштаб 0.94 → 1 и проявление). Экранам для этого ничего вызывать не нужно.
##
## Кнопки, которые двигаются сами (портреты в ленте хода и т. п.), можно исключить:
## button.set_meta("no_juice", true) до добавления в дерево.

const HOVER_SCALE := Vector2(1.04, 1.04)
const PRESS_SCALE := Vector2(0.96, 0.96)
const HOVER_TIME := 0.12
const POP_TIME := 0.18
## На наведение звука нет (решение владельца); щелчок — мягкий «шорох» ui_hover.wav.
## ui_click.wav больше не используется.
const HOVER_SOUND := ""
const CLICK_SOUND := "res://UI/Sounds/ui_hover.wav"

var _hover_player: AudioStreamPlayer
var _click_player: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_hover_player = _make_player(HOVER_SOUND, -16.0)
	_click_player = _make_player(CLICK_SOUND, -12.0)
	get_tree().node_added.connect(_on_node_added)
	_attach_recursive(get_tree().root)

func _make_player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = db
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	if path != "" and ResourceLoader.exists(path):
		p.stream = load(path)
	add_child(p)
	return p

func _attach_recursive(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children():
		_attach_recursive(c)

func _on_node_added(n: Node) -> void:
	if n is ColorRect and n.name == &"Backdrop":
		_animate_modal.call_deferred(n)
		return
	if not (n is BaseButton) or n.has_meta("no_juice") or n.has_meta("_juiced"):
		return
	n.set_meta("_juiced", true)
	var b := n as BaseButton
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)
	b.pivot_offset = b.size * 0.5
	b.mouse_entered.connect(_on_enter.bind(b))
	b.mouse_exited.connect(_on_exit.bind(b))
	b.button_down.connect(_on_down.bind(b))
	b.button_up.connect(_on_up.bind(b))

func _tween(b: Control, to: Vector2, t: float, trans := Tween.TRANS_BACK) -> void:
	if b.has_meta("_jt"):
		var old: Tween = b.get_meta("_jt")
		if old and old.is_valid():
			old.kill()
	var tw := b.create_tween().set_trans(trans).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", to, t)
	b.set_meta("_jt", tw)

func _on_enter(b: BaseButton) -> void:
	if b.disabled or not b.is_visible_in_tree():
		return
	_tween(b, HOVER_SCALE, HOVER_TIME)
	if _hover_player.stream:
		_hover_player.play()

func _on_exit(b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	_tween(b, Vector2.ONE, HOVER_TIME, Tween.TRANS_SINE)

func _on_down(b: BaseButton) -> void:
	if b.disabled:
		return
	b.scale = PRESS_SCALE  # нажатие — без анимации: отклик должен быть мгновенным
	if _click_player.stream:
		_click_player.play()

func _on_up(b: BaseButton) -> void:
	if not is_instance_valid(b):
		return
	_tween(b, HOVER_SCALE if b.is_hovered() else Vector2.ONE, HOVER_TIME)

## Подложка проявляется, а всё, что лежит над ней в том же окне, «выпрыгивает».
func _animate_modal(backdrop: ColorRect) -> void:
	if not is_instance_valid(backdrop) or not backdrop.is_inside_tree():
		return
	backdrop.modulate.a = 0.0
	backdrop.create_tween().tween_property(backdrop, "modulate:a", 1.0, POP_TIME)
	var parent := backdrop.get_parent()
	if parent == null:
		return
	var after := false
	for c in parent.get_children():
		if c == backdrop:
			after = true
			continue
		if after and c is Control:
			pop_in(c as Control)

## Появление окна: масштаб 0.94 → 1 и проявление.
func pop_in(c: Control, time: float = POP_TIME) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.94, 0.94)
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, time)
	tw.tween_property(c, "modulate:a", 1.0, time * 0.8)
