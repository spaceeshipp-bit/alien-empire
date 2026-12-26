extends Control
## The commander's ability: one big round button over the sheet. Ready, it glows; aiming,
## it turns into a way out; used, a dark wedge runs down the wait and says how long.
## While a Rally lasts, a bright ring around it runs out.

signal pressed

const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")
const AbilityText := preload("res://game/ability_text.gd")

const SIZE := Vector2(132, 150)
const RADIUS := 56.0
## A second tap this soon after one that counted is the same tap. One refused for coming too early locks nothing.
const LOCK_MS := 300
const COLORS := {"orbital_strike": Palette.HEAT, "emp_pulse": Palette.ION, "rally": Palette.EYE}

var kind: String = ""
var _id: String = ""
var aiming: bool = false
var enabled: bool = false
var _wait: float = 0.0  # the share of the cooldown left
var _seconds: int = 0
var _lasts: float = 0.0  # the share of a Rally left
var _time: float = 0.0
var _pop: float = 0.0
var _down: bool = false
var _locked_until: int = 0
var _name: Label


## id: which of the abilities with this effect it is, for its name.
func setup(ability: String, id: String = "") -> void:
	kind = ability
	_id = id if not id.is_empty() else ability
	name = "Ability"
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 20)
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_name.add_theme_constant_override("outline_size", 8)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.position = Vector2(-10, SIZE.y - 30)
	_name.size = Vector2(SIZE.x + 20, 30)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	_say()


func ready_now() -> bool:
	return enabled and _wait <= 0.0


## wait and lasts are shares, 1 to 0, of the cooldown and of a Rally; seconds is what's left of the cooldown.
func show_state(on: bool, wait: float, seconds: int, lasts: float) -> void:
	if _wait > 0.0 and wait <= 0.0:
		_pop = 1.0
		Input.vibrate_handheld(30)
	enabled = on
	_wait = wait
	_seconds = seconds
	_lasts = lasts


func set_aiming(on: bool) -> void:
	aiming = on
	_say()


func _say() -> void:
	_name.text = S.t("ability.cancel") if aiming else AbilityText.short_name(_id)


func _process(delta: float) -> void:
	_time += delta
	_pop = maxf(0.0, _pop - delta * 1.6)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or press.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if press.pressed:
		_down = true
	elif _down:
		_down = false
		if Rect2(Vector2.ZERO, size).has_point(press.position) and Time.get_ticks_msec() >= _locked_until:
			if ready_now():
				_locked_until = Time.get_ticks_msec() + LOCK_MS
			pressed.emit()


func _draw() -> void:
	var c := Vector2(SIZE.x / 2.0, RADIUS + 8.0)
	var color: Color = COLORS[kind]
	var on: bool = ready_now()
	var r: float = RADIUS * (0.94 if _down else 1.0)
	if on:
		var swell: float = 0.5 + 0.5 * sin(_time * 3.0)
		draw_circle(c, r + 5.0 + 4.0 * swell, Color(color, 0.16 + 0.12 * swell))
	draw_circle(c, r, Color(0.04, 0.07, 0.14, 0.96))
	draw_circle(c, r - 5.0, Color(color, 0.42 if aiming else (0.28 if on else 0.08)))
	draw_arc(c, r - 2.0, 0.0, TAU, 64, color if on else Color(Palette.MUTED, 0.5), 5.0, true)
	if aiming:
		for way: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			draw_line(c - way * 18.0, c + way * 18.0, Color.WHITE, 7.0, true)
	else:
		draw_sign(self, kind, c, Color.WHITE if on else Color(1, 1, 1, 0.28))
	if _wait > 0.0:
		if _wait > 0.004:
			var wedge := PackedVector2Array([c])
			for i in 33:
				wedge.append(c + Vector2.from_angle(-PI / 2.0 - TAU * minf(_wait, 0.998) * i / 32.0) * (r - 5.0))
			draw_colored_polygon(wedge, Color(0.02, 0.03, 0.07, 0.62))
		var font: Font = get_theme_default_font()
		var text: String = str(_seconds)
		var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x
		draw_string_outline(font, c + Vector2(-wide / 2.0, 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, 8, Color(0, 0, 0, 0.9))
		draw_string(font, c + Vector2(-wide / 2.0, 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color.WHITE)
	if _lasts > 0.0:
		draw_arc(c, r + 5.0, -PI / 2.0, -PI / 2.0 + TAU * _lasts, 64, color, 7.0, true)
	if _pop > 0.0:
		draw_arc(c, r + 26.0 * (1.0 - _pop), 0.0, TAU, 64, Color(color, _pop), 5.0, true)


## A beam from above; rings of a pulse; arrows going up.
static func draw_sign(on: CanvasItem, kind_: String, c: Vector2, color: Color) -> void:
	match kind_:
		"orbital_strike":
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -34), c + Vector2(5, -34), c + Vector2(9, 12), c + Vector2(-9, 12)]), color)
			for i in 7:
				var way: Vector2 = Vector2.from_angle(PI * (i + 0.5) / 7.0 + PI)
				if i != 3:
					on.draw_line(c + Vector2(0, 16) + way * 14.0, c + Vector2(0, 16) + way * 26.0, color, 4.0, true)
			on.draw_arc(c + Vector2(0, 14), 28.0, 0.15 * PI, 0.85 * PI, 24, color, 5.0, true)
		"emp_pulse":
			on.draw_circle(c, 7.0, color)
			for ring: float in [17.0, 29.0]:
				for i in 3:
					on.draw_arc(c, ring, TAU * i / 3.0 + 0.2 - PI / 2.0, TAU * (i + 1) / 3.0 - 0.2 - PI / 2.0, 16, color, 5.0, true)
		"rally":
			for i in 3:
				var y: float = 24.0 - 17.0 * i
				on.draw_polyline(PackedVector2Array([c + Vector2(-23, y), c + Vector2(0, y - 17), c + Vector2(23, y)]), Color(color, color.a * (0.5 + 0.25 * i)), 7.0, true)


## The sign alone, as a picture.
static func sign_picture(ability: String, side: float) -> Control:
	var out := Control.new()
	out.custom_minimum_size = Vector2(side, side)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.draw.connect(func() -> void:
		var k: float = side / 72.0
		out.draw_set_transform(out.size / 2.0, 0.0, Vector2(k, k))
		draw_sign(out, ability, Vector2.ZERO, COLORS[ability]))
	return out
