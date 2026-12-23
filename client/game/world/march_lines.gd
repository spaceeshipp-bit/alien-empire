extends Node2D
## The paths of armies on the move, each order in a line of its own: an attack is a
## solid line with chevrons, a scout dots, gatherers short dashes, a camp a dash and
## a dot, a reinforcement two lines side by side, and whoever comes home a faint
## dashed line. Color says whose. An attack on you is wide, red and pulsing.
## Drawn anew each frame, only the part on the screen, with one draw call for each run of dashes.

const Palette := preload("res://art/palette.gd")

## Dash and gap in screen pixels; no dash means a solid line.
const DASHES := {"scout": [2.0, 11.0], "gather": [13.0, 9.0], "camp": [22.0, 16.0], "back": [9.0, 13.0]}
const FLOW := 26.0  # pixels a second

var marches: Array = []  # Dictionaries: a, b (pixels at zoom 1), at, order, back, color, danger, chosen
var zoom: float = 1.0
var view := Rect2()
var _time: float = 0.0
var _drawn: bool = false


func _process(delta: float) -> void:
	_time += delta
	if not marches.is_empty() or _drawn:
		queue_redraw()


func _draw() -> void:
	_drawn = false
	for march: Dictionary in marches:
		var part: PackedVector2Array = clip(march["a"], march["b"], view.grow(60.0 / zoom))
		if part.size() < 2:
			continue
		_drawn = true
		_draw_line(march, part)


## A line about to end may have no room for a single dash, which the engine calls an error.
func _strokes(points: PackedVector2Array, color: Color, wide: float) -> void:
	if not points.is_empty():
		draw_multiline(points, color, wide)


func _draw_line(march: Dictionary, part: PackedVector2Array) -> void:
	var a: Vector2 = part[0]
	var b: Vector2 = part[1]
	var px: float = 1.0 / zoom
	var along: Vector2 = (b - a).normalized()
	var side: Vector2 = along.orthogonal() * px
	var color: Color = march["color"]
	var from: float = (march["a"] as Vector2).distance_to(a)  # dashes don't jump as the view moves
	if march["danger"]:
		var beat: float = 0.5 + 0.5 * sin(_time * 5.0)
		draw_line(a, b, Color(Palette.DANGER, 0.16 + 0.14 * beat), (22.0 + 8.0 * beat) * px)
		draw_line(a, b, Color(Palette.DANGER, 0.95), 6.0 * px)
		_strokes(_chevrons(a, b, along, side, 46.0, 11.0, from), Color(1.0, 0.92, 0.88), 4.0 * px)
		return
	var order: String = "back" if march["back"] else march["order"]
	var strength: float = 1.0 if march["chosen"] else 0.5 if march["back"] else 0.85
	color.a = strength
	if not march["back"]:  # a shade underneath, so lines read on light stone
		draw_line(a, b, Color(0.02, 0.03, 0.07, 0.45), (15.0 if order == "reinforce" else 9.0) * px)
	match order:
		"attack":
			draw_line(a, b, color, 4.0 * px)
			_strokes(_chevrons(a, b, along, side, 40.0, 8.0, from), color.lightened(0.35), 3.0 * px)
		"ambush":
			_strokes(_dashes(a, b, along, 24.0 * px, 16.0 * px, 0.0, from), color, 4.0 * px)
			_strokes(_chevrons(a, b, along, side, 40.0, 8.0, from), color.lightened(0.35), 3.0 * px)
		"reinforce":
			draw_line(a + side * 4.5, b + side * 4.5, color, 3.0 * px)
			draw_line(a - side * 4.5, b - side * 4.5, color, 3.0 * px)
		_:
			var dash: Array = DASHES.get(order, DASHES["gather"])
			var wide: float = 6.0 if order == "scout" else 3.0 if march["back"] else 4.0
			_strokes(_dashes(a, b, along, (dash[0] if order != "scout" else 5.0) * px, dash[1] * px, 0.0, from), color, wide * px)
			if order == "camp":
				_strokes(_dashes(a, b, along, 5.0 * px, (dash[0] + dash[1] - 5.0) * px, (dash[0] + 6.0) * px, from), color, wide * px)


func _dashes(a: Vector2, b: Vector2, along: Vector2, dash: float, gap: float, shift: float, from: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var far: float = a.distance_to(b)
	var at: float = fposmod(_time * FLOW / zoom - from + shift, dash + gap) - dash - gap
	while at < far:
		if at + dash > 0.0:
			out.append(a + along * maxf(at, 0.0))
			out.append(a + along * minf(at + dash, far))
		at += dash + gap
	return out


func _chevrons(a: Vector2, b: Vector2, along: Vector2, side: Vector2, gap: float, size: float, from: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var far: float = a.distance_to(b)
	var at: float = fposmod(_time * FLOW * 1.4 / zoom - from, gap / zoom)
	while at < far:
		var tip: Vector2 = a + along * at
		var back: Vector2 = tip - along * size / zoom
		out.append_array(PackedVector2Array([back + side * size, tip, tip, back - side * size]))
		at += gap / zoom
	return out


## The part of a line inside a rectangle, or nothing.
static func clip(a: Vector2, b: Vector2, inside: Rect2) -> PackedVector2Array:
	var from: float = 0.0
	var to: float = 1.0
	var way: Vector2 = b - a
	for axis in 2:
		if absf(way[axis]) < 0.001:
			if a[axis] < inside.position[axis] or a[axis] > inside.end[axis]:
				return PackedVector2Array()
			continue
		var enter: float = (inside.position[axis] - a[axis]) / way[axis]
		var leave: float = (inside.end[axis] - a[axis]) / way[axis]
		from = maxf(from, minf(enter, leave))
		to = minf(to, maxf(enter, leave))
	return PackedVector2Array([a + way * from, a + way * to]) if from < to else PackedVector2Array()
