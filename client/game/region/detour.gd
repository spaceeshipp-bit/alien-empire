extends RefCounted
## Leads armies around high rock, in the picture only: the rules know nothing of mesas, and roads clear
## their own ground (busy() in region_view.gd). Where a way runs over high ground, the stretch is laid
## anew between where it comes to the rock and where it leaves it; and so where it hangs over the depths.

const Plan := preload("res://game/region/land_plan.gd")
const RoadNet := preload("res://game/region/road_net.gd")
const Form := preload("res://game/region/land_form.gd")

const GRID := 64.0
const BESIDE := 22.0  # vehicles keep this far from a wall, about
const AWAY := 1300.0  # how far aside a detour may lead
const CLIMB := 100.0  # how many times as far a way leads over open ground before it takes to the rock
const LONGEST := 6000.0  # a stretch longer than this is left alone

var _plan: Plan
var _form := Form.new()
var _busy_in: Callable  # as in land.gd: the open ground of places and roads
var _moods: Dictionary = {}  # corner of a chunk -> how high its mesas are


func _init(plan: Plan, busy: Callable) -> void:
	_plan = plan
	_busy_in = busy


## How far inside high rock a spot would be if nothing had cleared it; below 0 is open.
func rock(at: Vector2) -> float:
	var chunk: Vector2 = (at / Plan.PIECE).floor()
	var share: Vector2 = at / Plan.PIECE - chunk
	var high: float = lerpf(lerpf(_mood(chunk), _mood(chunk + Vector2(1, 0)), share.x), lerpf(_mood(chunk + Vector2(0, 1)), _mood(chunk + Vector2(1, 1)), share.x), share.y)
	return minf(_form.high(at, high), Form.before_home(at, _plan.home))


func _mood(corner: Vector2) -> float:
	if not _moods.has(corner):
		_moods[corner] = _plan.mood(corner * Plan.PIECE).y
	return _moods[corner]


## The same way, around the rock in it.
func around(path: PackedVector2Array) -> PackedVector2Array:
	var high := PackedInt32Array()  # the points on rock
	var box := Rect2()
	var over: Dictionary = _over(path)
	for i in range(2, path.size() - 2):
		if over.has(i) or rock(path[i]) >= 0.0:
			box = Rect2(path[i], Vector2.ZERO) if high.is_empty() else box.expand(path[i])
			high.append(i)
	if high.is_empty():
		return path
	var busy: PackedVector3Array = _busy_in.call(box.grow(AWAY)) if _busy_in.is_valid() else PackedVector3Array()
	high = PackedInt32Array(Array(high).filter(func(i: int) -> bool: return not _is_clear(path[i], busy, 0.0 if over.has(i) else 40.0)))
	var out := PackedVector2Array()
	var joins := PackedInt32Array()
	var next: int = 0  # of the path's points, the first that isn't in out
	var k: int = 0
	while k < high.size():
		# From a few steps before the rock to a few after it; rocks with little between them are one
		var last: int = k
		while last + 1 < high.size() and high[last + 1] - high[last] < 14:
			last += 1
		var from: int = maxi(maxi(next, 2), high[k] - 6)  # what is by a gate stays
		var to: int = mini(path.size() - 3, high[last] + 6)
		var laid: PackedVector2Array = _lay(path[from], path[to], busy)
		if not laid.is_empty():
			out.append_array(path.slice(next, from))
			joins.append(out.size())
			out.append_array(laid)
			joins.append(out.size() - 1)
			next = to + 1
		k = last + 1
	if next == 0:
		return path
	out.append_array(path.slice(next))
	# No kinks where it joins. The rest stays as it was: its corners lead around the depths
	for join: int in joins:
		var first: int = maxi(1, join - 4)
		var bent: PackedVector2Array = RoadNet._worn(out.slice(first, mini(join + 5, out.size() - 1)))
		if _on_land(bent):
			for i in bent.size():
				out[first + i] = bent[i]
	return out


## The points of a way that hang over the depths, as a key each: between two chasms there may be no land left.
func _over(path: PackedVector2Array) -> Dictionary:
	var out: Dictionary = {}
	var torn := PackedVector3Array()
	var known := Rect2()
	for i in path.size():
		var at: Vector2 = path[i]
		if not known.has_point(at):  # a stretch at a time
			known = Rect2(at - Vector2.ONE * 700.0, Vector2.ONE * 1400.0)
			torn = _plan.lines(known.grow(500.0))
		if _form.inside(at, Plan._edge(at, 500.0, torn)[1] + Plan.HALF + 25.0) < -20.0 and not _plan.on_bridge(at):
			out[i] = true
	return out


## Whether nothing of a way hangs over the depths.
func _on_land(line: PackedVector2Array) -> bool:
	var box := Rect2(line[0], Vector2.ZERO)
	for at: Vector2 in line:
		box = box.expand(at)
	var torn: PackedVector3Array = _plan.lines(box.grow(500.0))
	for at: Vector2 in line:
		if _form.inside(at, Plan._edge(at, 500.0, torn)[1] + Plan.HALF + 25.0) < 0.0 and not _plan.on_bridge(at):
			return false
	return true


## Whether a place or a road keeps the ground open there.
static func _is_clear(at: Vector2, busy: PackedVector3Array, more: float) -> bool:
	for spot: Vector3 in busy:
		if Vector2(spot.x, spot.y).distance_squared_to(at) < (spot.z + more) * (spot.z + more):
			return true
	return false


## A way from a to b on open ground, or an empty one.
func _lay(a: Vector2, b: Vector2, busy: PackedVector3Array) -> PackedVector2Array:
	if a.distance_to(b) > LONGEST:
		return PackedVector2Array()
	var box: Rect2 = Rect2(a, Vector2.ZERO).expand(b).grow(AWAY)
	var origin: Vector2i = Vector2i((box.position / GRID).floor())
	var size: Vector2i = Vector2i((box.size / GRID).ceil())
	var open := AStarGrid2D.new()
	open.region = Rect2i(Vector2i.ZERO, size)
	open.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	open.update()
	var torn: PackedVector3Array = _plan.lines(box.grow(560.0))
	# How far each cell is from the middle of a canyon or a chasm
	var far := PackedFloat32Array()
	far.resize(size.x * size.y)
	far.fill(1000.0)
	for i in range(0, torn.size(), 2):
		var from := Vector2(torn[i].x, torn[i].y)
		var to := Vector2(torn[i + 1].x, torn[i + 1].y)
		var near: Rect2 = Rect2(from, Vector2.ZERO).expand(to).grow(560.0)
		var low: Vector2i = (Vector2i((near.position / GRID).ceil()) - origin).clamp(Vector2i.ZERO, size)
		var high: Vector2i = (Vector2i((near.end / GRID).ceil()) - origin).clamp(Vector2i.ZERO, size)
		for y in range(low.y, high.y):
			for x in range(low.x, high.x):
				var at: Vector2 = Vector2(origin + Vector2i(x, y)) * GRID
				var near_to: Vector2 = Geometry2D.get_closest_point_to_segment(at, from, to)
				far[y * size.x + x] = minf(far[y * size.x + x], at.distance_to(near_to) + Plan._narrow(near_to, torn[i], torn[i + 1]))
	for y in size.y:
		for x in size.x:
			var at: Vector2 = Vector2(origin + Vector2i(x, y)) * GRID
			var inside: float = _form.inside(at, far[y * size.x + x])
			var up: float = minf(rock(at), Form.off_the_rim(inside))
			if inside < 55.0 and not _plan.on_bridge(at) or at.distance_to(_plan.middle) > _plan.radius - 330.0:
				open.set_point_solid(Vector2i(x, y))  # the depths are no way around
			elif up > -BESIDE:
				open.set_point_weight_scale(Vector2i(x, y), CLIMB)
			elif inside < 120.0:
				open.set_point_weight_scale(Vector2i(x, y), 3.0)  # not along the brink, nor right along the wall
			elif up > -BESIDE * 4.0:
				open.set_point_weight_scale(Vector2i(x, y), 1.6)
	for spot: Vector3 in busy:  # places and roads have cleared theirs; past a place is better than through it
		_clear(open, size, origin, Vector2(spot.x, spot.y), spot.z + 20.0, 1.0 if spot.z <= RoadNet.OPEN else 4.0)
	var ends: Array = [a, b].map(func(p: Vector2) -> Vector2i: return Vector2i((p / GRID).round()) - origin)
	for end: Vector2i in ends:
		open.set_point_solid(end, false)
	var cells: Array[Vector2i] = open.get_id_path(ends[0], ends[1])
	if cells.size() < 2:
		return PackedVector2Array()
	var line := PackedVector2Array([a])
	for i in range(1, cells.size() - 1):
		line.append(Vector2(cells[i] + origin) * GRID)
	line.append(b)
	for turn in 6:  # the grid's corners go, but none is cut over the depths or the rock
		for odd in 2:
			for i in range(1 + odd, line.size() - 1, 2):
				var to: Vector2 = (line[i - 1] + line[i] * 2.0 + line[i + 1]) / 4.0
				var cell: Vector2i = (Vector2i((to / GRID).round()) - origin).clamp(Vector2i.ZERO, size - Vector2i.ONE)
				if not open.is_point_solid(cell) and open.get_point_weight_scale(cell) <= maxf(4.0, open.get_point_weight_scale((Vector2i((line[i] / GRID).round()) - origin).clamp(Vector2i.ZERO, size - Vector2i.ONE))):
					line[i] = to
	return line if _on_land(line) else PackedVector2Array()


## Opens the cells around a spot, but for the depths.
static func _clear(open: AStarGrid2D, size: Vector2i, origin: Vector2i, at: Vector2, room: float, weight: float) -> void:
	var low: Vector2i = (Vector2i(((at - Vector2.ONE * room) / GRID).ceil()) - origin).clamp(Vector2i.ZERO, size)
	var high: Vector2i = (Vector2i(((at + Vector2.ONE * room) / GRID).floor()) - origin + Vector2i.ONE).clamp(Vector2i.ZERO, size)
	for y in range(low.y, high.y):
		for x in range(low.x, high.x):
			if (Vector2(origin + Vector2i(x, y)) * GRID).distance_to(at) < room:
				open.set_point_weight_scale(Vector2i(x, y), weight)
