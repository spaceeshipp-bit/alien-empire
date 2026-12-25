extends "res://game/base/colony_ground.gd"
## The base as one painted place: every terrace with its own height, outline, lots, walls,
## bridges and cliffs, over an abyss full of fog. tools/art/base/terraces.py models it, a painter
## works over the model, and stand.py makes these tiles of it. Where things stand is plan.gd's.

const Alive := preload("res://game/base/alive.gd")
const Falls := preload("res://game/base/falls.gd")
const Walls := preload("res://art/base/walls.gd")

const WHOLE := Rect2(-130, -250, 2560, 4800)  # what the tiles cover, as in stand.py
const ALL := Rect2(-1380, -250, 5060, 4800)  # with the terraces on both sides
const PX := 1.25
const SIDE_TILES := [370.0, 1570.0, 2770.0]  # where the three on each side start; above and below them is only fog
const SIDES_END := 4000.0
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
	"foundry": [[Vector2(20, 60), 260.0, 1.0]],
	"deep_shelter": [[Vector2(75, 75), 190.0, 0.34]],
	"march_command": [[Vector2(60, 60), 250.0, 0.7], [Vector2(-140, 20), 120.0, 0.5]],
	"command_academy": [[Vector2(0, 60), 250.0, 0.6]],
	"veil_spire": [[Vector2(0, 30), 260.0, 0.75]],
	"salvage_yard": [[Vector2(-20, 50), 230.0, 0.55]],
	"listening_post": [[Vector2(30, 50), 220.0, 0.45]],
	"defense_grid": [[Vector2(0, 40), 240.0, 0.7]],
	"glassworks": [[Vector2(70, 70), 220.0, 0.75]],
	"drift_engine": [[Vector2(0, 60), 420.0, 0.7]],
	"war_room": [[Vector2(0, 60), 230.0, 0.6]],
	"interrogation_block": [[Vector2(0, 50), 230.0, 0.85]],
	"siege_cannon": [[Vector2(0, 40), 200.0, 0.4]],
	"drone_bay": [[Vector2(20, 70), 220.0, 0.6]],
	"simulation_dome": [[Vector2(30, 60), 230.0, 0.7]],
	"guild_depot": [[Vector2(20, 70), 230.0, 0.7]],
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

## A terrace nobody has opened yet: its lamps out, cold, and dark. sealed.png says which ground is whose.
const DARK := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D marks : filter_linear;
uniform vec4 shut = vec4(1.0);
uniform vec4 covers;
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	vec2 at = (covers.xy + UV * covers.zw) * vec2(1.0, 0.5);
	float dark = dot(vec4(texture(marks, at).rgb, texture(marks, at + vec2(0.0, 0.5)).r), shut);
	float least = min(c.r, min(c.g, c.b));
	float most = max(c.r, max(c.g, c.b));
	float lamp = smoothstep(0.12, 0.3, most - least);
	vec3 cold = mix(vec3(dot(c, vec3(0.3, 0.5, 0.2))), vec3(least), lamp) * vec3(0.50, 0.57, 0.72);
	COLOR = vec4(mix(c, cold, clamp(dark, 0.0, 1.0)), 1.0);
}"""

var falls: Falls
var _sides: Dictionary = {}  # "west", "east" -> the materials of its tiles
var _shut: Dictionary = {}  # which of a side's terraces lie dark

static var _banks: Texture2D


static func art(name: String) -> Texture2D:
	return Art.texture("res://art/base/%s.webp" % name)


## For whatever draws light on this ground: kit.gd's "light" in the light's color.
static func pools() -> ShaderMaterial:
	var out: ShaderMaterial = Alive.made(POOL)
	out.set_shader_parameter("ground", art("ground_low"))
	out.set_shader_parameter("covers", Vector4(ALL.position.x, ALL.position.y, ALL.size.x, ALL.size.y))
	return out


func _build() -> void:
	var all: Rect2 = ALL.grow(BLEED.x)
	for side: Rect2 in [Rect2(all.position, Vector2(all.size.x, ALL.position.y - all.position.y)), Rect2(all.position.x, ALL.end.y, all.size.x, all.end.y - ALL.end.y),
			Rect2(all.position, Vector2(ALL.position.x - all.position.x, all.size.y)), Rect2(ALL.end.x, all.position.y, all.end.x - ALL.end.x, all.size.y)]:  # only around the painting: rarely in sight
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
	_add_sides()
	falls = Falls.new(_fog_banks())  # the fog drifts before them
	add_child(falls)
	if Detail.low:
		return
	var fog := Sprite2D.new()
	fog.texture = Art.texture("res://art/base/deep.png")
	fog.centered = false
	fog.position = ALL.position
	fog.scale = ALL.size / fog.texture.get_size()
	var how: ShaderMaterial = Alive.made(FOG)
	how.set_shader_parameter("banks", _fog_banks())
	fog.material = how
	add_child(fog)


## The terraces to the left and right of the first ones, and the fog above and below them, which needs no detail.
func _add_sides() -> void:
	var low: Texture2D = art("ground_low")
	for side: String in ["west", "east"]:
		var left: float = ALL.position.x if side == "west" else WHOLE.end.x - 4.0 / PX
		var how: Array = []
		for i in SIDE_TILES.size():
			var tile := Sprite2D.new()
			tile.texture = art("ground_%s_%d" % [side, i])
			tile.centered = false
			tile.position = Vector2(left, SIDE_TILES[i])
			tile.scale = Vector2.ONE / PX
			var dark: ShaderMaterial = Alive.made(DARK)
			dark.set_shader_parameter("marks", Art.texture("res://art/base/sealed.png"))
			var at: Vector2 = (tile.position - ALL.position) / ALL.size
			var share: Vector2 = tile.texture.get_size() / PX / ALL.size
			dark.set_shader_parameter("covers", Vector4(at.x, at.y, share.x, share.y))
			tile.material = dark
			how.append(dark)
			add_child(tile)
		_sides[side] = how
		var wide: float = WHOLE.position.x - ALL.position.x
		for fog: Rect2 in [Rect2(left, ALL.position.y, wide, SIDE_TILES[0] - ALL.position.y), Rect2(left, SIDES_END, wide, ALL.end.y - SIDES_END)]:
			var far := Sprite2D.new()
			var scaled: Vector2 = low.get_size() / ALL.size
			far.texture = low
			far.region_enabled = true
			far.region_rect = Rect2((fog.position - ALL.position) * scaled, fog.size * scaled)
			far.centered = false
			far.position = fog.position
			far.scale = Vector2.ONE / scaled
			add_child(far)


## buildings: as Empire.buildings() gives them. A terrace's lamps come on when the first building stands there.
func show_open(buildings: Array) -> void:
	for side: String in _sides:
		var now: Vector4 = Plan.shut(side, buildings)
		if _shut.get(side) == now:
			continue
		var was: Vector4 = _shut.get(side, now)
		_shut[side] = now
		var put := func(shut: Vector4) -> void:
			for how: ShaderMaterial in _sides[side]:
				how.set_shader_parameter("shut", shut)
		if was == now or Detail.low or not is_inside_tree():
			put.call(now)
		else:
			create_tween().tween_method(put, was, now, 1.6)


static func rain() -> Polygon2D:
	var out := Polygon2D.new()
	out.polygon = PackedVector2Array([ALL.position, Vector2(ALL.end.x, ALL.position.y), ALL.end, Vector2(ALL.position.x, ALL.end.y)])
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
