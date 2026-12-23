extends RefCounted
## Collects lines and filled shapes and draws them all at once: hundreds of them are one draw call.

const SOFT := 0.8  # the width of a line's soft edge

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _order := PackedInt32Array()


## Draws what was collected and starts anew.
func flush(on: CanvasItem) -> void:
	if not _order.is_empty():
		RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), _order, _points, _colors)
	_points.clear()
	_colors.clear()
	_order.clear()


func box(at: Rect2, color: Color) -> void:
	shape([at.position, Vector2(at.end.x, at.position.y), at.end, Vector2(at.position.x, at.end.y)], color)


## A filled shape without dents.
func shape(points: PackedVector2Array, color: Color) -> void:
	var from: int = _points.size()
	_points.append_array(points)
	for i in points.size():
		_colors.append(color)
	for i in range(1, points.size() - 1):
		_order.append_array([from, from + i, from + i + 1])


func line(a: Vector2, b: Vector2, wide: float, color: Color) -> void:
	var clear := Color(color, 0.0)
	var side: Vector2 = (b - a).normalized().orthogonal()
	var core: Vector2 = side * wide / 2.0
	var soft: Vector2 = side * (wide / 2.0 + SOFT)
	var at: int = _points.size()
	_points.append_array(PackedVector2Array([a - soft, b - soft, a - core, b - core, a + core, b + core, a + soft, b + soft]))
	_colors.append_array(PackedColorArray([clear, clear, color, color, color, color, clear, clear]))
	_order.append_array(PackedInt32Array([at, at + 1, at + 2, at + 1, at + 3, at + 2, at + 2, at + 3, at + 4, at + 3, at + 5, at + 4, at + 4, at + 5, at + 6, at + 5, at + 7, at + 6]))


func outline(points: PackedVector2Array, wide: float, color: Color) -> void:
	for i in points.size():
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		var along: Vector2 = (b - a).normalized() * wide * 0.4
		line(a - along, b + along, wide, color)
