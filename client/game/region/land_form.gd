extends RefCounted
## Shapes a chunk of land: flat plateaus, mesas on them in steps, and ravines with ledges and sheer
## walls. Everything is one outline drawn at several heights. It only makes numbers, so it runs on
## a worker thread; land.gd turns them into a mesh.

const Plan := preload("res://game/region/land_plan.gd")

const DEEP := 760.0  # from the plateau down to the haze
const PIECE := Plan.PIECE
## Mesas: [how far inside the foot's outline, height, the step below]
const STEPS: Array = [[0.0, 88.0, 0.0], [105.0, 200.0, 88.0]]
const SUN := Vector2(-0.8, 0.6)  # on walls: from the left, a little from the front
const BACK := 6  # rows of cells known behind a chunk, for shadows that fall into it

var _wide := FastNoiseLite.new()
var _block := FastNoiseLite.new()
var _chip := FastNoiseLite.new()
var _hill := FastNoiseLite.new()
var _swell := FastNoiseLite.new()


func _init() -> void:
	for one: Array in [[_wide, 900.0, 3], [_hill, 1050.0, 5], [_swell, 420.0, 8]]:
		one[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		one[0].frequency = 1.0 / one[1]
		one[0].fractal_octaves = 2
		one[0].seed = one[2]
	for one: Array in [[_block, 150.0, 11], [_chip, 62.0, 12]]:
		one[0].noise_type = FastNoiseLite.TYPE_CELLULAR
		one[0].cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
		one[0].fractal_type = FastNoiseLite.FRACTAL_NONE
		one[0].frequency = 1.0 / one[1]
		one[0].seed = one[2]


## The work of one chunk. lines: every ravine near enough to matter, pairs of points, the same for
## neighboring chunks or they would not fit. bridges: for the 9 pieces around it. busy: Vector3(x, y, room)
## spots that need open ground. Returns {"points", "colors", "uvs", "order", "rocks"}.
func build(at: Vector2i, cells: int, line: PackedVector2Array, bridges: Dictionary, busy: PackedVector3Array) -> Dictionary:
	var out := {"points": PackedVector3Array(), "colors": PackedColorArray(), "uvs": PackedVector2Array(), "order": PackedInt32Array(), "rocks": []}
	var land: Dictionary = fields(at, cells, line, bridges, busy)
	var step: float = PIECE / cells
	var across: int = cells + BACK + 2
	var from: Vector2 = Vector2(at) * PIECE - Vector2.ONE * BACK * step
	var count: int = across * across
	var rim: PackedFloat32Array = land["rim"]
	var mesa: PackedFloat32Array = land["mesa"]
	var ledge: PackedFloat32Array = land["ledge"]
	var worn: PackedFloat32Array = land["worn"]
	var swell: PackedFloat32Array = land["swell"]
	var highest: float = land["highest"]
	var i: int = 0
	# Light on open ground: the mesas' shadows, darker feet, and a soft swell of the land
	var light := PackedFloat32Array()
	light.resize(count)
	for y in range(1, across):
		for x in range(1, across):
			i = y * across + x
			var dark: float = 0.0
			if highest > 0.0:
				for k in range(1, mini(BACK, mini(x, y)) + 1):
					dark = maxf(dark, clampf((_height(mesa[i - k * (across + 1)]) - k * step * 1.0) / 45.0, 0.0, 1.0))
			light[i] = (1.0 - 0.62 * dark) * (1.0 - 0.3 * smoothstep(-34.0, 0.0, mesa[i])) * (1.0 + clampf((swell[i] - swell[i - across - 1]) * 42.0 / step * 0.9, -0.24, 0.3))
	var shared := {"cells": cells, "step": step, "across": across, "from": from, "bridges": bridges, "worn": worn}
	_layer(out, shared, rim, light, 0.0, DEEP, rim, 1e9)
	var lower := PackedFloat32Array()
	lower.resize(count)
	for part: Array in ([[1.0, -150.0], [1.9, -345.0]] if cells >= 32 else [[1.0, -150.0]] if cells >= 16 else []):
		for k in count:
			lower[k] = rim[k] + (ledge[k] - rim[k]) * float(part[0])
			light[k] = 0.62 if rim[maxi(0, k - 2 * across - 2)] > 0.0 else 0.95
		_layer(out, shared, lower, light, part[1], DEEP + float(part[1]), rim, 40.0)
	for part: Array in STEPS:
		if highest <= float(part[0]):
			break
		for k in count:
			lower[k] = mesa[k] - float(part[0])
			light[k] = 1.10 - 0.4 * smoothstep(float(part[0]) + 25.0, float(part[0]) + 52.0, mesa[k])
		_layer(out, shared, lower, light, part[1], float(part[1]) - float(part[2]) + 4.0, rim, 1e9)
	_scatter(out, shared, at, rim, mesa, worn)
	return out


## The outlines of a chunk as numbers on a grid. Over 0 is inside: "rim" of the plateau, "mesa" of the
## high ground. "ledge" is for the steps in a ravine, "worn" for dust, "swell" for soft light.
func fields(at: Vector2i, cells: int, line: PackedVector2Array, bridges: Dictionary, busy: PackedVector3Array) -> Dictionary:
	var step: float = PIECE / cells
	var across: int = cells + BACK + 2
	var from: Vector2 = Vector2(at) * PIECE - Vector2.ONE * BACK * step
	var count: int = across * across
	var rim := PackedFloat32Array()  # how far inside the plateau: over 0 there is ground
	var mesa := PackedFloat32Array()
	var ledge := PackedFloat32Array()
	var worn := PackedFloat32Array()
	var swell := PackedFloat32Array()
	for one: PackedFloat32Array in [rim, mesa, ledge, worn, swell]:
		one.resize(count)
	var i: int = 0
	var highest: float = -1.0
	for y in across:
		for x in across:
			var p: Vector2 = from + Vector2(x, y) * step
			var piece := Vector2i((p / PIECE).floor())
			var near: float = 1000.0
			for k in range(0, line.size(), 2):
				near = minf(near, Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1]).distance_to(p))
			var blocks: float = _block.get_noise_2dv(p) * 34.0 + _chip.get_noise_2dv(p) * 13.0
			var wide: float = _wide.get_noise_2dv(p)
			var inside: float = minf(near - 205.0 - 95.0 * wide + blocks, 230.0)
			if bridges.has(piece):
				var off: Vector2 = p - Vector2(piece) * PIECE - Plan.MIDDLE
				inside = maxf(inside, 82.0 - absf(off.x if bridges[piece] == "ew" else off.y) + blocks * 0.35)
			var room: float = 400.0
			for spot: Vector3 in busy:
				room = minf(room, Vector2(spot.x - p.x, spot.y - p.y).length() - spot.z)
			inside = maxf(inside, -room + blocks * 0.4)
			var tall: float = minf(minf((_hill.get_noise_2dv(p) - 0.20) * 640.0 + blocks * 0.9, inside - 60.0), room - 60.0 + blocks * 0.9)
			rim[i] = inside
			mesa[i] = tall
			ledge[i] = inside + 46.0 + 80.0 * _swell.get_noise_2dv(p + Vector2(5000, 0))
			worn[i] = 1.0 - smoothstep(-20.0, 90.0, room)
			swell[i] = _swell.get_noise_2dv(p)
			highest = maxf(highest, tall)
			i += 1
	return {"rim": rim, "mesa": mesa, "ledge": ledge, "worn": worn, "swell": swell, "highest": highest}


static func _height(mesa: float) -> float:
	return 0.0 if mesa <= 0.0 else (88.0 if mesa <= 105.0 else 200.0)


## One height of the land: its flat top wherever inside is over 0, and the wall around it.
## Skips what lies more than hidden inside the rim, as the plateau covers it.
func _layer(out: Dictionary, shared: Dictionary, inside: PackedFloat32Array, light: PackedFloat32Array, top: float, drop: float, rim: PackedFloat32Array, hidden: float) -> void:
	var points: PackedVector3Array = out["points"]
	var colors: PackedColorArray = out["colors"]
	var uvs: PackedVector2Array = out["uvs"]
	var order: PackedInt32Array = out["order"]
	var across: int = shared["across"]
	var step: float = shared["step"]
	var from: Vector2 = shared["from"]
	var worn: PackedFloat32Array = shared["worn"]
	var known := PackedInt32Array()
	known.resize(across * across)
	known.fill(-1)
	var turn: Array = [0, 1, across + 1, across]
	var steps: Array = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for y in range(BACK, BACK + int(shared["cells"])):
		for x in range(BACK, BACK + int(shared["cells"])):
			var here: int = y * across + x
			var solid: int = 0
			for k: int in turn:
				solid += 1 if inside[here + k] > 0.0 else 0
			if solid == 0 or minf(minf(rim[here], rim[here + 1]), minf(rim[here + across], rim[here + across + 1])) > hidden:
				continue
			var ring := PackedInt32Array()
			var cuts: Array = []  # [spot, way out, leaving]
			for k in 4:
				var a: int = here + int(turn[k])
				var b: int = here + int(turn[(k + 1) % 4])
				if inside[a] > 0.0:
					if known[a] < 0:
						known[a] = points.size()
						var p: Vector2 = from + (Vector2(x, y) + steps[k]) * step
						var bent: Vector2 = Plan.bend(p)
						points.append(Vector3(bent.x, top, bent.y))
						colors.append(Color(light[a] * 0.5, worn[a], clampf(inside[a] / 60.0, 0.0, 1.0), 1.0))
						uvs.append(bent)
					ring.append(known[a])
				if (inside[a] > 0.0) != (inside[b] > 0.0):
					var share: float = inside[a] / (inside[a] - inside[b])
					var p: Vector2 = from + (Vector2(x, y) + (steps[k] as Vector2).lerp(steps[(k + 1) % 4], share)) * step
					var bent: Vector2 = Plan.bend(p)
					var fall: Vector2 = -(_slope(inside, a, across).lerp(_slope(inside, b, across), share)).normalized()
					ring.append(points.size())
					points.append(Vector3(bent.x, top, bent.y))
					colors.append(Color(lerpf(light[a], light[b], share) * 0.5, lerpf(worn[a], worn[b], share), 0.0, 1.0))
					uvs.append(bent)
					cuts.append([p, fall, inside[a] > 0.0])
			for k in range(1, ring.size() - 1):
				order.append_array([ring[0], ring[k], ring[k + 1]])
			if cuts.size() >= 2:
				var first: int = 0 if cuts[0][2] else 1
				for k in range(first, first + cuts.size(), 2):
					_wall(out, shared, cuts[k % cuts.size()], cuts[(k + 1) % cuts.size()], top, drop)


static func _slope(field: PackedFloat32Array, i: int, across: int) -> Vector2:
	return Vector2(field[mini(i + 1, field.size() - 1)] - field[i - 1], field[mini(i + across, field.size() - 1)] - field[i - across])


## The wall under one bit of an outline. Deep ones lean out in steps; under a bridge they end in an arch.
func _wall(out: Dictionary, shared: Dictionary, a: Array, b: Array, top: float, drop: float) -> void:
	var run: Vector2 = b[0] - a[0]
	if run.length() < 0.5:
		return
	var facing: Vector2 = Vector2(run.y, -run.x).normalized()
	if facing.y < -0.75:
		return  # never seen: the eye is always toward the player
	var points: PackedVector3Array = out["points"]
	var colors: PackedColorArray = out["colors"]
	var uvs: PackedVector2Array = out["uvs"]
	var order: PackedInt32Array = out["order"]
	var lit: float = 0.44 + 0.72 * maxf(0.0, facing.dot(SUN))
	var frontal: bool = absf(facing.y) > absf(facing.x)
	var rows: int = 4 if drop > 300.0 else 2
	var base: int = points.size()
	for one: Array in [a, b]:
		var p: Vector2 = one[0]
		var deep: float = drop
		var piece := Vector2i((p / PIECE).floor())
		if drop > 300.0 and (shared["bridges"] as Dictionary).has(piece):
			var off: Vector2 = p - Vector2(piece) * PIECE - Plan.MIDDLE
			var under: Vector2 = off if shared["bridges"][piece] == "ew" else Vector2(off.y, off.x)
			if absf(under.x) < 150.0:
				deep = lerpf(70.0, drop, smoothstep(30.0, 165.0, absf(under.y)))
		var bump: float = _chip.get_noise_2dv(p * 1.7)
		for row in rows:
			var share: float = [0.0, 0.2, 0.55, 1.0][row] if rows == 4 else float(row)
			var lean: float = ([0.0, 16.0 + 14.0 * bump, 58.0 + 26.0 * bump, 125.0][row] if rows == 4 else 9.0 * row) * minf(1.0, deep / 400.0 if rows == 4 else 1.0)
			var bent: Vector2 = Plan.bend(p + (one[1] as Vector2) * lean)
			points.append(Vector3(bent.x, top - deep * share, bent.y))
			colors.append(Color(lit * 0.5, clampf(deep * share / 90.0, 0.0, 1.0), (1.0 - share) if rows == 2 else 1.0, 0.0))
			uvs.append(Vector2(bent.x + bent.y * 0.3 if frontal else bent.y - bent.x * 0.3, top - deep * share))
	for row in rows - 1:
		var k: int = base + row
		order.append_array([k, k + rows, k + 1, k + 1, k + rows, k + rows + 1])


## Rocks and craters on open ground: [spot, kind, size].
func _scatter(out: Dictionary, shared: Dictionary, at: Vector2i, rim: PackedFloat32Array, mesa: PackedFloat32Array, worn: PackedFloat32Array) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(at * 17 + Vector2i(3, 5))
	for k in 9:
		var spot := Vector2(luck.randf(), luck.randf())
		var kind: int = [0, 1, 1, 2, 3, 1][luck.randi() % 6]
		var size: float = luck.randf_range(130, 210) if kind != 2 else luck.randf_range(210, 330)
		var i: int = (BACK + int(spot.y * int(shared["cells"]))) * int(shared["across"]) + BACK + int(spot.x * int(shared["cells"]))
		if rim[i] > size * 0.55 and mesa[i] < -size * 0.3 and worn[i] <= 0.0:
			(out["rocks"] as Array).append([Plan.bend((Vector2(at) + spot) * PIECE), kind, size])
