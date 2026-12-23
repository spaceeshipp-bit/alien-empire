extends Node2D
## The plate the colony stands on, adrift in the abyss: stone cut into hexagons, a
## broken rim lit from below, roads with light in them, and the lamps, tanks and
## glass between the buildings. All of it is one mesh, built once.

const Sketch := preload("res://game/sketch.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Plan := preload("res://game/base/plan.gd")
const Detail := preload("res://game/detail.gd")

const DEPTH := 58.0
const HEX := 46.0
const FLAT := 0.8  # how much the slant squeezes the ground
const BLEED := Vector2(560, 620)
const RING_X := [314.0, 646.0]
const TOP := 440.0
const BOTTOM := 1820.0
const STONE := Color(0.155, 0.205, 0.315)
const SEAM := Color(0.045, 0.07, 0.125)
const ROAD := Color(0.085, 0.12, 0.195)
const GLASS := [Color(0.93, 0.86, 1.0), Color(0.62, 0.4, 1.0), Color(0.3, 0.16, 0.62)]
const PINK := [Color(1.0, 0.86, 0.97), Color(0.95, 0.35, 0.85), Color(0.42, 0.12, 0.6)]

var _rng := RandomNumberGenerator.new()
var edge := PackedVector2Array()
var _mists: Array = []
var _time: float = 0.0


func _init() -> void:
	_rng.seed = 48
	var sketch := Sketch.new()
	_draw_abyss(sketch)
	_add(sketch)
	_add_mists()
	var stone := Sketch.new()
	_draw_shards(stone)
	_draw_plate(stone)
	_draw_roads(stone)
	_draw_props(stone)
	_add(stone)


func _add(sketch: Sketch) -> void:
	var shown := MeshInstance2D.new()
	shown.mesh = sketch.mesh()
	add_child(shown)


func _process(delta: float) -> void:
	if Detail.low:
		return
	_time += delta
	for m: Array in _mists:
		var phase: float = _time * float(m[2])
		(m[0] as Sprite2D).position = m[1] + Vector2(cos(phase), sin(phase * 1.3)) * 34.0
		(m[0] as Sprite2D).modulate.a = 0.34 + 0.12 * sin(phase * 2.1)


## The middles of the roads, for the haulers that drive them.
static func roads() -> Array:
	var ring := PackedVector2Array([Vector2(480, TOP - 40), Vector2(RING_X[0] + 40, TOP - 10), Vector2(RING_X[0], TOP + 30), Vector2(RING_X[0], BOTTOM - 60),
			Vector2(RING_X[0] + 50, BOTTOM - 20), Vector2(RING_X[1] - 50, BOTTOM - 20), Vector2(RING_X[1], BOTTOM - 60), Vector2(RING_X[1], TOP + 30),
			Vector2(RING_X[1] - 40, TOP - 10), Vector2(480, TOP - 40)])
	var out: Array = [ring]
	for type: String in Plan.SPOTS:
		for at: Vector2 in Plan.SPOTS[type]:
			if at.x < RING_X[0] - 20:
				out.append(PackedVector2Array([at + Vector2(20, 76), Vector2(RING_X[0] - 34, at.y + 76), Vector2(RING_X[0], maxf(at.y + 48, TOP + 44))]))
			elif at.x > RING_X[1] + 20:
				out.append(PackedVector2Array([at + Vector2(-20, 76), Vector2(RING_X[1] + 34, at.y + 76), Vector2(RING_X[1], maxf(at.y + 48, TOP + 44))]))
			elif at.y > BOTTOM - 200.0:  # the last in the middle: straight down to the ring
				out.append(PackedVector2Array([at, Vector2(at.x, BOTTOM - 20)]))
			elif at.y > TOP:
				out.append(PackedVector2Array([Vector2(RING_X[0], at.y + 92), Vector2(RING_X[0] + 40, at.y + 118), Vector2(RING_X[1] - 40, at.y + 118), Vector2(RING_X[1], at.y + 92)]))
	out.append(PackedVector2Array([Vector2(480, 200), Vector2(480, TOP - 40)]))
	return out


## The plate's edge: a rounded slab, bitten by the abyss.
func _outline() -> PackedVector2Array:
	var middle: Vector2 = Plan.SIZE / 2.0
	var half: Vector2 = Plan.SIZE / 2.0 + Vector2(52, 44)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.9
	var out := PackedVector2Array()
	var sides: int = 76
	for i in sides:
		var way: Vector2 = Vector2.from_angle(TAU * i / sides)
		# A superellipse: straight sides, cut corners.
		var reach: float = pow(pow(absf(way.x), 4.6) + pow(absf(way.y), 4.6), -1.0 / 4.6)
		var bite: float = noise.get_noise_2d(way.x * 5.0, way.y * 5.0) * 34.0 + _rng.randf_range(-7.0, 7.0)
		out.append(middle + way * reach * half + way * bite)
	return out


func _draw_abyss(sketch: Sketch) -> void:
	var from: Vector2 = -BLEED
	var to: Vector2 = Plan.SIZE + BLEED
	var top := Color(0.10, 0.035, 0.20)
	var low := Color(0.045, 0.03, 0.13)
	sketch.quad(from, Vector2(to.x, from.y), to, Vector2(from.x, to.y), top, top, low, low)
	# The rift's light falls over the far edge.
	sketch.disc(Vector2(480, 60), Vector2(760, 420), Color(0.75, 0.15, 0.7, 0.36), Color(0.4, 0.1, 0.6, 0.0), 0.0, 36)
	for i in 240:
		var at := Vector2(_rng.randf_range(from.x, to.x), _rng.randf_range(from.y, to.y))
		var size: float = _rng.randf_range(0.8, 2.2)
		sketch.disc(at, Vector2(size, size) * 3.0, Color(0.8, 0.6, 1.0, 0.4), Color(0.6, 0.3, 1.0, 0.0), 0.0, 6)
		sketch.disc(at, Vector2(size, size), Color(1, 0.95, 1, 0.9), Color(1, 0.8, 1, 0.4), 0.0, 5)


func _add_mists() -> void:
	for at: Vector2 in [Vector2(-90, 120), Vector2(1050, 260), Vector2(-120, 760), Vector2(1080, 1000), Vector2(-60, 1560), Vector2(1020, 1840), Vector2(480, Plan.SIZE.y + 120), Vector2(480, -90)]:
		var mist: Sprite2D = Art.light_sprite(Art.GLOW)
		mist.modulate = Color(0.55, 0.2, 0.85, 0.36)
		mist.scale = Vector2(2.9, 2.2)
		mist.position = at
		add_child(mist)
		_mists.append([mist, at, _rng.randf_range(0.12, 0.26)])


## Rubble and glass adrift around the plate.
func _draw_shards(sketch: Sketch) -> void:
	for i in 54:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var at := Vector2(480 + side * _rng.randf_range(560, 760), _rng.randf_range(-120, Plan.SIZE.y + 120))
		if i % 6 == 0:
			at = Vector2(_rng.randf_range(40, 920), _rng.randf_range(-190, -110) if i % 12 == 0 else _rng.randf_range(Plan.SIZE.y + 140, Plan.SIZE.y + 240))
		if i % 3 == 0:
			sketch.splinter(at, _rng.randf_range(16, 42), _rng.randf_range(-1.2, 1.2), GLASS if i % 4 else PINK)
			continue
		var rock := PackedVector2Array()
		var size: float = _rng.randf_range(12, 40)
		for k in 6:
			rock.append(at + Vector2.from_angle(TAU * k / 6 + _rng.randf_range(-0.3, 0.3)) * Vector2(size, size * FLAT))
		_cliff(sketch, rock, size * 0.8)
		sketch.fill(rock, STONE * 0.85)


func _cliff(sketch: Sketch, rim: PackedVector2Array, depth: float) -> void:
	var n: int = rim.size()
	var middle := Vector2.ZERO
	for p: Vector2 in rim:
		middle += p / n
	for i in n:
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[(i + 1) % n]
		if ((a + b) / 2.0 - middle).y < -depth:
			continue
		var da: float = depth * (0.72 + 0.5 * absf(sin(a.x * 0.31 + a.y * 0.17)))
		var db: float = depth * (0.72 + 0.5 * absf(sin(b.x * 0.31 + b.y * 0.17)))
		var lit: float = clampf(0.9 - (b - a).normalized().orthogonal().x * 0.35, 0.5, 1.3)
		var high: Color = Color(0.17, 0.15, 0.32) * lit
		var low: Color = Color(0.32, 0.10, 0.42) * lit
		high.a = 1.0
		low.a = 1.0
		sketch.quad(a, b, b + Vector2(0, db), a + Vector2(0, da), high, high, low, low)
		sketch.line(PackedVector2Array([a, a + Vector2(0, da)]), 1.0, Color(SEAM, 0.6))
		sketch.line(PackedVector2Array([a + Vector2(0, da), b + Vector2(0, db)]), 1.5, Color(1.0, 0.45, 0.95, 0.5), false, 5.0)


func _draw_plate(sketch: Sketch) -> void:
	edge = _outline()
	_cliff(sketch, edge, DEPTH)
	sketch.fill(edge, SEAM)
	# Hexagons of stone, chipped away where they'd cross the edge.
	var row: int = 0
	var y: float = -60.0
	while y < Plan.SIZE.y + 80.0:
		var x: float = -60.0 + (HEX * 1.5 if row % 2 else 0.0)
		while x < Plan.SIZE.x + 80.0:
			_hex(sketch, Vector2(x, y))
			x += HEX * 3.0
		y += HEX * 0.866 * FLAT
		row += 1
	# The rim catches the light, and glows where it meets the abyss.
	sketch.line(edge, 3.0, Color(0.62, 0.72, 0.95, 0.55), true, 1.0)
	sketch.line(edge, 2.0, Color(0.7, 0.35, 1.0, 0.16), true, 26.0)
	for i in range(0, edge.size(), 3):  # glass takes hold on the rim
		var p: Vector2 = edge[i].lerp(Plan.SIZE / 2.0, 0.02)
		if p.y < 330 and absf(p.x - 480) < 330 or _rng.randf() < 0.35:
			continue
		var tones: Array = PINK if p.y < 500 else GLASS
		for k in _rng.randi_range(2, 4):
			sketch.crystal(p + Vector2(_rng.randf_range(-24, 24), _rng.randf_range(-6, 10) + k), _rng.randf_range(8, 15), _rng.randf_range(16, 46), _rng.randf_range(-0.35, 0.35), tones)


func _hex(sketch: Sketch, at: Vector2) -> void:
	var shape := PackedVector2Array()
	var inside: int = 0
	for k in 6:
		var p: Vector2 = at + Vector2.from_angle(TAU * k / 6) * Vector2(HEX - 1.6, (HEX - 1.6) * FLAT)
		shape.append(p)
		if Geometry2D.is_point_in_polygon(p, edge):
			inside += 1
	if inside < 4:
		return
	var pieces: Array = [shape] if inside == 6 else Geometry2D.intersect_polygons(shape, edge)
	var bright: float = _rng.randf_range(0.86, 1.13)
	if _rng.randf() < 0.07:
		bright = 0.62  # a plate that has sunk
	var near: float = clampf(1.0 - at.distance_to(Vector2(480, 640)) / 1200.0, 0.0, 1.0)
	var tint: Color = (STONE.lerp(Color(0.19, 0.26, 0.40), near * 0.6)) * bright
	tint.a = 1.0
	for piece: PackedVector2Array in pieces:
		if inside < 6:
			sketch.fill(piece, tint * Color(0.9, 0.9, 0.9))
			continue
		var colors := PackedColorArray()
		for p: Vector2 in piece:
			var lit: float = (p - at).normalized().dot(Vector2(-0.5, -0.86))
			var c: Color = tint * (1.0 + 0.16 * lit)
			c.a = 1.0
			colors.append(c)
		sketch.fan(piece, at, tint, colors)
		sketch.line(PackedVector2Array([piece[3], piece[4], piece[5]]), 1.0, Color(0.7, 0.82, 1.0, 0.16))
		var pick: float = _rng.randf()
		if pick < 0.05:  # a vent
			sketch.fill(Sketch.oval(at, Vector2(10, 8), 0.0, 12), SEAM)
			sketch.line(Sketch.oval(at, Vector2(10, 8), 0.0, 12), 1.2, Color(Palette.YOU, 0.35), true)
		elif pick < 0.10:
			sketch.line(PackedVector2Array([piece[3].lerp(at, 0.3), at + Vector2(4, -5), piece[0].lerp(at, 0.45)]), 1.0, Color(SEAM, 0.8))


func _draw_roads(sketch: Sketch) -> void:
	var all: Array = roads()
	for road: PackedVector2Array in all:
		sketch.line(road, 40.0, SEAM, false, 2.0)
	for road: PackedVector2Array in all:
		sketch.line(road, 34.0, Color(0.36, 0.47, 0.64), false, 1.0)
	for road: PackedVector2Array in all:
		sketch.line(road, 30.0, ROAD, false, 1.0)
	for road: PackedVector2Array in all:  # power runs under them
		sketch.line(road, 2.0, Color(Palette.YOU, 0.34), false, 9.0)
		_dashes(sketch, road)


func _dashes(sketch: Sketch, road: PackedVector2Array) -> void:
	for i in road.size() - 1:
		var a: Vector2 = road[i]
		var b: Vector2 = road[i + 1]
		var length: float = a.distance_to(b)
		var way: Vector2 = (b - a) / maxf(length, 0.1)
		var at: float = 6.0
		while at + 12.0 < length:
			sketch.line(PackedVector2Array([a + way * at, a + way * (at + 12.0)]), 2.2, Color(0.72, 0.97, 1.0, 0.9))
			at += 30.0


func _draw_props(sketch: Sketch) -> void:
	for x: float in RING_X:
		var y: float = TOP + 60.0
		while y < BOTTOM - 60.0:
			for side: float in [-23.0, 23.0]:
				_lamp(sketch, Vector2(x + side, y))
			y += 132.0
	# Bunkers and tanks in the gaps between the buildings.
	for at: Vector2 in [Vector2(52, 500), Vector2(908, 505), Vector2(50, 1040), Vector2(912, 1038), Vector2(395, 1500), Vector2(565, 1500), Vector2(56, 1300), Vector2(904, 1306)]:
		_bunker(sketch, at)
	for at: Vector2 in [Vector2(270, 250), Vector2(690, 250), Vector2(480, 780), Vector2(200, 1870), Vector2(760, 1870), Vector2(480, 1130)]:
		_tanks(sketch, at)


func _lamp(sketch: Sketch, at: Vector2) -> void:
	sketch.disc(at + Vector2(0, 2), Vector2(24, 18), Color(Palette.YOU, 0.30), Color(Palette.YOU, 0.0), 0.0, 14)
	sketch.line(PackedVector2Array([at, at + Vector2(0, -13)]), 3.4, SEAM)
	sketch.line(PackedVector2Array([at, at + Vector2(0, -13)]), 1.8, Palette.METAL)
	sketch.disc(at + Vector2(0, -15), Vector2(3.4, 3.4), Color.WHITE, Palette.YOU, 0.0, 8)


## A bunker dug into the plate: a low armored cap with slits, behind hazard stripes.
func _bunker(sketch: Sketch, at: Vector2) -> void:
	var low: PackedVector2Array = Sketch.oval(at, Vector2(31, 24), PI / 8, 8)
	sketch.fill(Sketch.oval(at + Vector2(7, 6), Vector2(32, 24), PI / 8, 8), Color(0, 0, 0, 0.4))
	sketch.fill(low, Color(0.17, 0.22, 0.32))
	for i in 8:
		if i % 2 == 0:
			sketch.line(PackedVector2Array([low[i], low[(i + 1) % 8]]), 3.0, Color(Palette.RIVAL, 0.75))
	var cap: PackedVector2Array = Sketch.oval(at + Vector2(0, -8), Vector2(20, 14), PI / 8, 8)
	for i in 8:
		var a: Vector2 = cap[i]
		var b: Vector2 = cap[(i + 1) % 8]
		var shade: Color = Color(0.36, 0.45, 0.6) * (0.75 if a.x + b.x > at.x * 2.0 else 1.0)
		shade.a = 1.0
		sketch.quad(a, b, b + (b - at) * Vector2(0.18, 0.18) + Vector2(0, 11), a + (a - at) * Vector2(0.18, 0.18) + Vector2(0, 11), shade, shade, shade * Color(0.5, 0.5, 0.55), shade * Color(0.5, 0.5, 0.55))
	sketch.fill(cap, Color(0.60, 0.70, 0.84))
	sketch.line(cap, 1.0, Color(1, 1, 1, 0.4), true)
	sketch.line(PackedVector2Array([at + Vector2(-13, 8), at + Vector2(13, 8)]), 3.0, SEAM)
	sketch.line(PackedVector2Array([at + Vector2(-9, 8), at + Vector2(9, 8)]), 1.4, Palette.HEAT)


func _tanks(sketch: Sketch, at: Vector2) -> void:
	for i in 3:
		var p: Vector2 = at + Vector2((i - 1) * 19.0, absf(i - 1) * 5.0)
		sketch.fill(Sketch.oval(p + Vector2(5, 5), Vector2(10, 8), 0.0, 14), Color(0, 0, 0, 0.35))
		sketch.quad(p + Vector2(-8.5, -20), p + Vector2(8.5, -20), p + Vector2(8.5, 2), p + Vector2(-8.5, 2), Color(0.86, 0.92, 1.0), Color(0.42, 0.52, 0.68), Color(0.33, 0.42, 0.58), Color(0.66, 0.75, 0.88))
		sketch.fill(Sketch.oval(p + Vector2(0, 2), Vector2(8.5, 5), 0.0, 14), Color(0.42, 0.52, 0.68))
		sketch.fill(Sketch.oval(p + Vector2(0, -20), Vector2(8.5, 6), 0.0, 14), Color(0.9, 0.95, 1.0))
		sketch.fill(Sketch.oval(p + Vector2(0, -20), Vector2(4, 2.8), 0.0, 10), Palette.HEAT if i == 1 else Palette.YOU_DEEP)
