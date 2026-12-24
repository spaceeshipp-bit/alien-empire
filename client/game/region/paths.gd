extends Node2D
## The ways armies still have before them, on the ground, a line of its own for each order: an attack is
## solid with chevrons, a scout dots, gatherers short dashes, a camp dash and dot, an ambush dashes
## with chevrons, a reinforcement two
## lines, whoever comes home faint dashes. Color says whose. An attack on you is wide, red and
## pulsing. A bridge held against you is barred: a crossed barrier over the road at both ends.

const Lens := preload("res://game/region/lens.gd")
const Ink := preload("res://game/region/ink.gd")
const Marks := preload("res://game/region/marks.gd")
const Palette := preload("res://art/palette.gd")

## Dash and gap in screen pixels.
const DASHES := {"scout": [4.0, 10.0], "gather": [13.0, 9.0], "camp": [22.0, 16.0], "back": [9.0, 13.0]}
const FLOW := 26.0  # pixels a second

var lens: Lens
var armies: Array = []
var chosen: Variant = null
var bars: Array = []  # bridges held against you: [middle, direction, side]
var _ink := Ink.new()


func _draw() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	var window: Rect2 = get_viewport_rect().grow(40.0)
	var seen: Rect2 = lens.seen(get_viewport_rect().size).grow(300.0)
	for bar: Array in bars:
		_barrier(bar[0], bar[1], bar[2], lens.nearness(bar[0]))
	for army: Dictionary in armies:
		if army.get("hidden", false) or army["busy"]:
			continue
		var color: Color = Palette.DANGER if army["danger"] else Marks.SIDES[army["side"]]
		var style: String = "danger" if army["danger"] else "back" if army["back"] else army["order"]
		color.a = 1.0 if army["id"] == chosen else 0.45 if army["back"] else 0.8
		var beat: float = 0.5 + 0.5 * sin(clock * 5.0)
		var gone: float = -clock * FLOW  # how far along the dashes are, so they flow
		var path: PackedVector2Array = army["path"]
		var before: Vector2 = lens.to_screen(army["at"])
		var out: bool = false  # of sight
		for i in range(int(army["next"]), path.size()):
			if not seen.has_point(path[i]):
				out = true
				continue
			if out:
				out = false
				before = lens.to_screen(path[i])
				continue
			var faint: float = smoothstep(0.24, 0.4, lens.nearness(path[i]))
			var here: Vector2 = lens.to_screen(path[i])
			if before.distance_squared_to(here) < 200.0 and i < path.size() - 1:
				continue  # short bits add nothing
			if faint > 0.0 and (window.has_point(here) or window.has_point(before)):
				_stretch(before, here, gone, style, Color(color, color.a * faint), beat)
			gone += before.distance_to(here)
			before = here
	_ink.flush(self)


## At both ends of a bridge held against you.
func _barrier(middle: Vector2, way: Vector2, whose: String, near: float) -> void:
	var clear: float = smoothstep(0.1, 0.18, near)
	if clear <= 0.0:
		return
	var color := Color(Marks.SIDES[whose], clear)
	var dark := Color(Marks.INK, 0.9 * clear)
	var wide: float = clampf(6.5 * near, 2.5, 4.5)
	var size: float = clampf(30.0 * near, 9.0, 19.0)  # of the cross and the posts, in pixels
	for end: float in [-1.0, 1.0]:
		var side: Vector2 = way.orthogonal() * 120.0
		var a: Vector2 = lens.to_screen(middle + way * end * 330.0 - side)
		var b: Vector2 = lens.to_screen(middle + way * end * 330.0 + side)
		for post: Vector2 in [a, b]:
			_ink.line(post + Vector2(0, 3), post - Vector2(0, size + 2), wide + 4.0, dark)
			_ink.line(post + Vector2(0, 1), post - Vector2(0, size), wide, color)
		var up := Vector2(0, -size * 0.6)
		_ink.line(a + up, b + up, wide + 4.0, dark)
		_ink.line(a + up, b + up, wide, color)
		var at: Vector2 = (a + b) / 2.0 + up
		for pass_: Array in [[wide + 5.0, dark, 2.0], [wide, color, 0.0]]:
			var arm: float = size + float(pass_[2])
			_ink.line(at - Vector2(arm, arm), at + Vector2(arm, arm), pass_[0], pass_[1])
			_ink.line(at + Vector2(-arm, arm), at + Vector2(arm, -arm), pass_[0], pass_[1])


## A short bit of a line. gone: its length up to here.
func _stretch(a: Vector2, b: Vector2, gone: float, style: String, color: Color, beat: float) -> void:
	var far: float = a.distance_to(b)
	if far < 0.5:
		return
	var way: Vector2 = (b - a) / far
	var side: Vector2 = way.orthogonal()
	match style:
		"danger":
			_ink.line(a, b, 17.0 + 7.0 * beat, Color(color, color.a * (0.16 + 0.16 * beat)))
			_ink.line(a, b, 4.5, color)
			_chevrons(a, way, side, far, gone, 46.0, 10.0, Color(1.0, 0.86, 0.8, color.a))
		"attack", "hold", "siege":
			_ink.line(a, b, 3.0, color)
			_chevrons(a, way, side, far, gone, 40.0, 7.0, Color(color.lightened(0.35), color.a))
		"ambush":
			_dashes(a, way, far, gone, 24.0, 40.0, 3.0, color)
			_chevrons(a, way, side, far, gone, 40.0, 7.0, Color(color.lightened(0.35), color.a))
		"reinforce":
			_ink.line(a + side * 3.5, b + side * 3.5, 2.0, color)
			_ink.line(a - side * 3.5, b - side * 3.5, 2.0, color)
		_:
			var dash: Array = DASHES.get(style, DASHES["gather"])
			_dashes(a, way, far, gone, dash[0], dash[0] + dash[1], 4.0 if style == "scout" else 2.5, color)
			if style == "camp":
				_dashes(a, way, far, gone - float(dash[0]) - 6.0, 4.0, dash[0] + dash[1], 2.5, color)


func _dashes(a: Vector2, way: Vector2, far: float, gone: float, dash: float, every: float, wide: float, color: Color) -> void:
	var at: float = -fposmod(gone, every)
	while at < far:
		var from: float = maxf(at, 0.0)
		var to: float = minf(at + dash, far)
		if to - from > 0.3:
			_ink.line(a + way * from, a + way * to, wide, color)
		at += every


func _chevrons(a: Vector2, way: Vector2, side: Vector2, far: float, gone: float, every: float, size: float, color: Color) -> void:
	var at: float = every - fposmod(gone, every)
	while at < far:
		var tip: Vector2 = a + way * at
		_ink.line(tip - way * size + side * size, tip, 2.5, color)
		_ink.line(tip - way * size - side * size, tip, 2.5, color)
		at += every
