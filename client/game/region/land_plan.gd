extends RefCounted
## Where the land is torn. The rules' map gives the round canyons, the bridges over them and the
## edge of the world; between those, chasms are rolled from the spot they lie at, away from everything
## that stands there. So nothing here grows with the world but the canyons themselves. The rules
## know nothing of chasms: way() leads armies and roads around them.
##
## Land units: 128 to a tile, a tile's spot being its middle. The map always looks toward the heart of
## the world: for a base in the north the land is turned halfway round, so nobody lives with the
## world's edge before them.

const TILE := 128.0
const PIECE := 1024.0  # a chunk of land, 8 tiles wide
const CELL := 2900.0  # at most one chasm in each square this big, and none reaches out of its own
const HALF := 205.0  # half a canyon's usual width
const WANDER := 170.0  # how far a canyon strays from the rules' circle
const KEEP := 330.0  # from a canyon's or chasm's middle, whoever drives by keeps this far
const BRIDGE := 470.0  # half a bridge's length, banks and all

## They stay where they are, so chasms keep clear of them.
const FIXED: Array = ["home", "rival", "guild", "deposit", "gate", "citadel", "nest", "rift"]

var home := Vector2.INF  # your base
var middle := Vector2.ZERO  # of the round land
var radius: float = INF
var canyons: Array = []  # [middle, radius]
var halls: Array = []  # where the citadels stand, which need wide open ground
var bridges: Array = []  # [middle, direction across the canyon]
## [middle, how torn, how high its mesas, how many craters], each 0..1
var regions: Array = []
var _bends := FastNoiseLite.new()  # how ways wind: close ones, and long ones
var _sweeps := FastNoiseLite.new()
var _turned: bool = false
var _size := Vector2.ONE
var _rings: Dictionary = {}  # piece -> PackedVector3Array: pairs of points, z: how much narrower there
var _gullies: Array = []  # [root, tip]
var _grid := Vector2.ZERO  # where the cells start: the land right before your base is the middle of one
var _front: Vector2i
var _spots: Dictionary = {}  # cell -> PackedVector2Array of what stands there
var _chasms: Dictionary = {}  # cell -> {"lines", "walls"} or {}


## map: what the empire's world() returns.
func _init(map: Dictionary) -> void:
	_size = Vector2(float(map["width"]), float(map["height"])) * TILE
	for site: Dictionary in map["sites"]:
		if site["kind"] == "home":
			_turned = float(site["y"]) < float(map["height"]) * 0.42
			home = spot(Vector2(site["x"], site["y"]))
			_grid = (home + Vector2(0, -1150) - Vector2.ONE * CELL / 2.0).posmod(CELL)
			_front = cell_of(home + Vector2(0, -1150))
	middle = spot(Vector2(float(map["width"]), float(map["height"])) / 2.0)
	for one: Array in [[_bends, 520.0, 41], [_sweeps, 1500.0, 42]]:
		one[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		one[0].fractal_type = FastNoiseLite.FRACTAL_NONE
		one[0].frequency = 1.0 / one[1]
		one[0].seed = one[2]
	radius = (float(map.get("land_radius", map["width"])) + 1.0) * TILE
	for one: Dictionary in map.get("canyons", []):
		canyons.append([spot(Vector2(one["x"], one["y"])), float(one["radius"]) * TILE])
	for one: Dictionary in map.get("bridges", []):
		var at: Vector2 = spot(Vector2(one["x"], one["y"]))
		var ring: Array = canyons[_ring_at(at)]
		bridges.append([at, (at - (ring[0] as Vector2)).normalized()])
	for site: Dictionary in map["sites"]:
		if site["kind"] not in FIXED:
			continue
		var at: Vector2 = spot(Vector2(site["x"], site["y"]))
		if site["kind"] == "citadel":
			halls.append(at)
		var cell: Vector2i = cell_of(at)
		var list: PackedVector2Array = _spots.get(cell, PackedVector2Array())
		list.append(at)
		_spots[cell] = list
	for i in canyons.size():
		_lay_ring(i)


## A tile's spot on the land, for whole tiles or parts of them.
func spot(tile: Vector2) -> Vector2:
	var out: Vector2 = (tile + Vector2(0.5, 0.5)) * TILE
	return _size - out if _turned else out


func tile_at(at: Vector2) -> Vector2i:
	return Vector2i(((_size - at if _turned else at) / TILE).floor())


func cell_of(at: Vector2) -> Vector2i:
	return Vector2i(((at - _grid) / CELL).floor())


func _ring_at(at: Vector2) -> int:
	var best: int = 0
	for i in canyons.size():
		if absf(at.distance_to(canyons[i][0]) - canyons[i][1]) < absf(at.distance_to(canyons[best][0]) - canyons[best][1]):
			best = i
	return best


## A canyon as a line that wanders about its circle, but runs straight under its bridges.
func _lay_ring(which: int) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(which * 7 + 3)
	var from: Vector2 = canyons[which][0]
	var far: float = canyons[which][1]
	var count: int = int(TAU * far / 330.0)
	var line := PackedVector3Array()
	for i in count:
		var at: Vector2 = from + Vector2.from_angle(TAU * i / count) * far
		var calm: float = smoothstep(300.0, 1000.0, bridge_near(at))
		var sway: float = (luck.randf_range(-70, 70) + 130.0 * sin(i * 0.43 + 2.0 * sin(i * 0.17) + which)) * calm
		var p: Vector2 = from + (at - from) * (1.0 + sway / far)
		line.append(Vector3(p.x, p.y, -(luck.randf_range(0, 80) + 90.0 * smoothstep(2600.0, 1300.0, at.distance_to(home))) * calm))
		if calm >= 1.0 and luck.randf() < 0.36:  # a gully runs into the land the canyon goes around
			var tip: Vector2 = p + (from - p).normalized().rotated(luck.randf_range(-0.7, 0.7)) * luck.randf_range(360, 620)
			var bend: Vector2 = (p + tip) / 2.0 + (tip - p).orthogonal() * luck.randf_range(-0.2, 0.2)
			if clearance(tip, 700.0) > 380.0:
				_gullies.append([p, tip])
				_put(PackedVector3Array([Vector3(p.x, p.y, 0), Vector3(bend.x, bend.y, 30), Vector3(bend.x, bend.y, 30), Vector3(tip.x, tip.y, 170)]))
	for i in count:
		_put(PackedVector3Array([line[i], line[(i + 1) % count]]))


func _put(pairs: PackedVector3Array) -> void:
	for i in range(0, pairs.size(), 2):
		var at := Vector2i(floori((pairs[i].x + pairs[i + 1].x) / 2.0 / PIECE), floori((pairs[i].y + pairs[i + 1].y) / 2.0 / PIECE))
		var list: PackedVector3Array = _rings.get(at, PackedVector3Array())
		list.append_array([pairs[i], pairs[i + 1]])
		_rings[at] = list


func bridge_near(at: Vector2) -> float:
	var out: float = INF
	for bridge: Array in bridges:
		out = minf(out, at.distance_to(bridge[0]))
	return out


## How far it is from a spot to the nearest thing that stands there, looking no farther than most (up to a cell).
func clearance(at: Vector2, most: float) -> float:
	var out: float = most
	var cell: Vector2i = cell_of(at)
	for y in range(-1, 2):
		for x in range(-1, 2):
			for other: Vector2 in _spots.get(cell + Vector2i(x, y), PackedVector2Array()):
				out = minf(out, at.distance_to(other))
	return out


## What a region is like there, by the nearest ones: how torn, how high, how many craters.
func mood(at: Vector2) -> Vector3:
	var out := Vector3.ZERO
	var whole: float = 0.0
	for region: Array in regions:
		var near: float = pow(1500.0 / (1500.0 + at.distance_to(region[0])), 6.0)
		out += Vector3(region[1], region[2], region[3]) * near
		whole += near
	return out / whole if whole > 0.0 else Vector3(0.75, 0.5, 0.1)


func _roomy(at: Vector2, cell: Vector2i, room: float = 520.0) -> bool:
	if not Rect2(Vector2(cell) * CELL + _grid, Vector2.ONE * CELL).grow(-KEEP).has_point(at):
		return false
	if clearance(at, 600.0) < room or at.distance_to(middle) > radius - 700.0:
		return false
	if halls.any(func(hall: Vector2) -> bool: return at.distance_to(hall) < 1300.0):
		return false
	return canyons.all(func(canyon: Array) -> bool: return absf(at.distance_to(canyon[0]) - canyon[1]) > 1250.0)


## The chasm of a cell: {"lines": pairs of points as in lines(), "walls": [[points, whether its start is free]]}, or {}.
func chasm(cell: Vector2i) -> Dictionary:
	if _chasms.has(cell):
		return _chasms[cell]
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(cell * 13 + Vector2i(5, 1))
	var out: Dictionary = {}
	var at := Vector2.ZERO
	var way := Vector2.RIGHT
	var half: float = 0.0
	var torn: float = mood((Vector2(cell) + Vector2(0.5, 0.5)) * CELL + _grid).x
	if cell == _front:  # the first thing anyone sees of the world is how deep it's torn
		luck.seed = hash(_spots.size())
		torn = 1.0
	# The longest one that finds room between the places
	for i in 400 if cell == _front else 40 if luck.randf() < 0.45 + 0.75 * torn else 0:
		var here: Vector2 = (Vector2(cell) + Vector2(luck.randf(), luck.randf())) * CELL + _grid
		var turn: Vector2 = Vector2.from_angle(luck.randf() * TAU)
		var room: float = 520.0
		if cell == _front:  # across the view, near enough to look into
			here = (Vector2(cell) + Vector2(luck.randf_range(0.36, 0.64), luck.randf_range(0.2, 0.72))) * CELL + _grid
			turn = Vector2.from_angle(luck.randf_range(-0.6, 0.6))
			room = 430.0
		var far: float = 0.0
		while far < lerpf(800.0, 1300.0, torn) and _roomy(here + turn * far, cell, room) and _roomy(here - turn * far, cell, room):
			far += 150.0
		if far - 150.0 > half:
			half = far - 150.0
			at = here
			way = turn
	if half >= 300.0:
		var thin: float = clampf((900.0 - half) * 0.12, 0.0, 70.0)
		var spine := PackedVector2Array()
		var lines := PackedVector3Array()
		var walls: Array = [[spine, true]]
		for i in 6:
			var share: float = i / 2.5 - 1.0
			spine.append(at + way * half * share + way.orthogonal() * minf(half * 0.2, 170.0) * luck.randf_range(-1, 1) * (1.0 if i % 5 != 0 else 0.4))
		walls[0][0] = spine
		var narrow: Array = [185.0, thin + luck.randf_range(-20, 60), thin + luck.randf_range(-90, 10), thin + luck.randf_range(-90, 10), thin + luck.randf_range(-20, 60), 185.0]
		for i in 5:
			lines.append_array([Vector3(spine[i].x, spine[i].y, narrow[i]), Vector3(spine[i + 1].x, spine[i + 1].y, narrow[i + 1])])
		for i: int in [1, 2, 3, 4]:
			if luck.randf() < 0.6:
				var side: float = 1.0 if i % 2 == 0 else -1.0
				var tip: Vector2 = spine[i] + (way.orthogonal() * side + way * luck.randf_range(-0.6, 0.6)).normalized() * half * luck.randf_range(0.35, 0.7)
				if not _roomy(tip, cell):
					continue
				var bend: Vector2 = (spine[i] + tip) / 2.0 + way * luck.randf_range(-0.1, 0.1) * half
				lines.append_array([Vector3(spine[i].x, spine[i].y, 40), Vector3(bend.x, bend.y, 80), Vector3(bend.x, bend.y, 80), Vector3(tip.x, tip.y, 180)])
				walls.append([PackedVector2Array([spine[i], bend, tip]), false])
		out = {"lines": lines, "walls": walls}
	_chasms[cell] = out
	return out


## The middle lines of all canyons and chasms that touch a stretch of land: pairs of points, z being
## how much narrower than usual it is there.
func lines(around: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	var all: Array = []
	var wide: Rect2 = around.grow(PIECE / 2.0)
	for y in range(floori(wide.position.y / PIECE), floori(wide.end.y / PIECE) + 1):
		for x in range(floori(wide.position.x / PIECE), floori(wide.end.x / PIECE) + 1):
			if _rings.has(Vector2i(x, y)):
				all.append(_rings[Vector2i(x, y)])
	for cell: Vector2i in _cells(around.grow(1400.0)):
		if not chasm(cell).is_empty():
			all.append(chasm(cell)["lines"])
	for list: PackedVector3Array in all:
		for i in range(0, list.size(), 2):
			var a := Vector2(list[i].x, list[i].y)
			if around.intersects(Rect2(a, Vector2.ZERO).expand(Vector2(list[i + 1].x, list[i + 1].y)).grow(1.0)):
				out.append_array([list[i], list[i + 1]])
	return out


func _cells(around: Rect2) -> Array:
	var out: Array = []
	var from: Vector2i = cell_of(around.position)
	var to: Vector2i = cell_of(around.end)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			out.append(Vector2i(x, y))
	return out


# --- Ways ----------------------------------------------------------------------------------

## Whether a straight line crosses a canyon.
func crosses(a: Vector2, b: Vector2) -> bool:
	for canyon: Array in canyons:
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(canyon[0], a, b)
		var far: float = maxf(a.distance_to(canyon[0]), b.distance_to(canyon[0]))
		if near.distance_to(canyon[0]) < canyon[1] and far > canyon[1]:
			return true
	return false


## The way through these points as it's driven: over the middle of the bridges, beside the canyons,
## around chasms, off the rims, smooth, and winding as the land does. Points about every 40 units.
## loose: its ends wander with it, so that what goes on from there still meets it.
func way(points: PackedVector2Array, loose: bool = false) -> PackedVector2Array:
	var beside := PackedVector2Array()
	for i in points.size():
		var p: Vector2 = points[i]
		for bridge: Array in bridges:  # the rules' bridge stands on a whole tile, a little beside the canyon's spoke
			var off: Vector2 = p - bridge[0]
			var along: float = off.dot(bridge[1])
			if absf(along) < 400.0 and absf(off.dot((bridge[1] as Vector2).orthogonal())) < 100.0 and i > 0 and i < points.size() - 1:
				p = bridge[0] + bridge[1] * along
				break
		if i > 0:
			var from: Vector2 = beside[-1]
			var steps: int = int(from.distance_to(p) / 300.0)
			for k in range(1, steps):
				beside.append(_off_the_ring(from.lerp(p, float(k) / steps), points[0], points[-1]))
		beside.append(p)
	var around := PackedVector2Array([beside[0]])
	for i in range(1, beside.size()):
		_around(around, around[-1], beside[i], 0)
	# Taut: no corner stays that isn't needed
	var taut := PackedVector2Array([around[0]])
	var at: int = 0
	while at < around.size() - 1:
		var next: int = at + 1
		for i in range(at + 2, mini(at + 40, around.size())):
			if _open(around[at], around[i]):
				next = i
		taut.append(around[next])
		at = next
	return _off_the_rims(_winding(smooth(taut), loose))


## Nobody drives straight over broken land: each spot of it shifts whoever passes, always the same way, so ways
## side by side stay so. Straight only over bridges, and calm where a rim is close.
func _winding(path: PackedVector2Array, loose: bool) -> PackedVector2Array:
	var from: Vector2 = path[0]
	var to: Vector2 = path[-1]
	var torn := PackedVector3Array()
	var known := Rect2()
	for i in path.size():
		var p: Vector2 = path[i]
		var share: float = smoothstep(BRIDGE + 40.0, BRIDGE + 640.0, bridge_near(p))
		if not loose:
			share *= smoothstep(0.0, 420.0, minf(p.distance_to(from), p.distance_to(to)))
		if share <= 0.0:
			continue
		if not known.has_point(p):  # a stretch at a time
			known = Rect2(p - Vector2.ONE * 700.0, Vector2.ONE * 1400.0)
			torn = lines(known.grow(KEEP + 200.0))
		var far: float = KEEP + 200.0
		for k in range(0, torn.size(), 2):
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(p, Vector2(torn[k].x, torn[k].y), Vector2(torn[k + 1].x, torn[k + 1].y))
			far = minf(far, p.distance_to(near) + _narrow(near, torn[k], torn[k + 1]))
		path[i] = p + (share * (Vector2(_bends.get_noise_2dv(p), _bends.get_noise_2dv(p + Vector2(7000, 3000))) * 150.0
				+ Vector2(_sweeps.get_noise_2dv(p), _sweeps.get_noise_2dv(p + Vector2(4000, 9000))) * 230.0)).limit_length(maxf(0.0, far - KEEP))
	return path


## The rules let a march skim a canyon's circle, but the canyon wanders about it: stay on this side of it.
func _off_the_ring(at: Vector2, from: Vector2, to: Vector2) -> Vector2:
	if on_bridge(at):
		return at
	for canyon: Array in canyons:
		var off: Vector2 = at - canyon[0]
		var beside: float = off.length() - canyon[1]
		if absf(beside) < WANDER + KEEP:
			var strength: float = smoothstep(0.0, 160.0, minf(at.distance_to(from), at.distance_to(to)))
			at += off.normalized() * ((WANDER + KEEP) * (1.0 if beside >= 0.0 else -1.0) - beside) * strength
	return at


## Whether a straight line meets no canyon, gully or chasm.
func _open(a: Vector2, b: Vector2) -> bool:
	for canyon: Array in canyons:
		var from: float = a.distance_to(canyon[0]) - canyon[1]
		var to: float = b.distance_to(canyon[0]) - canyon[1]
		var near: float = Geometry2D.get_closest_point_to_segment(canyon[0], a, b).distance_to(canyon[0]) - canyon[1]
		if maxf(from, to) > -WANDER - KEEP + 20.0 and near < WANDER + KEEP - 20.0:
			return false
	for wall: Array in _walls(a, b):
		var line: PackedVector2Array = wall[0]
		for i in line.size() - 1:
			if Geometry2D.segment_intersects_segment(a, b, line[i], line[i + 1]) != null:
				return false
	return true


## The middle lines of what may lie across: [points, whether its start is free], a little longer than they
## are, so that nobody cuts it close around an end.
func _walls(a: Vector2, b: Vector2) -> Array:
	var out: Array = []
	for cell: Vector2i in _cells(Rect2(a, Vector2.ZERO).expand(b).grow(200.0)):
		out.append_array(chasm(cell).get("walls", []))
	for gully: Array in _gullies:
		if Geometry2D.get_closest_point_to_segment(gully[0], a, b).distance_to(gully[0]) < 1100.0:
			out.append([PackedVector2Array([gully[0], gully[1]]), false])
	return out.map(func(wall: Array) -> Array:
		var line: PackedVector2Array = (wall[0] as PackedVector2Array).duplicate()
		line[-1] += (line[-1] - line[-2]).normalized() * 200.0
		if wall[1]:
			line[0] += (line[0] - line[1]).normalized() * 200.0
		return [line, wall[1]])


## Adds the way from a to b, a not included.
func _around(out: PackedVector2Array, a: Vector2, b: Vector2, turns: int) -> void:
	var by := Vector2.INF
	var nearest: float = INF
	if turns < 5:
		for wall: Array in _walls(a, b):
			var line: PackedVector2Array = wall[0]
			for i in line.size() - 1:
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b, line[i], line[i + 1])
				if hit == null or a.distance_to(hit) >= nearest or a.distance_to(hit) < 1.0:
					continue
				nearest = a.distance_to(hit)
				by = line[-1] + (line[-1] - line[-2]).normalized() * 90.0
				if wall[1]:
					var other: Vector2 = line[0] + (line[0] - line[1]).normalized() * 90.0
					if a.distance_to(other) + other.distance_to(b) < a.distance_to(by) + by.distance_to(b):
						by = other
	if by == Vector2.INF:
		out.append(b)
		return
	_around(out, a, by, turns + 1)
	_around(out, by, b, turns + 1)


func _off_the_rims(path: PackedVector2Array) -> PackedVector2Array:
	for i in range(1, path.size() - 1):
		path[i] = _off_the_ring(path[i], path[0], path[-1])
	var torn := PackedVector3Array()
	var known := Rect2()
	for turn in 3:  # away from one rim can be over the next
		known = Rect2()
		for i in range(1, path.size() - 1):
			var p: Vector2 = path[i]
			if on_bridge(p):
				continue
			if not known.has_point(p):  # a stretch at a time
				known = Rect2(p - Vector2.ONE * 700.0, Vector2.ONE * 1400.0)
				torn = lines(known.grow(KEEP))
			var push := Vector2.ZERO
			for k in range(0, torn.size(), 2):
				var a := Vector2(torn[k].x, torn[k].y)
				var run := Vector2(torn[k + 1].x, torn[k + 1].y) - a
				var share: float = clampf((p - a).dot(run) / maxf(run.length_squared(), 0.01), 0.0, 1.0)
				var off: Vector2 = p - a - run * share
				var short: float = KEEP - off.length() - lerpf(torn[k].z, torn[k + 1].z, share)
				if short > push.length() and off.length() > 1.0:
					push = off.normalized() * short
			path[i] = p + push * smoothstep(0.0, 130.0, minf(p.distance_to(path[0]), p.distance_to(path[-1])))
		for i in range(1, path.size() - 1):  # and the kinks that made
			if not on_bridge(path[i]):
				path[i] = (path[i - 1] + path[i] * 2.0 + path[i + 1]) / 4.0
	return path


func on_bridge(at: Vector2) -> bool:
	for bridge: Array in bridges:
		var off: Vector2 = at - bridge[0]
		if absf(off.dot(bridge[1])) < BRIDGE + 60.0 and absf(off.dot((bridge[1] as Vector2).orthogonal())) < 120.0:
			return true
	return false


## A smooth line through points (Catmull-Rom).
static func smooth(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var b: Vector2 = points[i]
		var c: Vector2 = points[i + 1]
		var far: float = b.distance_to(c)
		# A long straight before a short turn would swing out, so the bends stay near their corner
		var a: Vector2 = b - (b - points[maxi(i - 1, 0)]).limit_length(far)
		var d: Vector2 = c + (points[mini(i + 2, points.size() - 1)] - c).limit_length(far)
		var steps: int = maxi(1, int(far / 40.0))
		for k in steps:
			out.append(b.cubic_interpolate(c, a, d, float(k) / steps))
	out.append(points[-1])
	return out


## Where the nearest canyon or chasm is, looking about this far: [its direction in radians, how far off its rim is].
func edge_near(at: Vector2, most: float) -> Array:
	return _edge(at, most, lines(Rect2(at, Vector2.ZERO).grow(most + HALF + 25.0)))


## How much narrower than usual a canyon or a chasm is at a spot on its middle line: they taper from end to end.
static func _narrow(at: Vector2, from: Vector3, to: Vector3) -> float:
	return lerpf(from.z, to.z, at.distance_to(Vector2(from.x, from.y)) / maxf(1.0, Vector2(to.x - from.x, to.y - from.y).length()))


static func _edge(at: Vector2, most: float, all: PackedVector3Array) -> Array:
	var best: Array = [0.0, most]
	for k in range(0, all.size(), 2):
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(at, Vector2(all[k].x, all[k].y), Vector2(all[k + 1].x, all[k + 1].y))
		var far: float = at.distance_to(near) - HALF - 25.0 + _narrow(near, all[k], all[k + 1])
		if far < best[1]:
			best = [(near - at).angle(), far]
	return best


## The spot nearest to this one that suits (Callable(Vector2, how far off every rim it is, up to room) -> 1 where it's fine), or the best there is close by.
func off_edge(at: Vector2, suits: Callable, room: float, reach: float) -> Vector2:
	var all: PackedVector3Array = lines(Rect2(at, Vector2.ZERO).grow(reach + room + HALF + 25.0))
	var out: Vector2 = at
	var best: float = suits.call(at, _edge(at, room, all)[1])
	for i in 96:
		if best >= 1.0:
			break
		var there: Vector2 = at + Vector2.from_angle(TAU * (i % 16) / 16.0) * reach * (i / 16 + 1) / 6.0
		var free: float = suits.call(there, _edge(there, room, all)[1]) if _same_side(at, there) else -INF
		if free > best:
			best = free
			out = there
	return out


## Whether two spots lie on the same side of every canyon, as the rules have those.
func _same_side(a: Vector2, b: Vector2) -> bool:
	return canyons.all(func(canyon: Array) -> bool: return (a.distance_to(canyon[0]) > canyon[1]) == (b.distance_to(canyon[0]) > canyon[1]))


## Where someone who tapped into a chasm most likely meant: the nearest rim.
func ashore(at: Vector2) -> Vector2:
	for turn in 4:
		for cell: Vector2i in _cells(Rect2(at, Vector2.ZERO).grow(1400.0)):
			var torn: PackedVector3Array = chasm(cell).get("lines", PackedVector3Array())
			for k in range(0, torn.size(), 2):
				var from: Vector2 = Geometry2D.get_closest_point_to_segment(at, Vector2(torn[k].x, torn[k].y), Vector2(torn[k + 1].x, torn[k + 1].y))
				var wide: float = HALF + 60.0 - _narrow(from, torn[k], torn[k + 1])
				if at.distance_to(from) < wide:
					at = from + ((at - from).normalized() if at.distance_to(from) > 1.0 else Vector2.DOWN) * wide
	return at
