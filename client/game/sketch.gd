extends RefCounted
## Collects flat shapes with soft edges into one vertex-colored mesh. A whole
## landscape of polygons, lines and glows then costs one draw call, stays sharp
## at any size, and is only ever built once. Shapes stack in the order added.

## How far edges fade out, in pixels, instead of multisampling.
const SOFT := 0.8

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var out := ArrayMesh.new()
	if not _indices.is_empty():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return out


func triangle_count() -> int:
	return _indices.size() / 3


func triangle(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	var at: int = _points.size()
	_points.append_array(PackedVector2Array([a, b, c]))
	_colors.append_array(PackedColorArray([ca, cb, cc]))
	_indices.append_array(PackedInt32Array([at, at + 1, at + 2]))


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var at: int = _points.size()
	_points.append_array(PackedVector2Array([a, b, c, d]))
	_colors.append_array(PackedColorArray([ca, cb, cc, cd]))
	_indices.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))


## Any simple polygon, filled with one color.
func fill(polygon: PackedVector2Array, color: Color) -> void:
	var order: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
	var at: int = _points.size()
	_points.append_array(polygon)
	for i in polygon.size():
		_colors.append(color)
	for i: int in order:
		_indices.append(at + i)


## A convex polygon as a fan around a middle point, each corner with its own color.
func fan(polygon: PackedVector2Array, middle: Vector2, middle_color: Color, colors: PackedColorArray) -> void:
	var at: int = _points.size()
	_points.append(middle)
	_colors.append(middle_color)
	_points.append_array(polygon)
	_colors.append_array(colors)
	for i in polygon.size():
		_indices.append_array(PackedInt32Array([at, at + 1 + i, at + 1 + (i + 1) % polygon.size()]))


## A disc fading from its middle to its rim.
func disc(center: Vector2, radius: Vector2, inner: Color, outer: Color, turn: float = 0.0, sides: int = 28) -> void:
	var points: PackedVector2Array = oval(center, radius, turn, sides)
	var colors := PackedColorArray()
	colors.resize(sides)
	colors.fill(outer)
	fan(points, center, inner, colors)


static func oval(center: Vector2, radius: Vector2, turn: float = 0.0, sides: int = 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		points.append(center + (Vector2.from_angle(TAU * i / sides) * radius).rotated(turn))
	return points


## The unit sideways direction at each point, longer at corners so lines keep their width.
static func normals(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n: int = points.size()
	for i in n:
		var before: Vector2 = points[(i - 1 + n) % n] if closed or i > 0 else points[i]
		var after: Vector2 = points[(i + 1) % n] if closed or i < n - 1 else points[i]
		var a: Vector2 = (points[i] - before).normalized().orthogonal()
		var b: Vector2 = (after - points[i]).normalized().orthogonal()
		var sum: Vector2 = (a + b).normalized()
		var straight: float = maxf(0.45, sum.dot(b if b != Vector2.ZERO else a))
		out.append(sum / straight)
	return out


## A band along a line, from one sideways distance to another, one color on each edge.
func band(points: PackedVector2Array, sideways: PackedVector2Array, from: float, to: float, from_color: Color, to_color: Color, closed: bool) -> void:
	var at: int = _points.size()
	var n: int = points.size()
	for i in n:
		_points.append(points[i] + sideways[i] * from)
		_points.append(points[i] + sideways[i] * to)
		_colors.append(from_color)
		_colors.append(to_color)
	for i in (n if closed else n - 1):
		var a: int = at + i * 2
		var b: int = at + ((i + 1) % n) * 2
		_indices.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))


## A line with soft edges. With a wide soft, it's a glow.
func line(points: PackedVector2Array, width: float, color: Color, closed: bool = false, soft: float = SOFT) -> void:
	if points.size() < 2:
		return
	var sideways: PackedVector2Array = normals(points, closed)
	var clear := Color(color, 0.0)
	var half: float = width / 2.0
	band(points, sideways, -half - soft, -half, clear, color, closed)
	band(points, sideways, -half, half, color, color, closed)
	band(points, sideways, half, half + soft, color, clear, closed)


## A crystal standing on foot, leaning by turn from straight up: three long
## facets under a cut point. tones run from the lit side to the shaded one.
func crystal(foot: Vector2, width: float, height: float, turn: float, tones: Array) -> void:
	var w: float = width / 2.0
	var cap: float = minf(width * 1.1, height * 0.42)
	var shape: Array = [Vector2(-w, 0), Vector2(-w, cap - height), Vector2(-w * 0.1, -height), Vector2(w, cap * 1.15 - height),
			Vector2(w, 0), Vector2(-w * 0.3, w * 0.35), Vector2(-w * 0.3, cap * 1.3 - height), Vector2(w * 0.45, w * 0.3), Vector2(w * 0.45, cap * 1.4 - height)]
	var p := PackedVector2Array()
	for v: Vector2 in shape:
		p.append(foot + v.rotated(turn))
	var lit: Color = tones[0]
	var mid: Color = tones[1]
	var shade: Color = tones[2]
	var low := Color(0.13, 0.08, 0.3)
	line(PackedVector2Array([p[0], p[1], p[2], p[3], p[4]]), 2.0, Color(low, 0.55), false, 1.2)
	quad(p[0], p[1], p[6], p[5], lit.lerp(low, 0.45), lit, lit, lit.lerp(low, 0.35))
	quad(p[5], p[6], p[8], p[7], mid.lerp(low, 0.45), mid, mid, mid.lerp(low, 0.45))
	quad(p[7], p[8], p[3], p[4], shade.lerp(low, 0.5), shade, shade, shade.lerp(low, 0.5))
	triangle(p[1], p[2], p[6], lit, Color.WHITE, lit.lightened(0.25))
	triangle(p[6], p[2], p[8], mid.lightened(0.15), Color.WHITE, mid.lightened(0.1))
	triangle(p[8], p[2], p[3], shade.lightened(0.1), mid, shade)
	line(PackedVector2Array([p[1], p[2], p[3]]), 0.7, Color(1.0, 1.0, 1.0, 0.75))


## A loose splinter of cut glass.
func splinter(at: Vector2, length: float, turn: float, tones: Array) -> void:
	var w: float = length * 0.26
	var p := PackedVector2Array()
	for v: Vector2 in [Vector2(0, -length * 0.58), Vector2(w, 0), Vector2(w * 0.1, length * 0.42), Vector2(-w * 0.85, length * 0.05), Vector2(w * 0.15, 0)]:
		p.append(at + v.rotated(turn))
	triangle(p[0], p[4], p[3], Color.WHITE, tones[0], tones[0])
	triangle(p[0], p[1], p[4], tones[1], tones[1], tones[1])
	triangle(p[3], p[4], p[2], tones[1], tones[2], tones[2])
	triangle(p[4], p[1], p[2], tones[2], tones[2], tones[2])
	line(PackedVector2Array([p[0], p[1], p[2], p[3]]), 0.5, Color(1.0, 1.0, 1.0, 0.45), true)
