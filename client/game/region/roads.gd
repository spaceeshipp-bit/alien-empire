extends Node2D
## Dirt roads: strips laid over the ground, seen through the same lens. Armies follow them.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const WIDE := 104.0
const LOOP := 420.0  # land units until the picture repeats

const ROAD := Land.PROJECT + """
void vertex() {
	spot = VERTEX;
	VERTEX = lens(spot);
	nearness = near_at(spot);
}
void fragment() {
	vec4 dirt = texture(TEXTURE, UV);
	COLOR = vec4(air(dirt.rgb, nearness, spot), dirt.a * 0.86 * smoothstep(0.22, 0.42, nearness));
}
"""


## roads: arrays of land points, already smooth.
func lay(roads: Array, land: Land) -> void:
	material = land.lens_material(ROAD)
	for road: PackedVector2Array in roads:
		var strip := MeshInstance2D.new()
		strip.mesh = _strip(road)
		strip.texture = load(Land.DIR + "road.webp")
		strip.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		strip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		strip.use_parent_material = true
		RenderingServer.canvas_item_set_custom_rect(strip.get_canvas_item(), true, Rect2(-1e7, -1e7, 2e7, 2e7))
		add_child(strip)


static func _strip(road: PackedVector2Array) -> ArrayMesh:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var gone: float = 0.0
	for i in road.size():
		var ahead: Vector2 = (road[mini(i + 1, road.size() - 1)] - road[maxi(i - 1, 0)]).normalized()
		# Drivers wander: the track shifts, and spreads and narrows
		var drift: float = sin(road[i].x * 0.011 + road[i].y * 0.017) + 0.6 * sin(road[i].x * 0.031 - road[i].y * 0.023)
		var side: Vector2 = ahead.orthogonal() * WIDE / 2.0 * (1.0 + 0.16 * drift)
		if i > 0:
			gone += road[i].distance_to(road[i - 1])
		for edge: float in [-1.0, 1.0]:
			var at: Vector2 = road[i] + side * edge
			points.append(Vector2(at.x, at.y * Lens.SQUASH))
			uvs.append(Vector2(gone / LOOP, 0.5 + 0.5 * edge))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return out


## A smooth line through points (Catmull-Rom), a point about every 40 units.
static func smooth(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var a: Vector2 = points[maxi(i - 1, 0)]
		var b: Vector2 = points[i]
		var c: Vector2 = points[i + 1]
		var d: Vector2 = points[mini(i + 2, points.size() - 1)]
		var steps: int = maxi(2, int(b.distance_to(c) / 40.0))
		for k in steps:
			out.append(b.cubic_interpolate(c, a, d, float(k) / steps))
	out.append(points[-1])
	return out
