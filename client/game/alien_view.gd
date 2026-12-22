extends Node2D
## One alien on screen, pooled. Motion comes from code (build prompt), and suits
## the being: the hive's insects walk with a bob, while in the Chorus the Chime's
## shards spin, the Geode rolls, the Bell sways and rings, the Ribbon undulates,
## the Lens shimmers and the Cathedral heaves along, sending out rings of sound (D-042;
## game/titan_view.gd has the rest of it). Every
## alien flashes white when hit and glows in its class color. Health and shield
## bars show once it has taken damage.
##
## Glows, bodies and bars each sit on their own z level, bodies by type, and the
## glow's color is baked into what it draws rather than set as modulate (which
## splits batches), so hundreds of aliens draw in a handful of batches.

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Detail := preload("res://game/detail.gd")
const TitanView := preload("res://game/titan_view.gd")

enum Motion { WALK, SPIN, ROLL, SWAY, WAVE, SHIMMER, PULSE }

## How each being of the Chorus moves. The hive's insects all walk.
const CHORUS_MOTION := {
	"swarmer": Motion.SPIN,
	"carapace_brute": Motion.ROLL,
	"shield_drone": Motion.SWAY,
	"skimmer": Motion.WAVE,
	"phaser": Motion.SHIMMER,
	"hive_carrier": Motion.PULSE,
}
const Z_GLOW := 1
## The biggest go lowest, so a swarm is never hidden behind a titan; flyers go on top.
const Z_BODY := {"hive_carrier": 2, "carapace_brute": 3, "shield_drone": 4, "phaser": 5, "swarmer": 6, "skimmer": 8}
const Z_BARS := 9
const FLASH_S := 0.09
## With more than this many on screen, each one moves its body every other frame,
## half of them at a time. They still travel every frame.
const CROWD := 90

static var _frame: int = -1
static var _seen: int = 0  # how many have been animated this frame
static var _crowd: int = 0  # and in the frame before

## Bends a sprite sideways in a wave that travels down it, on the GPU.
const WAVE_SHADER := "shader_type canvas_item;
varying vec4 tint;
varying float phase;
void vertex() {
	tint = COLOR;
	phase = (MODEL_MATRIX[3].x + MODEL_MATRIX[3].y) * 0.02;
}
void fragment() {
	vec2 uv = UV;
	uv.x += sin(uv.y * 8.0 - TIME * 6.0 + phase) * 0.055;
	COLOR = texture(TEXTURE, uv) * tint;
}"

## Wraps the Geode's two sides around a ball turned by a quaternion, lit from the
## upper left. Past the ball's rim, the front sprite's crystal spikes turn flat.
const BALL_SHADER := "shader_type canvas_item;
uniform sampler2D back : filter_linear_mipmap;
instance uniform vec4 turn = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform float twist = 0.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 p = (UV - 0.5) / 0.41;
	float r2 = dot(p, p);
	float inside = 1.0 - smoothstep(0.94, 1.0, r2);
	float c = cos(twist);
	float s = sin(twist);
	vec2 flat_uv = mat2(vec2(c, s), vec2(-s, c)) * (UV - 0.5);
	vec4 spikes = texture(TEXTURE, 0.5 + flat_uv);
	spikes.a *= step(max(abs(flat_uv.x), abs(flat_uv.y)), 0.495);
	vec3 n = vec3(p, sqrt(max(0.0, 1.0 - r2)));
	vec3 q = -turn.xyz;
	vec3 d = n + 2.0 * cross(q, cross(q, n) + turn.w * n);
	// Each side covers half the ball at even spacing, so nothing smears at the seam.
	vec2 at = normalize(d.xy + vec2(1e-5)) * acos(min(abs(d.z), 1.0)) * 0.236;
	vec4 near = textureLod(TEXTURE, 0.5 + at, 0.5);
	vec4 far = textureLod(back, 0.5 + vec2(-at.x, at.y), 0.5);
	vec4 rock = mix(far, near, smoothstep(-0.06, 0.06, d.z));
	rock.rgb *= 0.55 + 0.75 * max(0.0, dot(n, vec3(-0.42, -0.55, 0.72)));
	rock.a = 1.0;
	COLOR = mix(spikes, rock, inside) * tint;
}"
## A pack flies in ranks beside the lane's middle instead of in single file:
## sideways and forward, in tiles, by alien id.
const SWARM_RANKS := [Vector2(-0.2, 0.0), Vector2(0.2, 0.05), Vector2(0.0, -0.06)]
const FLIGHT_RANKS := [Vector2(-0.42, 0.0), Vector2(0.42, 0.0)]
const SLOW_TINT := Color(0.62, 0.86, 1.35)
## What a Cathedral lets go stays a ring around the place it fell, in tiles, once it has flown out and back.
const RELEASED_RING := 0.3
const RELEASED_REACH := 0.75
const RELEASED_S := 0.8

static var _wave_material: ShaderMaterial = null
static var _ball_material: ShaderMaterial = null

var id: int = 0
var kind: String = ""
var color: Color = Color.WHITE
var facing: float = 0.0
var hp_ratio: float = 1.0
var shield_ratio: float = 0.0
var has_shield: bool = false
var air: bool = false
var flash: float = 0.0
## Where the map keeps what the sim said: the last two ticks' places, the way it
## heads, its health as the sim counts it, and the ticks it was last and first there.
var from: Vector2 = Vector2.ZERO
var to: Vector2 = Vector2.ZERO
var heading: float = 0.0
var hp: int = -1
var shield: int = -1
var tick: int = 0
var born: int = 0  # the tick it first showed
var entry: Vector2 = Vector2.ZERO  # and where
var _body: Sprite2D
var _light: Node2D  # the glow under the alien, and its ring of sound
var _glow: Color = Color.WHITE
var _glow_px: float = 76.0
var _rings: bool = false
var _ring_rect: Rect2 = Rect2()
var _ring_color: Color = Color.WHITE
var _motion: Motion = Motion.WALK
var _base_scale: float = 1.0
var _phase: float = 0.0
var _radius: float = 20.0
var _pace: float = 9.0
var _turn: float = 0.0
var _rank: Vector2 = Vector2.ZERO  # its place beside the path, in pixels
var _clock: float = 0.0  # its own time: a slowed alien moves in slow motion
var _last: Vector2 = Vector2.ZERO
var _roll: Quaternion = Quaternion.IDENTITY
var _slow: float = 0.0  # the share of its speed it has lost
var _revealed: bool = false
var _owed: float = 0.0  # time since it last moved its body
var _drawn_low: bool = false  # whether the glow was last drawn for low detail
var _drawn_facing: float = 0.0
var _stray: Vector2 = Vector2.ZERO
var _stray_facing: float = INF
var _marked: bool = false
var _titan: TitanView = null  # only while this is a Cathedral
var _loose: float = 0.0  # seconds left of flying out of a Cathedral
var _loose_way: Vector2 = Vector2.ZERO


func _init() -> void:
	z_index = Z_BARS
	_light = Node2D.new()
	_light.material = Art.additive()
	_light.z_as_relative = false
	_light.z_index = Z_GLOW
	_light.draw.connect(_draw_light)
	add_child(_light)
	_body = Sprite2D.new()
	_body.z_as_relative = false
	add_child(_body)


func setup(alien_id: int, type_id: String, klass: String, is_air: bool, tile_px: float, speed_mtps: int, faction: String = Art.FACTION) -> void:
	id = alien_id
	kind = type_id
	air = is_air
	_motion = CHORUS_MOTION.get(type_id, Motion.WALK) if faction == "chorus" else Motion.WALK
	var scale_by: float = Art.alien_scale(type_id, faction)
	var size_tiles: float = scale_by * Art.alien_units(type_id) / 100.0
	_body.texture = Art.alien(type_id, faction)
	_base_scale = Art.sprite_scale(tile_px) * scale_by
	_body.scale = Vector2(_base_scale, _base_scale)
	_body.modulate = Color.WHITE
	_rank = Vector2.ZERO
	if _motion == Motion.SPIN:
		_rank = SWARM_RANKS[alien_id % SWARM_RANKS.size()] * tile_px
	elif _motion == Motion.WAVE:
		_rank = FLIGHT_RANKS[alien_id % FLIGHT_RANKS.size()] * tile_px
	_body.position = Vector2.ZERO  # a pooled view may last have been a flyer
	_clock = float(alien_id % 29)
	_last = Vector2.INF
	_owed = 0.0
	_stray_facing = INF
	_slow = 0.0
	_revealed = false
	_marked = false
	_body.rotation = 0.0
	_body.material = _wave() if _motion == Motion.WAVE else (_ball() if _motion == Motion.ROLL else null)
	_roll = Quaternion(Vector3(0.6, 0.8, 0.0), float(alien_id % 7))
	_body.z_index = int(Z_BODY.get(type_id, 3))
	facing = 0.0
	heading = 0.0
	hp = -1
	shield = -1
	_turn = float(alien_id % 13) * 0.5
	color = Art.class_color(klass)
	var glow: float = 0.35 if air else (0.2 if _motion == Motion.SHIMMER or _motion == Motion.SPIN else 0.5)
	_glow = Color(color, glow)
	_glow_px = tile_px * 1.15 * size_tiles
	_rings = _motion == Motion.SWAY or _motion == Motion.PULSE
	_ring_rect = Rect2()
	_loose = 0.0
	if _motion == Motion.PULSE:
		if _titan == null:
			_titan = TitanView.new()
			add_child(_titan)
		_titan.setup(tile_px / 100.0 * scale_by, int(Z_BODY[type_id]))
	elif _titan != null:
		_titan.queue_free()
		_titan = null
	_light.queue_redraw()
	_radius = tile_px * 0.36 * size_tiles
	_phase = float(alien_id % 17) * 0.7
	# Faster aliens scurry: a quicker beat.
	_pace = clampf(4.0 + speed_mtps / 250.0, 4.0, 14.0)
	flash = 0.0
	hp_ratio = 1.0
	shield_ratio = 1.0
	has_shield = false
	visible = true
	queue_redraw()


static func _wave() -> ShaderMaterial:
	if _wave_material == null:
		_wave_material = ShaderMaterial.new()
		_wave_material.shader = Shader.new()
		_wave_material.shader.code = WAVE_SHADER
	return _wave_material


static func _ball() -> ShaderMaterial:
	if _ball_material == null:
		_ball_material = ShaderMaterial.new()
		_ball_material.shader = Shader.new()
		_ball_material.shader.code = BALL_SHADER
		_ball_material.set_shader_parameter("back", Art.texture("res://art/fx/geode_back.svg"))
	return _ball_material


## How far this one is drawn from where the sim has it, in pixels: its place in its pack. Only for looks.
func stray() -> Vector2:
	if _loose > 0.0:
		var gone: float = 1.0 - _loose / RELEASED_S
		return _rank.rotated(facing) * minf(1.0, gone * 2.0) + _loose_way * sin(PI * sqrt(gone))
	if _rank == Vector2.ZERO:
		return Vector2.ZERO
	if facing != _stray_facing:
		_stray_facing = facing
		_stray = _rank.rotated(facing)
	return _stray


func is_titan() -> bool:
	return _titan != null


## It was inside a Cathedral that just fell: it flies out, one of count, and
## settles into its place in a ring. They all walk on the same spot in the sim.
func burst_out(index: int, count: int, tile_px: float) -> void:
	var way: Vector2 = Vector2.from_angle(TAU * (index + 0.5) / count)
	_rank = way * RELEASED_RING * tile_px
	_loose_way = way * RELEASED_REACH * tile_px
	_loose = RELEASED_S
	_stray_facing = INF


## A Cathedral far enough in from where it entered. Returns true the first time: it rises.
func rise() -> bool:
	return _titan != null and _titan.rise()


## The Cathedral falls: leaves its ruin sinking in host.
func leave_ruin(host: Node2D) -> void:
	TitanView.fall(host, position, _base_scale, _titan._px, _body.z_index, _body.scale.y / _base_scale)


## What the towers are doing to it. Returns true when a cloaked alien was just revealed.
func set_status(slow_bp: int, revealed: bool, marked: bool) -> bool:
	var slow: float = slow_bp / 10000.0
	if is_equal_approx(slow, _slow) and revealed == _revealed and marked == _marked:
		return false
	var fresh: bool = revealed and not _revealed
	_slow = slow
	_revealed = revealed
	_marked = marked
	_light.queue_redraw()
	queue_redraw()
	return fresh


## Returns true when that broke off another piece of a Cathedral.
func set_health(hp_share: float, shield_share: float, shielded: bool) -> bool:
	var broke: bool = false
	if not is_equal_approx(hp_share, hp_ratio) or not is_equal_approx(shield_share, shield_ratio) or shielded != has_shield:
		hp_ratio = hp_share
		shield_ratio = shield_share
		has_shield = shielded
		queue_redraw()
		if _titan != null and TitanView.wear_at(hp_ratio) != _titan.wear:
			_titan.wear = TitanView.wear_at(hp_ratio)
			_body.texture = TitanView.texture(_titan.wear)
			broke = _titan.wear > 0
	return broke


func hit() -> void:
	flash = FLASH_S


func animate(_t: float, delta: float) -> void:
	var frame: int = Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_crowd = _seen
		_seen = 0
	_seen += 1
	if _crowd > CROWD or Detail.low:
		_owed += delta
		if (frame + id) % 2 != 0:
			return
		delta = _owed
	_owed = 0.0
	_loose = maxf(0.0, _loose - delta)
	var real: float = delta
	delta *= 1.0 - minf(0.75, _slow * 2.0) if _slow < 1.0 else 0.0  # held by an EMP Pulse, it stops dead
	_clock += delta
	var t: float = _clock
	var alpha: float = 1.0
	match _motion:
		Motion.WALK:
			var bob: float = sin(t * _pace + _phase)
			var squash: float = 0.06 if not air else 0.02
			_body.scale = Vector2(_base_scale * (1.0 + squash * bob), _base_scale * (1.0 - squash * bob))
			_body.rotation = facing
		Motion.SPIN:
			_turn += delta * _pace * 0.5
			var breath: float = _base_scale * (1.0 + 0.07 * sin(t * 5.0 + _phase))
			_body.scale = Vector2(breath, breath)
			_body.rotation = _turn
		Motion.ROLL:
			# A ball rolls by its own radius, about the axis across its path.
			var moved: Vector2 = position - _last if _last != Vector2.INF else Vector2.ZERO
			_last = position
			var step: float = moved.length()
			if step > 0.0 and step < _radius * 2.0:
				_roll = (Quaternion(Vector3(-moved.y, moved.x, 0.0) / step, step / (_radius * 1.1)) * _roll).normalized()
				_turn += step / (_radius * 5.0)
				_body.set_instance_shader_parameter("turn", Vector4(_roll.x, _roll.y, _roll.z, _roll.w))
				_body.set_instance_shader_parameter("twist", _turn)
		Motion.SWAY:
			_body.rotation = 0.17 * sin(t * 3.0 + _phase)
			_sound(fposmod(t * 0.8 + _phase, 1.0), Vector2(0.75, 1.5), 0.55, 0.45)
		Motion.WAVE:
			_body.rotation = facing + 0.14 * sin(t * 2.6 + _phase)
		Motion.SHIMMER:
			var gleam: float = sin(t * 2.2 + _phase)
			alpha = (0.4 + 0.16 * gleam * gleam * gleam) if not _revealed else 1.0
			_body.rotation = 0.35 * sin(t * 0.7 + _phase)
			_body.scale = Vector2(_base_scale * (1.0 + 0.04 * sin(t * 4.0 + _phase)), _base_scale * (1.0 + 0.04 * cos(t * 4.0 + _phase)))
		Motion.PULSE:
			_sound(_titan.pose(_body, _base_scale, delta), Vector2(0.7, 1.75), 0.7 + 0.1 * _titan.wear, 0.6)
	if air:
		_body.position = Vector2(0, -_radius * 0.12 * (1.0 + sin(t * 2.4 + _phase)))
	# The trail behind a slowed alien turns with it; otherwise it can stay as drawn.
	if (_slow > 0.0 and absf(facing - _drawn_facing) > 0.05) or _drawn_low != Detail.low:
		_light.queue_redraw()
	var tint: Color = Color(1.0, 1.0, 1.0, alpha)
	if _slow > 0.0:  # a Cathedral keeps more of its own color, and its fire
		tint = Color(SLOW_TINT if _titan == null else SLOW_TINT.lerp(Color.WHITE, 0.6), alpha)
	if flash > 0.0:
		flash -= real
		# Something this big, hit this often, only glints: full white would strobe.
		var f: float = 1.0 + (2.0 if _titan == null else 0.45) * clampf(flash / FLASH_S, 0.0, 1.0)
		_body.modulate = Color(f, f, f, lerpf(alpha, 1.0, (f - 1.0) / 2.0))
	elif _body.modulate != tint:
		_body.modulate = tint


## A ring of sound spreading over the ground: at is 0 to 1 through its life,
## reach its first and last size against the body, flat how much the view squashes it.
func _sound(at: float, reach: Vector2, strength: float, flat: float) -> void:
	if Detail.low:
		return
	var across: float = _radius * 2.8 * lerpf(reach.x, reach.y, at)
	var size := Vector2(across, across * flat)
	_ring_rect = Rect2(Vector2(0, _radius * 0.62) - size / 2.0, size)
	_ring_color = Color(color, strength * (1.0 - at))
	_light.queue_redraw()


func _draw_light() -> void:
	var light: Texture2D = Art.light()
	_drawn_low = Detail.low
	_drawn_facing = facing
	var cloaked: bool = _motion == Motion.SHIMMER and not _revealed
	if not cloaked and not _drawn_low:
		_light.draw_texture_rect_region(light, _square(_glow_px), Art.GLOW, _glow)
	if _rings and not _drawn_low:
		_light.draw_texture_rect_region(light, _ring_rect, Art.SONG, _ring_color)
	if _motion == Motion.SHIMMER and _revealed:  # your light holds it in place
		_light.draw_texture_rect_region(light, _square(_radius * 3.1), Art.GLOW, Color(Palette.YOU, 0.4))
		_light.draw_texture_rect_region(light, _square(_radius * 2.95), Art.RING, Color(Palette.YOU, 0.95))
	if _slow > 0.0:  # cold light clings to it and drags out behind
		var back: Vector2 = Vector2.UP.rotated(facing)
		var strength: float = clampf(0.45 + _slow, 0.0, 0.85)
		_light.draw_texture_rect_region(light, _square(_radius * 3.0), Art.GLOW, Color(Palette.ION, strength))
		for i in (2 if _drawn_low else 4):
			var far: float = _radius * (0.85 + 0.42 * i)
			var size: float = _radius * (1.8 - 0.32 * i)
			_light.draw_texture_rect_region(light, Rect2(back * far - Vector2(size, size) / 2.0, Vector2(size, size)), Art.SPARK, Color(Palette.ION, strength * (0.75 - 0.16 * i)))


static func _square(size: float) -> Rect2:
	return Rect2(-size / 2.0, -size / 2.0, size, size)


## Bars and marks: all from the light texture, so every alien's draw together.
func _draw() -> void:
	var light: Texture2D = Art.light()
	if _slow >= 1.0:
		draw_texture_rect_region(light, _square(_radius * 3.0), Art.RING, Color(Palette.YOU, 0.95))
	if _marked:
		# Fainter on a swarm: a dozen bright brackets would hide the pack inside them.
		draw_texture_rect_region(light, _square(_radius * 3.0), Art.MARK, Color(Palette.YOU, 0.35 if _motion == Motion.SPIN else 0.75))
	if hp_ratio >= 0.999 and (not has_shield or shield_ratio >= 0.999):
		return
	var width: float = _radius * 1.7
	var tall: float = 6.0 if _titan != null else 4.0
	var bar := Rect2(Vector2(-width / 2.0, -_radius * (1.72 if _titan != null else 1.42)), Vector2(width, tall))
	draw_texture_rect_region(light, bar.grow(1.0), Art.SOLID, Color(0, 0, 0, 0.6))
	var hp_color: Color = Color(0.55, 1.0, 0.55).lerp(Palette.DANGER, 1.0 - hp_ratio)
	draw_texture_rect_region(light, Rect2(bar.position, Vector2(width * maxf(hp_ratio, 0.0), tall)), Art.SOLID, hp_color)
	if has_shield:
		var shield_bar := Rect2(bar.position - Vector2(0, 6), Vector2(width * maxf(shield_ratio, 0.0), 3.0))
		draw_texture_rect_region(light, shield_bar, Art.SOLID, Palette.CLASS_COLORS["shielded"])
