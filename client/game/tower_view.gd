extends Node2D
## One field tower on screen: a fixed base and a head that turns to aim, with
## recoil and a muzzle flash when it fires, a pop when built or upgraded, and
## pips for its level (docs/ART.md).

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")

## Heads stand proud of their base, so they read at phone size.
const BASE_SCALE := 1.06
const HEAD_SCALE := 1.3
## How far the muzzle is from the middle, in tiles.
const MUZZLE := {"railgun": 0.8, "ion_disruptor": 0.5, "flak_battery": 0.52}
const SWEEP_TURN := 1.5  # the Sensor Beacon's fan, radians a second
const SWEEP_WIDE := 1.15

static var _sweep_mesh: ArrayMesh = null

var id: int = 0
var tower_id: String = ""
var level: int = 1
var aim: float = -PI / 2.0
var has_target: bool = false
var _base: Sprite2D
var _head: Sprite2D
var _flash: Sprite2D
var _tile: float = 80.0
var _recoil: float = 0.0
var _flash_t: float = 0.0
var _pop: float = 0.0
var _scale: float = 1.0
var _idle: float = 0.0
var _sweep: MeshInstance2D
var _rim: Node2D
var _range_px: float = 0.0


func _init() -> void:
	_base = Sprite2D.new()
	_base.texture = Art.tower_base()
	add_child(_base)
	_head = Sprite2D.new()
	add_child(_head)
	_flash = Sprite2D.new()
	_flash.texture = Art.halo()
	_flash.material = Art.additive()
	_flash.visible = false
	add_child(_flash)


func setup(tower_index_id: int, type_id: String, tile_px: float) -> void:
	id = tower_index_id
	tower_id = type_id
	_tile = tile_px
	_scale = Art.sprite_scale(tile_px)
	_base.scale = Vector2(_scale, _scale) * BASE_SCALE
	_head.texture = Art.tower_head(type_id)
	_head.scale = Vector2(_scale, _scale) * HEAD_SCALE
	_head.rotation = 0.0
	aim = -PI / 2.0
	_idle = randf() * TAU
	level = 1
	if tower_id == "sensor_beacon":
		_add_sweep()
	pop()
	queue_redraw()


## The Sensor Beacon's fan of light turning over the ground it watches, under everything that walks there.
func _add_sweep() -> void:
	if _sweep_mesh == null:
		_sweep_mesh = _fan_mesh()
	_rim = Node2D.new()
	_rim.show_behind_parent = true
	_rim.draw.connect(func() -> void:
		_rim.draw_arc(Vector2.ZERO, _range_px, 0.0, TAU, 72, Color(Palette.YOU, 0.28), 1.5, true))
	add_child(_rim)
	_sweep = MeshInstance2D.new()
	_sweep.mesh = _sweep_mesh
	_sweep.material = Art.additive()
	_sweep.show_behind_parent = true
	_sweep.rotation = _idle
	add_child(_sweep)


## A unit fan, bright at its leading edge and trailing off behind.
static func _fan_mesh() -> ArrayMesh:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var steps: int = 14
	for i in steps:
		var a: float = float(i) / steps
		var b: float = float(i + 1) / steps
		points.append_array(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(-SWEEP_WIDE * (1.0 - a)), Vector2.from_angle(-SWEEP_WIDE * (1.0 - b))]))
		colors.append_array(PackedColorArray([Color(Palette.YOU, 0.3 * (a + b) / 2.0), Color(Palette.YOU, 0.16 * a * a), Color(Palette.YOU, 0.16 * b * b)]))
	var edge := Vector2(0.0, 0.006)
	points.append_array(PackedVector2Array([-edge, Vector2(1.0, 0.0), edge]))
	colors.append_array(PackedColorArray([Color(Palette.YOU, 0.7), Color(Palette.YOU, 0.35), Color(Palette.YOU, 0.7)]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


## The tower's range in pixels. Only the Sensor Beacon shows it all the time.
func set_range(px: float) -> void:
	if _sweep != null and not is_equal_approx(px, _range_px):
		_range_px = px
		_sweep.scale = Vector2(px, px)
		_rim.queue_redraw()


func set_level(new_level: int) -> void:
	if new_level != level:
		level = new_level
		pop()
		queue_redraw()


func pop() -> void:
	_pop = 1.0


## Fires toward angle (radians, screen space).
func fire(angle: float) -> void:
	aim = angle
	_recoil = 1.0
	_flash_t = 0.09
	var color: Color = Palette.HEAT if tower_id == "plasma_torch" or tower_id == "flak_battery" else (Palette.ION if tower_id == "ion_disruptor" else Palette.YOU)
	_flash.modulate = Color(color, 0.9)


## Where shots leave the barrel, in the parent's coordinates.
func muzzle() -> Vector2:
	return position + Vector2.from_angle(aim) * _tile * float(MUZZLE.get(tower_id, 0.48))


func animate(delta: float) -> void:
	if _sweep != null:  # it never aims: its mast turns with the fan
		_sweep.rotation = fposmod(_sweep.rotation + delta * SWEEP_TURN, TAU)
		aim = _sweep.rotation - SWEEP_WIDE / 2.0
	elif not has_target:
		_idle += delta * 0.6
		aim = lerp_angle(aim, -PI / 2.0 + sin(_idle) * 0.5, delta * 1.5)
	_head.rotation = lerp_angle(_head.rotation, aim + PI / 2.0, minf(1.0, delta * 18.0))
	_recoil = maxf(0.0, _recoil - delta * 7.0)
	_head.position = -Vector2.from_angle(aim) * _tile * 0.07 * _recoil
	if _flash_t > 0.0:
		_flash_t -= delta
		_flash.visible = true
		_flash.position = Vector2.from_angle(aim) * _tile * float(MUZZLE.get(tower_id, 0.48))
		var size: float = _tile * 0.5 * (0.6 + _flash_t / 0.09)
		_flash.scale = Vector2.ONE * size / (100.0 * Art.PX_PER_UNIT)
	else:
		_flash.visible = false
	if _pop > 0.0:
		_pop = maxf(0.0, _pop - delta * 4.0)
	var s: float = 1.0 + 0.28 * _pop * _pop
	scale = Vector2(s, s)


func _draw() -> void:
	var pips: int = level
	var gap: float = _tile * 0.12
	var y: float = _tile * 0.46
	for i in pips:
		var x: float = (i - (pips - 1) / 2.0) * gap
		draw_circle(Vector2(x, y), _tile * 0.035, Palette.YOU)
