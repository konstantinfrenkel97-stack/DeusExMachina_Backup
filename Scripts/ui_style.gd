extends RefCounted
class_name UiStyle

## Единый стиль интерфейса — «Астральная библиотека».
##
## Один источник для рамок окон, кнопок, полосок, цветов и шрифта заголовков. Экраны не
## собирают StyleBoxFlat сами, а берут готовое отсюда (или из темы Theme/main_theme.tres,
## где те же текстуры стоят по умолчанию для Button/PanelContainer). Поменять вид всего
## интерфейса — значит поменять картинки в UI/Skin или этот файл.
##
## Правило цвета (см. документ редизайна): весь текст — золотом GOLD, второстепенный —
## MUTED (#B2A482, контраст 6,8:1). Свои цвета только у того, что несёт смысл: RED — урон
## и опасность, GREEN — лечение и «станет лучше», BLUE — фантазия, серый — недоступно.

const GOLD := Color(0.83, 0.72, 0.45, 1.0)          # #D4B873 — основной текст
const GOLD_HI := Color(1.0, 0.9, 0.62, 1.0)         # выделение / наведение
const MUTED := Color(0.698, 0.643, 0.51, 1.0)       # #B2A482 — второстепенный текст
const RED := Color(0.91, 0.38, 0.33, 1.0)
const GREEN := Color(0.47, 0.82, 0.58, 1.0)
const BLUE := Color(0.47, 0.67, 1.0, 1.0)
const DISABLED := Color(0.5, 0.47, 0.4, 0.75)

# Полоски: плоские, без рамок, теней и скруглений.
const BAR_BG := Color(0.05, 0.05, 0.08, 0.92)
const HP_ALLY := Color(0.31, 0.70, 0.42, 1.0)
const HP_ENEMY := Color(0.81, 0.24, 0.20, 1.0)
const HP_GHOST := Color(0.95, 0.88, 0.75, 1.0)
const MAJESTY := Color(0.89, 0.71, 0.31, 1.0)
const FANTASY := Color(0.34, 0.55, 0.92, 1.0)
const FORGETTING := Color(0.67, 0.51, 0.9, 1.0)

const SKIN_DIR := "res://UI/Skin/"
const TITLE_FONT_PATH := "res://UI/Fonts/CormorantGaramond.ttf"
# Текстуры кнопок и рамок нарисованы с полями под свечение/тень: рамка начинается
# на SKIN_PAD пикселей внутри картинки. expand_margin выносит эти поля за границы
# контрола, чтобы видимая рамка совпадала с размером кнопки или окна.
const SKIN_PAD := 6
const BUTTON_MARGIN := 16
const PANEL_MARGIN := 18
const ORNATE_MARGIN := 40

static var _cache: Dictionary = {}

static func _tex(name: String) -> Texture2D:
	var key := "tex_" + name
	if not _cache.has(key):
		var path := SKIN_DIR + name + ".png"
		_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _cache[key]

static func _box(tex_name: String, margin: int, pad_h: float, pad_v: float) -> StyleBox:
	var tex := _tex(tex_name)
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(0.07, 0.08, 0.15, 0.95)
		flat.border_color = GOLD
		flat.set_border_width_all(1)
		flat.content_margin_left = pad_h
		flat.content_margin_right = pad_h
		flat.content_margin_top = pad_v
		flat.content_margin_bottom = pad_v
		return flat
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.texture_margin_left = margin
	box.texture_margin_right = margin
	box.texture_margin_top = margin
	box.texture_margin_bottom = margin
	box.expand_margin_left = SKIN_PAD
	box.expand_margin_right = SKIN_PAD
	box.expand_margin_top = SKIN_PAD
	box.expand_margin_bottom = SKIN_PAD
	box.content_margin_left = pad_h
	box.content_margin_right = pad_h
	box.content_margin_top = pad_v
	box.content_margin_bottom = pad_v
	return box

## Рамка окна или панели. ornate — с филигранью в углах (крупные окна, карточка юнита).
static func panel(ornate: bool = false, pad: float = 14.0) -> StyleBox:
	return _box("panel_ornate" if ornate else "panel_plain", ORNATE_MARGIN if ornate else PANEL_MARGIN, pad, pad * 0.75)

## Состояние кнопки: "normal", "hover", "pressed", "disabled".
static func button(state: String = "normal", pad: float = 10.0) -> StyleBox:
	var tex_name := "button_" + state
	if _tex(tex_name) == null:
		tex_name = "button_normal"
	return _box(tex_name, BUTTON_MARGIN, pad, pad * 0.5)

## Оформить кнопку целиком. selected — «нажатое/выбранное» состояние (вкладка, слот):
## тогда и обычный вид — подсвеченная рамка.
static func apply_button(b: Button, selected: bool = false, pad: float = 10.0) -> void:
	if b == null:
		return
	var normal := button("hover" if selected else "normal", pad)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", button("hover", pad))
	b.add_theme_stylebox_override("pressed", button("pressed", pad))
	b.add_theme_stylebox_override("hover_pressed", button("hover", pad))
	b.add_theme_stylebox_override("disabled", button("disabled", pad))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, GOLD_HI if selected else GOLD)
	b.add_theme_color_override("font_disabled_color", DISABLED)

## Квадратная иконка-кнопка (способность, заклинание): рамка без внутренних полей,
## чтобы картинка занимала кнопку целиком.
static func apply_icon_button(b: Button, selected: bool = false) -> void:
	apply_button(b, selected, 4.0)

static func apply_panel(p: Control, ornate: bool = false, pad: float = 14.0) -> void:
	if p == null:
		return
	p.add_theme_stylebox_override("panel", panel(ornate, pad))

## Плоская полоска: тёмная подложка и сплошная заливка.
static func style_bar(bar: Range, fill_color: Color) -> void:
	if bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = BAR_BG
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)

static func make_bar(fill_color: Color, min_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size = min_size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	style_bar(bar, fill_color)
	return bar

## Шрифт заголовков (Cormorant Garamond, жирный) — только для крупных заголовков:
## названия окон, имена богов и врагов. Основной текст — шрифт темы (Open Sans SemiBold).
static func title_font() -> Font:
	if not _cache.has("title_font"):
		var f: Font = null
		if ResourceLoader.exists(TITLE_FONT_PATH):
			var base := load(TITLE_FONT_PATH) as FontFile
			var v := FontVariation.new()
			v.base_font = base
			v.variation_opentype = {"wght": 700}
			# lnum — цифры одной высоты (у Cormorant по умолчанию «старостильные»).
			v.opentype_features = {"lnum": 1}
			f = v
		_cache["title_font"] = f
	return _cache["title_font"]

static func make_title(text: String, size: int = 30, color: Color = GOLD) -> Label:
	var lbl := Label.new()
	lbl.text = text
	apply_title(lbl, size, color)
	return lbl

static func apply_title(lbl: Control, size: int = 30, color: Color = GOLD) -> void:
	var f := title_font()
	if f != null:
		lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)

## Имя юнита — жирным основным шрифтом (Open Sans с утолщением): заголовочный
## Cormorant на мелких карточках выглядит слишком тонким.
static func name_font() -> Font:
	if not _cache.has("name_font"):
		var v := FontVariation.new()
		v.base_font = ThemeDB.fallback_font
		v.variation_embolden = 0.7
		_cache["name_font"] = v
	return _cache["name_font"]

static func apply_name_font(lbl: Control, size: int = 20, color: Color = GOLD_HI) -> void:
	lbl.add_theme_font_override("font", name_font())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)

## Подбирает размер шрифта надписи в одну строку: от max_size вниз, пока текст не
## влезет в ширину width (по умолчанию — текущая ширина надписи). Ниже min_size не идёт.
static func fit_font(lbl: Label, max_size: int, min_size: int = 10, width: float = -1.0) -> void:
	if lbl == null:
		return
	var orig_size := lbl.size
	var w: float = width if width > 0.0 else lbl.size.x
	var font: Font = lbl.get_theme_font("font")
	var outline := float(lbl.get_theme_constant("outline_size"))
	# Сначала только меряем шрифтом, надпись не трогаем: иначе она растягивается
	# под пробный крупный шрифт и потом не сжимается обратно.
	var size := max_size
	var fits := true
	if font != null and w > 0.0 and lbl.text != "":
		fits = font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + outline <= w
		while not fits and size > min_size:
			size -= 1
			fits = font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + outline <= w
	if fits:
		# Одна строка; многоточие — чтобы надпись не раздувалась шире рамки.
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		# Не влезло даже мелким шрифтом (длинная подпись вроде «Выбыл до конца миссии: …») —
		# переносим по словам, а не обрезаем.
		lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", size)
	# Сбрасываем запомненный минимальный размер (он мог остаться от прежнего текста),
	# иначе возврат к размеру рамки упрётся в устаревший минимум.
	lbl.update_minimum_size()
	lbl.size = orig_size
## Тонкий золотой разделитель.
static func make_divider() -> TextureRect:
	var t := TextureRect.new()
	t.texture = _tex("divider")
	t.custom_minimum_size = Vector2(0, 12)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## Подложка под модальным окном: размытая и притушенная картинка того, что под ним
## (хаб, бой), вместо сплошной чёрной заливки. Возвращает ColorRect во весь экран.
static func make_backdrop() -> ColorRect:
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.75)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _cache.has("blur_shader"):
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur = 2.5;
uniform vec4 tint : source_color = vec4(0.03, 0.04, 0.09, 0.62);
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, blur).rgb;
	COLOR = vec4(mix(c, tint.rgb, tint.a), 1.0);
}
"""
		_cache["blur_shader"] = sh
	var mat := ShaderMaterial.new()
	mat.shader = _cache["blur_shader"]
	bg.material = mat
	return bg
