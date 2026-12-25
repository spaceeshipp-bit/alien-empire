extends Node3D
## The ground, streamed: a mesh for each chunk in sight, shaped on worker threads (land_form.gd) and
## painted with two repeating pictures. What it holds depends on the screen, never on how big the
## world is. Haze, light in the depths, drifting mist, rocks, roads, sky and citadels live here too.

const Lens := preload("res://game/region/lens.gd")
const Plan := preload("res://game/region/land_plan.gd")
const Form := preload("res://game/region/land_form.gd")
const RoadNet := preload("res://game/region/road_net.gd")
const Forts := preload("res://game/region/forts.gd")
const Detail := preload("res://game/detail.gd")

const DIR := "res://art/region/"
const PIECE := Plan.PIECE
## Chunks seen bigger than this get cells this small; the rest the last. The second is for low detail.
const CELLS: Array = [[0.265, 32, 16], [0.115, 16, 10], [0.0, 8, 8]]
const ROADS_KEPT := 16  # blocks of roads kept after they left the screen
const KEPT := 40  # chunks kept after they left the screen
const FAR_CELLS := 16  # chunks this coarse are joined
const AT_ONCE := 4  # chunks shaped at the same time
const HAZE := Color(0.395, 0.375, 0.375)

## What every shader here starts with.
const COMMON := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled%s;
uniform sampler2D mist : repeat_enable, filter_linear_mipmap;
uniform vec3 haze : source_color;
uniform float clock;
uniform float middle;
varying vec3 spot;

// The depths glow violet, and light drifts in them.
vec3 deep(vec3 color, vec3 at) {
	float drift = texture(mist, at.xz * vec2(0.00065, 0.0009) + vec2(clock * -0.003, clock * 0.006)).r;
	vec3 glow = mix(vec3(0.105, 0.040, 0.235), vec3(0.420, 0.200, 0.680), smoothstep(0.25, 0.80, drift));
	float low = clamp((-at.y - 35.0) / 340.0, 0.0, 1.0);
	return mix(color, glow, low * low * (3.0 - 2.0 * low));
}
// Far land sinks into the haze, and banks of it drift everywhere.
vec3 air(vec3 color, vec2 at, float near) {
	float bank = texture(mist, at * 0.00017 + vec2(clock * 0.0020, clock * 0.0006)).r;
	float far = 1.0 - smoothstep(0.17, 0.66, near);
	return mix(color, haze * (0.82 + 0.36 * bank), clamp(far * far + smoothstep(0.55, 0.95, bank) * (0.05 + 0.4 * far), 0.0, 1.0));
}
"""
const SEEN := """
void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
"""
## Each region's own shade of rock, with soft borders, and the colors of all that is made of it.
const SHADES := """
uniform vec3 regions[12];
uniform vec3 tints[12];
varying vec3 tint;
vec3 shade(vec2 at) {
	vec4 all = vec4(0.0001);
	for (int i = 0; i < 12; i++) {
		float near = regions[i].z * pow(1500.0 / (1500.0 + distance(at, regions[i].xy)), 6.0) * 1000.0;
		all += vec4(tints[i], 1.0) * near;
	}
	return all.rgb / all.a;
}
vec3 grade(vec3 color, vec3 shaded) {
	return mix(vec3(dot(color, vec3(0.3, 0.5, 0.2))), color, 0.52) * vec3(0.795, 0.780, 0.770) * shaded;
}
"""
const GROUND := COMMON + SHADES + """
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff : source_color, repeat_enable, filter_linear_mipmap;
void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = shade(spot.xz);
}
void fragment() {
	// Color: light, worn (or how far down a wall), distance to the rim (or a wall's foot), top or wall
	float patches = texture(mist, spot.xz * 0.00052 + vec2(0.3, 0.7)).r;
	vec3 top = texture(rock, (spot.xz + spot.y * vec2(0.6, -0.8)) / 1250.0).rgb * mix(0.72, 1.28, patches);
	vec3 dust = vec3(0.205, 0.160, 0.122) * (0.55 + 1.6 * dot(top, vec3(1.0)));
	top = mix(top, dust, clamp(COLOR.g * 0.55 + smoothstep(0.55, 0.85, patches) * 0.35, 0.0, 1.0));
	top *= 1.0 + 0.55 * (1.0 - smoothstep(0.0, 0.28, COLOR.b));
	vec3 wall = texture(cliff, UV / 820.0 * vec2(1.0, -1.0)).rgb;
	wall *= mix(1.45, 1.0, smoothstep(0.0, 0.22, COLOR.g)) * mix(0.5, 1.0, smoothstep(0.0, 0.5, COLOR.b));
	vec3 color = mix(wall, top, step(0.5, COLOR.a)) * COLOR.r * 2.0;
	ALBEDO = air(deep(grade(color, tint), spot), spot.xz, middle / -VERTEX.z);
}
"""
const ABYSS := COMMON + SEEN + """
uniform vec3 land;  // the middle of the round land, and its radius
// The floor of it all. Past the world's edge lies a sea of cloud
void fragment() {
	vec3 floor_color = air(deep(vec3(0.0), spot), spot.xz, middle / -VERTEX.z);
	float puffs = texture(mist, spot.xz * 0.00011 + vec2(clock * 0.0011, 0.0)).r * 0.6 + texture(mist, spot.zx * 0.00037 - vec2(clock * 0.0017, 0.0)).r * 0.4;
	vec3 cloud = mix(vec3(0.100, 0.095, 0.110), haze * 1.02, smoothstep(0.30, 0.72, puffs));
	float out_there = smoothstep(land.z - 500.0, land.z + 500.0, distance(spot.xz, land.xy));
	ALBEDO = mix(floor_color, mix(cloud, haze, 1.0 - smoothstep(0.2, 0.7, middle / -VERTEX.z)), out_there * 0.94);
}
"""
## Worn tracks: the ground itself, ground to dust between uneven edges, with wheel ruts that come and go. All of it
## hangs on the spot in the land and nothing on how far along the road it is, so nothing repeats.
const ROAD := COMMON + SHADES + """
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = shade(spot.xz);
}
float rut(float across, float at, float wide) {
	float off = (across - at) / wide;
	return exp(-off * off);
}
void fragment() {
	// UV: how far from the middle, in land units, and how far the track has spread; COLOR.r: how much is left of it
	float across = UV.x;
	float slow = texture(mist, spot.xz * 0.0011 + vec2(0.61, 0.13)).r - 0.5;
	float swing = texture(mist, spot.xz * 0.0031 + vec2(0.17, 0.42)).r - 0.5;
	float rough = texture(mist, spot.xz * 0.0123).r - 0.5;
	float gone = texture(mist, spot.zx * 0.0047 + vec2(0.80, 0.35)).r;
	float half_wide = 21.0 * UV.y * (1.0 + 1.3 * slow);
	float off = abs(across - swing * 16.0) + rough * 20.0 + swing * 12.0;
	float body = 1.0 - smoothstep(half_wide * 0.45, half_wide * 1.35, off);
	// Two wheels, then a second pair that took a line of its own; where the ground is hard they left nothing
	float ruts = max(rut(across, -8.5 * UV.y + swing * 16.0, 2.3), rut(across, 8.0 * UV.y + swing * 16.0, 2.3)) * smoothstep(0.34, 0.52, gone);
	ruts = max(ruts, max(rut(across, slow * 62.0 - 7.0, 1.9), rut(across, slow * 62.0 + 8.0, 1.9)) * smoothstep(0.62, 0.46, gone) * 0.8);
	vec3 top = texture(rock, spot.xz / 1250.0).rgb;
	float bright = dot(top, vec3(0.4, 0.4, 0.2));
	vec3 worn = mix(top * 1.6, vec3(0.560, 0.482, 0.398), 0.72) * (1.06 + 0.55 * rough + 0.4 * swing);
	worn *= 1.0 - 0.42 * ruts;
	float patches = texture(mist, spot.xz * 0.00052 + vec2(0.3, 0.7)).r;
	float hard = smoothstep(0.30, 0.52, patches);  // on bare rock little is left but the ruts
	float near = middle / -VERTEX.z;
	ALBEDO = air(grade(worn, tint), spot.xz, near);
	ALPHA = clamp(max(body * mix(0.30, 0.80, hard), ruts * mix(0.30, 0.65, hard) * step(abs(across), 40.0)), 0.0, 1.0)
		* mix(0.35, 1.0, smoothstep(0.004, 0.022, bright)) * COLOR.r * smoothstep(0.18, 0.34, near);
}
"""
## Pictures taken from 45 degrees up, laid out on the ground so that they look upright again.
const ROCKS := COMMON + """
uniform sampler2D sheet : source_color, filter_linear_mipmap;
void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	UV = UV * 0.5 + INSTANCE_CUSTOM.xy;
}
void fragment() {
	vec4 look = texture(sheet, UV);
	float near = middle / -VERTEX.z;
	vec3 color = mix(vec3(dot(look.rgb, vec3(0.3, 0.5, 0.2))), look.rgb, 0.45) * vec3(0.80, 0.75, 0.71);
	ALBEDO = air(color, spot.xz, near);
	ALPHA = look.a * smoothstep(0.17, 0.3, near);
}
"""
## Banks of mist that stand between near and far land and drift along.
const BANKS := COMMON + """
varying float near;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	at.x += sin(clock * 0.05 + at.z) * 160.0;
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	seen.xy += VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	POSITION = PROJECTION_MATRIX * seen;
	near = middle / max(-seen.z, 1.0);
	spot = at;
}
void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float body = clamp(1.0 - dot(at, at), 0.0, 1.0);
	float curl = texture(mist, UV * vec2(0.55, 0.22) + spot.xz * 0.013 + vec2(clock * 0.009, 0.0)).r;
	ALBEDO = haze * 1.18;
	ALPHA = body * body * smoothstep(0.32, 0.85, curl) * 0.62 * smoothstep(0.17, 0.24, near) * (1.0 - smoothstep(0.50, 0.82, near));
}
"""
const SKY := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform sampler2D look : source_color, repeat_disable, filter_linear;
uniform vec3 haze : source_color;
void fragment() {
	vec3 sky = texture(look, UV).rgb;
	sky = mix(vec3(dot(sky, vec3(0.3, 0.6, 0.1))), sky, 0.62);
	ALBEDO = mix(sky, haze, smoothstep(0.80, 0.93, UV.y));
}
"""
## A citadel stands where it really is, however far, and its foot is lost in the mist.
const CITADEL := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform sampler2D look : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 haze : source_color;
uniform float clear;
void fragment() {
	vec4 seen = texture(look, UV);
	float bright = smoothstep(0.35, 0.9, max(seen.r, max(seen.g, seen.b)));
	ALBEDO = mix(haze, seen.rgb, clamp(clear + bright * 0.4, 0.0, 1.0));
	ALPHA = seen.a * (1.0 - smoothstep(0.62, 0.84, UV.y));
}
"""

var lens := Lens.new()
var plan: Plan
var camera := Camera3D.new()
## [picture, where it stands on the land, width in land units]
var citadels: Array = []
var horizon: Dictionary = {}  # the picture of each -> where it is on the screen
## Tells where open ground is needed: Callable(Rect2) -> PackedVector3Array of (x, y, room).
var busy_in: Callable
var roads: RoadNet
var forts := Forts.new()
var _form := Form.new()
var _chunks: Dictionary = {}  # Vector2i -> {"mesh": MeshInstance3D, "cells", "rocks", "seen", "old"}
var _blocks: Dictionary = {}  # four far chunks as one: Vector2i -> {"mesh", "parts": the meshes in it}
var _tasks: Dictionary = {}  # Vector2i -> [task, cells]
var _done: Array = []
var _lock := Mutex.new()
var _paint: ShaderMaterial
var _materials: Array = []
var _rocks := MultiMeshInstance3D.new()
var _banks := MultiMeshInstance3D.new()
var _banks_from := Vector2i(1 << 20, 0)
var _abyss := MeshInstance3D.new()
var _sky := MeshInstance3D.new()
var _towers: Array = []
var _strips: Dictionary = {}  # block -> {"mesh", "seen"}
var _road_paint: ShaderMaterial
var _look_again: bool = false  # a chunk in sight was made anew
var _wants: bool = true  # land in sight is still missing
var _frame: int = 0
var _seen_from: Array = []
var _is_done: bool = false


func _init() -> void:
	_paint = _material(GROUND % "", {"rock": "ground.webp", "cliff": "cliff.webp"})
	_road_paint = _material(ROAD % ", depth_draw_never", {"rock": "ground.webp"})
	var plane := PlaneMesh.new()
	plane.size = Vector2(60000, 60000)
	_abyss.mesh = plane
	_abyss.material_override = _material(ABYSS % "", {})
	add_child(_abyss)
	add_child(camera)
	# What nothing covers is haze
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = HAZE
	camera.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var quad := QuadMesh.new()
	_sky.mesh = quad
	_sky.material_override = _material(SKY, {"look": "sky.webp"})
	camera.add_child(_sky)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	_rocks.multimesh = _many(flat, true)
	_rocks.material_override = _material(ROCKS % ", depth_draw_never", {"sheet": "rocks.webp"})
	add_child(_rocks)
	_banks.multimesh = _many(quad, false)
	_banks.material_override = _material(BANKS % ", depth_draw_never", {})
	_banks.sorting_offset = 100.0
	add_child(_banks)
	forts.setup(COMMON, SHADES, _material, func(paint: ShaderMaterial) -> void: _materials.append(paint))
	add_child(forts)
	for one: MeshInstance3D in [_abyss, _sky]:
		one.extra_cull_margin = 16384.0
	for one: MultiMeshInstance3D in [_rocks, _banks]:
		one.custom_aabb = AABB(Vector3(-1e6, -1e4, -1e6), Vector3(2e6, 2e4, 2e6))


func _exit_tree() -> void:
	for at: Vector2i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[at][0])
	_tasks.clear()


func _material(code: String, pictures: Dictionary) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var out := ShaderMaterial.new()
	out.shader = shader
	out.set_shader_parameter("haze", HAZE)
	out.set_shader_parameter("mist", load(DIR + "mist.webp"))
	for name: String in pictures:
		out.set_shader_parameter(name, load(DIR + pictures[name]))
	_materials.append(out)
	return out


static func _many(mesh: Mesh, kinds: bool) -> MultiMesh:
	var out := MultiMesh.new()
	out.transform_format = MultiMesh.TRANSFORM_3D
	out.use_custom_data = kinds
	out.mesh = mesh
	return out


# --- What the land is told -----------------------------------------------------------------

## colors: [middle of a region, its shade], at most 12.
func set_land(new_plan: Plan, new_roads: RoadNet, busy: Callable, colors: Array) -> void:
	plan = new_plan
	forts.edge_near = plan.edge_near
	roads = new_roads
	busy_in = busy
	var middles := PackedVector3Array()
	var tints := PackedVector3Array()
	for one: Array in colors.slice(0, 12):
		middles.append(Vector3(one[0].x, one[0].y, 1.0))
		tints.append(Vector3(one[1].r, one[1].g, one[1].b))
	if middles.is_empty():
		middles.append(Vector3(0, 0, 1))
		tints.append(Vector3.ONE)
	middles.resize(12)
	tints.resize(12)
	(_abyss.material_override as ShaderMaterial).set_shader_parameter("land", Vector3(plan.middle.x, plan.middle.y, plan.radius))
	for one: ShaderMaterial in _materials:
		one.set_shader_parameter("regions", middles)
		one.set_shader_parameter("tints", tints)


## Something new stands here, or something is gone: the ground takes its shape again.
func reshape(at: Vector2, room: float) -> void:
	_look_again = true
	for chunk: Vector2i in _chunks:
		if Rect2(Vector2(chunk) * PIECE, Vector2.ONE * PIECE).grow(room + 400.0).has_point(at):
			_chunks[chunk]["old"] = true


## The roads that start in a block of land, as one mesh. wide: more for the picture from orbit (world.gd).
func _lay_roads(block: Vector2i, wide: float = 1.0) -> void:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for one: Array in roads.roads_of(block):
		var whole: PackedVector2Array = one[0]
		var road := PackedVector2Array([whole[0]])
		# Points side by side would fold the strip over itself, and where it runs straight few will do
		for i in range(1, whole.size()):
			var off: float = whole[i].distance_to(road[-1])
			if i == whole.size() - 1 or off > 36.0 and (off > 120.0 or absf((whole[i] - road[-1]).angle_to(whole[i + 1] - whole[i])) > 0.10):
				road.append(whole[i])
		for i in road.size():
			var ahead: Vector2 = (road[mini(i + 1, road.size() - 1)] - road[maxi(i - 1, 0)]).normalized()
			var spread: float = wide
			var left: float = 1.0
			for k in 2:
				var off: float = road[i].distance_to(road[-1] if k == 1 else road[0])
				match int(one[1 + k]):
					RoadNet.End.GATE:
						spread = maxf(spread, wide + 1.1 * smoothstep(240.0, 0.0, off))
					RoadNet.End.MERGE:
						left *= smoothstep(-40.0, 130.0, off)
					RoadNet.End.LOST:
						left *= smoothstep(60.0, 260.0, off)
			if i > 0:
				var k: int = points.size()
				order.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
			for edge: float in [-44.0, 44.0]:
				var at: Vector2 = road[i] + ahead.orthogonal() * edge * spread
				points.append(Vector3(at.x, 3.0, at.y))
				uvs.append(Vector2(edge * spread, spread))
				colors.append(Color(left, 0, 0))
	var strip := MeshInstance3D.new()
	if not order.is_empty():
		strip.mesh = _mesh(points, uvs, colors, order)
	strip.material_override = _road_paint
	strip.sorting_offset = -100.0
	add_child(strip)
	_strips[block] = {"mesh": strip, "seen": _frame}


static func _mesh(points: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray, order: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = order
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# --- Every frame ----------------------------------------------------------------------------

func see(window: Vector2, clock: float) -> void:
	lens.aim(camera, window)
	for one: ShaderMaterial in _materials:
		one.set_shader_parameter("clock", clock)
		one.set_shader_parameter("middle", lens.horizon / lens.zoom)
	# It ends where the land does; past that, the sky picture shows mist and far mesas
	_abyss.position = Vector3(lens.eye.x, -Form.DEEP + 40.0, lens.eye.y + 30000.0 - (1.0 / Lens.FARTHEST - 1.0) * lens.horizon / lens.zoom / Lens.SQUASH)
	var from_here: Array = [lens.eye, lens.zoom, lens.middle, window, Detail.low]
	if from_here == _seen_from and _is_done and not _look_again and ready_to_show():
		return  # nothing moved and nothing is missing
	_seen_from = from_here
	_frame += 1
	_receive()
	var seen: Rect2 = lens.seen(window)
	var from := Vector2i((seen.position / PIECE).floor())
	var to := Vector2i((seen.end / PIECE).floor())
	var wanted: Array = []
	var changed: bool = _look_again
	_look_again = false
	for y in range(to.y, from.y - 1, -1):  # near ones first
		for x in range(from.x, to.x + 1):
			var at := Vector2i(x, y)
			if not _in_sight(at, window):
				continue
			var big: float = lens.nearness(Vector2(x + 0.5, y + 1.0) * PIECE) * lens.zoom
			var cells: int = 0
			for level: Array in CELLS:
				if big >= float(level[0]):
					cells = level[2 if Detail.low else 1]
					break
			# Finer land is made at once, coarser only when it's much too fine
			if not _chunks.has(at) or int(_chunks[at]["cells"]) < cells or int(_chunks[at]["cells"]) >= cells * 2 or _chunks[at]["old"]:
				wanted.append([at, cells])
			if _chunks.has(at):
				changed = changed or int(_chunks[at]["seen"]) < _frame - 1
				_chunks[at]["seen"] = _frame
	for at: Vector2i in _chunks:
		var shown: bool = _chunks[at]["seen"] == _frame
		changed = changed or shown != _chunks[at]["mesh"].visible
		_chunks[at]["mesh"].visible = shown
	_wants = not wanted.is_empty()
	for one: Array in wanted:
		if _tasks.size() >= AT_ONCE:
			break
		if not _tasks.has(one[0]):
			_start(one[0], one[1])
	if changed:
		_place_rocks()
		_forget()
		_join()
	_is_done = _see_roads(seen)
	_place_banks()
	_place_sky(window)


## Lays the roads in sight, one block a frame. Returns whether all are there.
func _see_roads(seen: Rect2) -> bool:
	var made: bool = false
	var all: bool = true
	for block: Vector2i in RoadNet.blocks(seen.grow(400.0)):
		if not _strips.has(block):
			if made:
				all = false
				continue
			made = true  # one a frame
			_lay_roads(block)
		_strips[block]["seen"] = _frame
	var gone: Array = []
	for block: Vector2i in _strips:
		_strips[block]["mesh"].visible = _strips[block]["seen"] == _frame
		if _strips[block]["seen"] != _frame:
			gone.append([_strips[block]["seen"], block])
	if gone.size() > ROADS_KEPT:
		gone.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		_strips[gone[0][1]]["mesh"].queue_free()
		_strips.erase(gone[0][1])
	return all


## Whether nothing in sight is still being shaped.
func ready_to_show() -> bool:
	return not _wants and _tasks.is_empty()


func _in_sight(at: Vector2i, window: Vector2) -> bool:
	var box := Rect2(lens.to_screen(Vector2(at) * PIECE), Vector2.ZERO)
	for k in range(1, 4):
		box = box.expand(lens.to_screen(Vector2(at + Vector2i(k % 2, k / 2)) * PIECE))
	var more: float = 380.0 * lens.zoom * lens.nearness(Vector2(at.x, at.y + 1) * PIECE)  # mesas stand up
	return box.grow(20.0).intersects(Rect2(Vector2.ZERO, window + Vector2(0, more)))


func _start(at: Vector2i, cells: int) -> void:
	_tasks[at] = [WorkerThreadPool.add_task(_shape.bind(at, cells, around(at, cells))), cells]


## What a chunk needs to know of the land around it. Neighboring chunks must hear the same, or they would not fit.
func around(at: Vector2i, cells: int) -> Dictionary:
	var near := Rect2(Vector2(at) * PIECE, Vector2.ONE * PIECE).grow(Form.BACK * PIECE / cells)
	var moods: Array = []
	for k in 4:
		moods.append(plan.mood(Vector2(at + Vector2i(k % 2, k / 2)) * PIECE).y)
	return {"lines": plan.lines(near.grow(700.0)), "busy": busy_in.call(near.grow(600.0)), "home": plan.home, "middle": plan.middle, "radius": plan.radius, "mood": moods,
		"craters": plan.mood((Vector2(at) + Vector2(0.5, 0.5)) * PIECE).z, "bridges": plan.bridges.filter(func(b: Array) -> bool: return near.grow(700.0).has_point(b[0]))}


func _shape(at: Vector2i, cells: int, near: Dictionary) -> void:
	var made: Dictionary = _form.build(at, cells, near)
	_lock.lock()
	_done.append([at, cells, made])
	_lock.unlock()


func _receive() -> void:
	for turn in 2:  # two a frame, so none of them stutters
		_lock.lock()
		var one: Array = _done.pop_front() if not _done.is_empty() else []
		_lock.unlock()
		if one.is_empty():
			return
		var at: Vector2i = one[0]
		WorkerThreadPool.wait_for_task_completion(_tasks[at][0])
		_tasks.erase(at)
		if _chunks.has(at):
			_chunks[at]["mesh"].queue_free()
		_look_again = true
		var body := MeshInstance3D.new()
		var made: Dictionary = one[2]
		if not (made["order"] as PackedInt32Array).is_empty():
			body.mesh = _mesh(made["points"], made["uvs"], made["colors"], made["order"])
		body.material_override = _paint
		add_child(body)
		_chunks[at] = {"mesh": body, "cells": one[1], "rocks": made["rocks"], "seen": 0, "old": false,
			"made": made if one[1] <= FAR_CELLS else {}}


## Lets go of the chunks that have been out of sight the longest.
func _forget() -> void:
	var gone: Array = []
	for at: Vector2i in _chunks:
		if _chunks[at]["seen"] != _frame:
			gone.append([_chunks[at]["seen"], at])
	gone.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in gone.size() - KEPT:
		_chunks[gone[i][1]]["mesh"].queue_free()
		_chunks.erase(gone[i][1])


## Far land has few triangles but many chunks: every four of them become one mesh, so the whole view is few draws.
func _join() -> void:
	var groups: Dictionary = {}
	for at: Vector2i in _chunks:
		if _chunks[at]["seen"] == _frame and not _chunks[at]["made"].is_empty():
			var block := Vector2i(floori(at.x / 2.0), floori(at.y / 2.0))
			if not groups.has(block):
				groups[block] = []
			groups[block].append(at)
	for block: Vector2i in _blocks:
		_blocks[block]["mesh"].visible = false
	for block: Vector2i in groups:
		if groups[block].size() < 2:
			continue
		var parts: Array = []
		var all: Array = []
		for k in 4:
			var at: Vector2i = block * 2 + Vector2i(k % 2, k / 2)
			# The fine ones only when they are in sight themselves
			if _chunks.has(at) and not _chunks[at]["made"].is_empty() and (_chunks[at]["seen"] == _frame or int(_chunks[at]["cells"]) <= 8):
				all.append(at)
				parts.append((_chunks[at]["mesh"] as Object).get_instance_id())
		if not _blocks.has(block) or _blocks[block]["parts"] != parts:
			if _blocks.has(block):
				_blocks[block]["mesh"].queue_free()
			_blocks[block] = {"mesh": _joined(all), "parts": parts}
		_blocks[block]["mesh"].visible = true
		for at: Vector2i in all:
			_chunks[at]["mesh"].visible = false
	for block: Vector2i in _blocks.keys():
		if not groups.has(block) and _blocks.size() > KEPT / 4:
			_blocks[block]["mesh"].queue_free()
			_blocks.erase(block)


func _joined(all: Array) -> MeshInstance3D:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for at: Vector2i in all:
		var made: Dictionary = _chunks[at]["made"]
		var first: int = points.size()
		points.append_array(made["points"])
		uvs.append_array(made["uvs"])
		colors.append_array(made["colors"])
		for i: int in made["order"]:
			order.append(first + i)
	var out := MeshInstance3D.new()
	if not order.is_empty():
		out.mesh = _mesh(points, uvs, colors, order)
	out.material_override = _paint
	add_child(out)
	return out


func _place_rocks() -> void:
	var all: Array = []
	for at: Vector2i in _chunks:
		if _chunks[at]["seen"] == _frame:
			all.append_array(_chunks[at]["rocks"])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	var many: MultiMesh = _rocks.multimesh
	many.instance_count = all.size()
	for i in all.size():
		var size: float = all[i][2]
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, 1, size / Lens.SQUASH)), Vector3(all[i][0].x, 4.0, all[i][0].y)))
		many.set_instance_custom_data(i, Color(0.5 * (all[i][1] % 2), 0.5 * (all[i][1] / 2), 0, 0))


func _place_banks() -> void:
	const GRID := 1100.0
	var at := Vector2i((lens.eye / GRID).round())
	if at == _banks_from:
		return
	_banks_from = at
	var spots: Array = []
	for y in range(-14, 2):
		for x in range(-7 + y / 2, 8 - y / 2):
			var luck: int = hash(at + Vector2i(x, y))
			if luck % 3 == 0 or Detail.low and luck % 2 == 0:
				continue
			var spot: Vector2 = (Vector2(at + Vector2i(x, y)) + Vector2(luck % 97, luck % 89) / 97.0) * GRID
			var tall: float = 300 + luck % 210
			spots.append(Transform3D(Basis.from_scale(Vector3(1500 + luck % 1300, tall, 1)), Vector3(spot.x, tall * 0.44, spot.y)))  # its foot just touches the land
	_banks.multimesh.instance_count = spots.size()
	for i in spots.size():
		_banks.multimesh.set_instance_transform(i, spots[i])


## The sky and the citadels hang before the camera, in pixels turned into its own units.
func _place_sky(window: Vector2) -> void:
	var far: float = 80000.0
	var px: float = far / lens.horizon
	var wide: float = maxf(window.x * 1.5, 1080.0)
	var tall: float = wide * 0.4286
	# The horizon stands still while the land moves under it, and turns a little with the eye
	var drift: float = clampf(lens.eye.x * -0.006, -window.x * 0.2, window.x * 0.2)
	_sky.position = Vector3((window.x / 2.0 - lens.middle.x + drift) * px, (lens.horizon + tall * 0.22) * px, -far)
	_sky.scale = Vector3(wide * px, tall * px, 1)
	_sky.visible = lens.middle.y - lens.horizon > -60.0
	while _towers.size() < citadels.size():
		var tower := MeshInstance3D.new()
		tower.mesh = QuadMesh.new()
		tower.material_override = _material(CITADEL, {"look": "places/%s.webp" % citadels[_towers.size()][0]})
		tower.extra_cull_margin = 16384.0
		camera.add_child(tower)
		_towers.append(tower)
	for i in citadels.size():
		var tower: MeshInstance3D = _towers[i]
		var ahead: float = lens.horizon / lens.zoom - (float(citadels[i][1].y) - lens.eye.y) * Lens.SQUASH
		var foot: Vector2 = (citadels[i][1] - lens.eye) * Vector2(1, Lens.SQUASH)
		# On the horizon one that would stand past the screen's edge stands at it, on its own side
		var edge: float = window.x * 0.36 * ahead / lens.horizon
		foot.x = lerpf(foot.x, edge * tanh(foot.x / edge), smoothstep(5000.0, 9000.0, ahead))
		tower.visible = ahead > 1000.0
		var size := Vector2(citadels[i][2], float(citadels[i][2]) * 1.3333)
		tower.scale = Vector3(size.x, size.y, 1)
		tower.position = Vector3(foot.x, -foot.y + size.y * 0.30, -ahead)
		var near: float = lens.horizon / ahead
		if ahead > 0.0:
			horizon[citadels[i][0]] = Rect2(lens.middle + Vector2(tower.position.x - size.x / 2.0, -tower.position.y - size.y / 2.0) * near, size * near)
		(tower.material_override as ShaderMaterial).set_shader_parameter("clear", clampf(0.45 + 3000.0 / ahead, 0.5, 1.0))
