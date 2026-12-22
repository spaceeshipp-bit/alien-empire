extends Node2D
## The ground, streamed: only the pieces in sight exist, each picture is loaded once however
## often it's seen, and pieces that look small use small pictures. What it holds depends
## on the screen, never on how big the world is. The phone's graphics chip does the perspective.

const Lens := preload("res://game/region/lens.gd")
const LandPlan := preload("res://game/region/land_plan.gd")
const Detail := preload("res://game/detail.gd")

const DIR := "res://art/region/"
const PIECE := LandPlan.PIECE
const MARGIN := 64.0  # picture around a piece, in its pixels (tools/art/region/pieces.py)
const SIZE := Vector2(PIECE + 2.0 * MARGIN, 724.0 + 2.0 * MARGIN)
const NEAR := 0.52  # pieces seen bigger than this get the full picture
const KEPT := 14  # full pictures kept
const HAZE := Color(0.262, 0.247, 0.285)

## The lens, for shaders. Works on a point in the ground's picture (land x, land y * SQUASH).
const PROJECT := """
shader_type canvas_item;
render_mode skip_vertex_transform, unshaded;
uniform vec2 eye;
uniform vec2 middle;
uniform float zoom;
uniform float horizon;
uniform vec3 haze : source_color;
uniform float clock;
uniform sampler2D mist : repeat_enable, filter_linear;
varying float nearness;
varying vec2 spot;

vec2 lens(vec2 at) {
	vec2 q = (at - eye) * zoom;
	return middle + q * horizon / max(horizon - q.y, horizon * 0.3);
}
float near_at(vec2 at) {
	return horizon / max(horizon - (at.y - eye.y) * zoom, horizon * 0.3);
}

// Far land sinks into the haze, and banks of it drift everywhere.
vec3 air(vec3 color, float near, vec2 at) {
	float bank = texture(mist, at * 0.00021 + vec2(clock * 0.0022, clock * 0.0007)).r;
	float far = 1.0 - smoothstep(0.21, 0.74, near);
	float thick = clamp(far * far * 0.93 + smoothstep(0.52, 0.95, bank) * (0.10 + 0.5 * far), 0.0, 1.0);
	return mix(color, haze * (0.85 + 0.35 * bank), thick);
}
"""
const ROCK := """
// Brings out what lies in shadow, and lets light drift in the abyss.
vec3 rock(vec3 color, vec2 at) {
	float deep = clamp((color.b - max(color.r, color.g) * 1.3) * 5.0, 0.0, 1.0);
	float light = dot(color, vec3(0.35, 0.45, 0.2));
	color = color * (mix(2.5, 0.78, smoothstep(0.0, 0.15, light)) + 0.18 * smoothstep(0.17, 0.42, light));
	color = mix(vec3(dot(color, vec3(0.35, 0.45, 0.2))), color, 0.62) * vec3(0.98, 0.98, 1.0);
	float drift = texture(mist, at * vec2(0.0011, 0.0016) + vec2(clock * -0.004, clock * 0.009)).r;
	return mix(color, color * vec3(0.95, 0.85, 0.8) * (0.4 + 0.9 * drift) + vec3(0.21, 0.13, 0.31) * smoothstep(0.42, 0.95, drift), deep);
}
"""
const GROUND := PROJECT + ROCK + """
void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	VERTEX = lens(spot);
	nearness = near_at(spot);
}
void fragment() {
	COLOR.rgb = air(rock(texture(TEXTURE, UV).rgb, spot), nearness, spot);
	// Each piece fades in over the ones before it, at its left and far side
	vec2 edge = clamp(UV * vec2(%f, %f) / 110.0, 0.0, 1.0);
	COLOR.a = edge.x * edge.y * smoothstep(0.21, 0.34, nearness);
}
""" % [SIZE.x, SIZE.y]

## A landform cut from a piece, to stand elsewhere. Its alpha is in the corners' colors.
const STAMP := PROJECT + ROCK + """
varying float strength;
void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	VERTEX = lens(spot);
	nearness = near_at(spot);
	strength = COLOR.a;
}
void fragment() {
	COLOR = vec4(air(rock(texture(TEXTURE, UV).rgb, spot), nearness, spot), strength * smoothstep(0.21, 0.34, nearness));
}
"""
## Ridges, craters and broken shelves worth standing elsewhere: [piece, middle and reach in its picture].
const FORMS: Array = [["open_6", Vector2(460, 210), Vector2(170, 130)], ["open_6", Vector2(740, 520), Vector2(280, 200)], ["open_4", Vector2(660, 330), Vector2(450, 290)],
	["open_9", Vector2(600, 420), Vector2(470, 350)], ["open_3", Vector2(570, 550), Vector2(420, 210)], ["open_11", Vector2(420, 540), Vector2(380, 230)],
	["open_5", Vector2(780, 300), Vector2(180, 140)], ["open_7", Vector2(570, 440), Vector2(350, 300)], ["open_8", Vector2(730, 270), Vector2(380, 280)], ["open_8", Vector2(440, 550), Vector2(170, 130)]]
## Where they may stand in a piece, clear of any ravine's arms.
const CORNERS: Array = [Vector2(0.17, 0.2), Vector2(0.83, 0.18), Vector2(0.19, 0.82), Vector2(0.82, 0.8)]

## Whether ground at a spot is free, with this much room: func(at: Vector2, room: float) -> bool.
var is_free: Callable
var lens := Lens.new()
var plan: LandPlan
var _pieces: Dictionary = {}  # Vector2i -> MeshInstance2D
var _mesh: ArrayMesh
var _stamp_material: ShaderMaterial
var _stamp_meshes: Array = []
var _materials: Array = []  # every material that uses the lens
var _full: Dictionary = {}  # name -> Texture2D
var _used: Array = []  # names, the last used last
var _loading: Dictionary = {}


func _init() -> void:
	_mesh = _grid(8, 6)
	material = lens_material(GROUND)
	_stamp_material = lens_material(STAMP)


## A material that sees through the lens. Its shader starts with PROJECT.
func lens_material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var out := ShaderMaterial.new()
	out.shader = shader
	out.set_shader_parameter("haze", HAZE)
	out.set_shader_parameter("mist", load(DIR + "mist.webp"))
	_materials.append(out)
	return out


## Call whenever the lens moved, and each frame for the drifting haze.
func see(window: Vector2, clock: float) -> void:
	for one: ShaderMaterial in _materials:
		one.set_shader_parameter("eye", Vector2(lens.eye.x, lens.eye.y * Lens.SQUASH))
		one.set_shader_parameter("middle", lens.middle)
		one.set_shader_parameter("zoom", lens.zoom)
		one.set_shader_parameter("horizon", lens.horizon)
		one.set_shader_parameter("clock", clock)
	var seen: Rect2 = lens.seen(window).grow(MARGIN)
	var from := Vector2i((seen.position / PIECE).floor())
	# A ravine's far wall hangs over the piece in front, so nothing extra is needed there.
	var to := Vector2i((seen.end / PIECE).floor())
	for at: Vector2i in _pieces.keys():
		if at.x < from.x or at.y < from.y or at.x > to.x or at.y > to.y:
			_pieces[at].queue_free()
			_pieces.erase(at)
	_receive()
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var at := Vector2i(x, y)
			if not _in_sight(at, window):
				if _pieces.has(at):
					_pieces[at].queue_free()
					_pieces.erase(at)
				continue
			if not _pieces.has(at):
				_pieces[at] = _piece(at)
			var name: String = _pieces[at].get_meta("name")
			var near: float = lens.nearness(Vector2(x + 0.5, y + 1.0) * PIECE) * lens.zoom
			_pieces[at].texture = _picture(name, near > NEAR and not Detail.low)
			for stamp: MeshInstance2D in _pieces[at].get_meta("stamps"):
				stamp.visible = near > 0.15
				stamp.texture = _picture(stamp.get_meta("name"), near * 0.6 > NEAR and not Detail.low)


## Pieces in the corners of the seen rectangle are mostly beside the screen: far land is wide.
func _in_sight(at: Vector2i, window: Vector2) -> bool:
	var a: Vector2 = lens.to_screen(Vector2(at) * PIECE - Vector2.ONE * MARGIN)
	var b: Vector2 = lens.to_screen(Vector2(at.x + 1, at.y) * PIECE + Vector2(MARGIN, -MARGIN))
	var c: Vector2 = lens.to_screen(Vector2(at.x, at.y + 1) * PIECE + Vector2(-MARGIN, MARGIN))
	var d: Vector2 = lens.to_screen(Vector2(at + Vector2i.ONE) * PIECE + Vector2.ONE * MARGIN)
	return maxf(b.x, d.x) > 0.0 and minf(a.x, c.x) < window.x and c.y > 0.0 and a.y < window.y


func _piece(at: Vector2i) -> MeshInstance2D:
	var out := MeshInstance2D.new()
	out.mesh = _mesh
	out.position = Vector2(at.x * PIECE - MARGIN, at.y * PIECE * Lens.SQUASH - MARGIN)
	out.use_parent_material = true
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	out.set_meta("name", plan.piece(at))
	out.z_index = clampi(at.y, -100, 100) - 200  # nearer rows cover farther ones
	RenderingServer.canvas_item_set_custom_rect(out.get_canvas_item(), true, Rect2(-1e7, -1e7, 2e7, 2e7))
	add_child(out)
	out.set_meta("stamps", _stamps(out, at))
	# Within a row, the later covers the earlier: keep them in order from the left.
	var order: int = 0
	for other: Node in get_children():
		if other != out and (other as Node2D).position.x < out.position.x:
			order = maxi(order, other.get_index() + 1)
	move_child(out, mini(order, get_child_count() - 1))
	return out


## Up to three landforms on a piece, always the same ones, where no road or place wants the room.
func _stamps(piece: Node2D, at: Vector2i) -> Array:
	var out: Array = []
	if _stamp_meshes.is_empty():
		for form: Array in FORMS:
			_stamp_meshes.append(_grid(8, 6, form[1], form[2]))
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(at)
	for corner: Vector2 in CORNERS:
		var pick: int = luck.randi() % FORMS.size()
		var size: float = luck.randf_range(0.8, 1.15) * (130.0 if FORMS[pick][2].x < 200.0 else 230.0)
		var spot: Vector2 = (Vector2(at) + corner + Vector2(luck.randf_range(-0.07, 0.07), luck.randf_range(-0.07, 0.07))) * PIECE
		if luck.randf() < 0.25 or is_free.is_valid() and not is_free.call(spot, size * 0.8):
			continue
		var stamp := MeshInstance2D.new()
		stamp.mesh = _stamp_meshes[pick]
		stamp.material = _stamp_material
		stamp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		stamp.scale = Vector2.ONE * size / FORMS[pick][2].x
		stamp.position = Vector2(spot.x, spot.y * Lens.SQUASH) - piece.position
		stamp.z_as_relative = false
		stamp.z_index = -90
		stamp.set_meta("name", FORMS[pick][0])
		RenderingServer.canvas_item_set_custom_rect(stamp.get_canvas_item(), true, Rect2(-1e7, -1e7, 2e7, 2e7))
		piece.add_child(stamp)
		out.append(stamp)
	return out


## The picture for a piece: the full one if asked for and loaded, else the small one.
func _picture(name: String, full: bool) -> Texture2D:
	if full:
		if _full.has(name):
			_used.erase(name)
			_used.append(name)
			return _full[name]
		if not _loading.has(name):
			_loading[name] = true
			ResourceLoader.load_threaded_request(DIR + "land/%s.webp" % name)
	return load(DIR + "far/%s.webp" % name)


func _receive() -> void:
	for name: String in _loading.keys():
		var path: String = DIR + "land/%s.webp" % name
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			_full[name] = ResourceLoader.load_threaded_get(path)
			_used.append(name)
			_loading.erase(name)
			return  # one a frame, so none of them stutters
	while _used.size() > KEPT:
		_full.erase(_used.pop_front())


func waiting() -> bool:
	return not _loading.is_empty()


## A piece's mesh, or, with a middle and reach, a cut from its picture that fades out at its rim.
static func _grid(across: int, down: int, middle: Vector2 = Vector2.ZERO, reach: Vector2 = Vector2.ZERO) -> ArrayMesh:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var order := PackedInt32Array()
	var colors := PackedColorArray()
	for y in down + 1:
		for x in across + 1:
			var share := Vector2(float(x) / across, float(y) / down)
			if reach == Vector2.ZERO:
				uvs.append(share)
				points.append(share * SIZE)
				colors.append(Color.WHITE)
			else:
				points.append((share * 2.0 - Vector2.ONE) * reach)
				uvs.append((middle + points[-1]) / SIZE)
				colors.append(Color(1, 1, 1, 1.0 - smoothstep(0.55, 0.98, (share * 2.0 - Vector2.ONE).length())))
			if x < across and y < down:
				var i: int = y * (across + 1) + x
				order.append_array([i, i + 1, i + across + 1, i + 1, i + across + 2, i + across + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = order
	arrays[Mesh.ARRAY_COLOR] = colors
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
