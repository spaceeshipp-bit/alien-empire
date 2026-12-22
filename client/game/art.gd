extends RefCounted
## Textures and colors for the battle screen, from the art drawn in code in
## res://art/ (docs/ART.md). Sprites are drawn 100 units to a tile and import
## at 2 texture pixels a unit.

const Palette := preload("res://art/palette.gd")
const PX_PER_UNIT := 2.0

## Which aliens the game shows: "chorus" (glass and crystal) or "hive" (the
## insects). Change this one line to switch: the enemy ids, stats and stages are
## the same for both (D-042).
const FACTION := "chorus"

## The cells of res://art/fx/light.svg, in texture pixels. The glow under every
## alien, its sound rings and all short-lived effects share this one texture, so
## they draw together.
const LIGHT_PATH := "res://art/fx/light.svg"
const CELL_PX := 200.0
const GLOW := Rect2(0, 0, 200, 200)
const RING := Rect2(200, 0, 200, 200)
const SPLINTER := Rect2(400, 0, 200, 200)
const BEAM := Rect2(60, 208, 80, 184)
const SPARK := Rect2(200, 200, 200, 200)
const SONG := Rect2(400, 200, 200, 200)
const MARK := Rect2(608, 8, 184, 184)
const PUFF := Rect2(620, 220, 160, 160)
const SOLID := Rect2(608, 210, 8, 8)

## Whose something is. Your things are drawn in cyan; livery() turns that cyan,
## and the pale plating around it, to a rival's amber on the GPU, so no sprite is drawn twice.
const YOURS := "yours"
const RIVAL := "rival"
const LIVERY_SHADER := "shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	// How cyan it is: metal is barely, lights and trim fully.
	float cyan = min(c.g, c.b) - c.r;
	float lit = max(0.0, cyan - 0.03);
	vec3 amber = c.rgb + lit * vec3(1.02, -0.62, -1.95);
	// And its plating: pale gray metal takes on a brassy amber, dark parts don't.
	float top = max(c.r, max(c.g, c.b));
	float gray = 1.0 - smoothstep(0.12, 0.42, (top - min(c.r, min(c.g, c.b))) / max(top, 0.001));
	float plate = gray * smoothstep(0.3, 0.62, top);
	amber = mix(amber, vec3(top) * vec3(1.06, 0.73, 0.33), plate * 0.72);
	COLOR = vec4(max(amber, vec3(0.0)), c.a) * tint;
}"

## A rival's units fight among yours, small and close together, so theirs is a deeper
## amber than their base's, with a line of amber light around the outline.
const UNIT_LIVERY_SHADER := "shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float cyan = min(c.g, c.b) - c.r;
	float lit = max(0.0, cyan - 0.03);
	vec3 amber = c.rgb + lit * vec3(1.02, -0.62, -1.95);
	float top = max(c.r, max(c.g, c.b));
	float gray = 1.0 - smoothstep(0.12, 0.42, (top - min(c.r, min(c.g, c.b))) / max(top, 0.001));
	amber = mix(amber, vec3(top) * vec3(1.08, 0.64, 0.14), gray * smoothstep(0.3, 0.62, top) * 0.85);
	vec2 away = TEXTURE_PIXEL_SIZE * 5.0;
	float near = max(max(texture(TEXTURE, UV + vec2(away.x, 0.0)).a, texture(TEXTURE, UV - vec2(away.x, 0.0)).a),
			max(texture(TEXTURE, UV + vec2(0.0, away.y)).a, texture(TEXTURE, UV - vec2(0.0, away.y)).a));
	float rim = smoothstep(0.3, 0.7, near) * (1.0 - c.a);
	COLOR = vec4(mix(max(amber, vec3(0.0)), vec3(1.0, 0.62, 0.1), rim), max(c.a, rim)) * tint;
}"

static var _cache: Dictionary = {}
static var _unit_livery: ShaderMaterial = null
static var _livery: ShaderMaterial = null
static var _additive: CanvasItemMaterial = null


static func texture(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]


static func alien(id: String, faction: String = FACTION) -> Texture2D:
	return texture("res://art/aliens/%s/%s.svg" % [faction, id])


## How big an alien looks, against a tile, on top of its sprite's own size.
static func alien_scale(id: String, faction: String = FACTION) -> float:
	return float((Palette.ALIEN_SCALE[faction] as Dictionary).get(id, 1.0))


static func alien_units(id: String) -> float:
	return float(Palette.ALIEN_UNITS.get(id, 100))


static func tower_head(id: String) -> Texture2D:
	return texture("res://art/towers/%s.svg" % id)


static func tower_base() -> Texture2D:
	return texture("res://art/towers/base.svg")


static func pad() -> Texture2D:
	return texture("res://art/towers/pad.svg")


static func pad_light() -> Texture2D:
	return texture("res://art/towers/pad_light.svg")


static func tower_wreck() -> Texture2D:
	return texture("res://art/towers/wreck.svg")


static func unit(id: String) -> Texture2D:
	return texture("res://art/units/%s.svg" % id)


static func unit_part(id: String) -> Texture2D:
	return texture("res://art/units/parts/%s.svg" % id)


static func wall(broken: bool) -> Texture2D:
	return texture("res://art/walls/wall_broken.svg" if broken else "res://art/walls/wall.svg")


static func dome() -> Texture2D:
	return texture("res://art/fx/dome.svg")


static func damage() -> Texture2D:
	return texture("res://art/fx/damage.svg")


static func side_color(side: String) -> Color:
	return Palette.RIVAL if side == RIVAL else Palette.YOU


## The material that draws a side's things: null for yours, whose sprites are already cyan.
static func livery(side: String) -> ShaderMaterial:
	if side != RIVAL:
		return null
	if _livery == null:
		_livery = ShaderMaterial.new()
		_livery.shader = Shader.new()
		_livery.shader.code = LIVERY_SHADER
	return _livery


## The same for a raid unit's body.
static func unit_livery(side: String) -> ShaderMaterial:
	if side != RIVAL:
		return null
	if _unit_livery == null:
		_unit_livery = ShaderMaterial.new()
		_unit_livery.shader = Shader.new()
		_unit_livery.shader.code = UNIT_LIVERY_SHADER
	return _unit_livery


static func core() -> Texture2D:
	return texture("res://art/core/core.svg")


static func halo() -> Texture2D:
	return texture("res://art/fx/halo.svg")


static func light() -> Texture2D:
	return texture(LIGHT_PATH)


## A sprite showing one cell of the light texture, adding light.
static func light_sprite(cell: Rect2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = light()
	sprite.region_enabled = true
	sprite.region_rect = cell
	sprite.material = additive()
	return sprite


static func icon(klass: String) -> Texture2D:
	return texture("res://art/icons/%s.svg" % klass)


## The Sprite2D scale that draws a sprite at its intended size when a tile is tile_px wide.
static func sprite_scale(tile_px: float) -> float:
	return tile_px / (100.0 * PX_PER_UNIT)


static func class_color(klass: String) -> Color:
	return Palette.CLASS_COLORS.get(klass, Color.WHITE)


## The material that adds light: glows, flashes and tracers. Shared, so what uses it can batch.
static func additive() -> CanvasItemMaterial:
	if _additive == null:
		_additive = CanvasItemMaterial.new()
		_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive
