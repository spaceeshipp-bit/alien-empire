extends Node2D
## Names, times and signs on the region: thin lines, small letters, one color and one shape for
## each side. Nothing here is cute, and no color stands alone.

const Lens := preload("res://game/region/lens.gd")
const Places := preload("res://game/region/places.gd")
const Columns := preload("res://game/region/columns.gd")
const Clock := preload("res://game/world/clock.gd")
const Palette := preload("res://art/palette.gd")

const SIDES: Dictionary = {"yours": Color(0.45, 0.86, 1.0), "guild": Color(0.42, 0.92, 0.6), "rival": Color(1.0, 0.62, 0.25), "chorus": Color(0.82, 0.55, 1.0), "": Color(0.80, 0.78, 0.74), "gate": Color(1.0, 0.82, 0.42)}
const INK := Color(0.02, 0.02, 0.035, 0.82)

var lens: Lens
var places: Places
var armies: Array = []
var chosen: int = -1  # of places.sites
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _order := PackedInt32Array()
var _words: Array = []  # [where, words]


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var window: Rect2 = get_viewport_rect()
	var taken: Array = []
	_points.clear()
	_colors.clear()
	_order.clear()
	_words.clear()
	if chosen >= 0:
		_ring(places.sites[chosen])
	for army: Dictionary in armies:  # armies first: their times matter most
		var here: Array = Columns.along(army["path"], army["gone"])
		var at: Vector2 = lens.to_screen(here[0])
		if lens.nearness(here[0]) < 0.3 or not window.has_point(at):
			continue
		var color: Color = Palette.DANGER if army.get("danger", false) else SIDES[army["side"]]
		var top: Vector2 = at - Vector2(0, 44)
		_box(Rect2(at.x - 0.75, top.y + 9.0, 1.5, 23.0), Color(color, 0.8))
		_plate(font, top, army["side"], color, Clock.ticking(int(army["left"])), 16, taken, army.get("danger", false))
	for i in range(places.sites.size() - 1, -1, -1):  # near ones first
		var site: Dictionary = places.sites[i]
		var size: float = places.wide(site)
		var at: Vector2 = lens.to_screen(site["at"])
		if size < 34.0 or not window.grow(-8.0).has_point(at):
			continue
		var side: String = "gate" if site["kind"] == "gate" and site["side"] == "" else site["side"]
		var words: String = site["name"] if size > 66.0 or i == chosen else ""
		var level: String = str(site["level"]) if int(site.get("level", 0)) > 0 else ""
		_plate(font, at + Vector2(0, size * 0.36 + 12.0), side, SIDES[side], (level + "  " + words).strip_edges(), 16, taken)
	# All shapes are one draw and all letters another, however many signs there are
	if not _order.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _order, _points, _colors)
	for one: Array in _words:
		draw_string(font, one[0], one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.93, 0.93, 0.95))


func _box(at: Rect2, color: Color) -> void:
	_shape([at.position, Vector2(at.end.x, at.position.y), at.end, Vector2(at.position.x, at.end.y)], color)


## A filled shape without dents.
func _shape(points: PackedVector2Array, color: Color) -> void:
	var from: int = _points.size()
	_points.append_array(points)
	for i in points.size():
		_colors.append(color)
	for i in range(1, points.size() - 1):
		_order.append_array([from, from + i, from + i + 1])


## A closed line with soft edges.
func _outline(points: PackedVector2Array, wide: float, color: Color) -> void:
	var clear := Color(color, 0.0)
	for i in points.size():
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		var side: Vector2 = (b - a).normalized().orthogonal()
		var along: Vector2 = (b - a).normalized() * wide * 0.4
		var from: int = _points.size()
		for one: Array in [[-wide / 2.0 - 0.8, clear], [-wide / 2.0, color], [wide / 2.0, color], [wide / 2.0 + 0.8, clear]]:
			_points.append_array([a - along + side * float(one[0]), b + along + side * float(one[0])])
			_colors.append_array([one[1], one[1]])
		for k in 3:
			var at: int = from + k * 2
			_order.append_array([at, at + 1, at + 2, at + 1, at + 3, at + 2])


## One line of text beside its side's sign, over a thin rule in the side's color.
func _plate(font: Font, at: Vector2, side: String, color: Color, words: String, px: int, taken: Array, danger: bool = false) -> void:
	var wide: float = 24.0 + (font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 8.0 if not words.is_empty() else 0.0)
	var box := Rect2(at - Vector2(wide / 2.0, 11), Vector2(wide, 23))
	for other: Rect2 in taken:
		if box.intersects(other):
			box.position.y = other.end.y + 3.0
	taken.append(box)
	_box(box, Color(0.22, 0.02, 0.03, 0.9) if danger else INK)
	_box(Rect2(box.position + Vector2(0, box.size.y - 1.5), Vector2(box.size.x, 1.5)), Color(color, 0.95))
	_sign(box.position + Vector2(13, 11), 6.0, "danger" if danger else side, color)
	if not words.is_empty():
		_words.append([box.position + Vector2(25, 11 + px * 0.36), words])


func _sign(at: Vector2, r: float, side: String, color: Color) -> void:
	var points := PackedVector2Array()
	match side:
		"yours":
			for i in 6:
				points.append(Vector2.from_angle(TAU * i / 6.0) * r)
		"guild":
			points = [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r * 0.25), Vector2(0, r * 1.15), Vector2(-r, r * 0.25)]
		"rival":
			for i in 8:
				points.append(Vector2.from_angle(TAU * i / 8.0 - PI / 2.0) * (r * 1.2 if i % 2 == 0 else r * 0.45))
		"chorus":
			points = [Vector2(0, -r * 1.25), Vector2(r * 0.65, 0), Vector2(0, r * 1.25), Vector2(-r * 0.65, 0)]
		"danger":
			points = [Vector2(0, -r * 1.1), Vector2(r * 1.15, r * 0.9), Vector2(-r * 1.15, r * 0.9)]
		"gate":
			for i in 14:
				points.append(Vector2.from_angle(TAU * i / 14.0) * r * 0.95)
		_:
			points = [Vector2(-r, -r * 0.8), Vector2(r, -r * 0.8), Vector2(r, r * 0.8), Vector2(-r, r * 0.8)]
	for i in points.size():
		points[i] += at
	if side == "yours" or side == "danger":
		_shape(points, color)
	_outline(points, 1.6, color)


## A thin broken ring on the ground around the chosen place.
func _ring(site: Dictionary) -> void:
	var r: float = float(Places.LOOKS[site["kind"]][1]) * 0.56
	for part in 4:
		var line := PackedVector2Array()
		for i in 13:
			line.append(lens.to_screen(site["at"] + Vector2.from_angle(TAU * (part + 0.1 + i / 15.0) / 4.0) * r))
		draw_polyline(line, Color(SIDES[site["side"]], 0.95), 2.5, true)
