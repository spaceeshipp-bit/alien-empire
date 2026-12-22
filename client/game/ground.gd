extends Node2D
## The stage's ground (D-042): dark stone plates floating over a violet abyss,
## with the lanes cut into them as channels of magenta light (magenta marks the
## aliens, cyan you and amber a rival), crystal growths and a rift on the bare stone, and cyan tethers
## linking the pads. It is worked out from the stage's layout
## alone, so any stage gets it, and the same stage always looks the same.
##
## Everything still is two meshes built once. Only the mist under the plates and
## the sparks running down the lanes move. Positions are in pixels: k pixels per
## thousandth of a tile.

const Palette := preload("res://art/palette.gd")
const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")
const Sketch := preload("res://game/sketch.gd")

## Tiles drawn beyond the map's edges, so taller and wider screens still see ground.
const BLEED := Vector2(4.0, 4.0)
const LANE_HALF := 0.43
const CORNER_POINTS := 7
const PLATE_DEPTH := 0.36
## The share of the bare spots where the stone has fallen away.
const VOID_SHARE := 0.38
const MISTS := 9
const RUNNERS_PER_LANE := 5

## The Core's little machines, in tiles from it.
const DRONES := [Vector2(-2.6, 0.7), Vector2(2.6, 0.7), Vector2(-3.4, 1.0), Vector2(3.4, 1.0), Vector2(-1.9, 1.15), Vector2(1.9, 1.15)]

const SEAM := Color(0.034, 0.045, 0.088)
const HOME := "home"  # the campaign: your colony, and the aliens' magenta lanes
const RAIDED := "raided"  # your colony with a rival coming: their amber lights the lanes
const RIVAL_BASE := "rival_base"  # a rival's colony: amber, over embers, with your cyan on the way in

## What changes from one ground to another. Lanes glow in the color of whoever walks them.
const HOME_LOOK := {
	"stone": Color(0.215, 0.285, 0.385), "stone_2": Color(0.2, 0.19, 0.33), "rim": Color(0.5, 0.62, 0.76),
	"cliff": Color(0.105, 0.105, 0.2), "cliff_low": Color(0.2, 0.075, 0.36), "cliff_rim": Color(0.62, 0.32, 0.95),
	"void": Color(0.2, 0.065, 0.36), "void_deep": Color(0.095, 0.035, 0.2), "mist": Color(0.58, 0.24, 0.95),
	"lane": Palette.HIVE, "lane_floor": Color(0.115, 0.055, 0.165),
	"colony": Palette.YOU, "colony_deep": Palette.YOU_DEEP, "plaza": Color(0.05, 0.13, 0.2),
	"aura": Color(0.6, 0.4, 1.0), "rift": true,
	# Glass on the ground is paler and bluer than the aliens' amethyst, and never yellow.
	"glass": [[Color(0.84, 0.76, 1.0), Color(0.55, 0.72, 0.96), Color(0.45, 0.28, 0.85)],
		[Color(0.68, 0.92, 0.98), Color(0.64, 0.5, 0.98), Color(0.33, 0.22, 0.74)],
		[Color(0.92, 0.7, 0.98), Color(0.58, 0.42, 0.95), Color(0.26, 0.42, 0.78)]],
}
const RIVAL_LOOK := {
	"stone": Color(0.325, 0.275, 0.265), "stone_2": Color(0.27, 0.2, 0.24), "rim": Color(0.78, 0.64, 0.5),
	"cliff": Color(0.17, 0.1, 0.1), "cliff_low": Color(0.34, 0.12, 0.05), "cliff_rim": Color(0.95, 0.45, 0.16),
	"void": Color(0.27, 0.09, 0.045), "void_deep": Color(0.12, 0.035, 0.04), "mist": Color(0.85, 0.34, 0.08),
	"lane": Palette.YOU, "lane_floor": Color(0.04, 0.09, 0.14),
	"colony": Palette.RIVAL, "colony_deep": Color(0.62, 0.34, 0.08), "plaza": Color(0.17, 0.11, 0.06),
	"aura": Color(0.9, 0.5, 0.25), "rift": false,
	"glass": [[Color(1.0, 0.88, 0.78), Color(0.86, 0.6, 0.52), Color(0.5, 0.26, 0.3)],
		[Color(0.98, 0.8, 0.72), Color(0.74, 0.5, 0.56), Color(0.4, 0.22, 0.34)],
		[Color(1.0, 0.92, 0.84), Color(0.8, 0.52, 0.42), Color(0.46, 0.22, 0.22)]],
}

var stage: Dictionary = {}
var tile: float = 80.0
var k: float = 0.08
var _look: Dictionary = HOME_LOOK
var _lane: Color = Palette.HIVE
var _rng := RandomNumberGenerator.new()
var _lanes: Array = []  # each lane's path in tiles, as Vector2s
var _pads: Array = []  # each pad's middle in tiles
var _core: Vector2 = Vector2.ZERO
var _voids: Array = []  # middles of the fallen plates, in tiles
var _taken: Array = []  # spots the tethers and growths use, in tiles
var _mists: Array = []  # [Sprite2D, home, reach, pace]
var _runners: Array = []  # [Sprite2D, path in px, length, offset]
var _time: float = 0.0
var _still: bool = false


func setup(stage_data: Dictionary, tile_px: float, ground: String = HOME) -> void:
	_look = RIVAL_LOOK if ground == RIVAL_BASE else HOME_LOOK
	_lane = Palette.RIVAL if ground == RAIDED else _look["lane"]
	stage = stage_data
	tile = tile_px
	k = tile_px / 1000.0
	for child in get_children():
		child.queue_free()
	_lanes.clear()
	_pads.clear()
	_voids.clear()
	_taken.clear()
	_mists.clear()
	_runners.clear()
	_still = false
	_rng.seed = hash(String(stage["id"]))
	_core = Vector2(float(stage["core"][0]), float(stage["core"][1])) + Vector2(0.5, 0.5)
	for t: Array in stage["build_tiles"]:
		_pads.append(Vector2(float(t[0]), float(t[1])) + Vector2(0.5, 0.5))
	for lane: Dictionary in stage["lanes"]:
		var path := PackedVector2Array()
		for p: Array in lane["ground"]:
			path.append(Vector2(float(p[0]), float(p[1])) / 1000.0)
		_lanes.append(path)
	var cells: Array = _split_stone()
	var abyss := Sketch.new()
	_draw_abyss(abyss)
	_add_mesh(abyss)
	_add_mists()
	var stone := Sketch.new()
	_draw_plates(stone, cells)
	_draw_tethers(stone)
	_draw_growths(stone)
	_draw_lanes(stone)
	_draw_air(stone)
	_draw_colony(stone)
	_add_mesh(stone)
	_add_runners()


func size_px() -> Vector2:
	return Vector2(float(stage["width"]), float(stage["height"])) * tile


func _add_mesh(sketch: Sketch) -> void:
	var shown := MeshInstance2D.new()
	shown.mesh = sketch.mesh()
	add_child(shown)


func _process(delta: float) -> void:
	if _still != Detail.low:  # in low detail the mist holds still and the lane sparks go
		_still = Detail.low
		for r: Array in _runners:
			(r[0] as Sprite2D).visible = not _still
	if _still:
		return
	_time += delta
	for m: Array in _mists:
		var phase: float = _time * float(m[3])
		var mist: Sprite2D = m[0]
		mist.position = m[1] + Vector2(cos(phase), sin(phase * 1.3)) * float(m[2])
		mist.modulate.a = 0.42 + 0.16 * sin(phase * 2.1)
	for r: Array in _runners:
		var spark: Sprite2D = r[0]
		var length: float = r[2]
		var at: float = fposmod(float(r[3]) + _time * tile * 1.5, length)
		spark.position = _along(r[1], at)
		spark.modulate.a = 0.75 * clampf(minf(at, length - at) / tile, 0.0, 1.0)


# --- Where things are ------------------------------------------------------------

func _size() -> Vector2:
	return Vector2(float(stage["width"]), float(stage["height"]))


## How far a spot is from the nearest lane, pad or the Core, in tiles; under 0 is on one.
func _clearance(at: Vector2) -> float:
	var clear: float = _lane_distance(at) - LANE_HALF
	for pad: Vector2 in _pads:
		clear = minf(clear, maxf(absf(at.x - pad.x), absf(at.y - pad.y)) - 0.5)
	return minf(clear, at.distance_to(_core) - 1.25)


func _lane_distance(at: Vector2) -> float:
	var nearest: float = 1e9
	for path: PackedVector2Array in _lanes:
		for i in path.size() - 1:
			var from: Vector2 = path[i]
			if i == 0:  # the lane comes in from beyond the map
				from -= (path[1] - path[0]).normalized() * BLEED.y
			nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, path[i + 1])))
	return nearest


func _on_air_route(at: Vector2) -> bool:
	for lane: Dictionary in stage["lanes"]:
		var route: Array = lane.get("air", [])
		for i in route.size() - 1:
			var a: Vector2 = Vector2(float(route[i][0]), float(route[i][1])) / 1000.0
			var b: Vector2 = Vector2(float(route[i + 1][0]), float(route[i + 1][1])) / 1000.0
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) < 0.4:
				return true
	return false


func _free(at: Vector2, room: float) -> bool:
	for spot: Vector2 in _taken:
		if spot.distance_to(at) < room:
			return false
	return true


static func _along(path: PackedVector2Array, distance: float) -> Vector2:
	var left: float = distance
	for i in path.size() - 1:
		var length: float = path[i].distance_to(path[i + 1])
		if left <= length:
			return path[i].lerp(path[i + 1], left / maxf(length, 0.001))
		left -= length
	return path[path.size() - 1]


# --- Stone and abyss --------------------------------------------------------------

## Splits the ground into irregular plates: each scattered seed keeps the stone
## nearest to it. Bare spots then lose some of theirs to the abyss.
## Returns [seed, polygon in tiles, fallen] for each plate.
func _split_stone() -> Array:
	var from := Vector2i(-Vector2(BLEED))
	var to := Vector2i(_size() + BLEED)
	var seeds: Dictionary = {}  # grid spot -> seed
	for y in range(from.y, to.y):
		for x in range(from.x, to.x):
			if _rng.randf() < 0.8:
				seeds[Vector2i(x, y)] = Vector2(x + _rng.randf_range(0.04, 0.96), y + _rng.randf_range(0.04, 0.96))
	var cells: Array = []
	var bare: Array = []
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.frequency = 0.22
	for spot: Vector2i in seeds:
		var at: Vector2 = seeds[spot]
		var plate := PackedVector2Array([at + Vector2(-2, -2), at + Vector2(2, -2), at + Vector2(2, 2), at + Vector2(-2, 2)])
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var other: Variant = seeds.get(spot + Vector2i(dx, dy))
				if other != null and (dx != 0 or dy != 0) and at.distance_squared_to(other) < 16.0:
					plate = _nearer(plate, at, other)
		if plate.size() < 3:
			continue
		var clear: float = _clearance(at)
		cells.append([at, plate, false])
		if clear > 0.42:
			var outside: float = maxf(0.0, maxf(-at.x, at.x - _size().x))
			bare.append([noise.get_noise_2dv(at) + 0.3 * minf(clear, 1.0) + 0.1 * minf(outside, 1.0), cells.size() - 1])
	bare.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in int(bare.size() * VOID_SHARE):
		var cell: Array = cells[bare[i][1]]
		cell[2] = true
		_voids.append(cell[0])
	return cells


## The part of a convex polygon nearer to a than to b.
static func _nearer(polygon: PackedVector2Array, a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var middle: Vector2 = (a + b) / 2.0
	var away: Vector2 = b - a
	var n: int = polygon.size()
	for i in n:
		var p: Vector2 = polygon[i]
		var q: Vector2 = polygon[(i + 1) % n]
		var sp: float = (p - middle).dot(away)
		var sq: float = (q - middle).dot(away)
		if sp <= 0.0:
			out.append(p)
		if sp * sq < 0.0:
			out.append(p.lerp(q, sp / (sp - sq)))
	return out


## Pulls a convex plate in from its seams and chips its corners, in pixels.
func _chiseled(plate: PackedVector2Array, middle: Vector2, inset: float) -> PackedVector2Array:
	var smaller: Array = Geometry2D.offset_polygon(plate, -inset, Geometry2D.JOIN_MITER)
	if smaller.is_empty():
		return PackedVector2Array()
	var p: PackedVector2Array = smaller[0]
	var out := PackedVector2Array()
	var n: int = p.size()
	for i in n:
		var before: Vector2 = p[(i - 1 + n) % n] - p[i]
		var after: Vector2 = p[(i + 1) % n] - p[i]
		var chip: float = tile * (0.05 + 0.07 * absf(sin(p[i].x * 0.37 + p[i].y * 0.71)))
		if minf(before.length(), after.length()) < chip * 2.2:
			out.append(p[i])
			continue
		out.append(p[i] + before.normalized() * chip)
		out.append(p[i] + after.normalized() * chip)
	return out


func _draw_abyss(sketch: Sketch) -> void:
	var from: Vector2 = -BLEED * tile
	var to: Vector2 = (_size() + BLEED) * tile
	var half: float = (from.y + to.y) / 2.0
	sketch.quad(from, Vector2(to.x, from.y), Vector2(to.x, half), Vector2(from.x, half), (_look["void_deep"] as Color), (_look["void_deep"] as Color), (_look["void"] as Color), (_look["void"] as Color))
	sketch.quad(Vector2(from.x, half), Vector2(to.x, half), to, Vector2(from.x, to.y), (_look["void"] as Color), (_look["void"] as Color), (_look["void"] as Color).lightened(0.06), (_look["void"] as Color).lightened(0.06))
	for at: Vector2 in _voids:
		for i in 5:
			var star: Vector2 = (at + Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.7, 0.7))) * tile
			var size: float = tile * _rng.randf_range(0.008, 0.022)
			sketch.disc(star, Vector2(size, size) * 3.0, Color(0.85, 0.6, 1.0, 0.5), Color(0.6, 0.3, 1.0, 0.0), 0.0, 8)
			sketch.disc(star, Vector2(size, size), Color(1.0, 0.94, 1.0, 0.95), Color(1.0, 0.8, 1.0, 0.5), 0.0, 6)


func _add_mists() -> void:
	for at: Vector2 in _voids:
		if _mists.size() >= MISTS:
			break
		var crowded: bool = false
		for m: Array in _mists:
			crowded = crowded or (m[1] as Vector2).distance_to(at * tile) < tile * 2.6
		var inside: bool = Rect2(Vector2(-1.5, -0.5), _size() + Vector2(3.0, 1.0)).has_point(at)
		if crowded or not inside:
			continue
		var mist: Sprite2D = Art.light_sprite(Art.GLOW)
		mist.modulate = (_look["mist"] as Color)
		mist.scale = Vector2(1.0, 0.8) * tile * _rng.randf_range(3.0, 4.2) / Art.CELL_PX
		mist.position = at * tile
		add_child(mist)
		_mists.append([mist, at * tile, tile * _rng.randf_range(0.3, 0.6), _rng.randf_range(0.18, 0.34)])


func _draw_plates(sketch: Sketch, cells: Array) -> void:
	var depth := Vector2(0.0, tile * PLATE_DEPTH)
	# Rubble adrift in the gaps, then the cliffs under every plate, then the plates.
	for cell: Array in cells:
		if cell[2] and _rng.randf() < 0.45:
			var chunk := PackedVector2Array()
			var size: float = _rng.randf_range(0.12, 0.26)
			var middle: Vector2 = (cell[0] + Vector2(_rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.2, 0.2))) * tile
			var sides: int = _rng.randi_range(5, 7)
			for i in sides:
				chunk.append(middle + Vector2.from_angle(TAU * i / sides + _rng.randf_range(-0.25, 0.25)) * size * tile)
			_draw_cliff(sketch, chunk, depth * size * 2.0)
			_draw_plate_top(sketch, chunk, middle, 0.8)
	var plates: Array = []
	for cell: Array in cells:
		if cell[2]:
			continue
		var whole := PackedVector2Array()
		for p: Vector2 in cell[1]:
			whole.append(p * tile)
		plates.append([whole, cell[0] * tile])
		_draw_cliff(sketch, _chiseled(whole, cell[0] * tile, tile * 0.01), depth)
	for plate: Array in plates:
		var grown: PackedVector2Array = _chiseled(plate[0], plate[1], -tile * 0.005)
		if not grown.is_empty():
			sketch.fill(grown, SEAM)
	for plate: Array in plates:
		var top: PackedVector2Array = _chiseled(plate[0], plate[1], tile * _rng.randf_range(0.02, 0.035))
		if top.size() >= 3:
			_draw_plate_top(sketch, top, plate[1], _rng.randf_range(0.8, 1.16))


## The plate's thickness: walls below its lower edges, fading into the violet.
func _draw_cliff(sketch: Sketch, plate: PackedVector2Array, depth: Vector2) -> void:
	var turning: float = 1.0 if Geometry2D.is_polygon_clockwise(plate) else -1.0
	for i in plate.size():
		var a: Vector2 = plate[i]
		var b: Vector2 = plate[(i + 1) % plate.size()]
		var out: Vector2 = (b - a).orthogonal().normalized() * turning
		if out.y < 0.02:
			out = -out  # an upper edge: its wall is hidden, but keep the shape whole
		var shade: float = 0.75 + 0.5 * maxf(0.0, -out.x)
		sketch.quad(a, b, b + depth, a + depth, (_look["cliff"] as Color) * shade, (_look["cliff"] as Color) * shade, (_look["cliff_low"] as Color) * shade, (_look["cliff_low"] as Color) * shade)
		sketch.line(PackedVector2Array([a, a + depth]), 0.6, Color(SEAM, 0.5))
		sketch.line(PackedVector2Array([a + depth, b + depth]), 1.0, Color(_look["cliff_rim"], 0.35), false, 1.5)


## The plate's face: lit from the upper left, with a bright rim there and a worn facet or a crack.
func _draw_plate_top(sketch: Sketch, top: PackedVector2Array, middle: Vector2, bright: float) -> void:
	var tint: Color = (_look["stone"] as Color).lerp((_look["stone_2"] as Color), _rng.randf() * 0.35) * bright
	tint.a = 1.0
	var colors := PackedColorArray()
	for p: Vector2 in top:
		var lit: float = (p - middle).normalized().dot(Vector2(-0.55, -0.83))
		var shade: Color = tint * (1.0 + 0.2 * lit)
		shade.a = 1.0
		colors.append(shade)
	sketch.fan(top, middle, tint, colors)
	var n: int = top.size()
	if _rng.randf() < 0.4:  # a facet worn flat
		var first: int = _rng.randi() % n
		var facet: Color = tint * (1.13 if _rng.randf() < 0.5 else 0.87)
		facet.a = 1.0
		for j in _rng.randi_range(2, 3):
			sketch.triangle(middle, top[(first + j) % n], top[(first + j + 1) % n], facet, facet, facet)
	elif _rng.randf() < 0.55:  # a crack from the rim
		var start: Vector2 = top[_rng.randi() % n]
		var turn: Vector2 = start.lerp(middle, 0.45) + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * tile * 0.08
		var crack := PackedVector2Array([start, turn, start.lerp(middle, _rng.randf_range(0.75, 1.1))])
		sketch.line(crack, 1.0, Color(SEAM, 0.75))
		if _rng.randf() < 0.4:
			sketch.line(PackedVector2Array([turn, turn + (middle - start).orthogonal() * 0.35]), 0.7, Color(SEAM, 0.6))
	for i in n:
		var a: Vector2 = top[i]
		var b: Vector2 = top[(i + 1) % n]
		var lit: float = ((a + b) / 2.0 - middle).normalized().dot(Vector2(-0.55, -0.83))
		sketch.line(PackedVector2Array([a, b]), 1.0, Color((_look["rim"] as Color), 0.22 + 0.5 * maxf(0.0, lit)))


# --- Lanes ------------------------------------------------------------------------------

## The lane's middle, with its corners rounded off, coming in from beyond the map. In pixels.
func _lane_middle(path: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([(path[0] - (path[1] - path[0]).normalized() * BLEED.y) * tile])
	for i in range(1, path.size() - 1):
		var into: Vector2 = path[i - 1] - path[i]
		var on: Vector2 = path[i + 1] - path[i]
		var round_by: float = minf(0.32, minf(into.length(), on.length()) * 0.45)
		var a: Vector2 = path[i] + into.normalized() * round_by
		var b: Vector2 = path[i] + on.normalized() * round_by
		for s in CORNER_POINTS:
			var t: float = s / (CORNER_POINTS - 1.0)
			out.append(a.lerp(path[i], t).lerp(path[i].lerp(b, t), t) * tile)
	out.append(path[path.size() - 1] * tile)
	return out


## The outlines of all lanes together, so they flow into each other where they
## meet: walked in small steps, softened at the corners and roughened like broken
## stone. Holes, where lanes ring an island, turn the other way.
func _lane_edges() -> Array:
	var shapes: Array = []
	for path: PackedVector2Array in _lanes:
		var middle: PackedVector2Array = _lane_middle(path)
		# One stretch and its corner at a time, since a lane may cross itself.
		for from in range(0, middle.size() - 1, CORNER_POINTS):
			var stretch: PackedVector2Array = middle.slice(from, from + CORNER_POINTS + 1)
			for grown: PackedVector2Array in Geometry2D.offset_polyline(stretch, LANE_HALF * tile, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
				if not Geometry2D.is_polygon_clockwise(grown):
					shapes = _join(shapes, grown)
	var edges: Array = []
	for shape: PackedVector2Array in shapes:
		edges.append(_roughened(shape))
	return edges


## Adds a shape to a set of outlines, merging it with those it touches and covering any hole it crosses.
static func _join(shapes: Array, added: PackedVector2Array) -> Array:
	var out: Array = []
	var whole: PackedVector2Array = added
	for shape: PackedVector2Array in shapes:
		if Geometry2D.is_polygon_clockwise(shape):
			var hole: PackedVector2Array = shape.duplicate()
			hole.reverse()
			for left: PackedVector2Array in Geometry2D.clip_polygons(hole, added):
				left.reverse()
				out.append(left)
			continue
		var merged: Array = Geometry2D.merge_polygons(whole, shape)
		var outers: Array = merged.filter(func(p: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(p))
		if outers.size() == 1:
			whole = outers[0]
			out.append_array(merged.filter(func(p: PackedVector2Array) -> bool: return Geometry2D.is_polygon_clockwise(p)))
		else:
			out.append(shape)
	out.append(whole)
	return out


func _roughened(shape: PackedVector2Array) -> PackedVector2Array:
	var step: float = tile * 0.11
	var walked := PackedVector2Array()
	for i in shape.size():
		var a: Vector2 = shape[i]
		var b: Vector2 = shape[(i + 1) % shape.size()]
		var steps: int = maxi(1, int(a.distance_to(b) / step))
		for s in steps:
			walked.append(a.lerp(b, float(s) / steps))
	walked = _softened(walked, 6)
	var sideways: PackedVector2Array = Sketch.normals(walked, true)
	var drift: float = 0.0
	for i in walked.size():
		drift = drift * 0.72 + _rng.randf_range(-1.0, 1.0) * 0.026 * tile
		walked[i] += sideways[i] * drift
	return walked


func _draw_lanes(sketch: Sketch) -> void:
	var edges: Array = _lane_edges()
	var glow := Color(_lane, 0.0)
	var rings: bool = edges.any(func(edge: PackedVector2Array) -> bool: return Geometry2D.is_polygon_clockwise(edge))
	for edge: PackedVector2Array in edges:  # light spilling onto the stone
		# In-out: which side of the outline is stone.
		var sideways: PackedVector2Array = _outward(edge)
		_glow_band(sketch, edge, sideways, tile * 0.36, Color(_lane, 0.4))
	if rings:  # an island can't be cut out of one fill, so lay the floor along each lane
		for path: PackedVector2Array in _lanes:
			var middle: PackedVector2Array = _lane_middle(path)
			var half: float = (LANE_HALF - 0.01) * tile
			sketch.band(middle, Sketch.normals(middle, false), -half, half, (_look["lane_floor"] as Color), (_look["lane_floor"] as Color), false)
	else:
		for edge: PackedVector2Array in edges:
			sketch.fill(edge, (_look["lane_floor"] as Color))
	for edge: PackedVector2Array in edges:
		var sideways: PackedVector2Array = _outward(edge)
		_glow_band(sketch, edge, sideways, -tile * 0.27, Color(_lane, 0.55))
		sketch.band(edge, sideways, 0.0, -tile * 0.1, Color(_lane, 0.45), glow, true)
		sketch.line(edge, tile * 0.075, Color(0.05, 0.02, 0.09, 0.85), true, tile * 0.02)
		sketch.line(edge, tile * 0.045, Color(_lane, 1.0), true, tile * 0.03)
		sketch.line(edge, tile * 0.012, Color(_lane.lerp(Color.WHITE, 0.75), 0.9), true)
	for path: PackedVector2Array in _lanes:
		var middle: PackedVector2Array = _lane_middle(path)
		sketch.line(middle, tile * 0.03, Color(_lane, 0.3), false, tile * 0.12)
		sketch.line(middle, tile * 0.025, Color(_lane.lerp(Color.WHITE, 0.12), 0.75))
		_draw_chevrons(sketch, path)
		# The way in from beyond the map glows brightest.
		var into: Vector2 = (path[1] - path[0]).normalized()
		sketch.disc(path[0] * tile, Vector2(1.5, 1.9) * tile, Color(_lane, 0.42), glow, into.angle() - PI / 2.0)


## Light fading away from an outline. Its far edge is smoothed so it doesn't fold over itself at corners.
func _glow_band(sketch: Sketch, edge: PackedVector2Array, sideways: PackedVector2Array, reach: float, color: Color) -> void:
	var far := PackedVector2Array()
	for i in edge.size():
		far.append(edge[i] + sideways[i].normalized() * reach)
	far = _softened(far, 14)
	var clear := Color(color, 0.0)
	for i in edge.size():
		var j: int = (i + 1) % edge.size()
		sketch.quad(edge[i], edge[j], far[j], far[i], color, color, clear, clear)


static func _softened(points: PackedVector2Array, passes: int) -> PackedVector2Array:
	var n: int = points.size()
	for pass_index in passes:
		var softer := PackedVector2Array()
		for i in n:
			softer.append(points[i] * 0.5 + (points[(i - 1 + n) % n] + points[(i + 1) % n]) * 0.25)
		points = softer
	return points


## The direction out of the lane at each point of an outline, whichever way it turns.
static func _outward(edge: PackedVector2Array) -> PackedVector2Array:
	var sideways: PackedVector2Array = Sketch.normals(edge, true)
	# Outer outlines turn counter-clockwise by Godot's test and holes clockwise, so
	# the same side of the line is always stone; test one point to learn which.
	var probe: Vector2 = edge[0] + sideways[0].normalized() * 1.5
	var out: bool = not Geometry2D.is_point_in_polygon(probe, edge)
	if Geometry2D.is_polygon_clockwise(edge):
		out = not out
	if out:
		return sideways
	var turned := PackedVector2Array()
	for v: Vector2 in sideways:
		turned.append(-v)
	return turned


## Arrows along the lane, pointing the way the aliens go.
func _draw_chevrons(sketch: Sketch, path: PackedVector2Array) -> void:
	for i in path.size() - 1:
		var a: Vector2 = path[i] * tile
		var b: Vector2 = path[i + 1] * tile
		var dir: Vector2 = (b - a).normalized()
		var side: Vector2 = dir.orthogonal() * tile * 0.13
		var d: float = tile * 0.5
		while d < a.distance_to(b) - tile * 0.2:
			var tip: Vector2 = a + dir * (d + tile * 0.07)
			var back: Vector2 = tip - dir * tile * 0.14
			var mark := PackedVector2Array([back + side, tip, back - side])
			sketch.line(mark, tile * 0.03, Color(_lane, 0.35), false, tile * 0.05)
			sketch.line(mark, tile * 0.034, Color(_lane.lerp(Color.WHITE, 0.22), 0.95))
			d += tile


## Sparks that run down the lanes with the aliens: slow light, so the way is clear at a glance.
func _add_runners() -> void:
	for path: PackedVector2Array in _lanes:
		var middle: PackedVector2Array = _lane_middle(path)
		middle[0] = path[0] * tile
		var length: float = 0.0
		for i in middle.size() - 1:
			length += middle[i].distance_to(middle[i + 1])
		for i in RUNNERS_PER_LANE:
			var spark: Sprite2D = Art.light_sprite(Art.SPARK)
			spark.modulate = _lane
			spark.scale = Vector2.ONE * tile * 0.42 / Art.CELL_PX
			add_child(spark)
			_runners.append([spark, middle, length, length * i / RUNNERS_PER_LANE])


## The air routes: dashes of pale light above everything on the ground.
func _draw_air(sketch: Sketch) -> void:
	for lane: Dictionary in stage["lanes"]:
		if not lane.has("air"):
			continue
		var route: Array = lane["air"]
		for i in route.size() - 1:
			var a: Vector2 = Vector2(float(route[i][0]), float(route[i][1])) * k
			var b: Vector2 = Vector2(float(route[i + 1][0]), float(route[i + 1][1])) * k
			var dir: Vector2 = (b - a).normalized()
			var d: float = 0.0
			while d < a.distance_to(b):
				var dash := PackedVector2Array([a + dir * d, a + dir * minf(d + tile * 0.2, a.distance_to(b))])
				sketch.line(dash, tile * 0.03, Color(Palette.CLASS_COLORS["air"], 0.3), false, tile * 0.03)
				d += tile * 0.42


# --- Tethers ------------------------------------------------------------------------------

## Links each pad to its nearest neighbors, around the lanes, one tile at a time.
func _draw_tethers(sketch: Sketch) -> void:
	var nodes: Array = []
	for pad: Vector2 in _pads:
		nodes.append(Vector2i(pad.floor()))
	var group: Array = range(nodes.size())
	for pass_index in 3:
		for i in nodes.size():
			var path: Array = _tether_path(nodes, group, i)
			if path.is_empty():
				continue
			var j: int = nodes.find(path[path.size() - 1])
			var old: int = group[j]
			for g in group.size():
				if group[g] == old:
					group[g] = group[i]
			_draw_tether(sketch, path)
	for i in nodes.size():  # a pad nothing reaches still has its own short lines
		if group.count(group[i]) > 1:
			continue
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var end: Vector2 = _pads[i] + dir * 1.0
			if _clearance(end) > 0.15 and not _on_air_route(end):
				_draw_tether(sketch, [nodes[i], Vector2i(end.floor())], 0.35)


## The shortest way from pad i to a pad of another group, over tiles no lane or pad is on.
func _tether_path(nodes: Array, group: Array, i: int) -> Array:
	var from: Vector2i = nodes[i]
	var came: Dictionary = {from: from}
	var steps: Dictionary = {from: 0}
	var queue: Array = [from]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at != from and nodes.has(at):
			if group[nodes.find(at)] == group[i]:
				continue
			var path: Array = [at]
			while path[0] != from:
				path.push_front(came[path[0]])
			return path
		if steps[at] >= 9:
			continue
		for dir: Vector2i in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = at + dir
			var middle: Vector2 = Vector2(next) + Vector2(0.5, 0.5)
			var inside: bool = next.x >= -1 and next.y >= 0 and next.x <= int(_size().x) and next.y < int(_size().y)
			var hides_air: bool = not nodes.has(next) and _on_air_route(middle)
			if came.has(next) or not inside or hides_air or _lane_distance(middle) < 0.75 or middle.distance_to(_core) < 1.2:
				continue
			came[next] = at
			steps[next] = steps[at] + 1
			queue.append(next)
	return []


func _draw_tether(sketch: Sketch, path: Array, reach: float = 0.5) -> void:
	var points := PackedVector2Array()
	for i in path.size():
		var at: Vector2 = Vector2(path[i]) + Vector2(0.5, 0.5)
		if i == 0 or i == path.size() - 1:
			var next: Vector2 = Vector2(path[1] if i == 0 else path[i - 1]) + Vector2(0.5, 0.5)
			points.append((at + (next - at) * (0.46 if i == 0 or reach == 0.5 else reach)) * tile)
			continue
		var a: Vector2 = Vector2(path[i - 1] - path[i])
		var b: Vector2 = Vector2(path[i + 1] - path[i])
		_taken.append(at)
		if a == -b:
			continue
		points.append((at + a * 0.3) * tile)  # a cut corner
		points.append((at + b * 0.3) * tile)
	sketch.line(points, tile * 0.03, Color(_look["colony"], 0.2), false, tile * 0.09)
	sketch.line(points, tile * 0.06, Color(SEAM, 0.8))
	sketch.line(points, tile * 0.026, Color(_look["colony"], 0.8))
	for end: Vector2 in [points[0], points[points.size() - 1]]:
		var size: float = tile * 0.055
		sketch.fill(PackedVector2Array([end + Vector2(-size, -size), end + Vector2(size, -size), end + Vector2(size, size), end + Vector2(-size, size)]), Color(0.33, 0.42, 0.54))
		sketch.disc(end, Vector2.ONE * size * 0.7, Color.WHITE, _look["colony"], 0.0, 8)


# --- Growths ---------------------------------------------------------------------------------

## Crystals, a rift and loose glass, on stone that no lane, pad or tether needs.
func _draw_growths(sketch: Sketch) -> void:
	var spots: Array = []  # [room, at]
	for y in range(0, int(_size().y) * 2):
		for x in range(-2, int(_size().x) * 2 + 3):
			var at: Vector2 = Vector2(x, y) * 0.5 + Vector2(0.25, 0.25) + Vector2(_rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.15, 0.15))
			var room: float = _clearance(at)
			for hole: Vector2 in _voids:
				room = minf(room, at.distance_to(hole) - 0.35)
			if room > 0.34:
				spots.append([minf(room, 0.9) + _rng.randf() * 0.35, at, room])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for spot: Vector2 in DRONES:
		_taken.append(_core + spot)
	var growths: Array = []
	var grown: int = 0
	for spot: Array in spots:
		var at: Vector2 = spot[1]
		var room: float = minf(float(spot[2]), 0.85)
		if grown < 9 and _free(at, 1.0) and _spread(at, growths):
			growths.append(at)
			_draw_growth(sketch, at * tile, room * tile, grown)
			grown += 1
		elif _free(at, 0.45) and _spread(at, growths, 0.9) and _rng.randf() < 0.3:
			if _rng.randf() < 0.45:
				sketch.splinter(at * tile, tile * _rng.randf_range(0.14, 0.26), _rng.randf() * TAU, _look["glass"][_rng.randi() % 3])
			else:
				var size: float = tile * _rng.randf_range(0.05, 0.11)
				var pebble: PackedVector2Array = Sketch.oval(at * tile, Vector2(size, size * 0.85), _rng.randf() * TAU, 6)
				_draw_cliff(sketch, pebble, Vector2(0, size * 0.6))
				_draw_plate_top(sketch, pebble, at * tile, 1.25)


static func _spread(at: Vector2, growths: Array, apart: float = 2.3) -> bool:
	for other: Vector2 in growths:
		if other.distance_to(at) < apart:
			return false
	return true


func _draw_growth(sketch: Sketch, at: Vector2, room: float, index: int) -> void:
	var size: float = clampf(room, tile * 0.42, tile * 0.8)
	var kind: int = index % 5
	if kind == 1 and (index != 1 or not _look["rift"]):  # one rift is a wonder, two are wallpaper
		kind = 2
	match kind:
		1:
			_draw_rift(sketch, at, size)
		3:
			_draw_curl(sketch, at, size)
			_draw_cluster(sketch, at + Vector2(size * 0.3, size * 0.55), size * 0.5, 3, index)
		_:
			if kind == 2:  # a pool of still glass
				sketch.disc(at + Vector2(size * 0.35, size * 0.55), Vector2(size * 0.75, size * 0.36), Color(0.5, 0.62, 0.86, 0.75), Color(0.72, 0.8, 1.0, 0.45), -0.15)
				sketch.line(Sketch.oval(at + Vector2(size * 0.35, size * 0.55), Vector2(size * 0.75, size * 0.36), -0.15), 1.2, Color(0.88, 0.92, 1.0, 0.8), true)
			_draw_cluster(sketch, at + Vector2(0, size * 0.45), size, 7, index)
			if index == 0:  # a ring of light held above it
				var halo: PackedVector2Array = Sketch.oval(at + Vector2(0, -size * 0.62), Vector2(size * 0.62, size * 0.2), -0.08)
				sketch.line(halo, 1.4, Color(0.9, 0.7, 1.0, 0.35), true, tile * 0.05)
				sketch.line(halo, 1.4, Color(0.86, 0.95, 1.0, 0.9), true)


## Crystals fanned out from one foot, the tallest in the middle, the front ones last.
func _draw_cluster(sketch: Sketch, foot: Vector2, size: float, count: int, index: int) -> void:
	sketch.disc(foot, Vector2(size * 1.25, size * 0.7), Color(_look["aura"], 0.4), Color(_look["aura"], 0.0))
	sketch.disc(foot + Vector2(0, size * 0.06), Vector2(size * 0.7, size * 0.2), Color(0.03, 0.03, 0.08, 0.6), Color(0.03, 0.03, 0.08, 0.0))
	var order: Array = range(count)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(a - (count - 1) / 2.0) < absf(b - (count - 1) / 2.0))
	for i: int in order:
		var off: float = (i - (count - 1) / 2.0) / maxf(1.0, (count - 1) / 2.0)
		var height: float = size * (1.35 - 0.85 * absf(off)) * _rng.randf_range(0.85, 1.1)
		sketch.crystal(foot + Vector2(off * size * 0.42, absf(off) * size * 0.16), size * _rng.randf_range(0.2, 0.27) * (1.2 - 0.35 * absf(off)),
				height, off * 0.95 + _rng.randf_range(-0.08, 0.08), _look["glass"][(i + index) % 3])
	for i in 4:
		var angle: float = _rng.randf() * TAU
		sketch.splinter(foot + Vector2(cos(angle) * size * _rng.randf_range(0.6, 0.95), sin(angle) * size * 0.35), size * _rng.randf_range(0.14, 0.24), _rng.randf() * TAU, _look["glass"][i % 3])


## A tear in the air: black inside, violet at its lips.
func _draw_rift(sketch: Sketch, at: Vector2, size: float) -> void:
	var lean: float = 0.5
	sketch.disc(at, Vector2(size * 0.7, size * 1.25), Color(0.5, 0.25, 0.9, 0.5), Color(0.5, 0.2, 0.9, 0.0), lean)
	for layer in 4:
		var wide: float = size * (0.42 - layer * 0.07)
		var tall: float = size * (1.2 - layer * 0.13)
		var lip := PackedVector2Array()
		for side in [-1.0, 1.0]:
			for i in 14:
				var t: float = i / 14.0
				var y: float = lerpf(-tall, tall, t) * -side
				var x: float = side * wide * pow(cos((t - 0.5) * PI), 1.6) * (1.0 + 0.1 * sin(t * 9.0 + layer))
				lip.append(at + Vector2(x, y).rotated(lean))
		if layer == 3:
			sketch.fill(lip, Color(0.02, 0.005, 0.05))
			sketch.line(lip, 1.3, Color(0.93, 0.72, 1.0, 0.95), true)
		else:
			sketch.line(lip, 1.0, Color(0.72, 0.45, 1.0, 0.3 + layer * 0.15), true, 1.6)
	sketch.disc(at, Vector2.ONE * size * 0.16, Color(0.95, 0.8, 1.0, 0.9), Color(0.7, 0.4, 1.0, 0.0), 0.0, 14)


## A curl of blown glass, frozen as it rose.
func _draw_curl(sketch: Sketch, at: Vector2, size: float) -> void:
	for strand in 2:
		var middle := PackedVector2Array()
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in 22:
			var t: float = i / 21.0
			var x: float = sin(t * TAU * 1.05 + strand * PI) * size * 0.34 * (1.0 - t * 0.75)
			var width: float = size * 0.13 * (1.0 - t) * (0.55 + 0.45 * absf(cos(t * TAU * 1.05))) + 0.4
			var p: Vector2 = at + Vector2(x, size * (0.6 - 1.75 * t))
			middle.append(p)
			left.append(p + Vector2(-width, 0))
			right.append(p + Vector2(width, 0))
		var tones: Array = _look["glass"][strand]
		for i in 21:
			sketch.quad(left[i], left[i + 1], middle[i + 1], middle[i], Color(tones[0], 0.92), Color(tones[0], 0.92), Color(tones[1], 0.85), Color(tones[1], 0.85))
			sketch.quad(middle[i], middle[i + 1], right[i + 1], right[i], Color(tones[1], 0.85), Color(tones[1], 0.85), Color(tones[2], 0.9), Color(tones[2], 0.9))
		sketch.line(left, 0.7, Color(1.0, 1.0, 1.0, 0.7))


# --- The colony ------------------------------------------------------------------------------

## A lit plaza around the Core, and the little machines that tend it.
func _draw_colony(sketch: Sketch) -> void:
	var core: Vector2 = _core * tile
	var clear := Color(_look["colony_deep"], 0.0)
	sketch.disc(core, Vector2.ONE * tile * 2.1, Color(_look["colony_deep"], 0.75), clear, 0.0, 48)
	sketch.disc(core, Vector2.ONE * tile * 1.32, Color(_look["plaza"], 0.9), Color(_look["plaza"], 0.75), 0.0, 48)
	for ring: Array in [[1.32, 1.6, 0.7], [1.42, 0.9, 0.4], [1.62, 1.0, 0.28]]:
		sketch.line(Sketch.oval(core, Vector2.ONE * tile * float(ring[0]), 0.0, 56), float(ring[1]), Color(_look["colony"], float(ring[2])), true)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at: Vector2 = core + corner * tile * 1.5
		sketch.line(PackedVector2Array([at - Vector2(0, corner.y * tile * 0.28), at, at - Vector2(corner.x * tile * 0.28, 0)]), 1.6, Color(_look["colony"], 0.45))
	for spot: Vector2 in DRONES:
		_draw_drone(sketch, core + spot * tile, tile * 0.27)


func _draw_drone(sketch: Sketch, at: Vector2, size: float) -> void:
	sketch.disc(at + Vector2(size * 0.15, size * 0.35), Vector2(size * 1.35, size * 1.1), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0))
	for side in [-1.0, 1.0]:
		sketch.disc(at + Vector2(side * size * 0.95, 0), Vector2(size * 0.22, size * 0.42), Color(0.55, 0.63, 0.74), Color(0.3, 0.38, 0.5), 0.0, 12)
	var shell: PackedVector2Array = Sketch.oval(at, Vector2.ONE * size, 0.0, 26)
	var colors := PackedColorArray()
	for p: Vector2 in shell:
		colors.append(Color(0.36, 0.45, 0.57).lerp(Color(0.8, 0.87, 0.95), clampf(0.5 + (p - at).dot(Vector2(-0.45, -0.75)) / size * 0.6, 0.0, 1.0)))
	sketch.fan(shell, at + Vector2(-size, -size) * 0.28, Color(0.94, 0.97, 1.0), colors)
	sketch.line(shell, 0.9, Color(0.1, 0.16, 0.26, 0.9), true)
	sketch.line(PackedVector2Array([at + Vector2(-size, 0), at + Vector2(size, 0)]), 0.8, Color(0.25, 0.33, 0.45, 0.8))
	sketch.disc(at, Vector2.ONE * size * 0.46, Color(0.07, 0.13, 0.22), Color(0.1, 0.18, 0.28), 0.0, 18)
	sketch.disc(at, Vector2.ONE * size * 0.62, Color(_look["colony"], 0.6), Color(_look["colony"], 0.0), 0.0, 16)
	sketch.disc(at, Vector2.ONE * size * 0.24, Color.WHITE, _look["colony"], 0.0, 14)
