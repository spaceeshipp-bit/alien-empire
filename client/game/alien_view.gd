extends Node2D
## One alien on screen, pooled. Motion comes from code (build prompt), and suits
## the being: the hive's insects walk with a bob, while in the Chorus the Chime's
## shards spin, the Geode rolls, the Bell sways and rings, the Ribbon undulates,
## the Lens shimmers and the Cathedral sends out rings of sound (D-042). Every
## alien flashes white when hit and glows in its class color. Health and shield
## bars show once it has taken damage.
##
## Glows, bodies and bars each sit on their own z level, bodies by type, and the
## glow's color is baked into what it draws rather than set as modulate (which
## splits batches), so hundreds of aliens draw in a handful of batches.

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")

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

static var _wave_material: ShaderMaterial = null

var id: int = 0
var color: Color = Color.WHITE
var facing: float = 0.0
var hp_ratio: float = 1.0
var shield_ratio: float = 0.0
var has_shield: bool = false
var air: bool = false
var flash: float = 0.0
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
## Where this one flies within its swarm, off the middle of the lane. Only for looks.
var _stray: Vector2 = Vector2.ZERO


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
	air = is_air
	_motion = CHORUS_MOTION.get(type_id, Motion.WALK) if faction == "chorus" else Motion.WALK
	var scale_by: float = Art.alien_scale(type_id, faction)
	var size_tiles: float = scale_by * Art.alien_units(type_id) / 100.0
	_body.texture = Art.alien(type_id, faction)
	_base_scale = Art.sprite_scale(tile_px) * scale_by
	_body.scale = Vector2(_base_scale, _base_scale)
	_body.modulate = Color.WHITE
	_stray = Vector2.ZERO
	if _motion == Motion.SPIN:
		_stray = Vector2.from_angle(alien_id * 2.4) * tile_px * 0.14
	_body.position = _stray  # a pooled view may last have been a flyer
	_body.rotation = 0.0
	_body.material = _wave() if _motion == Motion.WAVE else null
	_body.z_index = int(Z_BODY.get(type_id, 3))
	facing = 0.0
	_turn = float(alien_id % 13) * 0.5
	color = Art.class_color(klass)
	var glow: float = 0.35 if air else (0.2 if _motion == Motion.SHIMMER or _motion == Motion.SPIN else 0.5)
	_glow = Color(color, glow)
	_glow_px = tile_px * 1.15 * size_tiles
	_rings = _motion == Motion.SWAY or _motion == Motion.PULSE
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


func set_health(hp: float, shield: float, shielded: bool) -> void:
	if not is_equal_approx(hp, hp_ratio) or not is_equal_approx(shield, shield_ratio) or shielded != has_shield:
		hp_ratio = hp
		shield_ratio = shield
		has_shield = shielded
		queue_redraw()


func hit() -> void:
	flash = FLASH_S


func animate(t: float, delta: float) -> void:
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
			# It lurches: slow while a flat side is down, quick over each edge.
			_turn += delta * _pace * 0.22 * (1.0 + 0.75 * sin(_turn * 5.0)) * (-1.0 if sin(facing) > 0.3 else 1.0)
			var lift: float = 0.03 * sin(_turn * 5.0)
			_body.scale = Vector2(_base_scale * (1.0 - lift), _base_scale * (1.0 + lift))
			_body.rotation = _turn
		Motion.SWAY:
			_body.rotation = 0.17 * sin(t * 3.0 + _phase)
			_sound(fposmod(t * 0.8 + _phase, 1.0), Vector2(0.75, 1.5), 0.55, 0.45)
		Motion.WAVE:
			_body.rotation = facing + 0.14 * sin(t * 2.6 + _phase)
		Motion.SHIMMER:
			var gleam: float = sin(t * 2.2 + _phase)
			alpha = 0.62 + 0.3 * gleam * gleam * gleam
			_body.rotation = 0.35 * sin(t * 0.7 + _phase)
			_body.scale = Vector2(_base_scale * (1.0 + 0.04 * sin(t * 4.0 + _phase)), _base_scale * (1.0 + 0.04 * cos(t * 4.0 + _phase)))
		Motion.PULSE:
			var beat: float = maxf(0.0, sin(t * 2.6 + _phase))
			beat *= beat * beat
			_body.scale = Vector2(_base_scale * (1.0 + 0.02 * beat), _base_scale * (1.0 + 0.05 * beat))
			_sound(fposmod((t * 2.6 + _phase - PI / 2.0) / TAU, 1.0), Vector2(0.7, 1.75), 0.7, 0.6)
	if air:
		_body.position = Vector2(0, -_radius * 0.12 * (1.0 + sin(t * 2.4 + _phase)))
	if flash > 0.0:
		flash -= delta
		var f: float = 1.0 + 2.0 * clampf(flash / FLASH_S, 0.0, 1.0)
		_body.modulate = Color(f, f, f, lerpf(alpha, 1.0, (f - 1.0) / 2.0))
	elif _body.modulate != Color(1.0, 1.0, 1.0, alpha):
		_body.modulate = Color(1.0, 1.0, 1.0, alpha)


## A ring of sound spreading over the ground: at is 0 to 1 through its life,
## reach its first and last size against the body, flat how much the view squashes it.
func _sound(at: float, reach: Vector2, strength: float, flat: float) -> void:
	var across: float = _radius * 2.8 * lerpf(reach.x, reach.y, at)
	var size := Vector2(across, across * flat)
	_ring_rect = Rect2(Vector2(0, _radius * 0.62) - size / 2.0, size)
	_ring_color = Color(color, strength * (1.0 - at))
	_light.queue_redraw()


func _draw_light() -> void:
	var size := Vector2(_glow_px, _glow_px)
	_light.draw_texture_rect_region(Art.light(), Rect2(_stray - size / 2.0, size), Art.GLOW, _glow)
	if _rings:
		_light.draw_texture_rect_region(Art.light(), _ring_rect, Art.SONG, _ring_color)


func _draw() -> void:
	if hp_ratio >= 0.999 and (not has_shield or shield_ratio >= 0.999):
		return
	var width: float = _radius * 1.7
	var top: float = -_radius * 1.42
	var bar := Rect2(_stray + Vector2(-width / 2.0, top), Vector2(width, 4.0))
	draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.6))
	var hp_color: Color = Color(0.55, 1.0, 0.55).lerp(Palette.DANGER, 1.0 - hp_ratio)
	draw_rect(Rect2(bar.position, Vector2(width * maxf(hp_ratio, 0.0), 4.0)), hp_color)
	if has_shield:
		var shield_bar := Rect2(bar.position - Vector2(0, 6), Vector2(width * maxf(shield_ratio, 0.0), 3.0))
		draw_rect(shield_bar, Palette.CLASS_COLORS["shielded"])
