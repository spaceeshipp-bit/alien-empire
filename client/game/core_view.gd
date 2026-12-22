extends Node2D
## The Core on screen: it breathes, reddens when hit, wears down in a raid, and
## falls. Yours is cyan and a rival's amber (docs/ART.md).

signal fallen

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const DamageView := preload("res://game/damage_view.gd")
const SCALE := 1.05
const FALL_S := 2.4
## When the falling Core bursts: before it, light is pulled in; after it, thrown out.
const BURST_AT := 0.9

var _glow: Sprite2D
var _body: Sprite2D
var _wear: DamageView
var _light: Node2D
var _tile: float = 80.0
var _color: Color = Palette.YOU
var _time: float = 0.0
var _hurt: float = 0.0
var _fall: float = -1.0  # seconds into the fall, or under 0
var _down: bool = false


func _init() -> void:
	_glow = Sprite2D.new()
	_glow.texture = Art.halo()
	_glow.material = Art.additive()
	add_child(_glow)
	_body = Sprite2D.new()
	_body.texture = Art.core()
	add_child(_body)
	_wear = DamageView.new()
	add_child(_wear)
	_light = Node2D.new()
	_light.material = Art.additive()
	_light.z_index = 11
	_light.draw.connect(_draw_fall)
	add_child(_light)


func setup(tile_px: float, side: String = Art.YOURS) -> void:
	_tile = tile_px
	_color = Art.side_color(side)
	_body.material = Art.livery(side)
	_body.position = Vector2.ZERO
	_wear.setup(tile_px * 1.7, -tile_px * 1.2)
	_hurt = 0.0
	_fall = -1.0
	_down = false
	animate(0.0)


## A raid's Core has health; in the campaign it has lives, and this is never called.
func set_health(ratio: float) -> void:
	if ratio < _wear.ratio:
		_hurt = maxf(_hurt, 0.5)
	_wear.set_health(ratio)


func hit() -> void:
	_hurt = 1.0


## The Core is lost: it draws its light in, bursts, and is left dark and burning.
## Emits fallen when the burst has played out.
func fall() -> void:
	if _fall < 0.0:
		_fall = 0.0
		_wear.set_health(0.0)


func animate(delta: float) -> void:
	_time += delta
	_wear.animate(delta)
	_hurt = maxf(0.0, _hurt - delta * 2.0)
	var base: float = Art.sprite_scale(_tile) * SCALE
	if _fall >= 0.0:
		if not _down:
			_animate_fall(delta, base)
		return
	_body.scale = Vector2.ONE * base * (1.0 + 0.04 * sin(_time * 2.2))
	_body.modulate = Color.WHITE.lerp(Color(2.0, 0.5, 0.5), _hurt)
	var glow_px: float = _tile * (2.6 + 0.3 * sin(_time * 2.2) + 1.2 * _hurt)
	_glow.scale = Vector2.ONE * glow_px / (100.0 * Art.PX_PER_UNIT)
	_glow.modulate = Color(_color, 0.45).lerp(Color(Palette.DANGER, 0.7), _hurt)


func _animate_fall(delta: float, base: float) -> void:
	_fall += delta
	if _fall < BURST_AT:
		var strain: float = _fall / BURST_AT
		_body.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _tile * 0.05 * strain
		_body.scale = Vector2.ONE * base * (1.0 - 0.1 * strain)
		var hot: float = 1.0 + 1.5 * strain * absf(sin(_fall * 26.0))
		_body.modulate = Color(hot, hot, hot)
		_glow.scale = Vector2.ONE * _tile * lerpf(2.6, 1.1, strain) / (100.0 * Art.PX_PER_UNIT)
		_glow.modulate = Color(_color.lerp(Color.WHITE, strain), 0.5 + 0.5 * strain)
	else:
		_wear.ruin()
		_body.position = Vector2.ZERO
		_body.scale = Vector2.ONE * base * 0.97
		_body.modulate = Color(0.24, 0.24, 0.29)
		var left: float = 1.0 - minf(1.0, (_fall - BURST_AT) / (FALL_S - BURST_AT))
		_glow.scale = Vector2.ONE * _tile * (2.2 + 4.0 * left) / (100.0 * Art.PX_PER_UNIT)
		_glow.modulate = Color(Palette.HEAT, 0.16 + 0.7 * left * left)
	_light.queue_redraw()
	if _fall >= FALL_S:
		_down = true
		_light.queue_redraw()
		fallen.emit()


func _draw_fall() -> void:
	if _fall < 0.0 or _down:
		return
	var light: Texture2D = Art.light()
	var unit := Rect2(-0.5, -0.5, 1.0, 1.0)
	if _fall < BURST_AT:  # rings closing in
		for i in 3:
			var near: float = fposmod(_fall * 1.7 + i / 3.0, 1.0)
			_light.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * _tile * lerpf(6.0, 1.2, near))
			_light.draw_texture_rect_region(light, unit, Art.RING, Color(_color, near * 0.8))
		return
	var gone: float = (_fall - BURST_AT) / (FALL_S - BURST_AT)
	var left: float = 1.0 - gone
	var out: float = 1.0 - left * left * left
	for i in 12:  # rays, uneven so they don't look like a cog
		var angle: float = TAU * i / 12.0 + sin(i * 3.7) * 0.2
		var reach: float = _tile * (2.4 + 1.6 * absf(sin(i * 2.1))) * out
		_light.draw_set_transform(Vector2.from_angle(angle) * reach * 0.6, angle, Vector2(reach, _tile * 0.4 * left))
		_light.draw_texture_rect_region(light, unit, Art.BEAM, Color(_color.lerp(Color.WHITE, 0.4 * left), left * left))
	for i in 18:  # pieces of it
		var angle: float = TAU * i / 18.0 + sin(i * 5.3) * 0.25
		var far: float = _tile * (1.4 + 2.4 * absf(sin(i * 1.7))) * out
		var size: float = _tile * (0.22 + 0.22 * absf(sin(i * 4.1)))
		_light.draw_set_transform(Vector2.from_angle(angle) * far, angle + gone * (6.0 + i % 5), Vector2(size, size))
		_light.draw_texture_rect_region(light, unit, Art.SPLINTER, Color(_color if i % 2 == 0 else Palette.METAL, minf(1.0, left * 1.6)))
	for i in 3:
		var wide: float = _tile * (3.0 + 2.6 * i) * out
		_light.draw_set_transform(Vector2.ZERO, 0.0, Vector2(wide, wide))
		_light.draw_texture_rect_region(light, unit, Art.RING, Color(_color.lerp(Palette.HEAT, i / 3.0), left))
	var flash: float = maxf(0.0, 1.0 - gone * 3.5)
	_light.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * _tile * 7.0 * (0.6 + 0.4 * out))
	_light.draw_texture_rect_region(light, unit, Art.GLOW, Color(1.0, 0.95, 0.85, flash))
	_light.draw_set_transform(Vector2.ZERO)
