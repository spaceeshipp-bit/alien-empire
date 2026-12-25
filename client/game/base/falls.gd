extends Node2D
## Energy that pours out of the cliffs into the abyss: what the Reactors make beyond need. The falls, the rock they
## light and the mist at their feet are painted (tools/art/base/falls.py); here the painted light runs down.
## They are as bright as the Reactors' levels add up to. All of them are one draw call.

const Alive := preload("res://game/base/alive.gd")
const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")
const At := preload("res://art/base/falls_at.gd")

## Reactor levels, added up, that make them as bright as they were painted.
const FULL := 30.0

## Two copies of the painting slide down and take turns, so that nothing repeats or ends in a line; finer light runs
## over them, faster the farther it has fallen. Only what falls moves: the rock and the outlets stay.
const RUN := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D flow : filter_linear;
uniform sampler2D banks : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;
uniform bool moves = true;
varying vec4 own;
void vertex() { own = COLOR; }
void fragment() {
	vec4 still = texture(TEXTURE, UV);
	vec3 way = texture(flow, UV).rgb;
	vec3 c = still.rgb;
	float falls = way.r;
	float glow = 1.0;
	if (moves) {
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		float lean = own.r * 2.0 - 1.0;
		vec2 down = vec2(lean, 1.0) * TEXTURE_PIXEL_SIZE * mix(26.0, 120.0, way.g);
		float t = TIME * 0.95 + own.g;
		float one = fract(t);
		float two = fract(t + 0.5);
		vec2 from_one = UV - down * one;
		vec2 from_two = UV - down * two;
		vec3 a = mix(c, texture(TEXTURE, from_one).rgb, texture(flow, from_one).r);
		vec3 b = mix(c, texture(TEXTURE, from_two).rgb, texture(flow, from_two).r);
		vec3 run = mix(a, b, abs(one * 2.0 - 1.0));
		float side = px.x - lean * px.y;
		float fallen = sqrt(way.g + 0.05);
		float broad = texture(banks, vec2(side * 0.013 + own.g, fallen * 0.95 - TIME * 0.62)).r;
		float fine = texture(banks, vec2(side * 0.041, fallen * 1.7 - TIME * 1.25 + own.g)).r;
		float strands = smoothstep(0.30, 0.72, broad * 0.55 + fine * 0.45);
		float hot = (1.0 - way.g) * (1.0 - way.g) * (1.0 - way.g);  // white where it comes out, cooling as it falls
		strands = mix(strands, 1.0, hot * 0.6 * power);
		run *= mix(vec3(0.34, 0.66, 0.72), vec3(1.10, 1.17, 1.16), strands);  // what cools goes cyan, never gray
		run += vec3(0.55, 0.75, 0.75) * smoothstep(0.66, 0.80, fine) * way.g * run.g;  // sparks
		c = mix(c, run, falls);
		float slow = texture(banks, vec2(TIME * 0.043 + own.g, own.g)).r;
		glow = 0.86 + 0.28 * slow;
		float mist = texture(banks, vec2(px.x * 0.0046 + TIME * 0.012, px.y * 0.0062 + TIME * 0.031)).r;
		c += vec3(0.12, 0.31, 0.33) * way.b * (1.0 - falls * 0.4) * (smoothstep(0.35, 0.8, mist) - 0.35) * mix(0.5, 1.0, power);
	}
	c *= mix(vec3(1.0), vec3(0.66, 1.0, 1.02), way.b * (1.0 - falls));
	c = mix(c * glow, c * mix(vec3(0.34, 0.62, 0.68), vec3(0.94, 1.02, 1.02), power), falls);
	COLOR = vec4(c, still.a * mix(mix(0.45, 1.0, power), 1.0, falls));
}"""


func _init(banks: Texture2D) -> void:
	name = "Falls"
	var how: ShaderMaterial = Alive.made(RUN)
	how.set_shader_parameter("flow", Art.texture("res://art/base/falls_flow.png"))
	how.set_shader_parameter("banks", banks)
	material = how


## buildings: as Empire.buildings() gives them.
func show_power(buildings: Array) -> void:
	var levels: int = 0
	for b: Dictionary in buildings:
		levels += int(b["level"]) if str(b["type"]) == "fusion_reactor" else 0
	(material as ShaderMaterial).set_shader_parameter("power", power(levels))
	(material as ShaderMaterial).set_shader_parameter("moves", not Detail.low)


## 0 to 1. The first levels show most.
static func power(levels: int) -> float:
	return sqrt(clampf(levels / FULL, 0.0, 1.0))


func _draw() -> void:
	var sheet: Texture2D = Art.texture("res://art/base/falls.webp")
	var i: int = 0
	for fall: Array in At.AT.values():
		draw_texture_rect_region(sheet, fall[0], fall[1], Color(float(fall[2]) * 0.5 + 0.5, i * 0.23, 0.0))
		i += 1
