extends Node2D
## What shows between the plates: the violet deep, slow clouds and stars. It lies far
## below, so it moves less than the map does. Drawn in screen pixels.

const Detail := preload("res://game/detail.gd")
const Sketch := preload("res://game/sketch.gd")
const Ground := preload("res://game/ground.gd")

const SLOWER := 0.35  # how much of the map's movement the deep follows
const PATCH := Vector2(1400, 1900)  # the stars repeat after this much

var _back := MeshInstance2D.new()
var _stars: Array = []


func _ready() -> void:
	add_child(_back)
	var stars: ArrayMesh = _patch()
	for i in 4:
		var one := MeshInstance2D.new()
		one.mesh = stars
		add_child(one)
		_stars.append(one)
	_fit()
	get_viewport().size_changed.connect(_fit)


func _fit() -> void:
	var to: Vector2 = get_viewport_rect().size
	var deep: Color = Ground.HOME_LOOK["void_deep"]
	var bright: Color = Ground.HOME_LOOK["void"]
	var back := Sketch.new()
	back.quad(Vector2.ZERO, Vector2(to.x, 0), Vector2(to.x, to.y * 0.5), Vector2(0, to.y * 0.5), deep, deep, bright, bright)
	back.quad(Vector2(0, to.y * 0.5), Vector2(to.x, to.y * 0.5), to, Vector2(0, to.y), bright, bright, deep, deep)
	_back.mesh = back.mesh()


## at: where the map's corner is on the screen.
func follow(at: Vector2) -> void:
	var start := Vector2(fposmod(at.x * SLOWER, PATCH.x), fposmod(at.y * SLOWER, PATCH.y)) - PATCH
	for i in 4:
		_stars[i].position = start + PATCH * Vector2(i % 2, i / 2)


func _patch() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var sketch := Sketch.new()
	var mist: Color = Ground.HOME_LOOK["mist"]
	for i in (4 if Detail.low else 9):
		var reach := Vector2(rng.randf_range(180, 330), rng.randf_range(120, 230))
		var at := Vector2(rng.randf_range(reach.x, PATCH.x - reach.x), rng.randf_range(reach.y, PATCH.y - reach.y))
		sketch.disc(at, reach, Color(mist, rng.randf_range(0.14, 0.3)), Color(mist, 0.0), 0.0, 24)
	for i in (90 if Detail.low else 240):
		var at := Vector2(rng.randf() * PATCH.x, rng.randf() * PATCH.y)
		var size: float = rng.randf_range(0.7, 2.0)
		if size > 1.6:
			sketch.disc(at, Vector2.ONE * size * 3.5, Color(0.85, 0.6, 1.0, 0.4), Color(0.6, 0.3, 1.0, 0.0), 0.0, 8)
		sketch.disc(at, Vector2.ONE * size, Color(1.0, 0.94, 1.0, 0.9), Color(1.0, 0.8, 1.0, 0.4), 0.0, 6)
	return sketch.mesh()
