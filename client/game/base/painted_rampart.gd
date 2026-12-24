extends "res://game/base/rampart.gd"
## The wall in painted metal (client/art/base/): its walk seen from above, its face where it
## looks at the player, small lamps along it, turrets where the base's towers stand, and the gate.

const Painted := preload("res://game/base/skin.gd")

const HIGH := 74.0
const THICK := 34.0
const LONG := 172.0  # how many units one picture of the wall covers
const WALK := 0.225  # the share of the picture that is the walk
const TURRET := 108.0
const POST := 50.0
const GATE_WIDE := 330.0
const LAMPS := 58.0

var _heads := Node2D.new()
var _glows := Node2D.new()


static func art(name: String) -> Texture2D:
	return Art.texture("res://art/base/%s.webp" % name)


func _build() -> void:
	var order: Array = _runs.duplicate()
	order.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return a[a.size() / 2].y < b[b.size() / 2].y)
	var shade := Sketch.new()
	var wall := Painted.new()
	var things := Painted.new()
	for run: PackedVector2Array in order:
		var low := PackedVector2Array()
		for p: Vector2 in run:
			low.append(p + Vector2(8, 8))
		shade.line(low, THICK, Color(0, 0, 0, 0.6), false, 30.0)
		_paint_run(wall, run)
		for foot: Vector2 in [run[0], run[run.size() - 1]]:
			if foot.distance_to(Plan.GATE) > GATE_WIDE:  # there the gate ends it
				things.thing("post", foot + Vector2(0, 20), POST, Color.WHITE, foot.x < Plan.NEXUS.x)
	var under := MeshInstance2D.new()
	under.mesh = shade.mesh()
	add_child(under)
	add_child(wall.node(art("wall")))
	things.shade(Plan.GATE + Vector2(0, 4), Vector2(GATE_WIDE * 1.15, 90), 0.9)
	things.thing("gate", Plan.GATE + Vector2(0, 26), GATE_WIDE)
	add_child(things.node(art("kit")))
	add_child(_heads)
	add_child(_glows)
	_add_lights(HIGH)


func _paint_run(skin: Painted, run: PackedVector2Array) -> void:
	var sides: Array = _sides(run)
	var near: PackedVector2Array = sides[0]
	var far: PackedVector2Array = sides[1]
	var up := Vector2(0, -HIGH)
	var gone: float = 0.0
	var walk: Array = []
	for i in run.size() - 1:
		var a: Vector2 = near[i]
		var b: Vector2 = near[i + 1]
		var next: float = gone + run[i].distance_to(run[i + 1]) / LONG
		var way: Vector2 = (b - a).normalized()
		if absf(way.x) > 0.12:
			var right: float = way.y * signf(way.x)  # which way a slanting piece faces
			var lit: float = clampf(0.84 + right * 0.16, 0.6, 1.0)
			var high := Color(lit, lit, lit)
			var low := Color(lit * 0.55, lit * 0.53, lit * 0.62)
			skin.quad([a + up, b + up, b, a], [Vector2(gone, WALK), Vector2(next, WALK), Vector2(next, 1), Vector2(gone, 1)], [high, high, low, low])
		walk.append([far[i] + up, far[i + 1] + up, b + up, a + up, gone, next])
		gone = next
	for w: Array in walk:
		skin.quad([w[0], w[1], w[2], w[3]], [Vector2(w[4], 0), Vector2(w[5], 0), Vector2(w[5], WALK), Vector2(w[4], WALK)], [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])


## The run's two edges: the one nearer the player first.
func _sides(run: PackedVector2Array) -> Array:
	var near := PackedVector2Array()
	var far := PackedVector2Array()
	for i in run.size():
		var along: Vector2 = (run[mini(i + 1, run.size() - 1)] - run[maxi(i - 1, 0)]).normalized()
		var across: Vector2 = along.orthogonal() * THICK / 2.0
		if across.y < 0.0:
			across = -across
		if i > 0 and (near[i - 1] - run[i - 1]).dot(across) < 0.0 and absf(across.y) < THICK * 0.2:
			across = -across  # a stretch straight ahead keeps the side of the piece before it
		across.y *= 0.6
		near.append(run[i] + across)
		far.append(run[i] - across)
	return [near, far]


## Small lamps on the edge of its walk. An alarm changes their color and wakes a wider light.
func _add_lights(tall: float) -> void:
	var light := Sketch.new()
	for run: PackedVector2Array in _runs:
		var near: PackedVector2Array = _sides(run)[0]
		var left: float = LAMPS / 2.0
		for i in near.size() - 1:
			var length: float = near[i].distance_to(near[i + 1])
			while left < length:
				var at: Vector2 = near[i].lerp(near[i + 1], left / length) - Vector2(0, tall - 3.0)
				light.disc(at + Vector2(0, 14), Vector2(34, 26), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.0), 0.0, 14)
				light.disc(at, Vector2(10, 8), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0), 0.0, 10)
				light.disc(at, Vector2(3.6, 2.8), Color.WHITE, Color(1, 1, 1, 0.9), 0.0, 8)
				left += LAMPS
			left -= length
	_light.mesh = light.mesh()
	_light.material = Art.additive()
	add_child(_light)
	for near: Vector2 in BEACONS:
		var beacon: Sprite2D = Art.light_sprite(Art.GLOW)
		beacon.position = _nearest(near) - Vector2(0, tall + 6.0)
		beacon.scale = Vector2.ONE * 1.1
		beacon.visible = false
		add_child(beacon)
		_beacons.append(beacon)


## Painted turrets are one kind for now; how many stand there is the truth.
func _add_gun(_id: String, at: Vector2) -> void:
	var cell: Rect2 = Painted.Kit.CELLS["turret"]
	var gun := Node2D.new()
	gun.position = at + Vector2(0, 22)
	_heads.add_child(gun)
	var tall: float = TURRET * cell.size.y / cell.size.x
	var head := Sprite2D.new()
	head.texture = art("kit")
	head.region_enabled = true
	head.region_rect = cell
	head.scale = Vector2.ONE * TURRET / cell.size.x
	head.flip_h = at.x < Plan.NEXUS.x
	head.position = Vector2(0, -tall / 2.0)
	gun.add_child(head)
	var glow: Sprite2D = Art.light_sprite(Art.GLOW)
	glow.scale = Vector2.ONE * 0.5
	glow.position = gun.position - Vector2(0, tall * 0.7)
	_glows.add_child(glow)
	_guns.append([head, glow, 0.0])
	_paint()


func show_towers(towers: Dictionary) -> void:
	if towers != _shown:
		for glow in _glows.get_children():
			glow.queue_free()
	super(towers)


func gun_spots() -> PackedVector2Array:
	var out := PackedVector2Array()
	for spot: Vector2 in super():
		out.append(spot - Vector2(0, 84))
	return out


## They don't turn: only the light on them tells of an alarm.
func _paint() -> void:
	super()
	for gun: Array in _guns:
		(gun[0] as Sprite2D).rotation = 0.0
		(gun[0] as Sprite2D).modulate = Color.WHITE if alarmed else Color(0.9, 0.92, 0.96)


func _process(delta: float) -> void:
	super(delta)
	for gun: Array in _guns:
		(gun[0] as Sprite2D).rotation = 0.0
