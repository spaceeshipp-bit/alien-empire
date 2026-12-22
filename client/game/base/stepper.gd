extends HBoxContainer
## A number with - and + beside it, and Max. Holding + or - runs on.

signal changed(value: int)

const Look := preload("res://game/base/look.gd")
const S := preload("res://game/strings.gd")

var value: int = 0
var least: int = 0
var most: int = 0

var _shown: Label
var _held: int = 0
var _hold_t: float = 0.0


func setup(start: int, from: int, to: int) -> void:
	least = from
	most = to
	value = clampi(start, from, maxi(from, to))
	add_theme_constant_override("separation", 6)
	add_child(_key("-", -1))
	_shown = Look.label(str(value), 26)
	_shown.custom_minimum_size = Vector2(56, 0)
	_shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_shown)
	add_child(_key("+", 1))
	var top: Button = Look.button(S.t("stepper.max"), func() -> void: set_value(most))
	top.name = "Max"
	top.custom_minimum_size.x = 84
	add_child(top)


func set_value(to: int) -> void:
	var next: int = clampi(to, least, maxi(least, most))
	if next == value:
		return
	value = next
	_shown.text = str(value)
	changed.emit(value)


func _key(text: String, step: int) -> Button:
	var out: Button = Look.button(text, func() -> void: pass)
	out.name = "Less" if step < 0 else "More"
	out.custom_minimum_size.x = 84
	out.button_down.connect(func() -> void:
		set_value(value + step)
		_held = step
		_hold_t = 0.45)
	out.button_up.connect(func() -> void: _held = 0)
	return out


func _process(delta: float) -> void:
	if _held == 0:
		return
	_hold_t -= delta
	if _hold_t <= 0.0:
		_hold_t = 0.06
		set_value(value + _held)
