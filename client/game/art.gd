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

static var _cache: Dictionary = {}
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
