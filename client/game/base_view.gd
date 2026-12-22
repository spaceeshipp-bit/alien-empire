extends Node2D
## A rival's base standing still: its ground, pads, walls, towers and Core. The
## scouting screen shows it as it is; the raid view (game/raid_view.gd) puts the
## fight on top.

const Ground := preload("res://game/ground.gd")
const TowerView := preload("res://game/tower_view.gd")
const WallView := preload("res://game/wall_view.gd")
const CoreView := preload("res://game/core_view.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")

var tile_px: float = 60.0
var k: float = 0.06
var towers: Array = []  # TowerView, in the base's order: the sim's tower ids count from 1
var walls: Array = []  # WallView, in the base's order, as the sim numbers them
var core: CoreView
var _size: Vector2 = Vector2.ZERO


func setup(config: SimConfig, base: Dictionary, tile_size: float) -> void:
	tile_px = tile_size
	k = tile_size / 1000.0
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_size = Vector2(float(base["width"]), float(base["height"])) * tile_px
	var tiles: Array = (base["towers"] as Array).map(func(t: Dictionary) -> Array: return t["tile"])
	var stage: Dictionary = base.duplicate()
	stage["build_tiles"] = tiles
	var ground := Ground.new()
	add_child(ground)
	ground.setup(stage, tile_px, Ground.RIVAL_BASE)
	for tile: Array in tiles:
		var pad := Sprite2D.new()
		pad.texture = Art.pad()
		pad.material = Art.livery(Art.RIVAL)
		pad.scale = Vector2.ONE * tile_px / pad.texture.get_width()
		pad.position = middle(tile)
		add_child(pad)
	for w: Dictionary in base["walls"]:
		var spot: Array = along(_lane(base, w["lane"])["ground"], float(w["at_mt"]))
		var wall := WallView.new()
		add_child(wall)
		wall.setup(tile_px, (spot[1] as Vector2).angle() - PI / 2.0, Art.RIVAL)
		wall.position = spot[0] * k
		walls.append(wall)
	core = CoreView.new()
	core.position = middle(base["core"])
	add_child(core)
	core.setup(tile_px, Art.RIVAL)
	for i in tiles.size():
		var data: Dictionary = base["towers"][i]
		var tower := TowerView.new()
		add_child(tower)
		tower.setup(i + 1, data["tower"], tile_px, Art.RIVAL)
		tower.position = middle(data["tile"])
		tower.set_level(int(data["level"]))
		var type: SimConfig.TowerType = config.tower(data["tower"])
		tower.set_range(type.range_mt * (1.0 + int(config.upgrades.range_step_bp) / 10000.0 * (int(data["level"]) - 1)) * k)
		towers.append(tower)


func size_px() -> Vector2:
	return _size


## The middle of a tile, in pixels.
func middle(tile: Array) -> Vector2:
	return (Vector2(float(tile[0]), float(tile[1])) + Vector2(0.5, 0.5)) * tile_px


static func _lane(base: Dictionary, id: String) -> Dictionary:
	for lane: Dictionary in base["lanes"]:
		if lane["id"] == id:
			return lane
	return {}


## [where, the way it runs there] at a distance along a lane, in thousandths of a tile.
static func along(points: Array, distance: float) -> Array:
	var left: float = distance
	for i in points.size() - 1:
		var from := Vector2(float(points[i][0]), float(points[i][1]))
		var to := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
		var length: float = from.distance_to(to)
		if left <= length or i == points.size() - 2:
			return [from.move_toward(to, left), (to - from).normalized()]
		left -= length
	return [Vector2.ZERO, Vector2.DOWN]


func _process(delta: float) -> void:
	for tower: TowerView in towers:
		tower.animate(delta)
	for wall: WallView in walls:
		wall.animate(delta)
	core.animate(delta)
