extends RefCounted
## Shapes a chunk of land: flat plateaus, mesas on them in steps, and ravines with ledges and sheer
## walls. Everything is one outline drawn at several heights. It only makes numbers, so it runs on
## a worker thread; land.gd turns them into a mesh.

const Plan := preload("res://game/region/land_plan.gd")

const DEEP := 760.0  # from the plateau down to the haze
const PIECE := Plan.PIECE
## High ground: [which outline, height, height of the step below]
const STEPS: Array = [["mesa", 88.0, 0.0], ["crown", 200.0, 88.0], ["peak", 320.0, 200.0]]
## Ground whose light differs less than this from its corners' becomes one big tile. Coarse chunks are far and small.
const EVEN := {32: 0.075, 16: 0.10, 10: 0.10, 8: 0.14}
const SUN := Vector2(-0.8, 0.6)  # on walls: from the left, a little from the front
const BACK := 6  # rows of cells known behind a chunk, for shadows that fall into it

var _wide := FastNoiseLite.new()
var _block := FastNoiseLite.new()
var _chip := FastNoiseLite.new()
var _hill := FastNoiseLite.new()
var _swell := FastNoiseLite.new()
var _knob := FastNoiseLite.new()
var _lift := FastNoiseLite.new()
var _crag := FastNoiseLite.new()  # bays and spurs in the high ground's sides


func _init() -> void:
	for one: Array in [[_wide, 900.0, 3], [_hill, 1050.0, 5], [_swell, 420.0, 8], [_knob, 470.0, 21], [_lift, 2400.0, 34], [_crag, 230.0, 55]]:
		one[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		one[0].frequency = 1.0 / one[1]
		one[0].fractal_octaves = 2
		one[0].seed = one[2]
	_crag.fractal_octaves = 3
	for one: Array in [[_block, 150.0, 11], [_chip, 62.0, 12]]:
		one[0].noise_type = FastNoiseLite.TYPE_CELLULAR
		one[0].cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
		one[0].fractal_type = FastNoiseLite.FRACTAL_NONE
		one[0].frequency = 1.0 / one[1]
		one[0].seed = one[2]


## The work of one chunk. near: what around() in land.gd found there. Returns {"points", "colors", "uvs", "order", "rocks"}.
func build(at: Vector2i, cells: int, near: Dictionary) -> Dictionary:
	var out := {"points": PackedVector3Array(), "colors": PackedColorArray(), "uvs": PackedVector2Array(), "order": PackedInt32Array(), "rocks": []}
	var land: Dictionary = fields(at, cells, near)
	var step: float = PIECE / cells
	var across: int = cells + BACK + 2
	var from: Vector2 = Vector2(at) * PIECE - Vector2.ONE * BACK * step
	var count: int = across * across
	var rim: PackedFloat32Array = land["rim"]
	var mesa: PackedFloat32Array = land["mesa"]
	var crown: PackedFloat32Array = land["crown"]
	var peak: PackedFloat32Array = land["peak"]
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
					var other: int = i - k * (across + 1)
					if mesa[other] > 0.0:
						dark = maxf(dark, clampf(((320.0 if peak[other] > 0.0 else 200.0 if crown[other] > 0.0 else 88.0) - k * step) / 45.0, 0.0, 1.0))
			light[i] = (1.0 - 0.62 * dark) * (1.0 - 0.3 * smoothstep(-34.0, 0.0, mesa[i])) * (1.0 + clampf((swell[i] - swell[i - across - 1]) * 42.0 / step * 0.9, -0.24, 0.3))
	var shared := {"cells": cells, "step": step, "across": across, "from": from, "bridges": near["bridges"], "worn": worn}
	_layer(out, shared, rim, light, 0.0, DEEP, rim, 1e9)
	var lower := PackedFloat32Array()
	lower.resize(count)
	for part: Array in ([[1.0, -150.0], [1.9, -345.0]] if cells >= 32 else [[1.0, -150.0]] if cells >= 16 else []):
		for k in count:
			lower[k] = rim[k] + (ledge[k] - rim[k]) * float(part[0])
			light[k] = 0.62 if rim[maxi(0, k - 2 * across - 2)] > 0.0 else 0.95
		_layer(out, shared, lower, light, part[1], DEEP + float(part[1]), rim, 40.0)
	for part: Array in STEPS:
		if highest <= 0.0:
			break
		var high: PackedFloat32Array = land[part[0]]
		var above: PackedFloat32Array = crown if part[0] == "mesa" else peak
		for k in count:
			light[k] = 1.10 - (0.4 * smoothstep(-52.0, -20.0, above[k]) if part[0] != "peak" else 0.0)
		var first: int = (out["points"] as PackedVector3Array).size()
		_layer(out, shared, high, light, part[1], float(part[1]) - float(part[2]) + 8.0, rim, 1e8)
		# No two are as high: a low broad table here, a towering one there, and all a little aslant
		var points: PackedVector3Array = out["points"]
		for k in range(first, points.size()):
			var rise: float = _lift.get_noise_2d(points[k].x, points[k].z)
			points[k].y *= 1.0 + (1.2 if rise > 0.0 else 0.7) * rise
	_scatter(out, shared, at, rim, mesa, worn, near["craters"])
	return out


## The outlines of a chunk as numbers on a grid. Over 0 is inside: "rim" of the plateau, "mesa", "crown"
## and "peak" of the high ground. "ledge" is for the steps in a ravine, "worn" for dust, "swell" for soft light.
func fields(at: Vector2i, cells: int, near: Dictionary) -> Dictionary:
	var step: float = PIECE / cells
	var across: int = cells + BACK + 2
	var from: Vector2 = Vector2(at) * PIECE - Vector2.ONE * BACK * step
	var count: int = across * across
	var rim := PackedFloat32Array()  # how far inside the plateau: over 0 there is ground
	var mesa := PackedFloat32Array()
	var crown := PackedFloat32Array()
	var peak := PackedFloat32Array()
	var ledge := PackedFloat32Array()
	var worn := PackedFloat32Array()
	var swell := PackedFloat32Array()
	for one: PackedFloat32Array in [rim, mesa, crown, peak, ledge, worn, swell]:
		one.resize(count)
	var line: PackedVector3Array = near["lines"]
	var starts := PackedVector2Array()
	var ways := PackedVector2Array()  # each divided by its own length twice, for a quick share
	var runs := PackedVector2Array()
	for k in range(0, line.size(), 2):
		starts.append(Vector2(line[k].x, line[k].y))
		var run := Vector2(line[k + 1].x - line[k].x, line[k + 1].y - line[k].y)
		runs.append(run)
		ways.append(run / maxf(run.length_squared(), 0.01))
	var busy: PackedVector3Array = near["busy"]
	var bridges: Array = near["bridges"]
	var moods: Array = near["mood"]
	var middle: Vector2 = near["middle"]
	var radius: float = near["radius"]
	var home: Vector2 = near["home"]
	var i: int = 0
	var highest: float = -1.0
	for y in across:
		for x in across:
			var p: Vector2 = from + Vector2(x, y) * step
			var far: float = 1000.0
			for k in starts.size():
				var share: float = clampf((p - starts[k]).dot(ways[k]), 0.0, 1.0)
				far = minf(far, p.distance_to(starts[k] + runs[k] * share) + lerpf(line[k * 2].z, line[k * 2 + 1].z, share))
			var blocks: float = _block.get_noise_2dv(p) * 34.0 + _chip.get_noise_2dv(p) * 13.0
			var wide: float = _wide.get_noise_2dv(p)
			var inside: float = minf(minf(far - 205.0 - 95.0 * wide, radius - p.distance_to(middle) + 260.0 * wide) + blocks, 230.0)
			for bridge: Array in bridges:
				var off: Vector2 = p - bridge[0]
				if absf(off.dot(bridge[1])) < Plan.BRIDGE:
					inside = maxf(inside, 84.0 - absf(off.dot((bridge[1] as Vector2).orthogonal())) + blocks * 0.35)
			var room: float = 400.0
			for spot: Vector3 in busy:
				room = minf(room, Vector2(spot.x - p.x, spot.y - p.y).length() - spot.z)
			inside = maxf(inside, -room + blocks * 0.4)
			var share_x: float = (p.x - at.x * PIECE) / PIECE
			var high: float = lerpf(lerpf(moods[0], moods[1], share_x), lerpf(moods[2], moods[3], share_x), (p.y - at.y * PIECE) / PIECE)
			var soft: float = _swell.get_noise_2dv(p)
			var crag: float = _crag.get_noise_2dv(p)
			var tall: float = _high(p, high, blocks, crag)
			tall = minf(minf(tall, off_the_rim(inside)), room - 60.0 + blocks * 0.9)
			tall = minf(tall, before_home(p, home) + blocks)
			rim[i] = inside
			mesa[i] = tall
			# The upper steps sit off the middle, so that one side drops sheer and another has a wide shelf
			crown[i] = minf(tall - 12.0, tall - 105.0 + 190.0 * soft - 70.0 * crag)
			peak[i] = minf(crown[i] - 16.0, crown[i] - 205.0 + 150.0 * high - 170.0 * soft)
			ledge[i] = inside + 46.0 + 80.0 * _swell.get_noise_2dv(p + Vector2(5000, 0))
			worn[i] = 1.0 - smoothstep(-20.0, 90.0, room)
			swell[i] = soft
			highest = maxf(highest, tall)
			i += 1
	return {"rim": rim, "mesa": mesa, "crown": crown, "peak": peak, "ledge": ledge, "worn": worn, "swell": swell, "highest": highest}


## Broad mesas, and here and there a lone butte: how far inside one a spot is, before the open ground around
## places, roads and rims is cut out of it.
func _high(p: Vector2, mood: float, blocks: float, crag: float) -> float:
	return maxf((_hill.get_noise_2dv(p) - 0.40 + 0.26 * mood) * 640.0, (_knob.get_noise_2dv(p) - 0.74 + 0.16 * mood) * 520.0) + blocks * 0.9 + minf(crag, 0.35) * 120.0


func high(p: Vector2, mood: float) -> float:
	return _high(p, mood, _block.get_noise_2dv(p) * 34.0 + _chip.get_noise_2dv(p) * 13.0, _crag.get_noise_2dv(p))


## How far inside the plateau a spot is that lies this far from the middle of the nearest canyon.
func inside(p: Vector2, far: float) -> float:
	return minf(far - 205.0 - 95.0 * _wide.get_noise_2dv(p) + _block.get_noise_2dv(p) * 34.0 + _chip.get_noise_2dv(p) * 13.0, 230.0)


## High ground stands back from every rim, so there is a way along it.
static func off_the_rim(within: float) -> float:
	return within * 2.1 - 380.0


## Nothing tall stands between your base and the canyon: below 0 there.
static func before_home(p: Vector2, home: Vector2) -> float:
	return ((p - home + Vector2(0, 640)) * Vector2(0.55, 1.0)).length() - 520.0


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
	var cells: int = shared["cells"]
	var even: float = EVEN.get(cells, 0.075)
	var done := PackedByteArray()
	done.resize(across * across)
	# Open even ground needs no small cells: the biggest squares that look the same come first
	var big: int = 8 if hidden > 1e8 else 4 if hidden > 1e6 else 1
	while big > 1:
		for y in range(BACK, BACK + cells - big + 1, big):
			for x in range(BACK, BACK + cells - big + 1, big):
				var here: int = y * across + x
				if done[here] == 1 or not _even(here, big, across, inside, light, worn, even):
					continue
				for v in big:
					for u in big:
						done[here + v * across + u] = 1
				var tile := PackedInt32Array()
				for corner: int in [here, here + big, here + big * across + big, here + big * across]:
					if known[corner] < 0:
						known[corner] = points.size()
						var p: Vector2 = from + Vector2(corner % across, corner / across) * step
						points.append(Vector3(p.x, top, p.y))
						colors.append(Color(light[corner] * 0.5, worn[corner], 1.0, 1.0))
						uvs.append(p)
					tile.append(known[corner])
				order.append_array([tile[0], tile[1], tile[2], tile[0], tile[2], tile[3]])
		big /= 2
	for y in range(BACK, BACK + cells):
		for x in range(BACK, BACK + cells):
			var here: int = y * across + x
			if done[here] == 1:
				continue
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
						points.append(Vector3(p.x, top, p.y))
						colors.append(Color(light[a] * 0.5, worn[a], clampf(inside[a] / 60.0, 0.0, 1.0), 1.0))
						uvs.append(p)
					ring.append(known[a])
				if (inside[a] > 0.0) != (inside[b] > 0.0):
					var share: float = inside[a] / (inside[a] - inside[b])
					var p: Vector2 = from + (Vector2(x, y) + (steps[k] as Vector2).lerp(steps[(k + 1) % 4], share)) * step
					var fall: Vector2 = -(_slope(inside, a, across).lerp(_slope(inside, b, across), share)).normalized()
					ring.append(points.size())
					points.append(Vector3(p.x, top - _broken(p, top), p.y))
					colors.append(Color(lerpf(light[a], light[b], share) * 0.5, lerpf(worn[a], worn[b], share), 0.0, 1.0))
					uvs.append(p)
					cuts.append([p, fall, inside[a] > 0.0])
			for k in range(1, ring.size() - 1):
				order.append_array([ring[0], ring[k], ring[k + 1]])
			if cuts.size() >= 2:
				var first: int = 0 if cuts[0][2] else 1
				for k in range(first, first + cuts.size(), 2):
					_wall(out, shared, cuts[k % cuts.size()], cuts[(k + 1) % cuts.size()], top, drop)


## How much of an edge has broken off there. Only high ground crumbles; the plateau's rim is where it is.
func _broken(at: Vector2, top: float) -> float:
	return 3.0 + 19.0 * absf(_chip.get_noise_2dv(at * 1.3)) if top > 0.0 else 0.0


## Whether a square of cells is all open ground whose light and dust can be read from its corners.
static func _even(here: int, big: int, across: int, inside: PackedFloat32Array, light: PackedFloat32Array, worn: PackedFloat32Array, even: float) -> bool:
	var b: int = here + big
	var c: int = here + big * across
	var d: int = c + big
	for v in big + 1:
		var low: float = float(v) / big
		for u in big + 1:
			var i: int = here + v * across + u
			if inside[i] < 60.0:
				return false
			var side: float = float(u) / big
			if absf(lerpf(lerpf(light[here], light[b], side), lerpf(light[c], light[d], side), low) - light[i]) > even * 2.0:
				return false
			if absf(lerpf(lerpf(worn[here], worn[b], side), lerpf(worn[c], worn[d], side), low) - worn[i]) > even * 3.0:
				return false
	return true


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
	var turned: float = 0.45 * signf(run.x * run.y)  # so the rock isn't stretched along slanting walls
	var frontal: bool = absf(facing.y) > absf(facing.x)
	var far: bool = int(shared["cells"]) < 16
	var rows: int = (3 if far else 4) if drop > 300.0 else 3 if top > 0.0 and int(shared["cells"]) >= 32 else 2
	var base: int = points.size()
	for one: Array in [a, b]:
		var p: Vector2 = one[0]
		var deep: float = drop
		if drop > 300.0:
			for bridge: Array in shared["bridges"]:
				var off: Vector2 = p - bridge[0]
				if absf(off.dot((bridge[1] as Vector2).orthogonal())) < 150.0:
					deep = minf(deep, lerpf(70.0, drop, smoothstep(30.0, 165.0, absf(off.dot(bridge[1])))))
		var bump: float = _chip.get_noise_2dv(p * 1.7)
		for row in rows:
			var share: float = [0.0, 0.2, 0.55, 1.0][row] if rows == 4 else row / (rows - 1.0)
			var lean: float = [0.0, 16.0 + 14.0 * bump, 58.0 + 26.0 * bump, 125.0][row] * minf(1.0, deep / 400.0) if rows == 4 else 9.0 * row
			if rows == 3 and drop > 300.0:  # the same, plainer, for far land
				share = [0.0, 0.32, 1.0][row]
				lean = [0.0, 30.0 + 18.0 * bump, 125.0][row] * minf(1.0, deep / 400.0)
			elif rows == 3:  # high ground stands on its own rubble: steep above, spilling out below
				share = [0.0, 0.52 + 0.16 * bump, 1.0][row]
				lean = [0.0, 8.0 + 10.0 * bump, 34.0 + 26.0 * _crag.get_noise_2dv(p * 1.9)][row]
			var foot: Vector2 = p + (one[1] as Vector2) * lean
			points.append(Vector3(foot.x, top - deep * share - (_broken(p, top) if row == 0 else 0.0), foot.y))
			colors.append(Color(lit * 0.5, clampf(deep * share / 90.0, 0.0, 1.0), 1.0 if drop > 300.0 else 1.0 - share, 0.0))
			uvs.append(Vector2(foot.x + foot.y * turned if frontal else foot.y + foot.x * turned, top - deep * share))
	for row in rows - 1:
		var k: int = base + row
		order.append_array([k, k + rows, k + 1, k + 1, k + rows, k + rows + 1])


## Rocks and craters on open ground: [spot, kind, size].
func _scatter(out: Dictionary, shared: Dictionary, at: Vector2i, rim: PackedFloat32Array, mesa: PackedFloat32Array, worn: PackedFloat32Array, craters: float) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(at * 17 + Vector2i(3, 5))
	for k in 11:
		var spot := Vector2(luck.randf(), luck.randf())
		var kind: int = [0, 1, 1, 2, 3, 1][luck.randi() % 6]
		if luck.randf() < craters:
			kind = 2
		var size: float = luck.randf_range(130, 210) if kind != 2 else luck.randf_range(210, 330)
		var i: int = (BACK + int(spot.y * int(shared["cells"]))) * int(shared["across"]) + BACK + int(spot.x * int(shared["cells"]))
		if rim[i] > size * 0.55 and mesa[i] < -size * 0.3 and worn[i] <= 0.0:
			(out["rocks"] as Array).append([(Vector2(at) + spot) * PIECE, kind, size])
	# What broke off the high ground lies at its foot
	if int(shared["cells"]) < 32:
		return
	for k in 120:
		var spot := Vector2(luck.randf(), luck.randf())
		var i: int = (BACK + int(spot.y * int(shared["cells"]))) * int(shared["across"]) + BACK + int(spot.x * int(shared["cells"]))
		if mesa[i] > -58.0 and mesa[i] < -14.0 and rim[i] > 60.0 and worn[i] <= 0.0:
			(out["rocks"] as Array).append([(Vector2(at) + spot) * PIECE, luck.randi() % 2, luck.randf_range(55, 130)])
