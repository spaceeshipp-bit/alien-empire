extends Node3D
## Places that stand in the land itself: bases sunk in craters, pits, nests, gates. Each kind is one light
## model with its light baked in (tools/art/region/forts.py), drawn for all places of that kind at once,
## in the land's own rock, haze and depth, so cliffs and rubble hide what is behind them.

const Lens := preload("res://game/region/lens.gd")

const DIR := "res://art/region/"
## kind: [land units across, at size 1, how far its light and shadow fall, in land units, where on the sheet of those]
const MODELS: Dictionary = {"home": [440.0, 760.0, 0], "rival": [360.0, 640.0, 1], "guild": [350.0, 640.0, 2], "deposit": [260.0, 500.0, 3], "nest": [250.0, 460.0, 4],
	"gate": [230.0, 520.0, 5], "camp": [180.0, 360.0, 6], "rift": [320.0, 420.0, 7], "wreck": [290.0, 500.0, 8]}
const FINE: Array = [260.0, 135.0, 60.0]  # pixels: places drawn wider than this use the model of that size
const SIZES: Array = ["", "_mid", "_far", "_tiny"]
## A base gets its next buildings, guns and walls at these levels. As in tools/art/region/sites.py.
const GROWS: Array = [1, 4, 9, 15]
## The breaches in a base's rim, which roads lead to: directions on the land. As in forts.py.
const GATES: Array = [128.0, 52.0, -24.0, -112.0]
const OUTSIDE := 0.62  # from a base's middle to just outside its rim, in widths

## What lies below the ground is drawn as if just above it, in its own order, so no hole need be cut in the land.
const CODE := """
uniform sampler2D look : source_color, filter_linear_mipmap;
varying float odd;
void vertex() {
	// A point's red is its stage of growth: what the place hasn't grown yet folds away to nothing
	vec3 at = COLOR.r > INSTANCE_CUSTOM.y + 0.1 ? vec3(0.0, -500.0, 0.0) : VERTEX;
	vec4 world = MODEL_MATRIX * vec4(at, 1.0);
	spot = world.xyz;
	tint = shade(world.xz);
	odd = INSTANCE_CUSTOM.x * 40.0;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 ray = world.xyz - eye;
	vec3 stand = world.xyz;
	if (at.y < -5.5) {
		stand = eye + ray * (eye.y / (eye.y - world.y));
		stand += (world.xyz - stand) * 0.05 - normalize(ray) * 14.0;
	}
	vec4 seen = PROJECTION_MATRIX * VIEW_MATRIX * vec4(stand, 1.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * world;
	POSITION.z = seen.z / seen.w * POSITION.w;
}
void fragment() {
	vec4 seen = texture(look, UV);
	float shine = clamp((seen.a - 0.53) / 0.47, 0.0, 1.0);
	vec3 color = grade(seen.rgb, tint);
	float beat = 0.86 + 0.14 * sin(clock * 6.0 + odd + spot.x * 0.05) * sin(clock * 2.3 + odd + spot.z * 0.03);
	color = mix(color, seen.rgb * 1.25 * beat, smoothstep(0.0, 0.25, shine));
	float near = middle / -VERTEX.z;
	// Lamps cut through the haze a little
	ALBEDO = mix(air(color, spot.xz, near), color, shine * 0.45);
}
"""
## Shadow (alpha) and lamplight (color) on the land around a place.
const FLOOR := """
uniform sampler2D look : source_color, filter_linear_mipmap;
varying vec2 out_there;
varying flat vec2 edge;  // which way the nearest canyon lies, and how far off, in halves of this picture's width
void vertex() {
	out_there = VERTEX.xz * 2.0;
	edge = INSTANCE_CUSTOM.zw;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	UV = (UV + INSTANCE_CUSTOM.xy) * vec2(1.0 / 3.0);
}
void fragment() {
	vec4 seen = texture(look, UV);
	float clear = smoothstep(0.12, 0.62, middle / -VERTEX.z);
	// Nothing falls on the open canyon
	float past = dot(out_there, vec2(cos(edge.x), sin(edge.x))) - edge.y;
	clear *= max(1.0 - smoothstep(-0.14, 0.06, past), 1.0 - smoothstep(0.60, 0.70, length(out_there)));
	ALBEDO = seen.rgb * 0.42 * clear;
	ALPHA = seen.a * 0.82 * clear;
}
"""

var _many: Dictionary = {}  # kind -> a MultiMeshInstance3D for each of SIZES
var _floor := MultiMeshInstance3D.new()
var _shown: Array = []
var _edges: Dictionary = {}  # spot -> as edge_near gave it
## Where the nearest canyon is: Callable(spot, most) -> [direction in radians, distance to its rim].
var edge_near: Callable


## paint: what makes a material of shader code and pictures (land.gd).
func setup(common: String, ground: String, paint: Callable) -> void:
	var stone: ShaderMaterial = paint.call(common.replace("cull_disabled", "cull_back") % "" + ground + CODE, {"look": "forts.webp"})
	for kind: String in MODELS:
		_many[kind] = []
		for far: String in SIZES:
			_many[kind].append(_crowd(load(DIR + "forts/%s%s.obj" % [kind, far]), stone))
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	_floor = _crowd(flat, paint.call(common % ", depth_draw_never, blend_premul_alpha" + FLOOR, {"look": "forts_ground.webp"}))
	_floor.sorting_offset = -50.0


func _crowd(mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var out := MultiMeshInstance3D.new()
	out.multimesh = MultiMesh.new()
	out.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	out.multimesh.use_custom_data = true
	out.multimesh.use_colors = true  # without it the shader sees no color of the points either
	out.multimesh.mesh = mesh
	out.material_override = material
	out.custom_aabb = AABB(Vector3(-1e6, -1e4, -1e6), Vector3(2e6, 2e4, 2e6))
	out.visible = false
	add_child(out)
	return out


## How far a place of this level has grown, from 0 to 3.
static func stage(level: int) -> int:
	return maxi(0, GROWS.filter(func(from: int) -> bool: return level >= from).size() - 1)


## rows: [kind, spot, width in land units, width in pixels, a number of its own from 0 to 1, level].
func stand(rows: Array) -> void:
	if rows == _shown:
		return
	_shown = rows
	var crowds: Dictionary = {}
	for row: Array in rows:
		var which: Array = [row[0], FINE.filter(func(least: float) -> bool: return row[3] < least).size()]
		if not crowds.has(which):
			crowds[which] = []
		crowds[which].append(row)
	for kind: String in MODELS:
		for far in SIZES.size():
			var mine: Array = crowds.get([kind, far], [])
			var body: MultiMeshInstance3D = _many[kind][far]
			body.visible = not mine.is_empty()
			if body.multimesh.instance_count < mine.size():
				body.multimesh.instance_count = mine.size()
			body.multimesh.visible_instance_count = mine.size()
			for i in mine.size():
				body.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * mine[i][2] / MODELS[kind][0]), Vector3(mine[i][1].x, 0, mine[i][1].y)))
				body.multimesh.set_instance_color(i, Color.WHITE)
				body.multimesh.set_instance_custom_data(i, Color(mine[i][4], stage(mine[i][5]) / 4.0, 0, 0))
	_floor.visible = not rows.is_empty()
	if _floor.multimesh.instance_count < rows.size():
		_floor.multimesh.instance_count = rows.size()
	_floor.multimesh.visible_instance_count = rows.size()
	for i in rows.size():
		var model: Array = MODELS[rows[i][0]]
		var wide: float = model[1] * rows[i][2] / model[0]
		if not _edges.has(rows[i][1]):
			if _edges.size() > 400:
				_edges.clear()
			_edges[rows[i][1]] = edge_near.call(rows[i][1], 1000.0)
		var edge: Array = _edges[rows[i][1]]
		_floor.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(wide, 1, wide)), Vector3(rows[i][1].x, 5.0, rows[i][1].y)))
		_floor.multimesh.set_instance_custom_data(i, Color(int(model[2]) % 3, int(model[2]) / 3, edge[0], edge[1] * 2.0 / wide))


## Where the road from a base starts, toward a spot: the middle, and outside the gate nearest that way.
static func way_out(from: Vector2, wide: float, to: Vector2) -> Vector2:
	var best := Vector2.RIGHT
	for gate: float in GATES:
		var way: Vector2 = Vector2.from_angle(deg_to_rad(gate))
		if way.dot((to - from).normalized()) > best.dot((to - from).normalized()) or best == Vector2.RIGHT:
			best = way
	return from + best * wide * OUTSIDE
