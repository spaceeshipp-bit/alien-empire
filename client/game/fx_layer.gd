extends Node2D
## Short-lived light: tracers, railgun beams, splash rings, sparks, glass
## splinters and floating credits. Every effect is one cell of the shared light
## texture, drawn additively in one pass, so hundreds of them cost one node and
## one batch. They live in fixed arrays: nothing is allocated while they play,
## and when all slots are full new ones are dropped.

const Art := preload("res://game/art.gd")

const MAX_BITS := 420
const Z_FX := 12
enum { BEAM, RING, SPARK, SPLINTER, PUFF }
## Fields of one effect in _bits.
enum { KIND, X, Y, VX, VY, TURN, SPIN, SIZE, SIZE_END, WIDTH, LIFE, LIFE_MAX, FIELDS }

var shake: float = 0.0
var _bits: PackedFloat32Array = PackedFloat32Array()
var _colors: PackedColorArray = PackedColorArray()
var _count: int = 0
var _texts: Array = []  # [pos, text, color, life, max_life]
var _labels: Node2D
var _font: Font


func _init() -> void:
	_bits.resize(MAX_BITS * FIELDS)
	_colors.resize(MAX_BITS)
	material = Art.additive()
	z_index = Z_FX


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_labels = Node2D.new()  # outlined text can't add light, so it draws on its own
	_labels.draw.connect(_draw_texts)
	add_child(_labels)


func _add(kind: int, at: Vector2, velocity: Vector2, turn: float, spin: float, size: float, size_end: float, width: float, life: float, color: Color) -> void:
	if _count >= MAX_BITS:
		return
	var i: int = _count * FIELDS
	_bits[i + KIND] = kind
	_bits[i + X] = at.x
	_bits[i + Y] = at.y
	_bits[i + VX] = velocity.x
	_bits[i + VY] = velocity.y
	_bits[i + TURN] = turn
	_bits[i + SPIN] = spin
	_bits[i + SIZE] = size
	_bits[i + SIZE_END] = size_end
	_bits[i + WIDTH] = width
	_bits[i + LIFE] = life
	_bits[i + LIFE_MAX] = life
	_colors[_count] = color
	_count += 1


func tracer(from: Vector2, to: Vector2, color: Color, width: float, life: float) -> void:
	var line: Vector2 = to - from
	_add(BEAM, (from + to) / 2.0, Vector2.ZERO, line.angle(), 0.0, line.length(), 0.0, width, life, color)


## Lightning: a jagged line of short beams, with a branch forking off it.
func bolt(from: Vector2, to: Vector2, color: Color, width: float, life: float) -> void:
	var line: Vector2 = to - from
	var steps: int = clampi(int(line.length() / (width * 6.0)), 4, 9)
	var side: Vector2 = line.normalized().orthogonal()
	var at: Vector2 = from
	for i in steps:
		var next: Vector2 = to
		if i < steps - 1:
			next = from + line * ((i + 1.0) / steps) + side * randf_range(-1.0, 1.0) * line.length() * 0.11
		tracer(at, next, color, width, life)
		if i == steps / 2:
			tracer(at, at + (next - at).rotated(randf_range(0.5, 0.9) * (1.0 if randf() < 0.5 else -1.0)) * 1.2, color, width * 0.6, life * 0.7)
		at = next


## A machine blows up: a flash, a burst of fire, a ring, and metal flying in its side's color.
func explode(center: Vector2, color: Color, size: float) -> void:
	_add(SPARK, center, Vector2.ZERO, 0.0, 0.0, size * 0.75, 0.0, 0.0, 0.22, Color(1.0, 0.94, 0.8))
	flak(center, size * 0.8, Color(1.0, 0.54, 0.24), 0.5)
	ring(center, size * 0.2, size * 1.1, color, 4.0, 0.4)
	shatter(center, Color(0.86, 0.91, 0.96), 7, size * 3.4, size * 0.38, 0.7)
	shatter(center, color, 6, size * 4.2, size * 0.3, 0.6)


## A shell going off in the air: one flash, then puffs spread over its splash.
func flak(center: Vector2, radius: float, color: Color, life: float) -> void:
	_add(PUFF, center, Vector2.ZERO, randf() * TAU, 0.0, radius * 1.25, radius * 1.9, 0.9, life * 0.7, color)
	for i in 4:
		var away: Vector2 = Vector2.from_angle(TAU * (i + randf() * 0.7) / 4.0) * radius * randf_range(0.5, 0.72)
		_add(PUFF, center + away, away * 0.8, randf() * TAU, 1.5, radius * 0.3, radius * 0.75, 0.7, life * randf_range(0.7, 1.0), color.lerp(Color(1.0, 0.92, 0.75), randf() * 0.7))


## The line's thickness goes with the ring's size; width sets how strongly it shines.
func ring(center: Vector2, r0: float, r1: float, color: Color, width: float, life: float) -> void:
	_add(RING, center, Vector2.ZERO, 0.0, 0.0, r0, r1, clampf(width / 3.0, 0.6, 2.0), life, color)


func burst(center: Vector2, color: Color, count: int, speed: float, size: float, life: float) -> void:
	for i in count:
		var angle: float = TAU * (i + randf() * 0.6) / count
		_add(SPARK, center, Vector2.from_angle(angle) * speed * randf_range(0.5, 1.0), 0.0, 0.0,
				size * randf_range(0.6, 1.0), 0.0, 0.0, life, color)


## Fire thrown from one point to another: a stream of sparks that fan out as they fly.
func jet(from: Vector2, to: Vector2, color: Color, count: int, size: float, life: float) -> void:
	# What drag leaves of a spark's speed over its life carries it all the way.
	var pull: float = 6.32
	var speed: float = from.distance_to(to) * pull / (1.0 - exp(-pull * life))
	var aim: float = (to - from).angle()
	for i in count:
		var reach: float = (i + 1.0) / count
		_add(SPARK, from, Vector2.from_angle(aim + randf_range(-0.16, 0.16)) * speed * reach * randf_range(0.85, 1.1), 0.0, 0.0,
				size * (0.6 + 0.7 * reach), 0.0, 0.0, life, color.lightened(0.45 * (1.0 - reach)))


## Something made of glass breaks: splinters tumble out, half clear glass and half its own color.
func shatter(center: Vector2, color: Color, count: int, speed: float, size: float, life: float) -> void:
	for i in count:
		var angle: float = TAU * (i + randf() * 0.8) / count
		var tint: Color = color if i % 2 == 0 else Color(0.86, 0.78, 1.0)
		_add(SPLINTER, center + Vector2.from_angle(angle) * size * 0.4, Vector2.from_angle(angle) * speed * randf_range(0.35, 1.0),
				angle + randf() * 2.0, randf_range(-9.0, 9.0), size * randf_range(0.5, 1.15), 0.0, 0.0, life * randf_range(0.7, 1.0), tint)


func text(at: Vector2, value: String, color: Color) -> void:
	_texts.append([at, value, color, 0.9, 0.9])


func _process(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 3.0)
	if not _texts.is_empty():
		for i in range(_texts.size() - 1, -1, -1):
			_texts[i][3] -= delta
			if _texts[i][3] <= 0.0:
				_texts.remove_at(i)
		_labels.queue_redraw()
	if _count == 0:
		return
	var drag: float = pow(0.9, delta * 60.0)
	var n: int = 0
	while n < _count:
		var i: int = n * FIELDS
		_bits[i + LIFE] -= delta
		if _bits[i + LIFE] <= 0.0:  # the last one takes its slot
			_count -= 1
			var last: int = _count * FIELDS
			for f in FIELDS:
				_bits[i + f] = _bits[last + f]
			_colors[n] = _colors[_count]
			continue
		_bits[i + X] += _bits[i + VX] * delta
		_bits[i + Y] += _bits[i + VY] * delta
		_bits[i + VX] *= drag
		_bits[i + VY] *= drag
		_bits[i + TURN] += _bits[i + SPIN] * delta
		n += 1
	queue_redraw()


func _draw() -> void:
	var light: Texture2D = Art.light()
	var unit := Rect2(-0.5, -0.5, 1.0, 1.0)
	for n in _count:
		var i: int = n * FIELDS
		var at := Vector2(_bits[i + X], _bits[i + Y])
		var left: float = _bits[i + LIFE] / _bits[i + LIFE_MAX]
		var size: float = _bits[i + SIZE]
		var color: Color = _colors[n]
		match int(_bits[i + KIND]):
			BEAM:
				var width: float = _bits[i + WIDTH] * (0.5 + 0.5 * left)
				draw_set_transform(at, _bits[i + TURN], Vector2(size, width * 3.4))
				draw_texture_rect_region(light, unit, Art.BEAM, Color(color, left))
				draw_set_transform(at, _bits[i + TURN], Vector2(size, width))
				draw_texture_rect_region(light, unit, Art.BEAM, Color(1.0, 1.0, 1.0, left * 0.6))
			RING:
				var gone: float = 1.0 - left
				var across: float = lerpf(size, _bits[i + SIZE_END], 1.0 - left * left * left) * 2.0 * 100.0 / 88.0
				draw_set_transform(at, 0.0, Vector2(across, across))
				draw_texture_rect_region(light, unit, Art.RING, Color(color, (1.0 - gone * gone) * _bits[i + WIDTH] * 0.7))
			SPARK:
				var dot: float = size * 4.0 * (0.35 + 0.65 * left)
				draw_set_transform(at, 0.0, Vector2(dot, dot))
				draw_texture_rect_region(light, unit, Art.SPARK, Color(color, left))
			PUFF:
				var wide: float = lerpf(_bits[i + SIZE_END], size, left * left)
				draw_set_transform(at, _bits[i + TURN], Vector2(wide, wide))
				draw_texture_rect_region(light, unit, Art.PUFF, Color(color, left * _bits[i + WIDTH]))
			SPLINTER:
				draw_set_transform(at, _bits[i + TURN], Vector2(size, size) * (0.55 + 0.45 * left))
				draw_texture_rect_region(light, unit, Art.SPLINTER, Color(color, minf(1.0, left * 1.8)))
	draw_set_transform(Vector2.ZERO)


func _draw_texts() -> void:
	for t: Array in _texts:
		var f: float = t[3] / t[4]
		var at: Vector2 = t[0] + Vector2(-30, -28.0 * (1.0 - f))
		_labels.draw_string_outline(_font, at, t[1], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, 6, Color(0.05, 0.04, 0.1, f * 0.8))
		_labels.draw_string(_font, at, t[1], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, Color(t[2] as Color, minf(1.0, f * 1.6)))
