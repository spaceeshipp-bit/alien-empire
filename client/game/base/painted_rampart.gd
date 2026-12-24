extends "res://game/base/rampart.gd"
## What changes on the painted walls: the turrets the base really has, each kind with its own picture,
## and the lamps, which burn along the whole wall only while an attack is on its way.

const Kit := preload("res://art/base/kit.gd")
const Walls := preload("res://art/base/walls.gd")

const HIGH := 58.0  # how high the wall's walk is seen over its foot
const TURRET := 0.98  # units to a pixel of its picture
## The light of each kind while all is calm.
const SHINE := {"pulse_turret": Color("7cf3ff"), "flak_battery": Color("ff9a3d"), "railgun": Color("d8f6ff"), "ion_disruptor": Color("4aa8ff"), "plasma_torch": Color("ff5a2a"), "sensor_beacon": Color("5dffb0")}
const MIDDLE := {"railgun": 0.355}  # where across its picture its base stands, if not in the middle
const LAMPS := 74.0

var _heads := Node2D.new()
var _glows := Node2D.new()


func _build() -> void:
	_add_lights(HIGH)
	add_child(_heads)
	add_child(_glows)


func _add_lights(tall: float) -> void:
	var light := Sketch.new()
	for run: PackedVector2Array in _runs:
		var left: float = LAMPS / 2.0
		for i in run.size() - 1:
			var length: float = run[i].distance_to(run[i + 1])
			while left < length:
				var at: Vector2 = run[i].lerp(run[i + 1], left / length) - Vector2(0, tall)
				light.disc(at + Vector2(0, 10), Vector2(42, 32), Color(1, 1, 1, 0.20), Color(1, 1, 1, 0.0), 0.0, 14)
				light.disc(at, Vector2(12, 9), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0), 0.0, 10)
				light.disc(at, Vector2(4.0, 3.0), Color.WHITE, Color(1, 1, 1, 0.9), 0.0, 8)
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


func _post(i: int) -> Vector2:
	return Walls.STANDS[i]


## Each kind of tower has its own picture (kit.gd), told apart by its outline and its light.
func _add_gun(id: String, at: Vector2) -> void:
	var cell: Rect2 = Kit.CELLS.get(id, Kit.CELLS["pulse_turret"])
	var gun := Node2D.new()
	gun.position = at
	_heads.add_child(gun)
	var size: Vector2 = cell.size * TURRET
	var head := Sprite2D.new()
	head.texture = Art.texture("res://art/base/kit.webp")
	head.region_enabled = true
	head.region_rect = cell
	head.scale = Vector2.ONE * TURRET
	head.flip_h = at.x < Plan.NEXUS.x
	var aside: float = (0.5 - float(MIDDLE.get(id, 0.5))) * size.x  # its base stands on the spot, not its barrel
	head.position = Vector2(-aside if head.flip_h else aside, -size.y / 2.0 + 6.0)
	gun.add_child(head)
	var shine := Sprite2D.new()  # from the same sheet, so that it costs no draw call
	shine.texture = head.texture
	shine.region_enabled = true
	shine.region_rect = Kit.CELLS["light"]
	shine.scale = Vector2.ONE * 0.9
	shine.position = Vector2(0, -size.y * 0.78)
	shine.modulate = Color(SHINE.get(id, Palette.YOU), 0.24)
	gun.add_child(shine)
	var glow: Sprite2D = Art.light_sprite(Art.GLOW)
	glow.scale = Vector2.ONE * 0.5
	glow.position = gun.position - Vector2(0, size.y * 0.78)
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
	_light.visible = alarmed
	for gun: Array in _guns:
		(gun[0] as Sprite2D).rotation = 0.0
		(gun[0] as Sprite2D).modulate = Color.WHITE


func _process(delta: float) -> void:
	super(delta)
	for gun: Array in _guns:
		(gun[0] as Sprite2D).rotation = 0.0
