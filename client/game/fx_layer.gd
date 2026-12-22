extends Node2D
## Short-lived light: tracers, railgun beams, splash rings, sparks, glass
## splinters and floating credits. Every effect is one instance of one mesh,
## written once when it starts; a shader then flies, turns and fades it by its
## age. So hundreds of effects are one draw call and cost no script time while
## they play. When all slots are used, a new effect takes the oldest's.
##
## Keep this layer unscaled and unturned: the instances carry speeds and times
## where a transform would go.

const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")

const MAX_BITS := 420
const Z_FX := 12
enum { BEAM, RING, SPARK, SPLINTER, PUFF }
enum { X, Y }

## How an instance is packed (every kind of number keeps the precision it needs:
## Godot stores colors and custom data as half floats, transforms as full ones):
##   transform x: velocity, y: start time and life, origin: where it starts
##   color: its color, and its width
##   custom: size at first, size at last, turn, and 100 × kind + spin
const FLIGHT_SHADER := "shader_type canvas_item;
render_mode blend_add, skip_vertex_transform;
uniform float now = 0.0;
varying flat vec4 tint;
varying flat vec4 cell;
varying flat float core;
varying vec2 across;
void vertex() {
	vec2 speed = MODEL_MATRIX[0].xy;
	float gone = (now - MODEL_MATRIX[1].x) / max(MODEL_MATRIX[1].y, 0.001);
	float left = 1.0 - gone;
	float age = now - MODEL_MATRIX[1].x;
	float kind = floor(INSTANCE_CUSTOM.w / 100.0 + 0.5);
	float spin = INSTANCE_CUSTOM.w - kind * 100.0;
	float size = INSTANCE_CUSTOM.x;
	float wide = COLOR.a;
	vec2 span = vec2(size);
	core = 0.0;
	if (kind < 0.5) { // beam
		span = vec2(size, wide * 3.4 * (0.5 + 0.5 * left));
		cell = vec4(60.0, 208.0, 80.0, 184.0);
		tint = vec4(COLOR.rgb, left);
		core = 1.0;
	} else if (kind < 1.5) { // ring
		span = vec2(mix(size, INSTANCE_CUSTOM.y, 1.0 - left * left * left) * 2.2727);
		cell = vec4(200.0, 0.0, 200.0, 200.0);
		tint = vec4(COLOR.rgb, (1.0 - gone * gone) * wide * 0.7);
	} else if (kind < 2.5) { // spark
		span = vec2(size * 4.0 * (0.35 + 0.65 * left));
		cell = vec4(200.0, 200.0, 200.0, 200.0);
		tint = vec4(COLOR.rgb, left);
	} else if (kind < 3.5) { // splinter
		span = vec2(size * (0.55 + 0.45 * left));
		cell = vec4(400.0, 0.0, 200.0, 200.0);
		tint = vec4(COLOR.rgb, min(1.0, left * 1.8));
	} else { // puff
		span = vec2(mix(INSTANCE_CUSTOM.y, size, left * left));
		cell = vec4(620.0, 220.0, 160.0, 160.0);
		tint = vec4(COLOR.rgb, left * wide);
	}
	if (gone >= 1.0 || gone < 0.0) {
		span = vec2(0.0); // over: nothing to fill
	}
	float turn = INSTANCE_CUSTOM.z + spin * age;
	vec2 at = VERTEX * span;
	at = vec2(at.x * cos(turn) - at.y * sin(turn), at.x * sin(turn) + at.y * cos(turn));
	// Drag takes a tenth of the speed every sixtieth of a second.
	VERTEX = MODEL_MATRIX[3].xy + speed * (1.0 - exp(-6.32 * age)) / 6.32 + at;
	across = UV;
}
void fragment() {
	vec4 light = texture(TEXTURE, (cell.xy + across * cell.zw) * TEXTURE_PIXEL_SIZE);
	COLOR = light * tint;
	if (core > 0.5) { // a beam's white-hot middle
		float v = (across.y - 0.5) * 3.4;
		if (abs(v) < 0.5) {
			float hot = texture(TEXTURE, (cell.xy + vec2(across.x, v + 0.5) * cell.zw) * TEXTURE_PIXEL_SIZE).a * 0.6 * tint.a;
			COLOR = vec4(COLOR.rgb * COLOR.a + vec3(hot), 1.0);
		}
	}
}"

static var _shader: Shader = null
static var _quad: ArrayMesh = null

var shake: float = 0.0
var _now: float = 0.0
var _count: int = 0  # effects started so far
var _bits := PackedFloat32Array()  # where the last MAX_BITS of them started (the client tests look)
var _flight: MultiMesh
var _flyers: MultiMeshInstance2D
var _look: ShaderMaterial
var _last_end: float = 0.0
var _texts: Array = []  # [pos, text, color, life, max_life]
var _labels: Node2D
var _font: Font


func _init() -> void:
	z_index = Z_FX
	_bits.resize(MAX_BITS * 2)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = FLIGHT_SHADER
		_quad = _unit_quad()
	_look = ShaderMaterial.new()
	_look.shader = _shader
	_flight = MultiMesh.new()
	_flight.transform_format = MultiMesh.TRANSFORM_2D
	_flight.use_colors = true
	_flight.use_custom_data = true
	_flight.mesh = _quad
	_flight.instance_count = MAX_BITS
	_flyers = MultiMeshInstance2D.new()
	_flyers.multimesh = _flight
	_flyers.texture = Art.light()
	_flyers.material = _look
	_flyers.visible = false
	# Its instances' transforms aren't transforms, so it can't work out its own bounds.
	RenderingServer.canvas_item_set_custom_rect(_flyers.get_canvas_item(), true, Rect2(-10000, -10000, 20000, 20000))
	add_child(_flyers)


static func _unit_quad() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_labels = Node2D.new()
	_labels.draw.connect(_draw_texts)
	add_child(_labels)


func _add(kind: int, at: Vector2, velocity: Vector2, turn: float, spin: float, size: float, size_end: float, width: float, life: float, color: Color) -> void:
	var slot: int = _count % MAX_BITS
	_count += 1
	_bits[slot * 2 + X] = at.x
	_bits[slot * 2 + Y] = at.y
	_flight.set_instance_transform_2d(slot, Transform2D(velocity, Vector2(_now, life), at))
	_flight.set_instance_color(slot, Color(color.r, color.g, color.b, width))
	_flight.set_instance_custom_data(slot, Color(size, size_end, turn, 100.0 * kind + spin))
	_last_end = maxf(_last_end, _now + life)
	_flyers.visible = true


## Fewer of what only decorates, in low detail.
static func _some(count: int) -> int:
	return maxi(1, count * 2 / 5) if Detail.low else count


func tracer(from: Vector2, to: Vector2, color: Color, width: float, life: float) -> void:
	var line: Vector2 = to - from
	_add(BEAM, (from + to) / 2.0, Vector2.ZERO, line.angle(), 0.0, line.length(), 0.0, width, life, color)


## Lightning: a jagged line of short beams, with a branch forking off it.
func bolt(from: Vector2, to: Vector2, color: Color, width: float, life: float) -> void:
	var line: Vector2 = to - from
	var steps: int = clampi(int(line.length() / (width * 6.0)), 4, 9)
	var side: Vector2 = line.normalized().orthogonal()
	var at: Vector2 = from
	for i in steps:
		var next: Vector2 = to
		if i < steps - 1:
			next = from + line * ((i + 1.0) / steps) + side * randf_range(-1.0, 1.0) * line.length() * 0.11
		tracer(at, next, color, width, life)
		if i == steps / 2 and not Detail.low:
			tracer(at, at + (next - at).rotated(randf_range(0.5, 0.9) * (1.0 if randf() < 0.5 else -1.0)) * 1.2, color, width * 0.6, life * 0.7)
		at = next


## A machine blows up: a flash, a burst of fire, a ring, and metal flying in its side's color.
func explode(center: Vector2, color: Color, size: float) -> void:
	_add(SPARK, center, Vector2.ZERO, 0.0, 0.0, size * 0.75, 0.0, 0.0, 0.22, Color(1.0, 0.94, 0.8))
	flak(center, size * 0.8, Color(1.0, 0.54, 0.24), 0.5)
	ring(center, size * 0.2, size * 1.1, color, 4.0, 0.4)
	shatter(center, Color(0.86, 0.91, 0.96), 7, size * 3.4, size * 0.38, 0.7)
	shatter(center, color, 6, size * 4.2, size * 0.3, 0.6)


## A shell going off in the air: one flash, then puffs spread over its splash.
func flak(center: Vector2, radius: float, color: Color, life: float) -> void:
	_add(PUFF, center, Vector2.ZERO, randf() * TAU, 0.0, radius * 1.25, radius * 1.9, 0.9, life * 0.7, color)
	for i in (1 if Detail.low else 4):
		var away: Vector2 = Vector2.from_angle(TAU * (i + randf() * 0.7) / 4.0) * radius * randf_range(0.5, 0.72)
		_add(PUFF, center + away, away * 0.8, randf() * TAU, 1.5, radius * 0.3, radius * 0.75, 0.7, life * randf_range(0.7, 1.0), color.lerp(Color(1.0, 0.92, 0.75), randf() * 0.7))


## The line's thickness goes with the ring's size; width sets how strongly it shines.
func ring(center: Vector2, r0: float, r1: float, color: Color, width: float, life: float) -> void:
	_add(RING, center, Vector2.ZERO, 0.0, 0.0, r0, r1, clampf(width / 3.0, 0.6, 2.0), life, color)


func burst(center: Vector2, color: Color, count: int, speed: float, size: float, life: float) -> void:
	count = _some(count)
	for i in count:
		var angle: float = TAU * (i + randf() * 0.6) / count
		_add(SPARK, center, Vector2.from_angle(angle) * speed * randf_range(0.5, 1.0), 0.0, 0.0,
				size * randf_range(0.6, 1.0), 0.0, 0.0, life, color)


## Fire thrown from one point to another: a stream of sparks that fan out as they fly.
func jet(from: Vector2, to: Vector2, color: Color, count: int, size: float, life: float) -> void:
	# What drag leaves of a spark's speed over its life carries it all the way.
	var pull: float = 6.32
	var speed: float = from.distance_to(to) * pull / (1.0 - exp(-pull * life))
	var aim: float = (to - from).angle()
	count = _some(count)
	for i in count:
		var reach: float = (i + 1.0) / count
		_add(SPARK, from, Vector2.from_angle(aim + randf_range(-0.16, 0.16)) * speed * reach * randf_range(0.85, 1.1), 0.0, 0.0,
				size * (0.6 + 0.7 * reach), 0.0, 0.0, life, color.lightened(0.45 * (1.0 - reach)))


## Something made of glass breaks: splinters tumble out, half clear glass and half its own color.
func shatter(center: Vector2, color: Color, count: int, speed: float, size: float, life: float) -> void:
	count = _some(count)
	for i in count:
		var angle: float = TAU * (i + randf() * 0.8) / count
		var tint: Color = color if i % 2 == 0 else Color(0.86, 0.78, 1.0)
		_add(SPLINTER, center + Vector2.from_angle(angle) * size * 0.4, Vector2.from_angle(angle) * speed * randf_range(0.35, 1.0),
				angle + randf() * 2.0, randf_range(-9.0, 9.0), size * randf_range(0.5, 1.15), 0.0, 0.0, life * randf_range(0.7, 1.0), tint)


func text(at: Vector2, value: String, color: Color) -> void:
	_texts.append([at, value, color, 0.9, 0.9])


func _process(delta: float) -> void:
	Detail.watch(delta)
	shake = maxf(0.0, shake - delta * 3.0)
	_now += delta
	if _flyers.visible:
		if _now >= _last_end:
			_flyers.visible = false
		else:
			_look.set_shader_parameter("now", _now)
	if not _texts.is_empty():
		for i in range(_texts.size() - 1, -1, -1):
			_texts[i][3] -= delta
			if _texts[i][3] <= 0.0:
				_texts.remove_at(i)
		_labels.queue_redraw()


func _draw_texts() -> void:
	for t: Array in _texts:
		var f: float = t[3] / t[4]
		var at: Vector2 = t[0] + Vector2(-30, -28.0 * (1.0 - f))
		_labels.draw_string_outline(_font, at, t[1], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, 6, Color(0.05, 0.04, 0.1, f * 0.8))
		_labels.draw_string(_font, at, t[1], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, Color(t[2] as Color, minf(1.0, f * 1.6)))
