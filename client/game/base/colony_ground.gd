extends Node2D
## The ground the base stands on: raised terraces of black stone over a violet abyss
## (plan.gd says where), joined by bridges, with leveled lots where buildings stand or
## could one day, and paths of light between them. One still mesh, built once.

const Sketch := preload("res://game/sketch.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Plan := preload("res://game/base/plan.gd")
const Dress := preload("res://game/base/dress.gd")
const Detail := preload("res://game/detail.gd")

const HEX := 62.0
const FLAT := 0.8  # how much the slant squeezes the ground
const BLEED := Vector2(900, 900)
const CUT := 0.42  # how much of a terrace's corners is cut off
const STEP := 64.0  # between the points of an edge
const BRIDGE := 84.0  # how wide one is
const STONE := Color(0.150, 0.172, 0.222)
const SEAM := Color(0.040, 0.050, 0.080)
const PAVED := Color(0.205, 0.235, 0.295)
const GLASS := [Color(0.93, 0.86, 1.0), Color(0.62, 0.4, 1.0), Color(0.3, 0.16, 0.62)]
const PINK := [Color(1.0, 0.86, 0.97), Color(0.95, 0.35, 0.85), Color(0.42, 0.12, 0.6)]

var _rng := RandomNumberGenerator.new()
var _edges: Array = []  # each terrace's outline, as Plan.TERRACES
var _mists: Array = []
var _time: float = 0.0


func _init() -> void:
	_rng.seed = 48
	for t: Dictionary in Plan.TERRACES:
		_edges.append(_outline(t))
	_build()


## Far to near, all of it still.
func _build() -> void:
	var abyss := Sketch.new()
	_draw_abyss(abyss)
	_add(abyss)
	_add_mists()
	var stone := Sketch.new()
	_draw_shards(stone)
	for i: int in _far_first():
		var painted: Texture2D = Plan.ground(Plan.TERRACES[i]["id"])
		if painted == null:
			_draw_terrace(stone, i)
			continue
		_add(stone)  # what's behind it
		stone = Sketch.new()
		var shown := Sprite2D.new()
		var canvas: Rect2 = Plan.canvas(Plan.TERRACES[i])
		shown.texture = painted
		shown.position = canvas.get_center()
		shown.scale = canvas.size / painted.get_size()
		add_child(shown)
	for b: Array in Plan.BRIDGES:
		_draw_bridge(stone, b[0], b[1])
	_draw_bridge(stone, Plan.GATE - Vector2(0, 60), Plan.GATE + Vector2(0, 560))
	for path: PackedVector2Array in paths():
		_draw_path(stone, path)
	for type: String in Plan.SPOTS:
		for at: Vector2 in Plan.SPOTS[type]:
			_draw_lot(stone, at, Dress.half(type) + 26.0, false)
	for at: Vector2 in Plan.LATER.values():
		_draw_lot(stone, at, 156.0, true)
	_draw_props(stone)
	_add(stone)


func _add(sketch: Sketch) -> void:
	if sketch.triangle_count() == 0:
		return
	var shown := MeshInstance2D.new()
	shown.mesh = sketch.mesh()
	add_child(shown)


## A near terrace hides the cliffs of the far ones.
func _far_first() -> Array:
	var order: Array = range(_edges.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _low(a) < _low(b))
	return order


func _low(i: int) -> float:
	return Plan.TERRACES[i]["at"].y + Plan.TERRACES[i]["half"].y


func _process(delta: float) -> void:
	if Detail.low:
		return
	_time += delta
	for m: Array in _mists:
		var phase: float = _time * float(m[2])
		(m[0] as Sprite2D).position = m[1] + Vector2(cos(phase), sin(phase * 1.3)) * 34.0
		(m[0] as Sprite2D).modulate.a = 0.34 + 0.12 * sin(phase * 2.1)


## Which terrace a point is on, or -1 over the abyss.
func terrace_at(at: Vector2) -> int:
	for i in _edges.size():
		if Geometry2D.is_point_in_polygon(at, _edges[i]):
			return i
	return -1


## Where the wall runs: along every walled terrace's edge that faces outward, away from
## the other terraces and clear of the bridges and the gate.
func walls() -> Array:
	var out: Array = []
	for i in _edges.size():
		if not bool(Plan.TERRACES[i]["walled"]):
			continue
		var rim: PackedVector2Array = _edges[i]
		var n: int = rim.size()
		var open: Array = range(n).map(func(k: int) -> bool: return _faces_out(i, k))
		var from: int = maxi(0, open.find(false))  # so a run never crosses the end of the list
		var run := PackedVector2Array()
		for k in n + 1:
			var at: int = (from + k) % n
			if open[at] and k < n:
				run.append(rim[at].move_toward(Plan.TERRACES[i]["at"], 22.0))
			else:
				if run.size() > 1:
					out.append(run)
				run = PackedVector2Array()
	return out


func _faces_out(i: int, k: int) -> bool:
	var rim: PackedVector2Array = _edges[i]
	var p: Vector2 = rim[k]
	var along: Vector2 = rim[(k + 1) % rim.size()] - rim[k - 1]
	var out: Vector2 = along.orthogonal().normalized()
	if out.dot(p - Plan.TERRACES[i]["at"]) < 0.0:
		out = -out
	if absf(p.x - Plan.GATE.x) < 105.0 and p.y > Plan.GATE.y - 120.0:
		return false
	for b: Array in Plan.BRIDGES:
		if Geometry2D.get_closest_point_to_segment(p, b[0], b[1]).distance_to(p) < BRIDGE * 0.85:
			return false
	for reach: float in [90.0, 180.0, 300.0]:
		var on: int = terrace_at(p + out * reach)
		if on >= 0 and on != i:
			return false
	return true


## The lit paths: from the front of every lot along the ground to its terrace's middle, and on
## to the bridges.
static func paths() -> Array:
	var out: Array = []
	var ends: Array = []
	for b: Array in Plan.BRIDGES:
		ends.append_array(b)
	ends.append(Plan.GATE)
	for t: Dictionary in Plan.TERRACES:
		var hub: Vector2 = t["at"]
		for type: String in Plan.SPOTS:
			for at: Vector2 in Plan.SPOTS[type]:
				if _on(t, at) and at.distance_to(hub) > 60.0:
					out.append(PackedVector2Array([at, Vector2(at.x, hub.y), hub] if absf(at.y - hub.y) > 40.0 else [at, hub]))
		for at: Vector2 in Plan.LATER.values():
			if _on(t, at) and at.distance_to(hub) > 60.0:
				out.append(PackedVector2Array([at, Vector2(at.x, hub.y), hub] if absf(at.y - hub.y) > 40.0 else [at, hub]))
		for at: Vector2 in ends:
			if _on(t, at):
				out.append(PackedVector2Array([at, Vector2(at.x, hub.y), hub] if absf(at.x - hub.x) > 30.0 and absf(at.y - hub.y) > 30.0 else [at, hub]))
	return out


static func _on(t: Dictionary, at: Vector2) -> bool:
	var off: Vector2 = (at - t["at"]).abs() - (t["half"] as Vector2)
	return off.x < 30.0 and off.y < 30.0


## The round the haulers make: from the mines over the Nexus's terrace to the yard, to the
## reactors, and back.
static func rounds() -> PackedVector2Array:
	var way := PackedVector2Array([Vector2(450, 2180), Vector2(890, 2180), Vector2(940, 2330), Vector2(1080, 2405), Vector2(1130, 2430), Vector2(1130, 3000),
			Vector2(1170, 3000), Vector2(1170, 2430), Vector2(1220, 2405), Vector2(1360, 2330), Vector2(1410, 2180), Vector2(1850, 2180)])
	var back: PackedVector2Array = way.duplicate()
	back.reverse()
	way.append_array(back)
	return way


## A terrace's edge: a slab with cut corners, chipped by the abyss.
func _outline(t: Dictionary) -> PackedVector2Array:
	var h: Vector2 = t["half"]
	var c: float = minf(h.x, h.y) * CUT
	var corners := PackedVector2Array([Vector2(h.x, -h.y + c), Vector2(h.x, h.y - c), Vector2(h.x - c * 1.2, h.y), Vector2(-h.x + c * 1.2, h.y),
			Vector2(-h.x, h.y - c), Vector2(-h.x, -h.y + c), Vector2(-h.x + c * 1.2, -h.y), Vector2(h.x - c * 1.2, -h.y)])
	var out := PackedVector2Array()
	for i in corners.size():
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % corners.size()]
		var steps: int = maxi(1, roundi(a.distance_to(b) / STEP))
		for k in steps:
			out.append((t["at"] as Vector2) + a.lerp(b, float(k) / steps) + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-5, 5)))
	return out


func _draw_abyss(sketch: Sketch) -> void:
	var from: Vector2 = -BLEED
	var to: Vector2 = Plan.SIZE + BLEED
	var top := Color(0.055, 0.035, 0.105)
	var low := Color(0.035, 0.025, 0.080)
	sketch.quad(from, Vector2(to.x, from.y), to, Vector2(from.x, to.y), top, top, low, low)
	sketch.disc(Vector2(1150, 420), Vector2(1300, 620), Color(0.55, 0.14, 0.75, 0.38), Color(0.4, 0.1, 0.6, 0.0), 0.0, 36)  # the rift's light
	for t: Dictionary in Plan.TERRACES:  # the violet far below shows around every terrace
		sketch.disc((t["at"] as Vector2) + Vector2(0, 90), (t["half"] as Vector2) * 1.75, Color(0.36, 0.10, 0.62, 0.42), Color(0.3, 0.08, 0.5, 0.0), 0.0, 28)
	for i in 160:
		var at := Vector2(_rng.randf_range(from.x, to.x), _rng.randf_range(from.y, to.y))
		var size: float = _rng.randf_range(0.8, 2.0)
		sketch.disc(at, Vector2(size, size) * 3.0, Color(0.8, 0.6, 1.0, 0.3), Color(0.6, 0.3, 1.0, 0.0), 0.0, 6)


func _add_mists() -> void:
	for at: Vector2 in [Vector2(-60, 1000), Vector2(2360, 980), Vector2(1150, 1600), Vector2(850, 1700), Vector2(-40, 1700), Vector2(2340, 1720), Vector2(180, 2820), Vector2(2120, 2820),
			Vector2(1150, 3560), Vector2(330, 3760), Vector2(1980, 3760), Vector2(1150, 4560)]:
		var mist: Sprite2D = Art.light_sprite(Art.GLOW)
		mist.modulate = Color(0.5, 0.2, 0.85, 0.36)
		mist.scale = Vector2(3.6, 2.4)
		mist.position = at
		add_child(mist)
		_mists.append([mist, at, _rng.randf_range(0.12, 0.26)])


## Rubble and glass adrift in the gaps.
func _draw_shards(sketch: Sketch) -> void:
	for i in 130:
		var at := Vector2(_rng.randf_range(-260, Plan.SIZE.x + 260), _rng.randf_range(-160, Plan.SIZE.y + 260))
		if range(4).any(func(k: int) -> bool: return terrace_at(at + Vector2.from_angle(k * PI / 2.0) * 50.0) >= 0):
			continue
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
		var high: Color = Color(0.135, 0.140, 0.185) * lit
		var low: Color = Color(0.21, 0.08, 0.34) * lit
		high.a = 1.0
		low.a = 1.0
		sketch.quad(a, b, b + Vector2(0, db), a + Vector2(0, da), high, high, low, low)
		sketch.line(PackedVector2Array([a, a + Vector2(0, da)]), 1.6, Color(SEAM, 0.8))
		sketch.line(PackedVector2Array([a + Vector2(0, da), b + Vector2(0, db)]), 1.5, Color(0.72, 0.3, 1.0, 0.45), false, 7.0)


func _draw_terrace(sketch: Sketch, i: int) -> void:
	var rim: PackedVector2Array = _edges[i]
	var t: Dictionary = Plan.TERRACES[i]
	var at: Vector2 = t["at"]
	var half: Vector2 = t["half"]
	_cliff(sketch, rim, t["deep"])
	sketch.fill(rim, SEAM)
	var row: int = 0
	var y: float = at.y - half.y - HEX
	while y < at.y + half.y + HEX:
		var x: float = at.x - half.x - HEX * 2.0 + (HEX * 1.5 if row % 2 else 0.0)
		while x < at.x + half.x + HEX * 2.0:
			_hex(sketch, Vector2(x, y), rim)
			x += HEX * 3.0
		y += HEX * 0.866 * FLAT
		row += 1
	sketch.line(rim, 3.0, Color(0.55, 0.62, 0.78, 0.5), true, 1.0)
	for k in range(0, rim.size(), 3):  # glass takes hold on the rim, most of all by the rift
		if _rng.randf() < (0.25 if t["id"] == "rift" else 0.72):
			continue
		var tall: float = 1.9 if t["id"] == "rift" else 1.0
		for g in _rng.randi_range(2, 4):
			sketch.crystal(rim[k].lerp(at, 0.03) + Vector2(_rng.randf_range(-24, 24), _rng.randf_range(-6, 10) + g), _rng.randf_range(8, 15) * tall, _rng.randf_range(16, 46) * tall,
					_rng.randf_range(-0.35, 0.35), PINK if t["id"] == "rift" else GLASS)


func _hex(sketch: Sketch, at: Vector2, rim: PackedVector2Array) -> void:
	var shape := PackedVector2Array()
	var inside: int = 0
	for k in 6:
		var p: Vector2 = at + Vector2.from_angle(TAU * k / 6) * Vector2(HEX - 1.6, (HEX - 1.6) * FLAT)
		shape.append(p)
		if Geometry2D.is_point_in_polygon(p, rim):
			inside += 1
	if inside < 1:
		return
	var pieces: Array = [shape] if inside == 6 else Geometry2D.intersect_polygons(shape, rim)
	var tint: Color = STONE * (_rng.randf_range(0.86, 1.12) if _rng.randf() > 0.07 else 0.66)
	tint.a = 1.0
	for piece: PackedVector2Array in pieces:
		if inside < 6:
			sketch.fill(piece, tint * Color(0.9, 0.9, 0.9))
			continue
		var colors := PackedColorArray()
		for p: Vector2 in piece:
			var c: Color = tint * (1.0 + 0.16 * (p - at).normalized().dot(Vector2(-0.5, -0.86)))
			c.a = 1.0
			colors.append(c)
		sketch.fan(piece, at, tint, colors)
		sketch.line(PackedVector2Array([piece[3], piece[4], piece[5]]), 1.0, Color(0.7, 0.8, 1.0, 0.13))
		if _rng.randf() < 0.05:  # a vent
			sketch.fill(Sketch.oval(at, Vector2(12, 9), 0.0, 12), SEAM)
			sketch.line(Sketch.oval(at, Vector2(12, 9), 0.0, 12), 1.2, Color(Palette.YOU, 0.3), true)


## A deck with rails and a strip of light, and its dark side below.
func _draw_bridge(sketch: Sketch, from: Vector2, to: Vector2) -> void:
	var way: Vector2 = (to - from).normalized()
	var side: Vector2 = way.orthogonal() * BRIDGE / 2.0 * (1.0 if absf(way.y) > 0.5 else 0.84)
	var under := Vector2(0, 26)
	var a: Vector2 = from + side
	var b: Vector2 = to + side
	var c: Vector2 = to - side
	var d: Vector2 = from - side
	for edge: Array in [[a, b], [c, d], [b, c]]:
		sketch.quad(edge[0], edge[1], edge[1] + under, edge[0] + under, Color(0.16, 0.18, 0.24), Color(0.16, 0.18, 0.24), Color(0.06, 0.05, 0.11), Color(0.06, 0.05, 0.11))
	sketch.quad(a, b, c, d, PAVED * Color(0.92, 0.92, 0.92), PAVED * Color(0.92, 0.92, 0.92), PAVED * Color(0.78, 0.78, 0.8), PAVED * Color(0.78, 0.78, 0.8))
	var length: float = from.distance_to(to)
	var at: float = 0.0
	while at < length:  # its plates
		sketch.line(PackedVector2Array([a + way * at, d + way * at]), 1.4, Color(SEAM, 0.8))
		at += 42.0
	for rail: Array in [[a, b], [d, c]]:
		sketch.line(PackedVector2Array(rail), 7.0, SEAM)
		sketch.line(PackedVector2Array([rail[0] - Vector2(0, 7), rail[1] - Vector2(0, 7)]), 4.0, Color(0.42, 0.48, 0.60))
	_draw_path(sketch, PackedVector2Array([from, to]))


## A strip of cyan light set into the ground.
func _draw_path(sketch: Sketch, path: PackedVector2Array) -> void:
	sketch.line(path, 26.0, Color(0.10, 0.12, 0.17, 0.9), false, 3.0)
	sketch.line(path, 2.0, Color(Palette.YOU, 0.20), false, 12.0)
	for i in path.size() - 1:
		var way: Vector2 = path[i + 1] - path[i]
		var length: float = way.length()
		way /= maxf(length, 0.1)
		var at: float = 10.0
		while at + 34.0 < length:
			sketch.line(PackedVector2Array([path[i] + way * at, path[i] + way * (at + 34.0)]), 2.6, Color(0.62, 0.95, 1.0, 0.75))
			at += 74.0


## A paved lot with a lit edge; one kept for later is bare, its corners marked.
func _draw_lot(sketch: Sketch, at: Vector2, half: float, kept: bool) -> void:
	var shape: PackedVector2Array = Sketch.oval(at + Vector2(0, 8), Vector2(half, half * 0.82), PI / 8, 8)
	sketch.fill(Sketch.oval(at + Vector2(0, 17), Vector2(half, half * 0.82), PI / 8, 8), Color(0.05, 0.06, 0.09))
	sketch.fill(shape, PAVED * (Color(0.72, 0.72, 0.75) if kept else Color.WHITE))
	sketch.line(shape, 2.0, Color(0.55, 0.64, 0.80, 0.35 if kept else 0.7), true)
	var inner: PackedVector2Array = Sketch.oval(at + Vector2(0, 8), Vector2(half, half * 0.82) * 0.9, PI / 8, 8)
	for i in 8:
		if kept:
			sketch.line(PackedVector2Array([inner[i].lerp(inner[i - 1], 0.16), inner[i], inner[i].lerp(inner[(i + 1) % 8], 0.16)]), 3.0, Color(Palette.HEAT, 0.45))
		elif i % 2 == 0:
			sketch.line(PackedVector2Array([inner[i], inner[(i + 1) % 8]]), 2.0, Color(Palette.YOU, 0.55), false, 5.0)


func _draw_props(sketch: Sketch) -> void:
	for b: Array in Plan.BRIDGES + [[Plan.GATE - Vector2(0, 60), Plan.GATE + Vector2(0, 560)]]:
		var way: Vector2 = (b[1] - b[0]).normalized()
		for at: float in range(20, int((b[0] as Vector2).distance_to(b[1])), 150):
			for side: float in [-1.0, 1.0]:
				_lamp(sketch, b[0] + way * at + way.orthogonal() * side * BRIDGE * 0.5)
	for at: Vector2 in [Vector2(800, 330), Vector2(1500, 330), Vector2(790, 1130), Vector2(1510, 1130), Vector2(200, 2280), Vector2(2100, 2280), Vector2(930, 2700), Vector2(1370, 2700), Vector2(940, 3330), Vector2(1360, 3330)]:
		_bunker(sketch, at)
	for at: Vector2 in [Vector2(650, 2330), Vector2(1650, 2330), Vector2(560, 1420), Vector2(1740, 1160), Vector2(520, 3030), Vector2(1780, 3030), Vector2(960, 3010), Vector2(1340, 3010), Vector2(600, 4080), Vector2(1700, 4080)]:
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
