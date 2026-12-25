extends "res://game/base/colony_ground.gd"
## The base as one painted place: every terrace with its own height, outline, lots, walls,
## bridges and cliffs, over an abyss full of fog. tools/art/base/terraces.py models it, a painter
## works over the model, and stand.py makes these tiles of it. Where things stand is plan.gd's.

const Alive := preload("res://game/base/alive.gd")
const Falls := preload("res://game/base/falls.gd")
const Walls := preload("res://art/base/walls.gd")

const WHOLE := Rect2(-130, -250, 2560, 4800)  # what the tiles cover, as in stand.py
const PX := 1.25
const VOID := Color(0.036, 0.034, 0.060)
## The lamps of each building that reach the ground: where from its foot, how far, how strong.
const POOLS := {
	"command_nexus": [[Vector2(0, 40), 380.0, 0.5]],
	"rift_gate": [[Vector2(0, 50), 330.0, 0.8], [Vector2(-190, 20), 130.0, 0.6], [Vector2(190, 20), 130.0, 0.6]],
	"alloy_extractor": [[Vector2(0, 40), 250.0, 0.75]],
	"fusion_reactor": [[Vector2(0, 40), 240.0, 0.7]],
	"barracks": [[Vector2(0, 62), 150.0, 1.0], [Vector2(-128, 40), 90.0, 0.5], [Vector2(128, 40), 90.0, 0.5]],
	"warehouse": [[Vector2(-40, 90), 150.0, 0.55], [Vector2(120, 40), 120.0, 0.45]],
	"hospital": [[Vector2(-120, 30), 150.0, 0.65], [Vector2(70, 80), 160.0, 0.75]],
	"vehicle_factory": [[Vector2(85, 85), 190.0, 1.0]],
	"relay_hall": [[Vector2(0, 40), 210.0, 0.7], [Vector2(80, 100), 120.0, 0.7]],
	"research_lab": [[Vector2(-60, 90), 150.0, 0.75], [Vector2(130, 60), 130.0, 0.6], [Vector2(-160, 10), 100.0, 0.4]],
	"watchtower": [[Vector2(-30, 80), 170.0, 0.5]],
	"airfield": [[Vector2(0, 70), 260.0, 0.45]],
	"resonance_chamber": [[Vector2(0, 50), 230.0, 0.8]],
}
## Light shows what it falls on: the ground's own picture, in the light's color.
const POOL := """shader_type canvas_item;
render_mode blend_add, unshaded;
uniform sampler2D ground : filter_linear_mipmap;
uniform vec4 covers;
varying vec2 at;
varying vec4 tint;
void vertex() { at = (VERTEX - covers.xy) / covers.zw; tint = COLOR; }
void fragment() {
	vec3 under = texture(ground, at).rgb;
	float wet = smoothstep(0.18, 0.55, dot(under, vec3(0.333)));
	float near = texture(TEXTURE, UV).a;
	COLOR = vec4(tint.rgb * (under * 2.6 + wet * 0.35 + 0.02) * near * tint.a, 1.0);
}"""
## Fog that drifts through the gaps: deep.png says where the ground is far down.
const FOG := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D banks : repeat_enable, filter_linear_mipmap;
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() {
	float deep = texture(TEXTURE, UV).r;
	float a = texture(banks, at * vec2(0.00055, 0.0011) + vec2(TIME * 0.0042, TIME * 0.0011)).r;
	float b = texture(banks, at * vec2(0.0013, 0.0024) - vec2(TIME * 0.0061, 0.0)).r;
	float thick = smoothstep(0.42, 0.95, a * 0.62 + b * 0.48);
	COLOR = vec4(vec3(0.150, 0.146, 0.225) * (0.75 + 0.5 * b), thick * deep * 0.62);
}"""
## A little rain before everything, the same however near the player looks.
const RAIN := """shader_type canvas_item;
render_mode blend_add, unshaded;
float luck(float n) { return fract(sin(n * 12.9898) * 4375.85); }
void fragment() {
	float light = 0.0;
	for (int i = 0; i < 2; i++) {
		float k = float(i);
		vec2 p = SCREEN_UV * vec2(46.0 - 18.0 * k, 2.6 - 0.9 * k);
		p.x += p.y * (0.9 + 0.3 * k);
		float row = floor(p.x);
		float own = luck(row + 37.0 * k);
		float drop = fract(p.y + own * 7.0 + TIME * (1.5 + 0.7 * own) * (1.0 + 0.4 * k));
		float line = 1.0 - smoothstep(0.0, 0.055, abs(fract(p.x) - 0.5));
		light += line * smoothstep(0.86, 1.0, drop) * step(0.45, own) * (0.6 + 0.4 * k);
	}
	COLOR = vec4(vec3(0.42, 0.52, 0.66) * light * 0.22, 1.0);
}"""

var falls: Falls

static var _banks: Texture2D


static func art(name: String) -> Texture2D:
	return Art.texture("res://art/base/%s.webp" % name)


## For whatever draws light on this ground: kit.gd's "light" in the light's color.
static func pools() -> ShaderMaterial:
	var out: ShaderMaterial = Alive.made(POOL)
	out.set_shader_parameter("ground", art("ground_low"))
	out.set_shader_parameter("covers", Vector4(WHOLE.position.x, WHOLE.position.y, WHOLE.size.x, WHOLE.size.y))
	return out


func _build() -> void:
	var all := Rect2(-BLEED, Plan.SIZE + BLEED * 2.0)
	for side: Rect2 in [Rect2(all.position, Vector2(all.size.x, WHOLE.position.y - all.position.y)), Rect2(all.position.x, WHOLE.end.y, all.size.x, all.end.y - WHOLE.end.y),
			Rect2(all.position, Vector2(WHOLE.position.x - all.position.x, all.size.y)), Rect2(WHOLE.end.x, all.position.y, all.end.x - WHOLE.end.x, all.size.y)]:  # only around the painting: rarely in sight
		var far := Polygon2D.new()
		far.color = VOID
		far.polygon = PackedVector2Array([side.position, Vector2(side.end.x, side.position.y), side.end, Vector2(side.position.x, side.end.y)])
		add_child(far)
	for i in 8:  # two across, four down, each reaching a little under the next
		var tile := Sprite2D.new()
		tile.texture = art("ground_%d" % i)
		tile.centered = false
		tile.position = WHOLE.position + Vector2(i % 2 * WHOLE.size.x / 2.0, i / 2 * WHOLE.size.y / 4.0)
		tile.scale = Vector2.ONE / PX
		add_child(tile)
	falls = Falls.new(_fog_banks())  # the fog drifts before them
	add_child(falls)
	if Detail.low:
		return
	var fog := Sprite2D.new()
	fog.texture = Art.texture("res://art/base/deep.png")
	fog.centered = false
	fog.position = WHOLE.position
	fog.scale = WHOLE.size / fog.texture.get_size()
	var how: ShaderMaterial = Alive.made(FOG)
	how.set_shader_parameter("banks", _fog_banks())
	fog.material = how
	add_child(fog)


static func rain() -> Polygon2D:
	var out := Polygon2D.new()
	out.polygon = PackedVector2Array([WHOLE.position, Vector2(WHOLE.end.x, WHOLE.position.y), WHOLE.end, Vector2(WHOLE.position.x, WHOLE.end.y)])
	out.material = Alive.made(RAIN)
	return out


## Clouds that repeat, made once.
static func _fog_banks() -> Texture2D:
	if _banks == null:
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.frequency = 0.022
		noise.fractal_octaves = 4
		var image: Image = noise.get_seamless_image(128, 128)
		image.generate_mipmaps()
		_banks = ImageTexture.create_from_image(image)
	return _banks


## The walls are painted; this is where they run.
func walls() -> Array:
	return Walls.RUNS
