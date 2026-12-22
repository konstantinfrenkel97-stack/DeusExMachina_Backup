class_name Forgetting
extends RefCounted
## Правила и вид шкалы забвения — один источник для Колодца памяти, выбора миссии и
## состояния бога. На MAX бог растворяется; с DANGER_LEVEL деления шкалы краснеют.

const MAX := 5.0
const SEGMENTS := 5  # одно деление — один уровень
const DANGER_LEVEL := 4.0

const COLOR := Color(0.67, 0.51, 0.9, 1.0)
const DANGER_COLOR := Color(0.9, 0.31, 0.27, 1.0)

static func bar_color(level: float) -> Color:
	return DANGER_COLOR if level >= DANGER_LEVEL else COLOR

## «3» для целого уровня, «3,5» для дробного.
static func format_level(level: float) -> String:
	if is_equal_approx(level, roundf(level)):
		return str(int(roundf(level)))
	return ("%.1f" % level).replace(".", ",")
