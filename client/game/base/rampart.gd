extends Node2D
## The wall around the colony and the guns on it: the towers a raider meets, as
## many as the base really has. At rest the wall's light is a dim cyan and the guns
## look ahead; while an attack is on its way it burns red, the guns wake and sweep
## the abyss, and beacons swell at the corners.

const Sketch := preload("res://game/sketch.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Plan := preload("res://game/base/plan.gd")
const Detail := preload("res://game/detail.gd")

const TALL := 54.0
const GUN_SCALE := 0.62
const TOWER := 34.0  # half a turret's tower across
## Where guns stand, most needed first: each on the wall nearest to its place.
const POSTS := [Vector2(960, 4290), Vector2(1340, 4290), Vector2(760, 4290), Vector2(1540, 4290), Vector2(540, 4100), Vector2(1760, 4100), Vector2(450, 3300), Vector2(1850, 3300),
		Vector2(100, 2300), Vector2(2200, 2300), Vector2(100, 1250), Vector2(2200, 1250), Vector2(300, 340), Vector2(2000, 340), Vector2(1150, 210)]
const BEACONS := [Vector2(860, 4290), Vector2(1440, 4290), Vector2(430, 3000), Vector2(1870, 3000), Vector2(100, 2000), Vector2(2200, 2000)]

var alarmed: bool = false
var _warning: Color = Palette.DANGER

var _runs: Array = []  # PackedVector2Array, each a stretch of wall
var _wall := PackedVector2Array()  # all their points
var _light := MeshInstance2D.new()
var _guns: Array = []  # [head, light, facing]
var _beacons: Array = []
var _shown: Dictionary = {}
var _time: float = 0.0


## runs: where the wall stands, from Ground.walls().
func setup(runs: Array) -> void:
	_runs = runs
	for run: PackedVector2Array in runs:
		_wall.append_array(run)
	_build()
	_paint()


func _build() -> void:
	var stone := Sketch.new()
	var order: Array = _runs.duplicate()  # the far ones first
	order.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return a[a.size() / 2].y < b[b.size() / 2].y)
	for run: PackedVector2Array in order:
		_draw_wall(stone, run)
	_draw_gate(stone)
	var wall := MeshInstance2D.new()
	wall.mesh = stone.mesh()
	add_child(wall)
	_add_lights(TALL)


func _add_lights(tall: float) -> void:
	var light := Sketch.new()
	for run: PackedVector2Array in _runs:
		var top := PackedVector2Array()
		for p: Vector2 in run:
			top.append(p - Vector2(0, tall))
		light.line(top, 3.0, Color.WHITE, false, 1.0)
		light.line(top, 3.0, Color(1, 1, 1, 0.28), false, 16.0)
	_light.mesh = light.mesh()
	add_child(_light)
	for near: Vector2 in BEACONS:
		var beacon: Sprite2D = Art.light_sprite(Art.GLOW)
		beacon.position = _nearest(near) - Vector2(0, tall + 8)
		beacon.scale = Vector2.ONE * 1.8
		beacon.modulate = Palette.DANGER
		beacon.visible = false
		add_child(beacon)
		_beacons.append(beacon)


func _nearest(to: Vector2) -> Vector2:
	var best: Vector2 = _wall[0]
	for p: Vector2 in _wall:
		if p.distance_squared_to(to) < best.distance_squared_to(to):
			best = p
	return best


func _draw_wall(sketch: Sketch, run: PackedVector2Array) -> void:
	var up := Vector2(0, -TALL)
	var parts: Array = range(run.size() - 1)
	parts.sort_custom(func(a: int, b: int) -> bool: return run[a].y + run[a + 1].y < run[b].y + run[b + 1].y)
	for i: int in parts:
		var a: Vector2 = run[i]
		var b: Vector2 = run[i + 1]
		var steep: float = absf((b - a).normalized().y)
		var face: Color = Color(0.225, 0.255, 0.325) * (1.0 - 0.3 * steep)
		face.a = 1.0
		sketch.line(PackedVector2Array([a + Vector2(6, 9), b + Vector2(6, 9)]), 18.0, Color(0, 0, 0, 0.35), false, 8.0)
		sketch.quad(a + up, b + up, b, a, face, face, face * Color(0.42, 0.42, 0.5), face * Color(0.42, 0.42, 0.5))
		sketch.line(PackedVector2Array([a.lerp(a + up, 0.55), b.lerp(b + up, 0.55)]), 2.0, Color(0.04, 0.05, 0.08, 0.7))
		sketch.line(PackedVector2Array([a + up, b + up]), 21.0, Color(0.045, 0.055, 0.085))
		sketch.line(PackedVector2Array([a + up, b + up]), 16.0, Color(0.33, 0.37, 0.46))
	for i in run.size():
		if i % 2 == 0 or i == run.size() - 1:  # a buttress
			_block(sketch, run[i], 11.0, TALL + 8.0, Color(0.36, 0.41, 0.51))


func _block(sketch: Sketch, at: Vector2, half: float, tall: float, tone: Color) -> void:
	var up := Vector2(0, -tall)
	sketch.quad(at + up + Vector2(-half, 0), at + up + Vector2(half, 0), at + Vector2(half * 1.25, 7), at + Vector2(-half * 1.25, 7), tone, tone * Color(0.75, 0.75, 0.8), tone * Color(0.3, 0.3, 0.36), tone * Color(0.42, 0.42, 0.5))
	sketch.quad(at + up + Vector2(-half, -half * 0.8), at + up + Vector2(half, -half * 0.8), at + up + Vector2(half, 0), at + up + Vector2(-half, 0), tone * Color(1.4, 1.4, 1.4), tone * Color(1.25, 1.25, 1.25), tone * Color(1.15, 1.15, 1.15), tone * Color(1.3, 1.3, 1.3))


## Two heavy towers and the doors between them, where the bridge comes in.
func _draw_gate(sketch: Sketch) -> void:
	var at: Vector2 = Plan.GATE - Vector2(0, 12)
	var door := Color(0.16, 0.18, 0.24)
	sketch.quad(at + Vector2(-70, -92), at + Vector2(70, -92), at + Vector2(70, 8), at + Vector2(-70, 8), door * Color(1.5, 1.5, 1.5), door * Color(1.4, 1.4, 1.4), door * Color(0.6, 0.6, 0.7), door * Color(0.6, 0.6, 0.7))
	for x: float in [-35.0, 0.0, 35.0]:
		sketch.line(PackedVector2Array([at + Vector2(x, -88), at + Vector2(x, 6)]), 3.0, Color(0.04, 0.05, 0.08))
	sketch.line(PackedVector2Array([at + Vector2(-66, -50), at + Vector2(66, -50)]), 3.0, Color(Palette.HEAT, 0.9), false, 7.0)
	for side: float in [-1.0, 1.0]:
		_block(sketch, at + Vector2(side * 98, 4), 36.0, 132.0, Color(0.33, 0.37, 0.46))
		sketch.line(PackedVector2Array([at + Vector2(side * 98, -104), at + Vector2(side * 98, -30)]), 5.0, Palette.YOU, false, 8.0)
	_block(sketch, at + Vector2(0, -78), 66.0, 26.0, Color(0.30, 0.34, 0.43))


## Empire.status()["towers"]: {tower id: how many}.
func show_towers(towers: Dictionary) -> void:
	if towers == _shown:
		return
	_shown = towers.duplicate()
	for gun: Array in _guns:
		(gun[0] as Node2D).get_parent().queue_free()
	_guns.clear()
	var left: Dictionary = towers.duplicate()
	var post: int = 0
	while post < POSTS.size() and not left.is_empty():  # one of each kind in turn, so that every kind stands near the gate
		for id: String in left.keys():
			if int(left[id]) <= 0:
				left.erase(id)
			elif post < POSTS.size():
				left[id] = int(left[id]) - 1
				_add_gun(id, _post(post))
				post += 1


func _post(i: int) -> Vector2:
	return _nearest(POSTS[i])


func _add_gun(id: String, at: Vector2) -> void:
	var gun := Node2D.new()
	gun.position = at - Vector2(0, TALL + 14)
	gun.scale = Vector2.ONE * GUN_SCALE
	add_child(gun)
	var tower := Sketch.new()
	_block(tower, Vector2(0, (TALL + 22) / GUN_SCALE), TOWER / GUN_SCALE, (TALL + 10) / GUN_SCALE, Color(0.31, 0.35, 0.44))
	var stand := MeshInstance2D.new()
	stand.mesh = tower.mesh()
	gun.add_child(stand)
	var base := Sprite2D.new()
	base.texture = Art.tower_base()
	gun.add_child(base)
	var head := Sprite2D.new()
	head.texture = Art.tower_head(id)
	gun.add_child(head)
	var glow: Sprite2D = Art.light_sprite(Art.GLOW)
	glow.scale = Vector2.ONE * 1.5
	glow.modulate = Palette.DANGER
	gun.add_child(glow)
	_guns.append([head, glow, (at - Plan.NEXUS).angle() - PI / 2.0])  # heads are drawn facing down
	_paint()


## Where the guns are, for the shots of a fight at the wall.
func gun_spots() -> PackedVector2Array:
	var out := PackedVector2Array()
	for gun: Array in _guns:
		out.append(((gun[0] as Node2D).get_parent() as Node2D).position)
	return out


## The wall's points on both sides of the gate, where attackers come.
func front() -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in _wall:
		if absf(p.x - Plan.GATE.x) < 430.0 and p.y > Plan.GATE.y - 90.0:
			out.append(p)
	return out


## color: red for a rival, violet for the Chorus.
func alarm(on: bool, color: Color = Palette.DANGER) -> void:
	if on != alarmed or color != _warning:
		alarmed = on
		_warning = color
		_paint()


func _paint() -> void:
	_light.modulate = _warning if alarmed else Color(Palette.YOU, 0.45)
	for beacon: Sprite2D in _beacons:
		beacon.visible = alarmed
		beacon.modulate = _warning
	for gun: Array in _guns:
		(gun[0] as Sprite2D).rotation = gun[2]
		(gun[0] as Sprite2D).modulate = Color.WHITE if alarmed else Color(0.62, 0.68, 0.78)
		(gun[1] as Sprite2D).visible = alarmed
		(gun[1] as Sprite2D).modulate = _warning


func _process(delta: float) -> void:
	if not alarmed or Detail.low:
		return
	_time += delta
	# A slow swell, never a flicker: it must be safe to look at.
	_light.modulate.a = 0.75 + 0.25 * sin(_time * 3.0)
	for i in _beacons.size():
		(_beacons[i] as Sprite2D).modulate.a = 0.5 + 0.25 * sin(_time * 3.0 + i * PI / 2.0)
	for i in _guns.size():
		(_guns[i][0] as Sprite2D).rotation = float(_guns[i][2]) + sin(_time * 0.9 + i * 1.7) * 0.6
		(_guns[i][1] as Sprite2D).modulate.a = 0.35 + 0.15 * sin(_time * 3.0)
