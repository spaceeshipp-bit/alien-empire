extends "res://game/base/rampart.gd"
## The wall in painted metal (client/art/base/): a face where it looks at the player, its
## walk seen from above, turrets where the base's towers stand, and the gate.

const Painted := preload("res://game/base/skin.gd")

const HIGH := 78.0
const THICK := 30.0
const LONG := 253.0  # how many units one picture of the wall covers
const POST := 58.0
const TURRET := 104.0
const GATE_WIDE := 330.0


static func art(name: String) -> Texture2D:
	return Art.texture("res://art/base/%s.webp" % name)


func _build() -> void:
	var order: Array = _runs.duplicate()
	order.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return a[a.size() / 2].y < b[b.size() / 2].y)
	var shade := Sketch.new()
	for run: PackedVector2Array in order:
		var low := PackedVector2Array()
		for p: Vector2 in run:
			low.append(p + Vector2(10, 12))
		shade.line(low, THICK, Color(0, 0, 0, 0.5), false, 26.0)
	_add_mesh(shade)
	for run: PackedVector2Array in order:
		_paint_run(run)
	var gate: Texture2D = art("gate")
	var skin := Painted.new()
	skin.stand(Plan.GATE + Vector2(0, 14), GATE_WIDE, GATE_WIDE * gate.get_height() / gate.get_width())
	add_child(skin.node(gate))
	_add_lights(HIGH + 2.0)


func _add_mesh(sketch: Sketch) -> void:
	var shown := MeshInstance2D.new()
	shown.mesh = sketch.mesh()
	add_child(shown)


func _paint_run(run: PackedVector2Array) -> void:
	var front: Array = _sides(run)
	var near: PackedVector2Array = front[0]
	var far: PackedVector2Array = front[1]
	var up := Vector2(0, -HIGH)
	var face := Painted.new()
	for i in run.size() - 1:
		var a: Vector2 = near[i]
		var b: Vector2 = near[i + 1]
		var flat: float = absf((b - a).normalized().x)
		if flat < 0.1:
			continue
		var right: float = (b - a).normalized().y * signf(b.x - a.x)  # which way a slanting piece faces
		var lit: float = clampf(0.80 + right * 0.2, 0.55, 0.97)
		var high := Color(lit, lit, lit * 1.03)
		var low := Color(lit * 0.55, lit * 0.53, lit * 0.62)
		face.quad([a + up, b + up, b, a], [Vector2(a.x / LONG, 0.02), Vector2(b.x / LONG, 0.02), Vector2(b.x / LONG, 0.98), Vector2(a.x / LONG, 0.98)], [high, high, low, low])
	add_child(face.node(art("wall")))
	var post: Texture2D = art("post")
	var walk := Painted.new()  # the rail of the bridge, seen from above, is the walk of the wall
	var gone: float = 0.0
	for i in run.size() - 1:
		var next: float = gone + run[i].distance_to(run[i + 1]) / 150.0
		var tone := Color(0.97, 0.98, 1.0)
		walk.quad([near[i] + up, near[i + 1] + up, far[i + 1] + up, far[i] + up], [Vector2(0.145, gone), Vector2(0.145, next), Vector2(0.03, next), Vector2(0.03, gone)], [tone, tone, tone, tone])
		gone = next
	add_child(walk.node(art("bridge")))
	var ends := Painted.new()
	for foot: Vector2 in [run[0], run[run.size() - 1]]:
		if foot.distance_to(Plan.GATE) > GATE_WIDE:  # there the gate ends it
			ends.stand(foot + Vector2(0, 18), POST, POST * post.get_height() / post.get_width(), Color.WHITE, foot.x < Plan.NEXUS.x)
	add_child(ends.node(post))


## The run's two edges: the one nearer the player first.
func _sides(run: PackedVector2Array) -> Array:
	var near := PackedVector2Array()
	var far := PackedVector2Array()
	var first: Vector2 = run[0]
	var last: Vector2 = run[run.size() - 1]
	for i in run.size():
		var along: Vector2 = (run[mini(i + 1, run.size() - 1)] - run[maxi(i - 1, 0)]).normalized()
		var across: Vector2 = along.orthogonal() * THICK / 2.0
		if i == 0 and (last - first).x < 0.0:
			pass
		if across.y < 0.0:
			across = -across
		if absf(across.y) < 1.0 and i > 0 and (near[i - 1] - run[i - 1]).dot(across) < 0.0:
			across = -across
		across.y *= 0.8
		near.append(run[i] + across)
		far.append(run[i] - across)
	return [near, far]


## Painted turrets are one kind for now; how many stand there is the truth.
func _add_gun(_id: String, at: Vector2) -> void:
	var gun := Node2D.new()
	gun.position = at + Vector2(0, 16)
	add_child(gun)
	var picture: Texture2D = art("turret")
	var tall: float = TURRET * picture.get_height() / picture.get_width()
	var shade: Sprite2D = Art.light_sprite(Art.GLOW)
	shade.material = null
	shade.modulate = Color(0, 0, 0, 0.6)
	shade.scale = Vector2(0.72, 0.4)
	shade.position = Vector2(10, -4)
	gun.add_child(shade)
	var head := Sprite2D.new()
	head.texture = picture
	head.scale = Vector2.ONE * TURRET / picture.get_width()
	head.flip_h = at.x < Plan.NEXUS.x
	head.position = Vector2(0, -tall / 2.0)
	gun.add_child(head)
	var glow: Sprite2D = Art.light_sprite(Art.GLOW)
	glow.scale = Vector2.ONE * 1.3
	glow.position = Vector2(0, -tall * 0.6)
	gun.add_child(glow)
	_guns.append([head, glow, 0.0])
	_paint()


func gun_spots() -> PackedVector2Array:
	var out := PackedVector2Array()
	for spot: Vector2 in super():
		out.append(spot - Vector2(0, 80))
	return out


## They don't turn: only the light on them tells of an alarm.
func _paint() -> void:
	super()
	for gun: Array in _guns:
		(gun[0] as Sprite2D).rotation = 0.0
		(gun[0] as Sprite2D).modulate = Color.WHITE if alarmed else Color(0.86, 0.88, 0.94)


func _process(delta: float) -> void:
	super(delta)
	for gun: Array in _guns:
		(gun[0] as Sprite2D).rotation = 0.0
