extends RefCounted
## The ways across the map (D-050, D-051). Round canyons divide it into lands:
## a large one around the middle land, and in it a small one around each of the two
## citadels. Only land bridges cross a canyon, so many marches bend around.
##
## The rule for blocking: whoever camps on a bridge holds it. Marches that aren't
## on the holder's side can't set out across it; they take another bridge, or get
## "no_way" if none is open. It closes nothing else: a march already under way
## passes, scouts and homebound marches always pass, and the camp itself can be
## attacked from both sides. So nobody is ever trapped, and a block lasts only as
## long as the camp.
##
## The network is a few corner points around each canyon and both ends of every
## bridge. Points here are in hundredths of a tile. e is the empire.

const Fight := preload("res://empire/fight.gd")
const FAR := 1 << 40
## Twelve directions, x1000: enough corners that a straight line between two neighbors clears the canyon.
const DIRS: Array = [[1000, 0], [866, 500], [500, 866], [0, 1000], [-500, 866], [-866, 500], [-1000, 0], [-866, -500], [-500, -866], [0, -1000], [500, -866], [866, -500]]
const EDGE := 200  # corners and bridge ends stand this far from the canyon
const CORNER := 1036  # x1000: corners stand further out, 1/cos(15 degrees), so the line from one to the next misses the canyon
## Lands: inside each small canyon has its canyon's number (1, 2), the middle is 0 and the outer land -1.
const MIDDLE := 0
const OUTER := -1


static func _canyons(e: RefCounted) -> Array:
	return e._c["map"]["canyons"]


static func _out(canyon: Dictionary, dir: int, radius: int) -> Array:
	return [int(canyon["x"]) * 100 + int(DIRS[dir][0]) * radius / 1000, int(canyon["y"]) * 100 + int(DIRS[dir][1]) * radius / 1000]


static func _length(a: Array, b: Array) -> int:
	var dx: int = int(a[0]) - int(b[0])
	var dy: int = int(a[1]) - int(b[1])
	return Fight.isqrt(dx * dx + dy * dy)


## The tile in a direction from a canyon's center, `radius` tiles out.
static func spot(canyon: Dictionary, dir: int, radius: int) -> Array:
	var p: Array = _out(canyon, dir, radius * 100)
	return [(int(p[0]) + 50) / 100, (int(p[1]) + 50) / 100]


static func _away(canyon: Dictionary, tile: Array) -> int:
	return _length([int(tile[0]) * 100, int(tile[1]) * 100], [int(canyon["x"]) * 100, int(canyon["y"]) * 100])


static func land(e: RefCounted, tile: Array) -> int:
	var canyons: Array = _canyons(e)
	for i in range(1, canyons.size()):
		if _away(canyons[i], tile) < int(canyons[i]["radius"]) * 100:
			return i
	return MIDDLE if _away(canyons[0], tile) < int(canyons[0]["radius"]) * 100 else OUTER


## The build prompt's rings: 0 the inner land around either citadel, 1 the middle, 2 the outer.
static func ring(e: RefCounted, tile: Array) -> int:
	var at: int = land(e, tile)
	return 2 if at == OUTER else (1 if at == MIDDLE else 0)


## Whether a tile is ground to stand on: on the round land, and not within `clear` tiles of a canyon or the edge.
static func is_ground(e: RefCounted, tile: Array, clear: int = 1) -> bool:
	var map: Dictionary = e._c["map"]
	if _away({"x": int(map["width"]) / 2, "y": int(map["height"]) / 2}, tile) > (int(map["land_radius"]) - clear + 1) * 100:
		return false
	for canyon: Dictionary in _canyons(e):
		if absi(_away(canyon, tile) - int(canyon["radius"]) * 100) < clear * 100 + 50:
			return false
	return true


## The network, built once: "bridges" ({"id", "x", "y", "between": two rings, "ends": its first point}), "points", the "lands" they're in, and "steps", the
## length of the straight way between two points or FAR.
static func net(e: RefCounted) -> Dictionary:
	if not e._roads.is_empty():
		return e._roads
	var points: Array = []
	var lands: Array = []
	var bridges: Array = []
	var canyons: Array = _canyons(e)
	for i in canyons.size():
		var outside: int = OUTER if i == 0 else MIDDLE
		var inside: int = MIDDLE if i == 0 else i
		var radius: int = int(canyons[i]["radius"]) * 100
		for dir in DIRS.size():
			points.append(_out(canyons[i], dir, radius * CORNER / 1000 + EDGE))
			lands.append(outside)
		for dir: int in canyons[i]["bridges"]:
			var at: Array = spot(canyons[i], dir, canyons[i]["radius"])
			bridges.append({"id": "bridge%d" % (bridges.size() + 1), "x": at[0], "y": at[1], "between": [1, 2] if i == 0 else [0, 1], "ends": points.size()})
			points.append(_out(canyons[i], dir, radius - EDGE))
			lands.append(inside)
			points.append(_out(canyons[i], dir, radius + EDGE))
			lands.append(outside)
	var steps: Array = []
	for i in points.size():
		var row := PackedInt64Array()
		row.resize(points.size())
		for j in points.size():
			row[j] = FAR
			if i != j and lands[i] == lands[j] and _clear(e, points[i], points[j], lands[i]):
				row[j] = _length(points[i], points[j])
		steps.append(row)
	e._roads = {"bridges": bridges, "points": points, "lands": lands, "steps": steps}
	return e._roads


static func bridge_at(e: RefCounted, tile: Array) -> int:
	var all: Array = net(e)["bridges"]
	for i in all.size():
		if int(all[i]["x"]) == int(tile[0]) and int(all[i]["y"]) == int(tile[1]):
			return i
	return -1


## Who holds each bridge: the owner of the camp on it, or "".
static func holders(e: RefCounted) -> Array:
	var out: Array = []
	for bridge: Dictionary in net(e)["bridges"]:
		var at: String = e._site_at([bridge["x"], bridge["y"]])
		out.append(e._site(at)["owner"] if at != "" else "")
	return out


## The bridges someone can't set out across.
static func closed_to(e: RefCounted, who: String) -> Array:
	var out: Array = []
	var held: Array = holders(e)
	for i in held.size():
		if held[i] != "" and not e._friends(who, held[i]):
			out.append(i)
	return out


## Whether the straight line between two points of one land stays in it, clear of the canyons that land surrounds.
static func _clear(e: RefCounted, a: Array, b: Array, at: int) -> bool:
	var canyons: Array = _canyons(e)
	match at:
		OUTER:
			return _clears(canyons[0], a, b)
		MIDDLE:
			for i in range(1, canyons.size()):
				if not _clears(canyons[i], a, b):
					return false
	return true


static func _clears(canyon: Dictionary, a: Array, b: Array) -> bool:
	var radius: int = int(canyon["radius"]) * 100
	var ax: int = int(a[0]) - int(canyon["x"]) * 100
	var ay: int = int(a[1]) - int(canyon["y"]) * 100
	var dx: int = int(b[0]) - int(a[0])
	var dy: int = int(b[1]) - int(a[1])
	var whole: int = dx * dx + dy * dy
	if whole == 0:
		return true
	var along: int = clampi(-(ax * dx + ay * dy) * 1000 / whole, 0, 1000)
	var px: int = ax + dx * along / 1000
	var py: int = ay + dy * along / 1000
	return px * px + py * py >= radius * radius


## The points of the network one can walk straight to from here: {point: distance}.
static func _links(e: RefCounted, at: Array, tile: Array) -> Dictionary:
	var all: Dictionary = net(e)
	var on: int = bridge_at(e, tile)
	if on >= 0:
		var end: int = all["bridges"][on]["ends"]
		return {end: EDGE, end + 1: EDGE}
	var here: int = land(e, tile)
	var out: Dictionary = {}
	for i in (all["points"] as Array).size():
		if all["lands"][i] == here and _clear(e, at, all["points"][i], here):
			out[i] = _length(at, all["points"][i])
	return out


## The shortest way between two tiles with some bridges closed: {"length" (tiles x100), "path": [[x, y], ...] in thousandths of a tile, ends included}, or
## {} if there's none.
static func way(e: RefCounted, from: Array, to: Array, closed: Array) -> Dictionary:
	var a: Array = [int(from[0]) * 100, int(from[1]) * 100]
	var b: Array = [int(to[0]) * 100, int(to[1]) * 100]
	var here: int = land(e, from)
	if from == to or (here == land(e, to) and bridge_at(e, from) < 0 and bridge_at(e, to) < 0 and _clear(e, a, b, here)):
		return {"length": _length(a, b), "path": [_thousandths(a), _thousandths(b)]}
	# Dijkstra from the target, so that following "next" from the start gives the path in order.
	var all: Dictionary = net(e)
	var points: Array = all["points"]
	var n: int = points.size()
	var over: Dictionary = {}  # an open bridge's two ends
	for i in (all["bridges"] as Array).size():
		if not closed.has(i):
			var end: int = all["bridges"][i]["ends"]
			over[end] = end + 1
			over[end + 1] = end
	var far := PackedInt64Array()
	far.resize(n)
	far.fill(FAR)
	var next := PackedInt32Array()
	next.resize(n)
	next.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	var ends: Dictionary = _links(e, b, to)
	for i: int in ends:
		far[i] = ends[i]
	while true:
		var near: int = -1
		for i in n:
			if done[i] == 0 and far[i] < FAR and (near < 0 or far[i] < far[near]):
				near = i
		if near < 0:
			break
		done[near] = 1
		var row: PackedInt64Array = all["steps"][near]
		for i in n:
			if far[near] + row[i] < far[i]:
				far[i] = far[near] + row[i]
				next[i] = near
		if over.has(near) and far[near] + 2 * EDGE < far[over[near]]:
			far[over[near]] = far[near] + 2 * EDGE
			next[over[near]] = near
	var starts: Dictionary = _links(e, a, from)
	var first: int = -1
	for i: int in starts:
		if far[i] < FAR and (first < 0 or int(starts[i]) + far[i] < int(starts[first]) + far[first]):
			first = i
	if first < 0:
		return {}
	var length: int = int(starts[first]) + far[first]
	var path: Array = [_thousandths(a)]
	while first >= 0:
		path.append(_thousandths(points[first]))
		first = next[first]
	path.append(_thousandths(b))
	return {"length": length, "path": path}


static func _thousandths(p: Array) -> Array:
	return [int(p[0]) * 10, int(p[1]) * 10]


## The point `done` of `whole` along a path.
static func along(path: Array, done: int, whole: int) -> Array:
	var total: int = 0
	for i in range(1, path.size()):
		total += _length(path[i - 1], path[i])
	var left: int = total * done / maxi(whole, 1)
	for i in range(1, path.size()):
		var a: Array = path[i - 1]
		var b: Array = path[i]
		var step: int = _length(a, b)
		if left <= step and step > 0:
			return [int(a[0]) + (int(b[0]) - int(a[0])) * left / step, int(a[1]) + (int(b[1]) - int(a[1])) * left / step]
		left -= step
	return (path[-1] as Array).duplicate()
