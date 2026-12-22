extends Node2D
## An invasion's fight, shown at the wall as it was settled: the Chorus drifts in from
## the abyss, the guns on the wall answer, and those the report says fell shatter.
## What's left of a swarm that won sings at the wall, and is gone.

signal over

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Detail := preload("res://game/detail.gd")
const FxLayer := preload("res://game/fx_layer.gd")

const MOST := 18
const MOST_LOW := 8
const FAR := 240.0  # how far outside the wall they appear
const WALK := 2.2
const FIGHT := 3.0
const SHOT_EVERY := 0.09
const SIDE := 46.0  # an alien's size

var _aliens: Array = []  # {"body", "from", "to", "late", "dies"}
var _guns: PackedVector2Array
var _fx: Node2D
var _won: bool = false
var _time: float = 0.0
var _shot: float = 0.0
var _broke: bool = false


func start(report: Dictionary, wall: PackedVector2Array, guns: PackedVector2Array) -> void:
	_guns = guns
	_won = report["won"]
	_fx = FxLayer.new()
	var side: Dictionary = report["sides"]["them"]
	var sent: int = 0
	var fell: int = 0
	for id: String in side:
		sent += int(side[id]["sent"])
		fell += int(side[id]["lost"])
	var shown: int = mini(sent, MOST_LOW if Detail.low else MOST)
	var dying: int = shown if _won else shown * fell / maxi(1, sent)
	# The near side of the wall: the first guns stand there, and the camera looks there.
	var posts: Array = Array(wall)
	posts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y)
	posts = posts.slice(0, maxi(4, posts.size() / 4))
	posts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	for i in shown:
		var id: String = _type_at(side, float(i) / shown * sent)
		var post: Vector2 = posts[(i * 7 + 3) % posts.size()]
		var out := Vector2(0, 1).rotated(-clampf((post.x - 480.0) / 480.0, -1.0, 1.0) * 0.5)
		var body := Sprite2D.new()
		body.texture = Art.alien(id)
		body.scale = Vector2.ONE * SIDE * (1.0 + Art.alien_units(id) / 200.0) / maxf(1.0, body.texture.get_size().x)
		body.position = post + out * FAR
		body.modulate.a = 0.0
		add_child(body)
		_aliens.append({"body": body, "from": body.position, "to": post + out * (40.0 + 16.0 * (i % 3)), "late": 0.12 * (i % 6),
				"dies": WALK * 0.7 + FIGHT * (i + 1) / maxi(1, dying) if i < dying else INF})
	_fx.top_level = true  # the colony is zoomed, and this layer must not be: it draws in screen pixels
	add_child(_fx)


static func _type_at(side: Dictionary, n: float) -> String:
	for id: String in side:
		n -= float(side[id]["sent"])
		if n < 0.0:
			return id
	return side.keys()[-1]


func _process(delta: float) -> void:
	_time += delta
	_shot -= delta
	var alive: Array = []
	for a: Dictionary in _aliens:
		var body: Sprite2D = a["body"]
		if not body.visible:
			continue
		var gone: float = clampf((_time - float(a["late"])) / WALK, 0.0, 1.0)
		body.position = (a["from"] as Vector2).lerp(a["to"], ease(gone, 0.7)) + Vector2(sin(_time * 2.0 + a["late"] * 9.0) * 5.0, cos(_time * 2.6 + a["late"] * 7.0) * 4.0)
		body.modulate.a = minf(1.0, gone * 4.0)
		if _time >= float(a["dies"]):
			body.visible = false
			_fx.shatter(body.global_position, Palette.HIVE, 8, 130.0, 12.0, 0.6)
			_fx.ring(body.global_position, 5.0, 28.0, Palette.EYE, 3.0, 0.3)
		elif gone > 0.35:
			alive.append(body)
	if _shot <= 0.0 and not alive.is_empty() and not _guns.is_empty() and not _broke:
		_shot = SHOT_EVERY * (3.0 if Detail.low else 1.0)
		var at: Vector2 = (alive.pick_random() as Sprite2D).position
		var from: Vector2 = _guns[0]
		for gun: Vector2 in _guns:
			if gun.distance_squared_to(at) + randf() * 60000.0 < from.distance_squared_to(at):
				from = gun
		_fx.tracer(to_global(from), to_global(at), Palette.YOU, 5.0, 0.14)
		_fx.burst(to_global(at), Palette.EYE, 3, 60.0, 4.0, 0.2)
	if not _won and not _broke and _time >= WALK + FIGHT:
		_broke = true
		for a: Dictionary in _aliens:  # the wall rings where they stand
			if (a["body"] as Sprite2D).visible:
				_fx.ring((a["body"] as Sprite2D).global_position, 10.0, 90.0, Palette.DANGER, 5.0, 0.7)
				var tween: Tween = create_tween()
				tween.tween_property(a["body"], "self_modulate:a", 0.0, 0.7)
	if _time >= WALK + FIGHT + 1.0:
		set_process(false)
		over.emit()
		queue_free()
