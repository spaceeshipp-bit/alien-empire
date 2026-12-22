extends Node2D
## The places of the region: fortresses, mines, nests, camps and gates, standing on the ground in
## its light and haze, with fires and lamps that flicker.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")

## kind: [picture, width in land units, how far its picture's middle stands above its spot, as a share of its width]
const LOOKS: Dictionary = {"home": ["home", 470.0, 0.0], "rival": ["rival", 390.0, 0.04], "guild": ["guild", 370.0, 0.05], "deposit": ["mine", 400.0, 0.0],
	"nest": ["nest", 250.0, 0.12], "camp": ["camp", 210.0, 0.02], "gate": ["gate", 260.0, 0.16]}
## Side: the light it throws on the land around it.
const SHINE: Dictionary = {"yours": Color(0.20, 0.55, 0.75), "guild": Color(0.14, 0.62, 0.30), "rival": Color(0.85, 0.36, 0.10), "chorus": Color(0.48, 0.20, 0.80), "": Color(0.62, 0.48, 0.30)}
## kind: [[where in the picture (from its middle, in widths), size in widths, color, how unsteady]]
const LAMPS: Dictionary = {
	"home": [[Vector2(0.0, -0.05), 0.34, Color(0.25, 0.85, 1.0), 0.12], [Vector2(-0.30, 0.17), 0.07, Color(1.0, 0.6, 0.25), 0.5], [Vector2(0.31, 0.17), 0.07, Color(1.0, 0.6, 0.25), 0.5]],
	"rival": [[Vector2(0.24, 0.10), 0.20, Color(1.0, 0.45, 0.12), 0.55], [Vector2(-0.18, 0.12), 0.18, Color(1.0, 0.45, 0.12), 0.55], [Vector2(0.06, -0.12), 0.24, Color(1.0, 0.5, 0.2), 0.2]],
	"guild": [[Vector2(-0.05, -0.05), 0.30, Color(0.25, 1.0, 0.45), 0.1], [Vector2(0.24, 0.14), 0.18, Color(0.25, 1.0, 0.45), 0.2]],
	"deposit": [[Vector2(-0.08, 0.05), 0.10, Color(1.0, 0.65, 0.3), 0.9], [Vector2(0.12, 0.08), 0.08, Color(1.0, 0.65, 0.3), 0.9]],
	"nest": [[Vector2(0.02, 0.03), 0.62, Color(1.0, 0.5, 0.18), 0.22], [Vector2(0.0, 0.0), 1.0, Color(0.45, 0.2, 0.9), 0.1]],
	"camp": [[Vector2(0.08, 0.05), 0.2, Color(1.0, 0.7, 0.4), 0.3]],
	"gate": [[Vector2(0.0, -0.1), 0.75, Color(1.0, 0.75, 0.3), 0.15]],
}
## Sprites pass how clear the air is in their color's red.
const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform vec3 haze : source_color;
varying float clear;
void vertex() { clear = COLOR.r; }
void fragment() {
	vec4 look = texture(TEXTURE, UV);
	COLOR = vec4(mix(haze, look.rgb * mix(1.7, 1.12, clear), clear), look.a * smoothstep(0.0, 0.3, clear));
}
"""

var lens: Lens
var sites: Array = []
var _sprites: Array = []
var ground := Node2D.new()  # what lies under places and armies: light and shadow
var _glow := Node2D.new()


func show_sites(new_sites: Array) -> void:
	for old: Sprite2D in _sprites:
		old.queue_free()
	_sprites.clear()
	sites = new_sites.duplicate()
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"].y < b["at"].y)
	var shader := Shader.new()
	shader.code = SHADER
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("haze", Land.HAZE)
	for site: Dictionary in sites:
		var sprite := Sprite2D.new()
		sprite.texture = load(Land.DIR + "places/%s.webp" % LOOKS[site["kind"]][0])
		sprite.material = paint
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(sprite)
		_sprites.append(sprite)
	if _glow.get_parent() == null:
		_glow.material = Art.additive()
		_glow.draw.connect(_draw_glow)
		_glow.z_index = 1
		ground.material = Art.additive()
		ground.draw.connect(_draw_ground)
		add_child(_glow)


## How wide a site looks now, in pixels. In the distance it's drawn bigger than it is, to stay a landmark.
func wide(site: Dictionary) -> float:
	var near: float = lens.nearness(site["at"])
	return float(LOOKS[site["kind"]][1]) * lens.zoom * near * (1.1 + 0.75 * smoothstep(0.85, 0.45, near))


func see(window: Rect2) -> void:
	for i in sites.size():
		var site: Dictionary = sites[i]
		var near: float = lens.nearness(site["at"])
		var size: float = wide(site)
		var at: Vector2 = lens.to_screen(site["at"])
		var sprite: Sprite2D = _sprites[i]
		sprite.visible = near > 0.2 and window.grow(size).has_point(at)
		if sprite.visible:
			sprite.position = at - Vector2(0, float(LOOKS[site["kind"]][2]) * size)
			sprite.scale = Vector2.ONE * size / sprite.texture.get_width()
			var far: float = 1.0 - smoothstep(0.17, 0.72, near)
			sprite.self_modulate = Color(1.0 - far * far * 0.5, 1, 1)
	_glow.queue_redraw()
	ground.queue_redraw()


func _draw_ground() -> void:
	for i in sites.size():
		if _sprites[i].visible:
			var size: float = wide(sites[i]) * 1.9
			ground.draw_texture_rect(Art.halo(), Rect2(lens.to_screen(sites[i]["at"]) - Vector2(size, size * 0.62) / 2.0, Vector2(size, size * 0.62)), false, Color(SHINE[sites[i]["side"]], 0.34))


func _draw_glow() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	for i in sites.size():
		if not _sprites[i].visible:
			continue
		var size: float = wide(sites[i])
		if size < 40.0 and Detail.low:
			continue
		for lamp: Array in LAMPS[sites[i]["kind"]]:
			var beat: float = 0.5 + 0.25 * sin(clock * 7.3 + i * 2.1 + lamp[0].x * 40.0) + 0.25 * sin(clock * 17.1 + i)
			var wide_px: float = size * float(lamp[1])
			_glow.draw_texture_rect(Art.halo(), Rect2(_sprites[i].position + lamp[0] * size - Vector2.ONE * wide_px / 2.0, Vector2.ONE * wide_px), false,
				Color(lamp[2], (0.5 + 0.35 * smoothstep(0.8, 0.4, lens.nearness(sites[i]["at"]))) * (1.0 - float(lamp[3]) * beat) * _sprites[i].self_modulate.r))
