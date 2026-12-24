extends "res://game/base/painted_ground.gd"
## Terraces painted whole, each a built place with its own levels, walls, bridges and cliffs
## (tools/art/base/terraces.py models them, stand.py lays the painting out), in one picture.
## Where things stand is still plan.gd's.

const PIECES := {"town": Rect2(325, 1690, 1650, 2200)}  # what each picture covers
const VOID := Color(0.032, 0.030, 0.058)
## The lamps of each building that reach the ground: where from its foot, how far, how strong.
const POOLS := {
	"command_nexus": [[Vector2(0, 40), 380.0, 0.5]],
	"barracks": [[Vector2(0, 62), 150.0, 1.0], [Vector2(-128, 40), 90.0, 0.5], [Vector2(128, 40), 90.0, 0.5]],
	"warehouse": [[Vector2(-40, 90), 150.0, 0.55], [Vector2(120, 40), 120.0, 0.45]],
	"hospital": [[Vector2(-120, 30), 150.0, 0.65], [Vector2(70, 80), 160.0, 0.75]],
	"vehicle_factory": [[Vector2(85, 85), 190.0, 1.0]],
	"relay_hall": [[Vector2(0, 40), 210.0, 0.7], [Vector2(80, 100), 120.0, 0.7]],
	"research_lab": [[Vector2(-60, 90), 150.0, 0.75], [Vector2(130, 60), 130.0, 0.6], [Vector2(-160, 10), 100.0, 0.4]],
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


static func pools() -> ShaderMaterial:
	var made: ShaderMaterial = Alive.made(POOL)
	var r: Rect2 = PIECES["town"]
	made.set_shader_parameter("ground", Art.texture("res://art/base/built/town.webp"))
	made.set_shader_parameter("covers", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	return made


func _build() -> void:
	var far := Polygon2D.new()
	far.color = VOID
	far.polygon = PackedVector2Array([-BLEED, Vector2(Plan.SIZE.x + BLEED.x, -BLEED.y), Plan.SIZE + BLEED, Vector2(-BLEED.x, Plan.SIZE.y + BLEED.y)])
	add_child(far)
	for id: String in PIECES:
		var piece := Sprite2D.new()
		piece.texture = Art.texture("res://art/base/built/%s.webp" % id)
		piece.centered = false
		piece.position = (PIECES[id] as Rect2).position
		piece.scale = (PIECES[id] as Rect2).size / piece.texture.get_size()
		add_child(piece)
