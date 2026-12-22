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
const KEPT := 12  # full pictures kept
const HAZE := Color(0.235, 0.22, 0.285)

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
const GROUND := PROJECT + """
void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	VERTEX = lens(spot);
	nearness = near_at(spot);
}
void fragment() {
	COLOR.rgb = air(texture(TEXTURE, UV).rgb * 1.12, nearness, spot);
	// Each piece fades in over the ones before it, at its left and far side
	vec2 edge = clamp(UV * vec2(%f, %f) / 110.0, 0.0, 1.0);
	COLOR.a = edge.x * edge.y * smoothstep(0.21, 0.34, nearness);
}
""" % [SIZE.x, SIZE.y]

var lens := Lens.new()
var plan: LandPlan
var _pieces: Dictionary = {}  # Vector2i -> MeshInstance2D
var _mesh: ArrayMesh
var _materials: Array = []  # every material that uses the lens
var _full: Dictionary = {}  # name -> Texture2D
var _used: Array = []  # names, the last used last
var _loading: Dictionary = {}


func _init() -> void:
	_mesh = _grid(8, 6)
	material = lens_material(GROUND)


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
	# Within a row, the later covers the earlier: keep them in order from the left.
	var order: int = 0
	for other: Node in get_children():
		if other != out and (other as Node2D).position.x < out.position.x:
			order = maxi(order, other.get_index() + 1)
	move_child(out, mini(order, get_child_count() - 1))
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


static func _grid(across: int, down: int) -> ArrayMesh:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var order := PackedInt32Array()
	for y in down + 1:
		for x in across + 1:
			uvs.append(Vector2(float(x) / across, float(y) / down))
			points.append(uvs[-1] * SIZE)
			if x < across and y < down:
				var i: int = y * (across + 1) + x
				order.append_array([i, i + 1, i + across + 1, i + 1, i + across + 2, i + across + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = order
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
