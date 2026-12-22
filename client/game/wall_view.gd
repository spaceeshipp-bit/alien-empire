extends Node2D
## One wall across a lane: posts units squeeze between, worn down as it is hit
## and rubble once it falls. Pooled or not: setup() starts it fresh.

const Art := preload("res://game/art.gd")
const DamageView := preload("res://game/damage_view.gd")

var _body: Sprite2D
var _wear: DamageView
var _scale: float = 1.0
var _shake: float = 0.0


func _init() -> void:
	_body = Sprite2D.new()
	add_child(_body)
	_wear = DamageView.new()
	add_child(_wear)


## facing is the way the lane runs here, as for units: 0 is down the screen.
func setup(tile_px: float, facing: float = 0.0, side: String = Art.YOURS) -> void:
	_scale = Art.sprite_scale(tile_px)
	_body.texture = Art.wall(false)
	_body.scale = Vector2(_scale, _scale)
	_body.rotation = facing
	_body.modulate = Color.WHITE
	_body.material = Art.livery(side)
	_wear.setup(tile_px * 0.8, -tile_px * 0.42)
	_shake = 0.0


func set_health(ratio: float) -> void:
	if ratio < _wear.ratio:
		_shake = 1.0
	_wear.set_health(ratio)


func destroy() -> void:
	_body.texture = Art.wall(true)
	_body.position = Vector2.ZERO
	_body.modulate = Color.WHITE
	_wear.ruin()


func animate(delta: float) -> void:
	_wear.animate(delta)
	if _wear.ruined or _shake <= 0.0:
		return
	_shake = maxf(0.0, _shake - delta * 6.0)
	_body.position = Vector2(sin(_shake * 40.0) * 2.5 * _shake, 0.0)
	_body.modulate = Color.WHITE.lerp(Color(1.8, 1.8, 1.8), _shake * 0.6)
