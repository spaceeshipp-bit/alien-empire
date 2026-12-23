extends Control
## What wants the player outside the part of the base on the screen: an attack at the
## gate, a building or a job that is done. A round button at the screen's edge, pointing
## the way; a tap goes there. A job's mark is gone once the player has seen its building.

signal go(mark: Dictionary)

const Plan := preload("res://game/base/plan.gd")
const Look := preload("res://game/base/look.gd")
const Palette := preload("res://art/palette.gd")

const SIDE := 100.0  # to the finger; the disc is smaller
const DISC := 36.0
const APART := 104.0
const MOST := 4
const SEEN_S := 0.6

## [{"id", "at": base pixels, "icon", "color", "stays": until taken away, not until seen}]
var _marks: Array = []
var _buttons: Dictionary = {}  # id -> Button
var _seen: Dictionary = {}  # id -> seconds in sight


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func add(mark: Dictionary) -> void:
	remove(mark["id"])
	if mark.get("stays", false):
		_marks.push_front(mark)
	else:
		_marks.append(mark)


func remove(id: String) -> void:
	_marks = _marks.filter(func(m: Dictionary) -> bool: return m["id"] != id)
	_seen.erase(id)


func has(id: String) -> bool:
	return _marks.any(func(m: Dictionary) -> bool: return m["id"] == id)


## The ids shown now.
func showing() -> Array:
	return _buttons.keys().filter(func(id: String) -> bool: return (_buttons[id] as Button).visible)


func button(id: String) -> Button:
	return _buttons.get(id)


## Once a frame. free: the open part of the screen. held: a finger is on a button, so none moves or goes.
func follow(colony: Node2D, free: Rect2, delta: float, held: bool) -> void:
	if _buttons.values().any(func(b: Button) -> bool: return b.button_pressed):
		held = true
	if held:
		return
	var sight: Rect2 = colony.shown()
	var out: Array = []
	for m: Dictionary in _marks.duplicate():
		if sight.has_point(m["at"]):
			if not m.get("stays", false):
				_seen[m["id"]] = float(_seen.get(m["id"], 0.0)) + delta
				if float(_seen[m["id"]]) >= SEEN_S:
					remove(m["id"])
		else:
			out.append(m)
	out = out.slice(0, MOST)
	var wanted: Array = out.map(func(m: Dictionary) -> String: return m["id"])
	for id: String in _buttons.keys():
		if not wanted.has(id):
			(_buttons[id] as Button).queue_free()
			_buttons.erase(id)
	var box: Rect2 = free.grow(-SIDE / 2.0)
	var taken: Array = []
	for m: Dictionary in out:
		var way: Vector2 = colony.to_screen(m["at"]) - box.get_center()
		var at: Vector2 = _edge(box, way)
		for i in 24:  # on along the edge until it has room
			if not taken.any(func(p: Vector2) -> bool: return p.distance_to(at) < APART):
				break
			at = _edge(box, (at - box.get_center()).rotated(0.09))
		taken.append(at)
		_show(m, at, way.angle())


static func _edge(box: Rect2, way: Vector2) -> Vector2:
	var half: Vector2 = box.size / 2.0
	var grow: float = minf(half.x / maxf(0.001, absf(way.x)), half.y / maxf(0.001, absf(way.y)))
	return box.get_center() + way * grow


func _show(mark: Dictionary, at: Vector2, angle: float) -> void:
	var b: Button = _buttons.get(mark["id"])
	if b == null:
		b = Button.new()
		b.name = "Mark_" + str(mark["id"])
		b.size = Vector2(SIDE, SIDE)
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.pressed.connect(func() -> void: go.emit(mark))
		b.draw.connect(_draw_mark.bind(b, mark))
		add_child(b)
		_buttons[mark["id"]] = b
	b.position = at - b.size / 2.0
	if absf(angle_difference(float(b.get_meta("angle", 9.0)), angle)) > 0.01:
		b.set_meta("angle", angle)
		b.queue_redraw()


func _draw_mark(b: Button, mark: Dictionary) -> void:
	var color: Color = mark["color"]
	var middle: Vector2 = b.size / 2.0
	var way := Vector2.from_angle(float(b.get_meta("angle", 0.0)))
	b.draw_colored_polygon(PackedVector2Array([middle + way * (DISC + 13.0), middle + way.rotated(0.42) * (DISC - 1.0), middle + way.rotated(-0.42) * (DISC - 1.0)]), color)
	b.draw_circle(middle, DISC, color)
	b.draw_circle(middle, DISC - 3.0, Color(0.05, 0.08, 0.15, 0.97))
	b.draw_texture_rect(Plan.icon(mark["icon"]), Rect2(middle - Vector2(22, 22), Vector2(44, 44)), false)
