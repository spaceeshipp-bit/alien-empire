extends Node2D
## The sector map's ground (D-048): islands of stone plates over the violet abyss,
## in the look of the stages' ground (game/ground.gd). The map is far too big to
## build at once, so it's made in square pieces as they come near the screen, one a
## frame, and each piece is two still meshes: its cliffs, and the plates on top.
## Every plate is worked out from its own spot alone, so pieces fit together and
## the same map always looks the same.

const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")
const Sketch := preload("res://game/sketch.gd")
const Ground := preload("res://game/ground.gd")

const TILE := 100.0  # pixels a map tile takes at zoom 1
## Plates are bigger than a tile, so a whole region still reads as stone when zoomed out.
const PLATE := 1.25
const CHUNK := 8  # plates along one side of a piece
const CHUNK_PX := CHUNK * PLATE * TILE
const DEPTH := 0.5
## Pieces this far outside the view are dropped again.
const KEEP := 1.5
const SITE_ROOM := 0.75  # tiles of stone kept around a site

var _look: Dictionary = Ground.HOME_LOOK
var _seed: int = 0
var _size := Vector2.ZERO  # tiles
var _solid: Dictionary = {}  # plate spots under or beside a site
var _near_nest: Dictionary = {}  # and those the Chorus has grown over
var _noise := FastNoiseLite.new()
var _chunks: Dictionary = {}  # Vector2i -> [cliffs, tops]
var _cliffs := Node2D.new()
var _tops := Node2D.new()


func _init() -> void:
	add_child(_cliffs)
	add_child(_tops)


func setup(map: Dictionary) -> void:
	for spot: Vector2i in _chunks.keys():
		_drop(spot)
	_size = Vector2(float(map["width"]), float(map["height"]))
	_seed = hash([map["width"], map["height"], "sector"])
	_noise.seed = _seed
	_noise.frequency = 0.24
	_solid.clear()
	_near_nest.clear()
	for site: Dictionary in map["sites"]:
		if site["kind"] in ["camp", "monster"]:
			continue  # they come and go
		var at := Vector2(float(site["x"]) + 0.5, float(site["y"]) + 0.5)
		var from := Vector2i(((at - Vector2.ONE * SITE_ROOM) / PLATE).floor())
		var to := Vector2i(((at + Vector2.ONE * SITE_ROOM) / PLATE).floor())
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				_solid[Vector2i(x, y)] = true
				if site["kind"] in ["nest", "rift"]:
					_near_nest[Vector2i(x, y)] = true


## Keeps the pieces in and around view (in pixels at zoom 1). Returns true while some are
## still to be made. all: make them at once, for the first frame.
func show_around(view: Rect2, all: bool = false) -> bool:
	var near: Rect2i = _pieces(view.grow(CHUNK_PX * 0.2))
	var middle: Vector2 = view.get_center() / CHUNK_PX - Vector2(0.5, 0.5)
	var wanted: Array = []
	for y in range(near.position.y, near.end.y):
		for x in range(near.position.x, near.end.x):
			if not _chunks.has(Vector2i(x, y)):
				wanted.append(Vector2i(x, y))
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).distance_squared_to(middle) < Vector2(b).distance_squared_to(middle))
	for spot: Vector2i in (wanted if all else wanted.slice(0, 1)):
		_make(spot)
	var keep: Rect2 = view.grow(CHUNK_PX * KEEP)
	for spot: Vector2i in _chunks.keys():
		if not keep.intersects(Rect2(Vector2(spot) * CHUNK_PX, Vector2.ONE * CHUNK_PX)):
			_drop(spot)
	return not all and wanted.size() > 1


func piece_count() -> int:
	return _chunks.size()


func _pieces(view: Rect2) -> Rect2i:
	var from := Vector2i((view.position / CHUNK_PX).floor())
	return Rect2i(from, Vector2i((view.end / CHUNK_PX).ceil()) - from)


func _drop(spot: Vector2i) -> void:
	for part: Node in _chunks[spot]:
		part.queue_free()
	_chunks.erase(spot)


func _make(spot: Vector2i) -> void:
	var cliffs := Sketch.new()
	var tops := Sketch.new()
	var first: Vector2i = spot * CHUNK
	for y in range(first.y, first.y + CHUNK):
		for x in range(first.x, first.x + CHUNK):
			_draw_spot(Vector2i(x, y), cliffs, tops)
	var made: Array = []
	for pair: Array in [[cliffs, _cliffs], [tops, _tops]]:
		var part := MeshInstance2D.new()
		part.mesh = pair[0].mesh()
		(pair[1] as Node2D).add_child(part)
		made.append(part)
	_chunks[spot] = made


## The middle of the plate at a spot, in tiles.
func _seed_at(spot: Vector2i) -> Vector2:
	var h: int = hash([spot.x, spot.y, _seed])
	return (Vector2(spot) + Vector2(0.1 + 0.8 * float(h & 1023) / 1023.0, 0.1 + 0.8 * float((h >> 10) & 1023) / 1023.0)) * PLATE


func _is_stone(spot: Vector2i, at: Vector2) -> bool:
	if _solid.has(spot):
		return true
	# The sector frays into the abyss at its edges.
	var inside: float = minf(minf(at.x, at.y), minf(_size.x - at.x, _size.y - at.y))
	return _noise.get_noise_2dv(at) - 0.02 - 0.32 * clampf(1.0 - inside / 2.5, 0.0, 2.0) > 0.0


func _draw_spot(spot: Vector2i, cliffs: Sketch, tops: Sketch) -> void:
	var at: Vector2 = _seed_at(spot)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([spot.y, spot.x, _seed])
	if not _is_stone(spot, at):
		if rng.randf() < 0.28:  # rubble adrift
			var size: float = rng.randf_range(0.14, 0.38)
			var bit := PackedVector2Array()
			var sides: int = rng.randi_range(5, 7)
			for i in sides:
				bit.append((at + Vector2.from_angle(TAU * i / sides + rng.randf_range(-0.25, 0.25)) * size) * TILE)
			_draw_cliff(cliffs, bit, size * 0.8 * TILE)
			_draw_top(tops, bit, at * TILE, 0.72, rng)
		return
	var plate := PackedVector2Array([at + Vector2(-3, -3), at + Vector2(3, -3), at + Vector2(3, 3), at + Vector2(-3, 3)])
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx != 0 or dy != 0:
				plate = Ground._nearer(plate, at, _seed_at(spot + Vector2i(dx, dy)))
	if plate.size() < 3:
		return
	var whole := PackedVector2Array()
	for p: Vector2 in plate:
		whole.append(p * TILE)
	var shape: PackedVector2Array = _chiseled(whole, 1.5)
	if shape.size() < 3:
		return
	_draw_cliff(cliffs, shape, DEPTH * TILE)
	var seam: PackedVector2Array = _chiseled(whole, -1.0)
	cliffs.fill(seam if seam.size() >= 3 else shape, Ground.SEAM)
	var top: PackedVector2Array = _chiseled(whole, rng.randf_range(2.5, 5.0))
	if top.size() < 3:
		return
	_draw_top(tops, top, at * TILE, rng.randf_range(0.78, 1.08), rng)
	if not Detail.low and rng.randf() < (0.55 if _near_nest.has(spot) else 0.09):
		_draw_growth(tops, top, at * TILE, rng)


## Pulls a plate in from its seams and cuts its corners.
func _chiseled(plate: PackedVector2Array, inset: float) -> PackedVector2Array:
	var smaller: Array = Geometry2D.offset_polygon(plate, -inset, Geometry2D.JOIN_MITER)
	if smaller.is_empty():
		return PackedVector2Array()
	var p: PackedVector2Array = smaller[0]
	var out := PackedVector2Array()
	for i in p.size():
		var before: Vector2 = p[(i - 1 + p.size()) % p.size()] - p[i]
		var after: Vector2 = p[(i + 1) % p.size()] - p[i]
		var chip: float = 11.0
		if minf(before.length(), after.length()) < chip * 2.2:
			out.append(p[i])
			continue
		out.append(p[i] + before.normalized() * chip)
		out.append(p[i] + after.normalized() * chip)
	return out


func _draw_cliff(sketch: Sketch, plate: PackedVector2Array, depth: float) -> void:
	var down := Vector2(0.0, depth)
	var middle := Vector2.ZERO
	for p: Vector2 in plate:
		middle += p / plate.size()
	for i in plate.size():
		var a: Vector2 = plate[i]
		var b: Vector2 = plate[(i + 1) % plate.size()]
		if (a.y + b.y) / 2.0 < middle.y - depth * 0.3:
			continue  # an upper edge hides its own wall
		var shade: float = 0.8 + 0.4 * clampf(-((a + b) / 2.0 - middle).normalized().x, 0.0, 1.0)
		var high: Color = (_look["cliff"] as Color).lightened(0.05) * shade
		var low: Color = (_look["cliff_low"] as Color).lightened(0.12) * shade
		high.a = 1.0
		low.a = 1.0
		sketch.quad(a, b, b + down, a + down, high, high, low, low)
		sketch.line(PackedVector2Array([a + down, b + down]), 1.4, Color(_look["cliff_rim"], 0.3), false, 3.0)


func _draw_top(sketch: Sketch, top: PackedVector2Array, middle: Vector2, bright: float, rng: RandomNumberGenerator) -> void:
	# Deeper in, toward the middle of the sector, the stone turns violet: Chorus country.
	var deep: float = 1.0 - clampf((middle / TILE - _size / 2.0).length() / (minf(_size.x, _size.y) * 0.5), 0.0, 1.0)
	var tint: Color = (_look["stone"] as Color).lerp(_look["stone_2"], clampf(rng.randf() * 0.3 + deep * 0.75, 0.0, 1.0)) * bright
	tint.a = 1.0
	var n: int = top.size()
	var colors := PackedColorArray()
	for p: Vector2 in top:
		var shade: Color = tint * (1.0 + 0.2 * (p - middle).normalized().dot(Vector2(-0.55, -0.83)))
		shade.a = 1.0
		colors.append(shade)
	sketch.fan(top, middle, tint, colors)
	if rng.randf() < 0.4:  # a facet worn flat
		var first: int = rng.randi() % n
		var facet: Color = tint * (1.12 if rng.randf() < 0.5 else 0.88)
		facet.a = 1.0
		for j in 2:
			sketch.triangle(middle, top[(first + j) % n], top[(first + j + 1) % n], facet, facet, facet)
	elif not Detail.low and rng.randf() < 0.6:  # a crack from the rim
		var start: Vector2 = top[rng.randi() % n]
		var turn: Vector2 = start.lerp(middle, 0.45) + Vector2(rng.randf_range(-9, 9), rng.randf_range(-9, 9))
		sketch.line(PackedVector2Array([start, turn, start.lerp(middle, rng.randf_range(0.75, 1.1))]), 1.4, Color(Ground.SEAM, 0.7))
	for i in n:
		var a: Vector2 = top[i]
		var b: Vector2 = top[(i + 1) % n]
		var lit: float = ((a + b) / 2.0 - middle).normalized().dot(Vector2(-0.55, -0.83))
		if lit > 0.0:
			sketch.line(PackedVector2Array([a, b]), 1.5, Color(_look["rim"] as Color, 0.18 + 0.5 * lit))


## A few crystals of the Chorus, on a corner of a plate, out of a site's way.
func _draw_growth(sketch: Sketch, top: PackedVector2Array, middle: Vector2, rng: RandomNumberGenerator) -> void:
	var foot: Vector2 = middle.lerp(top[rng.randi() % top.size()], 0.72)
	var tones: Array = _look["glass"][rng.randi() % 3]
	sketch.disc(foot, Vector2(38, 27), Color(_look["aura"] as Color, 0.3), Color(_look["aura"] as Color, 0.0), 0.0, 16)
	for i in rng.randi_range(2, 4):
		sketch.crystal(foot + Vector2((i - 1) * 9.0, rng.randf_range(-4, 5)), rng.randf_range(7, 11), rng.randf_range(16, 36), (i - 1) * 0.28 + rng.randf_range(-0.12, 0.12), tones)
