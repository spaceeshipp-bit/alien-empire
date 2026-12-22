extends Node2D
## The wall around the colony and the guns on it: the towers a raider meets, as
## many as the base really has. At rest the wall's light is a dim cyan and the guns
## look ahead; while an attack is on its way it burns red, the guns wake and sweep
## the abyss, and beacons turn at the corners.

const Sketch := preload("res://game/sketch.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Plan := preload("res://game/base/plan.gd")
const Detail := preload("res://game/detail.gd")

const TALL := 26.0
const GUN_SCALE := 0.36
## Where guns stand, as shares of the way round the wall from the right, the front ones first.
const POSTS := [0.19, 0.31, 0.25, 0.06, 0.44, 0.11, 0.39, 0.15, 0.35, 0.56, 0.94, 0.22, 0.28, 0.60, 0.90]

var alarmed: bool = false
var _warning: Color = Palette.DANGER

var _wall := PackedVector2Array()
var _light := MeshInstance2D.new()
var _guns: Array = []  # [head, light, facing]
var _beacons: Array = []
var _shown: Dictionary = {}
var _time: float = 0.0


func setup(edge: PackedVector2Array) -> void:
	for p: Vector2 in edge:
		_wall.append(p.move_toward(Plan.SIZE / 2.0, 30.0))
	var stone := Sketch.new()
	_draw_wall(stone)
	var wall := MeshInstance2D.new()
	wall.mesh = stone.mesh()
	add_child(wall)
	var light := Sketch.new()
	var top := PackedVector2Array()
	for p: Vector2 in _wall:
		top.append(p - Vector2(0, TALL))
	light.line(top, 3.0, Color.WHITE, true, 1.0)
	light.line(top, 3.0, Color(1, 1, 1, 0.28), true, 16.0)
	_light.mesh = light.mesh()
	add_child(_light)
	for share: float in [0.125, 0.375, 0.625, 0.875]:
		var beacon: Sprite2D = Art.light_sprite(Art.BEAM)
		beacon.position = _wall[int(share * _wall.size())] - Vector2(0, TALL + 8)
		beacon.offset = Vector2(0, -92)
		beacon.scale = Vector2(1.5, 1.9)
		beacon.modulate = Palette.DANGER
		beacon.visible = false
		add_child(beacon)
		_beacons.append(beacon)
	_paint()


func _draw_wall(sketch: Sketch) -> void:
	var n: int = _wall.size()
	var order: Array = range(n)  # the far side first, so the near side stands before it
	order.sort_custom(func(a: int, b: int) -> bool: return _wall[a].y < _wall[b].y)
	for i: int in order:
		var a: Vector2 = _wall[i]
		var b: Vector2 = _wall[(i + 1) % n]
		var up := Vector2(0, -TALL)
		var front: bool = (a.y + b.y) / 2.0 > Plan.SIZE.y / 2.0
		var face: Color = Color(0.30, 0.38, 0.53) if front else Color(0.20, 0.26, 0.38)
		sketch.line(PackedVector2Array([a + Vector2(4, 6), b + Vector2(4, 6)]), 12.0, Color(0, 0, 0, 0.3), false, 6.0)
		sketch.quad(a + up, b + up, b, a, face, face, face * Color(0.45, 0.45, 0.5), face * Color(0.45, 0.45, 0.5))
		sketch.line(PackedVector2Array([a + up, b + up]), 11.0, Color(0.05, 0.08, 0.14))
		sketch.line(PackedVector2Array([a + up, b + up]), 8.0, Color(0.56, 0.66, 0.80))
		if i % 2 == 0:  # a buttress
			sketch.quad(a + up + Vector2(-7, -6), a + up + Vector2(7, -6), a + Vector2(9, 5), a + Vector2(-9, 5), Color(0.66, 0.75, 0.88), Color(0.42, 0.52, 0.68), Color(0.18, 0.23, 0.34), Color(0.26, 0.33, 0.46))


## Empire.status()["towers"]: {tower id: how many}.
func show_towers(towers: Dictionary) -> void:
	if towers == _shown:
		return
	_shown = towers.duplicate()
	for gun: Array in _guns:
		(gun[0] as Node2D).get_parent().queue_free()
	_guns.clear()
	var post: int = 0
	for id: String in towers:
		for i in int(towers[id]):
			if post >= POSTS.size():
				return
			_add_gun(id, _wall[int(POSTS[post] * _wall.size()) % _wall.size()])
			post += 1


func _add_gun(id: String, at: Vector2) -> void:
	var gun := Node2D.new()
	gun.position = at - Vector2(0, TALL)
	gun.scale = Vector2.ONE * GUN_SCALE
	add_child(gun)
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
	_guns.append([head, glow, (at - Plan.SIZE / 2.0).angle() - PI / 2.0])  # heads are drawn facing down
	_paint()


## Where the guns are, for the shots of a fight at the wall.
func gun_spots() -> PackedVector2Array:
	var out := PackedVector2Array()
	for gun: Array in _guns:
		out.append(((gun[0] as Node2D).get_parent() as Node2D).position)
	return out


func wall() -> PackedVector2Array:
	return _wall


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
		(_beacons[i] as Sprite2D).rotation = _time * 1.5 + i * PI / 2.0
		(_beacons[i] as Sprite2D).modulate.a = 0.6
	for i in _guns.size():
		(_guns[i][0] as Sprite2D).rotation = float(_guns[i][2]) + sin(_time * 0.9 + i * 1.7) * 0.6
		(_guns[i][1] as Sprite2D).modulate.a = 0.35 + 0.15 * sin(_time * 3.0)
