extends Node2D
## The region as the player sees it: sky and horizon, land, roads, armies, places, and the signs over
## them. One finger moves, two fingers or the wheel zoom, from a single fortress out to the whole
## world. It shows what it is given and decides nothing.

signal place_tapped(site: Dictionary)

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const LandPlan := preload("res://game/region/land_plan.gd")
const Detail := preload("res://game/detail.gd")
const Places := preload("res://game/region/places.gd")
const Columns := preload("res://game/region/columns.gd")
const Marks := preload("res://game/region/marks.gd")
const WorldPicture := preload("res://game/region/world_picture.gd")

const CLOSEST := 1.15
const FARTHEST := 0.19
const WHOLE := Vector2(0.28, 0.20)  # the whole world fades in between these zooms

var lens: Lens
var bounds := Rect2()
var land := Land.new()
var places := Places.new()
var columns := Columns.new()
var marks := Marks.new()
var whole := WorldPicture.new()
var _fingers: Dictionary = {}
var _moved: float = 0.0
var _speed: Vector2 = Vector2.ZERO


func _init() -> void:
	lens = land.lens
	add_child(land)
	for one: Node2D in [places.ground, columns, places, marks, whole]:
		add_child(one)
	for one: Node in [places, columns, marks]:
		one.set("lens", lens)
	marks.places = places


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if Detail.low else Viewport.MSAA_2X
	get_viewport().scaling_3d_scale = 0.75 if Detail.low else 1.0


func _exit_tree() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 1.0


## busy: Vector3(x, y, room) that needs open ground, in the rules' straight grid. All else is where bend() puts it.
func show_region(plan: LandPlan, busy: PackedVector3Array, roads: Array, sites: Array, around: Rect2) -> void:
	land.set_land(plan, busy)
	bounds = around
	land.lay_roads(roads, 92.0, 420.0)
	places.show_sites(sites)


func show_armies(armies: Array) -> void:
	columns.armies = armies
	marks.armies = armies


func look_at_land(at: Vector2, zoom: float) -> void:
	lens.eye = at
	lens.set_zoom(zoom)


func _process(delta: float) -> void:
	if land.plan == null:
		return
	if _fingers.is_empty() and _speed.length() > 4.0:
		_drag(_speed * delta)
		_speed *= exp(-delta * 5.0)
	var window: Vector2 = get_viewport_rect().size
	lens.middle = Vector2(window.x / 2.0, window.y * 0.68)
	var above: float = 1.0 - smoothstep(WHOLE.y, WHOLE.x, lens.zoom)  # how far out we are
	whole.modulate.a = above
	whole.visible = above > 0.0
	for one: Node2D in [places.ground, columns, places, marks]:
		one.visible = above < 1.0
	land.visible = above < 1.0
	if above >= 1.0:
		return
	land.see(window, Time.get_ticks_msec() / 1000.0)
	places.see(Rect2(Vector2.ZERO, window))
	columns.queue_redraw()
	marks.queue_redraw()


func _drag(by: Vector2) -> void:
	var from: Vector2 = lens.to_land(lens.middle)
	var to: Vector2 = lens.to_land(lens.middle + by)
	lens.eye = (lens.eye + (from - to)).clamp(bounds.position, bounds.end)


func zoom_by(factor: float) -> void:
	lens.set_zoom(clampf(lens.zoom * factor, FARTHEST, CLOSEST))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
			_speed = Vector2.ZERO
			if _fingers.size() == 1:
				_moved = 0.0
		else:
			if _fingers.size() == 1 and _moved < 14.0:
				_tap(event.position)
			_fingers.erase(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		if _fingers.size() == 1:
			_moved += event.relative.length()
			_drag(event.relative)
			_speed = event.velocity.limit_length(3000.0)
		else:
			_moved = 100.0
			var other: Vector2 = Vector2.ZERO
			for index: int in _fingers:
				if index != event.index:
					other = _fingers[index]
			zoom_by(clampf((event.position as Vector2).distance_to(other) / maxf(1.0, (_fingers[event.index] as Vector2).distance_to(other)), 0.8, 1.25))
		_fingers[event.index] = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_by(1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)


func _tap(at: Vector2) -> void:
	marks.chosen = -1
	var best: float = INF
	for i in places.sites.size():
		var reach: float = maxf(38.0, places.wide(places.sites[i]) * 0.45)
		var far: float = lens.to_screen(places.sites[i]["at"]).distance_to(at)
		if lens.zoom > WHOLE.x and far < reach and far < best:
			best = far
			marks.chosen = i
	if marks.chosen >= 0:
		place_tapped.emit(places.sites[marks.chosen])
