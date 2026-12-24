extends Control
## A unit's painted picture on a plate, for the base's and the map's screens: its lights and its frame in the color of
## whoever it belongs to. The tower battle and the raid keep the drawn sprites (unit_picture.gd).

const Art := preload("res://game/art.gd")
const UnitPicture := preload("res://game/unit_picture.gd")
const WorldArt := preload("res://game/world/world_art.gd")

const DIR := "res://art/portraits/"
## Steel stays steel: only the cyan of the lights turns. The plate, the round corners and the frame are drawn here too,
## so that a portrait is one draw.
const SHADER := "shader_type canvas_item;
uniform vec3 lights : source_color;
uniform bool turned;
uniform sampler2D plate : source_color, filter_linear, repeat_disable;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (turned) {
		float lit = clamp((min(c.g, c.b) - c.r) * 4.0 - 0.15, 0.0, 1.0);
		float top = max(c.g, c.b);
		c.rgb = mix(c.rgb, mix(lights * min(1.0, top * 1.2), vec3(1.0), smoothstep(0.75, 1.0, c.r) * 0.5), lit);
	}
	vec3 back = texture(plate, UV).rgb + lights * 0.10 * (1.0 - UV.y);
	vec3 all = mix(back, c.rgb, c.a);
	float px = fwidth(UV.x);
	float round_by = 0.09;
	vec2 q = abs(UV - 0.5) - 0.5 + round_by;
	float off = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_by;
	float line = max(0.02, 1.5 * px);
	all = mix(all, lights * 0.8, smoothstep(-line - px, -line, off) * 0.75);
	COLOR = vec4(all, 1.0 - smoothstep(-px, 0.0, off));
}"

static var _materials: Dictionary = {}  # whose -> its lights

var _unit: String = ""


## whose: "yours", "guild" or "rival".
static func make(unit_id: String, side_px: float, whose: String = WorldArt.YOURS) -> Control:
	if not has(unit_id):
		var drawn: Control = UnitPicture.make(unit_id, side_px)
		drawn.material = WorldArt.material(whose)
		return drawn
	var picture: Control = new()
	picture._unit = unit_id
	picture.custom_minimum_size = Vector2(side_px, side_px)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.material = lights(whose)
	return picture


static func has(unit_id: String) -> bool:
	return ResourceLoader.exists(DIR + unit_id + ".webp")


static func lights(whose: String) -> ShaderMaterial:
	if not _materials.has(whose):
		var out := ShaderMaterial.new()
		out.shader = _materials.values()[0].shader if not _materials.is_empty() else Shader.new()
		out.shader.code = SHADER
		out.set_shader_parameter("lights", WorldArt.LIGHTS[whose])
		out.set_shader_parameter("turned", whose != WorldArt.YOURS)
		out.set_shader_parameter("plate", Art.texture(DIR + "plate.webp"))
		_materials[whose] = out
	return _materials[whose]


func _draw() -> void:
	var side: float = minf(size.x, size.y)
	draw_texture_rect(Art.texture(DIR + _unit + ".webp"), Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side)), false)
