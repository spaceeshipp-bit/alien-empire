extends RefCounted
## The roads: around every canyon where the rules' marches bend, over every bridge, and from each place
## to its neighbor nearer to those. They wind as the land does, fork and run into each other, and never cross square. Each block of land works out its own when it comes into sight, so a
## world of any size has roads and none of them wait in memory.

const Plan := preload("res://game/region/land_plan.gd")
const Forts := preload("res://game/region/forts.gd")

const BLOCK := 4096.0
const FAR := 3300.0  # the longest road from one place to the next
const PART := 900.0
const CORNER := 1.036  # how far out marches turn around a canyon (client/empire/roads.gd)
const EDGE := 256.0
const KEPT := 90  # blocks
const OPEN := 62.0  # the ground beside a road that nothing covers
const NEST := 175.0  # a road passes this far from a nest's middle

## What a road does where it starts or ends: goes on in its next part, spreads before a gate, runs into another
## road, or is lost at a place that has no gate.
enum End { ON, GATE, MERGE, LOST }

var plan: Plan
## Callable(Rect2) -> Array of [spot, id, width if it has gates, else 0] of the places that roads lead to.
var places_in: Callable
## Callable(Rect2) -> Array of the spots where nests stand. Roads pass beside them.
var nests_in: Callable
## The great roads: {"from", "to", "ring": of which canyon, or -1, "bridge", "joins": whether it ends in a ring, "path", "parts"},
## the last two once known.
var _trunks: Array = []
var _blocks: Dictionary = {}


func _init(new_plan: Plan, places: Callable, nests: Callable = func(_around: Rect2) -> Array: return []) -> void:
	plan = new_plan
	places_in = places
	nests_in = nests
	for i in plan.canyons.size():
		for k in 12:
			_trunks.append({"from": _corner(i, k), "to": _corner(i, k + 1), "ring": i, "k": k})
	for bridge: Array in plan.bridges:
		var which: int = plan._ring_at(bridge[0])
		var inner: Vector2 = bridge[0] - bridge[1] * Plan.BRIDGE
		var outer: Vector2 = plan.canyons[which][0] + bridge[1] * (float(plan.canyons[which][1]) * CORNER + EDGE)
		_trunks.append({"from": inner, "to": outer, "ring": -1, "bridge": bridge, "of": which})
		var goal: Vector2 = plan.canyons[which][0]
		var joins: int = -1
		if which == 0 and plan.canyons.size() > 1:  # on to the nearest corner around a citadel's canyon
			goal = _corner(1, 0)
			joins = 1
			for i in range(1, plan.canyons.size()):
				for k in 12:
					if inner.distance_to(_corner(i, k)) < inner.distance_to(goal):
						goal = _corner(i, k)
						joins = i
		elif not plan.halls.is_empty():
			for center: Vector2 in plan.halls:
				if inner.distance_to(center) < inner.distance_to(goal) + 1.0:
					goal = center
		_trunks.append({"from": inner, "to": goal, "ring": -1, "joins": joins, "out": -bridge[1]})


func _corner(canyon: int, k: int) -> Vector2:
	return plan.canyons[canyon][0] + Vector2.from_angle(TAU * k / 12.0) * (float(plan.canyons[canyon][1]) * CORNER + EDGE)


static func blocks(around: Rect2) -> Array:
	var out: Array = []
	for y in range(floori(around.position.y / BLOCK), floori(around.end.y / BLOCK) + 1):
		for x in range(floori(around.position.x / BLOCK), floori(around.end.x / BLOCK) + 1):
			out.append(Vector2i(x, y))
	return out


## Every road that starts in this block: [points, what its start does, what its end does].
func roads_of(block: Vector2i) -> Array:
	if _blocks.has(block):
		return _blocks[block]
	var out: Array = []
	var here := Rect2(Vector2(block) * BLOCK, Vector2.ONE * BLOCK)
	for trunk: Dictionary in _trunks:
		if not here.grow(1500.0).intersects(Rect2(trunk["from"], Vector2.ZERO).expand(trunk["to"])):
			continue
		_know(trunk)
		for part: Array in trunk["parts"]:
			if here.has_point(part[0][0]):
				out.append(part)
	for place: Array in places_in.call(here):
		for goal: Array in _goals(place[0], place[1]):
			_lead(out, place, goal)
	_blocks[block] = out
	if _blocks.size() > KEPT:
		_blocks.erase(_blocks.keys()[0])
	return out


## A road from a place to its goal. Into a great road it runs at a slant, and some fork before it, one arm each way.
func _lead(out: Array, place: Array, goal: Array) -> void:
	var start: End = End.GATE if place[2] > 0.0 else End.LOST
	if not goal[2]:
		var way: PackedVector2Array = _past(_outside(between(PackedVector2Array([place[0], goal[0]]), place[2], goal[1]), place[2], goal[1]))
		out.append([_worn(way) if _kinked(way) else way, start, End.GATE if goal[1] > 0.0 else End.LOST])
		return
	var luck: int = hash(place[1])
	var side: float = 1.0 if luck % 2 == 0 else -1.0
	var far: float = place[0].distance_to(goal[0])
	var trunk: Dictionary = _nearest(goal[0])
	var by: float = clampf(far * 0.6, 160.0 + float(place[2]) * 1.2, 760.0)  # its gate may be close to the great road
	var fork: bool = luck % 5 < 3
	if plan.bridge_near(goal[0]) < 1100.0:  # the way over the bridge forks there already
		by = 900.0
		fork = false
	var join: Array = _join(trunk, goal[0], side * by)
	if start == End.LOST and place[0].distance_to(join[0]) < 260.0:
		return  # it stands beside the road already
	var road := PackedVector2Array()
	var fits: bool = false
	for more: float in [0.0, 300.0, 600.0]:  # a gate right by the great road needs room to turn into it
		for way: float in [side, -side]:
			join = _join(trunk, goal[0], way * (by + more))
			road = _past(_outside(_arrive(between(PackedVector2Array([place[0], join[0]]), place[2], 0.0), join[1], 460.0), place[2], 0.0))
			fits = _runs_in(road, join[1]) and (road.size() > 7 or not _kinked(road))
			if fits:
				side = way
				by += more
				break
		if fits:
			break
	if _kinked(road):
		road = _worn(road)
	out.append([road, start, End.MERGE])
	if fork and road.size() > 16:
		var at: int = int(road.size() * (0.45 + 0.02 * (luck % 7)))
		join = _join(trunk, goal[0], -side * by)
		var arm: PackedVector2Array = _past(_arrive(_leave(plan.way(PackedVector2Array([road[at], join[0]])), road[at + 1] - road[at - 1], 300.0), join[1], 460.0))
		if _runs_in(arm, join[1]) and not _kinked(arm):
			out.append([arm, End.MERGE, End.MERGE])


## The way along these points. Where it starts or ends in a base this wide, it goes through the gate nearest that way.
func between(points: PackedVector2Array, from_wide: float, to_wide: float) -> PackedVector2Array:
	var outside: PackedVector2Array = points.duplicate()
	if from_wide > 0.0:
		outside[0] = Forts.way_out(points[0], from_wide, points[1])
	if to_wide > 0.0:
		outside[-1] = Forts.way_out(points[-1], to_wide, points[-2])
	var out: PackedVector2Array = plan.way(outside)
	if from_wide > 0.0:
		out = _leave(out, outside[0] - points[0], 380.0)
	if to_wide > 0.0:
		out = _arrive(out, points[-1] - outside[-1], 380.0)
	out = _worn(out)
	if from_wide > 0.0:
		out.insert(0, points[0])
	if to_wide > 0.0:
		out.append(points[-1])
	return out


## Whether a road comes in along the one it runs into.
static func _runs_in(road: PackedVector2Array, way: Vector2) -> bool:
	return (road[-1] - road[-2]).normalized().dot(way.normalized()) > 0.85


static func _kinked(road: PackedVector2Array) -> bool:
	for i in range(1, road.size() - 1):
		if absf((road[i] - road[i - 1]).angle_to(road[i + 1] - road[i])) > 0.8:
			return true
	return false


## Wears down what sharp turns are left.
static func _worn(road: PackedVector2Array) -> PackedVector2Array:
	for turn in 8:
		for i in range(1, road.size() - 1):
			if absf((road[i] - road[i - 1]).angle_to(road[i + 1] - road[i])) > 0.4:
				road[i] = (road[i - 1] + road[i] * 2.0 + road[i + 1]) / 4.0
	return road


## Swings a road past the nests it would run under, on the side it already leans to unless the depths are there.
func _past(road: PackedVector2Array) -> PackedVector2Array:
	var box := Rect2(road[0], Vector2.ZERO)
	for p: Vector2 in road:
		box = box.expand(p)
	var nests: Array = nests_in.call(box.grow(NEST))
	for turn in nests.size() * 2:  # a bend may bring another bit of the road close: once more around
		var nest: Vector2 = nests[turn % nests.size()]
		var i: int = 0
		for k in road.size():
			if road[k].distance_squared_to(nest) < road[i].distance_squared_to(nest):
				i = k
		var off: Vector2 = road[i] - nest
		if off.length() >= (NEST if turn < nests.size() else NEST * 0.69) or i < 3 or i > road.size() - 4:
			continue
		var across: Vector2 = (road[i + 1] - road[i - 1]).normalized().orthogonal()
		var side: float = 1.0 if off.dot(across) >= 0.0 else -1.0
		var best := PackedVector2Array()
		for one: Array in [[side, NEST], [-side, NEST], [side, NEST * 0.7], [-side, NEST * 0.7]]:  # a little closer where the land is narrow
			var by: Vector2 = across * (float(one[0]) * float(one[1]) - off.dot(across))
			var long: float = 260.0 + by.length() * 2.2
			var bent: PackedVector2Array = road.duplicate()
			for step: int in [-1, 1]:
				var room: float = 0.0  # its ends stay where they are
				var k: int = i
				while k + step >= 0 and k + step < road.size() and room < long:
					room += road[k].distance_to(road[k + step])
					k += step
				var gone: float = 0.0
				k = i
				while k >= 0 and k < road.size() and gone < room:
					bent[k] = road[k] + by * (0.5 + 0.5 * cos(PI * gone / room))
					if k + step < 0 or k + step >= road.size():
						break
					gone += road[k].distance_to(road[k + step])
					k += step
			if plan.on_bridge(bent[i]) or plan.edge_near(bent[i], 200.0)[1] >= 60.0:
				best = bent
				break
		if not best.is_empty():
			road = _worn(best)
	return road


## The same without the ends that lie in the bases, but for the bit under the gate.
static func _outside(road: PackedVector2Array, from_wide: float, to_wide: float) -> PackedVector2Array:
	if from_wide > 0.0:
		road[0] = road[1] + (road[0] - road[1]).normalized() * from_wide * 0.13
	if to_wide > 0.0:
		road[-1] = road[-2] + (road[-1] - road[-2]).normalized() * to_wide * 0.13
	return road


## Bends the first stretch of a road so that it sets out in this direction.
static func _leave(road: PackedVector2Array, way: Vector2, long: float) -> PackedVector2Array:
	var last: int = 0
	var gone: float = 0.0
	while last < road.size() - 2 and gone < long:
		gone += road[last].distance_to(road[last + 1])
		last += 1
	if last < 2:
		return road
	var a: Vector2 = road[0]
	var d: Vector2 = road[last]
	var on: Vector2 = (road[last + 1] - road[last - 1]).normalized()
	# The more it has to turn, the wider it swings
	var pull: float = a.distance_to(d) * (0.4 + 0.15 * (1.0 - way.normalized().dot(on)))
	var out := PackedVector2Array()
	var steps: int = last * 2
	for i in steps:
		out.append(a.bezier_interpolate(a + way.normalized() * pull, d - on * pull, d, float(i) / steps))
	out.append_array(road.slice(last))
	return _worn(out)


## The same for how it comes in.
static func _arrive(road: PackedVector2Array, way: Vector2, long: float) -> PackedVector2Array:
	road.reverse()
	road = _leave(road, -way, long)
	road.reverse()
	return road


## Works out how a great road runs.
func _know(trunk: Dictionary) -> void:
	if trunk.has("path"):
		return
	var path: PackedVector2Array
	trunk["parts"] = []
	if trunk.has("bridge"):  # past the bridge it forks, one arm each way around the canyon
		var over: Array = trunk["bridge"]
		var bank: Vector2 = over[0] + over[1] * Plan.BRIDGE * 0.6
		path = plan.way(PackedVector2Array([trunk["from"], bank]), true)
		var ring: Dictionary = _nearest(bank, trunk["of"])
		var far: float = _join(ring, bank, 0.0)[0].distance_to(bank)
		for side: float in [-1.0, 1.0]:
			var join: Array = _join(ring, bank, side * (420.0 + far * 0.7))
			var arm: PackedVector2Array = plan.way(PackedVector2Array([bank, join[0]]))
			trunk["parts"].append([_past(_arrive(_leave(arm, over[1], 300.0), join[1], 300.0)), End.ON, End.MERGE])
	elif int(trunk.get("joins", -1)) >= 0:
		var join: Array = _join(_nearest(trunk["to"], trunk["joins"]), trunk["to"], 520.0)
		path = _arrive(plan.way(PackedVector2Array([trunk["from"], join[0]])), join[1], 600.0)
	else:
		path = plan.way(PackedVector2Array([trunk["from"], trunk["to"]]), true)
		if trunk["ring"] >= 0:  # no kinks at the corners
			var turn := Vector2.from_angle(TAU * trunk["k"] / 12.0).orthogonal() * -1.0
			path = _arrive(_leave(path, turn, 700.0), turn.rotated(TAU / 12.0), 700.0)
	if trunk.has("out"):
		path = _leave(path, trunk["out"], 420.0)
	path = _past(_worn(path))
	trunk["path"] = path
	var each: int = int(PART / 40.0)
	for i in range(0, path.size() - 1, each):
		var last: int = mini(i + each, path.size() - 1)
		trunk["parts"].append([path.slice(i, last + 1), End.ON, End.MERGE if last == path.size() - 1 and int(trunk.get("joins", -1)) >= 0 else End.ON])


## The great road nearest to a spot, other than bridges; of one canyon's ring if that's given.
func _nearest(at: Vector2, ring: int = -1) -> Dictionary:
	var out: Dictionary = {}
	var best: float = INF
	for trunk: Dictionary in _trunks:
		if trunk.has("bridge") or ring >= 0 and trunk["ring"] != ring:
			continue
		var far: float = Geometry2D.get_closest_point_to_segment(at, trunk["from"], trunk["to"]).distance_squared_to(at)
		if far < best:
			best = far
			out = trunk
	return out


## A spot on a great road, this far along it from where it's nearest to at, and which way it runs there, seen from at.
func _join(trunk: Dictionary, at: Vector2, along: float) -> Array:
	_know(trunk)
	var path: PackedVector2Array = trunk["path"]
	var i: int = 0
	for k in path.size():
		if path[k].distance_squared_to(at) < path[i].distance_squared_to(at):
			i = k
	var step: int = 1 if along >= 0.0 else -1
	var left: float = absf(along)
	while left > 0.0:
		if i + step <= 0 or i + step >= path.size() - 1:
			if trunk["ring"] < 0:
				break
			# On around the canyon
			trunk = _trunks[trunk["ring"] * 12 + posmod(trunk["k"] + step, 12)]
			_know(trunk)
			path = trunk["path"]
			i = 0 if step > 0 else path.size() - 1
		left -= path[i].distance_to(path[i + step])
		i += step
	return [path[i], (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]) * step]


## Where the roads from a place lead, as [spot, width of its gates' ring, whether that is a great road]: the neighbor on the way to the great roads, or those themselves.
func _goals(at: Vector2, id: String) -> Array:
	var trunk: Vector2 = _trunk_near(at)
	var mine: float = at.distance_to(trunk)
	if mine < 200.0:
		return []
	var near: Array = []  # [distance, spot, width of its gates' ring]
	for other: Array in places_in.call(Rect2(at, Vector2.ZERO).grow(FAR)):
		var far: float = at.distance_to(other[0])
		if other[1] != id and far < FAR and (other[0] as Vector2).distance_to(_trunk_near(other[0])) < mine and not plan.crosses(at, other[0]) and not _over_a_trunk(at, other[0]):
			near.append([far, other[0], other[2], false])
	if mine < FAR * 1.4 and not plan.crosses(at, trunk):
		near.append([mine, trunk, 0.0, true])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = near.slice(0, 1).map(func(one: Array) -> Array: return one.slice(1))
	if near.size() > 1 and hash(id) % 3 == 0:
		var turn: float = absf(((near[0][1] as Vector2) - at).angle_to((near[1][1] as Vector2) - at))
		if turn > 0.7:  # a second one, if it leads somewhere else
			out.append(near[1].slice(1))
	return out


## How far a spot is from the great roads, up to a distance. Nests make way for those first (region_view.gd), then the roads for the nests.
func off_trunks(at: Vector2, most: float) -> float:
	var out: float = most * most
	for trunk: Dictionary in _trunks:
		if Rect2(trunk["from"], Vector2.ZERO).expand(trunk["to"]).grow(1500.0).has_point(at):
			_know(trunk)
			for part: Array in trunk["parts"]:
				for p: Vector2 in part[0]:
					out = minf(out, p.distance_squared_to(at))
	return sqrt(out)


## Whether a great road runs between two places: then both have their road into it, and none across.
func _over_a_trunk(a: Vector2, b: Vector2) -> bool:
	return _trunks.any(func(trunk: Dictionary) -> bool: return Geometry2D.segment_intersects_segment(a, b, trunk["from"], trunk["to"]) != null)


func _trunk_near(at: Vector2) -> Vector2:
	var out := Vector2.INF
	for trunk: Dictionary in _trunks:
		var here: Vector2 = Geometry2D.get_closest_point_to_segment(at, trunk["from"], trunk["to"])
		if here.distance_squared_to(at) < out.distance_squared_to(at):
			out = here
	return out


## The open ground the roads need in a stretch of land: Vector3(x, y, room).
func busy(around: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for block: Vector2i in blocks(around.grow(FAR)):
		for one: Array in roads_of(block):
			var road: PackedVector2Array = one[0]
			for i in range(0, road.size(), 3):
				if around.has_point(road[i]) and not plan.on_bridge(road[i]):
					out.append(Vector3(road[i].x, road[i].y, OPEN))
	return out
