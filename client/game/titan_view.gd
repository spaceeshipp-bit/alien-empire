extends Node2D
## What makes the Cathedral more than a big sprite: it comes in
## sunk to its door and rises once it is far enough onto the map to be seen whole, heaves as it walks, carries its broken crystal in a slow ring
## around itself, and leaks more and more firelight as its health falls. An
## AlienView holds one while it shows a Cathedral, and animates it. Everything
## here adds light from the shared light texture, over the body and under every
## other alien, so what fights around the Cathedral stays in sight.

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Detail := preload("res://game/detail.gd")

## Wear goes up a step as health falls through each of these.
const WEAR_AT := [0.75, 0.5, 0.25]
const ARRIVE_S := 1.1
const SUNK := 0.42  # how much of its height shows before it rises
const FALL_S := 0.9
## In the sprite's units, a hundredth of a tile before scaling: where the furnace
## is, which stands on its place on the lane, and where its foot meets the ground.
const FURNACE_Y := 22.0
const FOOT_Y := 52.0
const SPLINTERS := 9
const SPLINTERS_LOW := 4
const VIOLET := Color(0.72, 0.55, 1.0)
## Where fire shines out at each wear, on top of the ones before.
const LEAKS := [[Vector2(0, -28)], [Vector2(-30, -2), Vector2(30, -6)], [Vector2(-48, -4), Vector2(38, -20), Vector2(-20, 44)],
		[Vector2(0, -46), Vector2(48, -2), Vector2(26, 44), Vector2(-34, -16)]]

var wear: int = 0
var _px: float = 1.0  # pixels in one unit of the sprite
var _up_for: float = -1.0  # seconds since it began to rise, or -1
var _clock: float = 0.0
var _back: Node2D  # the splinters behind it


func _init() -> void:
	material = Art.additive()
	z_as_relative = false
	_back = Node2D.new()
	_back.material = Art.additive()
	_back.z_as_relative = false
	_back.draw.connect(_draw_splinters.bind(_back, false))
	add_child(_back)


func setup(px: float, z: int) -> void:
	_px = px
	z_index = z
	_back.z_index = z - 1
	wear = 0
	_up_for = -1.0
	_clock = 0.0
	visible = true
	_redraw()


static func texture(at_wear: int) -> Texture2D:
	return Art.alien("hive_carrier", "chorus") if at_wear == 0 else Art.texture("res://art/fx/cathedral_%d.svg" % at_wear)


static func wear_at(hp_ratio: float) -> int:
	var steps: int = 0
	for share: float in WEAR_AT:
		if hp_ratio <= share:
			steps += 1
	return steps


## Returns true the first time: it starts to rise.
func rise() -> bool:
	if _up_for >= 0.0:
		return false
	_up_for = 0.0
	return true


## 0 while it's sunk in the ground, 1 once it stands.
func risen() -> float:
	return clampf(_up_for / ARRIVE_S, 0.0, 1.0)


## Moves the body and its lights: called instead of a plain pulse. Returns how far through its beat it is, 0 to 1.
func pose(body: Sprite2D, base_scale: float, delta: float) -> float:
	if _up_for >= 0.0:
		_up_for += delta
	_clock += delta
	# It climbs from the ground, a little too far, and settles.
	var left: float = 1.0 - risen()
	var up: float = SUNK + (1.0 - SUNK) * (1.0 - left * left * (2.6 * left - 1.6))
	# Then it walks like something far too heavy: a slow lean from side to side, sinking between.
	var stride: float = _clock * 1.5
	var heave: float = sin(stride * 2.0)
	var beat: float = maxf(0.0, sin(_clock * 2.6 - PI / 2.0))
	beat *= beat * beat
	var tall: float = up * (1.0 + 0.018 * heave + 0.03 * beat)
	var wide: float = (0.75 + 0.25 * up) * (1.0 - 0.012 * heave + 0.012 * beat)
	body.scale = Vector2(base_scale * wide, base_scale * tall)
	body.rotation = 0.032 * sin(stride) * up
	# Scaled and leaned about its foot, not its middle.
	var foot := Vector2(0.0, (FOOT_Y - FURNACE_Y) * _px)
	body.position = foot - Vector2(0.0, FOOT_Y * _px * tall).rotated(body.rotation)
	position = body.position
	rotation = body.rotation
	scale = Vector2(wide, tall)
	_redraw()
	return fposmod((_clock * 2.6 - PI) / TAU, 1.0)


func _redraw() -> void:
	queue_redraw()
	_back.queue_redraw()


func _spot(canvas: CanvasItem, at: Vector2, size: float, cell: Rect2, color: Color) -> void:
	canvas.draw_texture_rect_region(Art.light(), Rect2((at - Vector2(size, size) / 2.0) * _px, Vector2(size, size) * _px), cell, color)


func _draw() -> void:
	# The furnace breathes; the worse the damage, the faster and rougher it burns.
	var breath: float = 0.5 + 0.5 * sin(_clock * (2.6 + wear * 1.3))
	var flicker: float = 1.0 if Detail.low else 0.9 + 0.1 * sin(_clock * 23.0) * sin(_clock * 7.3)
	_spot(self, Vector2(0, 20), 74.0 + wear * 12.0 + 10.0 * breath, Art.GLOW, Color(Palette.HEAT, (0.3 + 0.08 * wear + 0.16 * breath) * flicker))
	for step in range(1, wear + 1):
		var leaks: Array = LEAKS[step]
		for i in (1 if Detail.low else leaks.size()):
			var burn: float = 0.6 + 0.4 * sin(_clock * (3.0 + i) + step * 2.0 + i)
			_spot(self, leaks[i], 30.0 + 10.0 * burn, Art.GLOW, Color(Palette.HEAT, 0.5 * burn))
	if wear > 0 and not Detail.low:  # thin shafts of light, sweeping slowly out of the cracks
		for i in wear * 2:
			var turn: float = -PI / 2.0 + (i - wear + 0.5) * 0.62 + 0.12 * sin(_clock * 0.9 + i * 1.7)
			var long: float = 74.0 + 14.0 * sin(_clock * 1.3 + i * 2.1)
			draw_set_transform(Vector2(0, 12) * _px, turn)
			draw_texture_rect_region(Art.light(), Rect2(Vector2(10.0, -7.0) * _px, Vector2(long, 14.0) * _px), Art.BEAM, Color(1.0, 0.78, 0.45, 0.16 + 0.05 * wear))
		draw_set_transform(Vector2.ZERO)
	_draw_splinters(self, true)


## Its broken crystal, carried around it in a tilted ring: half passes before it and half behind.
func _draw_splinters(canvas: CanvasItem, front: bool) -> void:
	var count: int = SPLINTERS_LOW if Detail.low else SPLINTERS
	var open: float = 0.35 + 0.65 * risen()
	for i in count:
		var around: float = _clock * 0.38 + TAU * i / count
		if (sin(around) > 0.0) != front:
			continue
		var near: float = sin(around)
		var reach: float = (70.0 + 9.0 * sin(i * 2.4)) * open
		var at := Vector2(cos(around) * reach, near * reach * 0.34 - 8.0 + 13.0 * sin(i * 1.9) + 3.0 * sin(_clock * 1.7 + i))
		var size: float = (19.0 + 6.0 * sin(i * 3.1)) * (1.0 + 0.2 * near) * _px
		canvas.draw_set_transform(at * _px, _clock * (0.5 + 0.13 * (i % 3)) + i)
		canvas.draw_texture_rect_region(Art.light(), Rect2(-size / 2.0, -size / 2.0, size, size), Art.SPLINTER, Color(VIOLET, 0.85 + 0.15 * near))
	canvas.draw_set_transform(Vector2.ZERO)


## Its last moment, once the sim has taken it away: the ruin sinks and goes dark
## under what it let go. height is how much of it stood. Adds itself to host, and frees itself.
static func fall(host: Node2D, at: Vector2, base_scale: float, px: float, z: int, height: float = 1.0) -> void:
	var ruin := Sprite2D.new()
	ruin.texture = texture(3)
	ruin.z_as_relative = false
	ruin.z_index = z
	host.add_child(ruin)
	var foot: Vector2 = at + Vector2(0.0, (FOOT_Y - FURNACE_Y) * px)
	var sink := func(gone: float) -> void:
		var tall: float = height * (1.0 - 0.85 * gone * gone)
		ruin.scale = Vector2(base_scale * (1.0 + 0.1 * gone), base_scale * tall)
		ruin.position = foot - Vector2(0.0, FOOT_Y * px * tall)
		var hot: float = 1.0 + 0.5 * maxf(0.0, 1.0 - gone * 5.0)
		ruin.modulate = Color(hot, hot, hot, 1.0 - gone * gone)
	sink.call(0.0)
	var tween: Tween = ruin.create_tween()
	tween.tween_method(sink, 0.0, 1.0, FALL_S)
	tween.tween_callback(ruin.queue_free)
