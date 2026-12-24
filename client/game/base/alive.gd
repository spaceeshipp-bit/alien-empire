extends RefCounted
## What makes a painted building live without another picture: its own lights swell and
## fade, and while it's being upgraded a band of light goes up through it.

const CODE := """shader_type canvas_item;
uniform bool work = false;
varying float phase;
void vertex() { phase = MODEL_MATRIX[3].x * 0.013 + MODEL_MATRIX[3].y * 0.007; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float high = max(c.r, max(c.g, c.b));
	float lit = smoothstep(0.16, 0.42, high - min(c.r, min(c.g, c.b))) * smoothstep(0.42, 0.78, high);
	c.rgb *= 1.0 + lit * (0.16 + 0.34 * (0.5 + 0.5 * sin(TIME * 1.3 + phase)));
	if (work) {
		float at = fract(TIME * 0.22) * 1.3 - 0.15;
		float band = smoothstep(0.10, 0.0, abs(1.0 - UV.y - at));
		float net = 0.6 + 0.4 * step(0.5, fract(UV.y * 90.0));
		c.rgb = mix(c.rgb, vec3(1.0, 0.62, 0.25) * (0.25 + dot(c.rgb, vec3(0.6))), 0.04 * net);
		c.rgb += vec3(1.0, 0.55, 0.18) * band * net;
	}
	COLOR = c;
}"""

static var _made: Dictionary = {}


## The code has to be in the shader before the material gets it, or the material stays blank.
static func made(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var out := ShaderMaterial.new()
	out.shader = shader
	return out


static func material(work: bool) -> ShaderMaterial:
	if not _made.has(work):
		_made[work] = made(CODE)
		(_made[work] as ShaderMaterial).set_shader_parameter("work", work)
	return _made[work]
