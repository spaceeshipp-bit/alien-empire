extends RefCounted
## The roads: around every canyon where the rules' marches bend, over every bridge, and from each place
## to its neighbor nearer to those. Each block of land works out its own when it comes into sight, so a
## world of any size has roads and none of them wait in memory.

const Plan := preload("res://game/region/land_plan.gd")
const Forts := preload("res://game/region/forts.gd")

const BLOCK := 4096.0
const FAR := 3300.0  # the longest road from one place to the next
const PART := 900.0
const CORNER := 1.036  # how far out marches turn around a canyon (client/empire/roads.gd)
const EDGE := 256.0
const KEPT := 90  # blocks

var plan: Plan
## Callable(Rect2) -> Array of [spot, id, width if it has gates, else 0] of the places that roads lead to.
var places_in: Callable
var _trunks: Array = []  # [from, to, its parts once known]
var _blocks: Dictionary = {}


func _init(new_plan: Plan, places: Callable) -> void:
	plan = new_plan
	places_in = places
	for i in plan.canyons.size():
		for k in 12:
			_trunks.append([_corner(i, k), _corner(i, k + 1), []])
	for bridge: Array in plan.bridges:
		var which: int = plan._ring_at(bridge[0])
		var inner: Vector2 = bridge[0] - bridge[1] * Plan.BRIDGE
		var outer: Vector2 = plan.canyons[which][0] + bridge[1] * (float(plan.canyons[which][1]) * CORNER + EDGE)
		_trunks.append([inner, outer, []])
		var goal: Vector2 = plan.canyons[which][0]
		if which == 0 and plan.canyons.size() > 1:  # on to the nearest corner around a citadel's canyon
			goal = _corner(1, 0)
			for i in range(1, plan.canyons.size()):
				for k in 12:
					if inner.distance_to(_corner(i, k)) < inner.distance_to(goal):
						goal = _corner(i, k)
		elif not plan.halls.is_empty():
			for center: Vector2 in plan.halls:
				if inner.distance_to(center) < inner.distance_to(goal) + 1.0:
					goal = center
		_trunks.append([inner, goal, []])


func _corner(canyon: int, k: int) -> Vector2:
	return plan.canyons[canyon][0] + Vector2.from_angle(TAU * k / 12.0) * (float(plan.canyons[canyon][1]) * CORNER + EDGE)


static func blocks(around: Rect2) -> Array:
	var out: Array = []
	for y in range(floori(around.position.y / BLOCK), floori(around.end.y / BLOCK) + 1):
		for x in range(floori(around.position.x / BLOCK), floori(around.end.x / BLOCK) + 1):
			out.append(Vector2i(x, y))
	return out


## Arrays of points: every road that starts in this block.
func roads_of(block: Vector2i) -> Array:
	if _blocks.has(block):
		return _blocks[block]
	var out: Array = []
	var here := Rect2(Vector2(block) * BLOCK, Vector2.ONE * BLOCK)
	for trunk: Array in _trunks:
		if not here.grow(1500.0).intersects(Rect2(trunk[0], Vector2.ZERO).expand(trunk[1])):
			continue
		if (trunk[2] as Array).is_empty():
			trunk[2] = _parts(plan.way(PackedVector2Array([trunk[0], trunk[1]])))
		for part: PackedVector2Array in trunk[2]:
			if here.has_point(part[0]):
				out.append(part)
	for place: Array in places_in.call(here):
		for goal: Array in _goals(place[0], place[1]):
			out.append(between(PackedVector2Array([place[0], goal[0]]), place[2], goal[1]))
	_blocks[block] = out
	if _blocks.size() > KEPT:
		_blocks.erase(_blocks.keys()[0])
	return out


## The way along these points. Where it starts or ends in a base this wide, it goes through the gate nearest that way.
func between(points: PackedVector2Array, from_wide: float, to_wide: float) -> PackedVector2Array:
	var outside: PackedVector2Array = points.duplicate()
	if from_wide > 0.0:
		outside[0] = Forts.way_out(points[0], from_wide, points[1])
	if to_wide > 0.0:
		outside[-1] = Forts.way_out(points[-1], to_wide, points[-2])
	var out: PackedVector2Array = plan.way(outside)
	if from_wide > 0.0:
		out.insert(0, points[0])
	if to_wide > 0.0:
		out.append(points[-1])
	return out


static func _parts(road: PackedVector2Array) -> Array:
	var out: Array = []
	var each: int = int(PART / 40.0)
	for i in range(0, road.size() - 1, each):
		out.append(road.slice(i, mini(i + each + 1, road.size())))
	return out


## Where the roads from a place lead, as [spot, width of its gates' ring]: the neighbor on the way to the great roads, or those themselves.
func _goals(at: Vector2, id: String) -> Array:
	var trunk: Vector2 = _trunk_near(at)
	var mine: float = at.distance_to(trunk)
	if mine < 200.0:
		return []
	var near: Array = []  # [distance, spot, width of its gates' ring]
	for other: Array in places_in.call(Rect2(at, Vector2.ZERO).grow(FAR)):
		var far: float = at.distance_to(other[0])
		if other[1] != id and far < FAR and (other[0] as Vector2).distance_to(_trunk_near(other[0])) < mine and not plan.crosses(at, other[0]):
			near.append([far, other[0], other[2]])
	if mine < FAR * 1.4 and not plan.crosses(at, trunk):
		near.append([mine, trunk, 0.0])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = near.slice(0, 1).map(func(one: Array) -> Array: return one.slice(1))
	if near.size() > 1 and hash(id) % 3 == 0:
		var turn: float = absf(((near[0][1] as Vector2) - at).angle_to((near[1][1] as Vector2) - at))
		if turn > 0.7:  # a second one, if it leads somewhere else
			out.append(near[1].slice(1))
	return out


func _trunk_near(at: Vector2) -> Vector2:
	var out := Vector2.INF
	for trunk: Array in _trunks:
		var here: Vector2 = Geometry2D.get_closest_point_to_segment(at, trunk[0], trunk[1])
		if here.distance_squared_to(at) < out.distance_squared_to(at):
			out = here
	return out


## The open ground the roads need in a stretch of land: Vector3(x, y, room).
func busy(around: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for block: Vector2i in blocks(around.grow(FAR)):
		for road: PackedVector2Array in roads_of(block):
			for i in range(0, road.size(), 3):
				if around.has_point(road[i]) and not plan.on_bridge(road[i]):
					out.append(Vector3(road[i].x, road[i].y, 62.0))
	return out
