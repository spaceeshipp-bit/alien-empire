extends Node2D
## The colony from above: the ground, every building where it stands, empty plots,
## and its small life. Pans, zooms and says what was tapped; the base screen
## (scenes/base.gd) decides what that does. Screen sizes are in viewport pixels.

signal picked(view: BuildingView)
signal bubble(view: BuildingView)
signal sealed  # a tap on a foundation nothing can be built on yet
signal plot(type: String)

const Ground := preload("res://game/base/colony_ground.gd")
const PaintedGround := preload("res://game/base/painted_ground.gd")
const PaintedRampart := preload("res://game/base/painted_rampart.gd")
const BuildingView := preload("res://game/base/building_view.gd")
const WallFight := preload("res://game/base/wall_fight.gd")
const Life := preload("res://game/base/life.gd")
const Rampart := preload("res://game/base/rampart.gd")
const Plan := preload("res://game/base/plan.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Dress := preload("res://game/base/dress.gd")
const Detail := preload("res://game/detail.gd")
const S := preload("res://game/strings.gd")

const ZOOM := [0.25, 1.6]  # from half the city to one building
const START_ZOOM := 0.6  # the Nexus with what stands around it
const AFAR := 0.27  # the whole width of the city, almost
const CLOSE := 0.75  # near enough to look at one building
const FAST := 260.0  # base pixels a second: a finger put down on a faster slide stops it, and taps nothing
const SLIP := 14.0  # how far a finger may move and still be tapping
const ROOM := Vector2(130, 150)  # how much of the abyss shows beyond the base
const SIDES := [420.0, 4150.0]  # at the far left and right there is nothing to see above and below these
const HAULERS := 9
const HAULER_SPEED := 64.0

var views: Dictionary = {}  # building id -> BuildingView
var zoom: float = START_ZOOM
var middle: Vector2 = Plan.NEXUS  # the base pixel in the middle of the open area

var rampart: Rampart = Rampart.new() if Plan.old_look else PaintedRampart.new()

var _area := Rect2(0, 0, 720, 1280)
var _stage := Node2D.new()  # buildings and plots, nearest in front
var _air := Node2D.new()
var _spills := Node2D.new()  # the light painted buildings throw on the ground, all in one
var _craft: Life
var _falls: PaintedGround.Falls
var _painted: PaintedGround
var _plots: Dictionary = {}  # type -> Node2D
var _haulers: Array = []
var _drones: Array = []
var _touches: Dictionary = {}
var _moved: float = 0.0
var _speed := Vector2.ZERO
var _glide_to: Variant = null
var _glide_zoom: float = 0.0  # 0: the zoom stays
var _hold: float = 0.0  # before a glide sets out
var _pace: float = 9.0  # of a glide: how much of the way it takes in a second
var _at := Vector2.INF  # the middle a frame ago, while gliding
var _time: float = 0.0


func _init() -> void:
	var ground: Ground = Ground.new() if Plan.old_look else PaintedGround.new()
	add_child(ground)
	if ground is PaintedGround:
		_painted = ground
		_falls = _painted.falls
	rampart.setup(ground.walls())
	add_child(rampart)
	_stage.y_sort_enabled = true
	_stage.z_index = 2  # the shadows of its buildings lie one below, over the ground and under everything else
	rampart.z_index = 2
	_air.z_index = 2
	if not Plan.old_look:
		_spills.material = PaintedGround.pools()
		_spills.draw.connect(_draw_pools)
		for under: Node2D in [_spills, Life.new()]:
			under.z_index = 1
			add_child(under)
	add_child(_stage)
	add_child(_air)
	if Plan.old_look:
		_add_life()
	else:
		_craft = Life.new()
		_craft.air = true
		_air.add_child(_craft)
		if not Detail.low:
			_air.add_child(PaintedGround.rain())


## The part of the screen not under the bars.
func set_area(area: Rect2) -> void:
	_area = area
	_place()


## Shows Empire.buildings(). buildable: {type: {"blocked"}} for the empty plots.
func show_buildings(buildings: Array, buildable: Dictionary) -> void:
	var places: Dictionary = Plan.places(buildings)
	for b: Dictionary in buildings:
		if not places.has(b["id"]):
			continue
		var view: BuildingView = views.get(b["id"])
		if view == null:
			view = BuildingView.new()
			views[b["id"]] = view
			_stage.add_child(view)
			view.show_zoom(zoom)
		view.position = places[b["id"]]
		view.show_building(b)
	_spills.queue_redraw()
	if _falls != null:
		_falls.show_power(buildings)
		_painted.show_open(buildings)
	if _craft != null:
		_craft.sites = views.values().filter(func(v: BuildingView) -> bool: return v.upgrading()).map(func(v: BuildingView) -> Vector2: return v.position)
	var open: Dictionary = {}
	for p: Array in Plan.plots(buildings):
		var type: String = p[0]
		if not buildable.has(type):
			continue
		open[type] = true
		var ready: bool = str(buildable[type].get("blocked", "")).is_empty()
		var shown: Node2D = _plots.get(type)
		if shown == null:
			shown = _make_plot(type)
			_plots[type] = shown
			_stage.add_child(shown)
		shown.position = p[1]
		if bool(shown.get_meta("ready", not ready)) != ready:
			shown.set_meta("ready", ready)
			for child in shown.get_children():
				(child as CanvasItem).queue_redraw()
	for type: String in _plots.keys():
		if not open.has(type):
			(_plots[type] as Node2D).queue_free()
			_plots.erase(type)


## The light of its lamps on the ground around it: soft, flat, and strongest where the lamp is.
func _draw_pools() -> void:
	var kit: Texture2D = Art.texture("res://art/base/kit.webp")
	for view: BuildingView in views.values():
		var color: Color = (Dress.PAINTED.get(view.type, {"color": Palette.YOU}) as Dictionary)["color"]
		var key: String = "%s_%d" % [view.type, Plan.look(view.level)]
		if not Dress.Feet.AT.has(key):
			continue
		var share: float = float(Dress.Feet.AT[key][3]) / float(Dress.Feet.AT[view.type + "_15"][3])
		for p: Array in PaintedGround.POOLS.get(view.type, []):
			var size := Vector2(p[1], float(p[1]) * 0.6) * 2.0 * share
			_spills.draw_texture_rect_region(kit, Rect2(view.position + (p[0] as Vector2) * share - size / 2.0, size), Life.Kit.CELLS["light"], Color(color, p[2]))


func view_of(type: String) -> BuildingView:
	for view: BuildingView in views.values():
		if view.type == type:
			return view
	return null


func plot_at(type: String) -> Vector2:
	return (_plots[type] as Node2D).position


func _make_plot(type: String) -> Node2D:
	var out := Node2D.new()
	var pad := Node2D.new()
	pad.draw.connect(func() -> void:
		var ready: bool = out.get_meta("ready", false)
		var color: Color = Palette.YOU if ready else Palette.MUTED
		var ghost: Texture2D = Plan.sprite(type, 1)
		if Plan.old_look:
			var shape := PackedVector2Array()
			for i in 8:
				shape.append(Vector2.from_angle(TAU * (i + 0.5) / 8) * Vector2(98, 78) * Dress.USUAL)
			pad.draw_colored_polygon(shape, Color(0.03, 0.06, 0.12, 0.55))
			shape.append(shape[0])
			for i in 8:
				pad.draw_dashed_line(shape[i], shape[i + 1], Color(color, 0.9 if ready else 0.5), 3.0, 12.0)
			pad.draw_texture_rect(ghost, Rect2(-94, -103, 188, 188), false, Color(0.5, 0.85, 1.0, 0.34 if ready else 0.18))
		else:  # its foundation is painted: only a plan of light stands on it
			pad.draw_texture_rect_region(Art.texture("res://art/base/kit.webp"), Rect2(-190, -114, 380, 228), Life.Kit.CELLS["light"], Color(color, 0.20 if ready else 0.07))
			pad.draw_texture_rect(ghost, Dress.stand(type, ghost), false, Color(0.45, 0.85, 1.0, 0.40 if ready else 0.22))
		if ready:
			pad.draw_circle(Vector2(0, 0), 27, Palette.YOU)
			pad.draw_circle(Vector2(0, 0), 24, Color(0.05, 0.10, 0.19))
			pad.draw_line(Vector2(-11, 0), Vector2(11, 0), Palette.YOU, 5)
			pad.draw_line(Vector2(0, -11), Vector2(0, 11), Palette.YOU, 5)
	)
	var title := Node2D.new()
	title.z_index = 2  # as the names of what stands
	title.draw.connect(func() -> void:
		if zoom < BuildingView.NAMES_FROM:
			return
		var color: Color = Palette.YOU if out.get_meta("ready", false) else Palette.MUTED
		title.draw_set_transform(Vector2(0, 96), 0.0, Vector2.ONE / zoom)
		title.draw_string_outline(ThemeDB.fallback_font, Vector2(-150, 22), BuildingView.named(type), HORIZONTAL_ALIGNMENT_CENTER, 300, BuildingView.NAME_TEXT, 8, Color(0.02, 0.05, 0.1, 0.95))
		title.draw_string(ThemeDB.fallback_font, Vector2(-150, 22), BuildingView.named(type), HORIZONTAL_ALIGNMENT_CENTER, 300, BuildingView.NAME_TEXT, Color(color, 1.0))
	)
	out.add_child(pad)
	out.add_child(title)
	return out


# --- Moving around ---------------------------------------------------------------

func to_base(screen: Vector2) -> Vector2:
	return (screen - position) / zoom


func to_screen(at: Vector2) -> Vector2:
	return position + at * zoom


## Glides so that a place in the base sits at this share of the open area's height.
## near: the zoom to be at then, or 0 for the one there is.
func look_at_place(at: Vector2, share: float = 0.5, jump: bool = false, near: float = 0.0) -> void:
	if _hold > 0.0 or _pace < 9.0:  # the first look at the city, cut short
		near = near if near > 0.0 else START_ZOOM
		_hold = 0.0
		_pace = 9.0
	_glide_zoom = near
	var target: Vector2 = at + Vector2(0, (0.5 - share) * _area.size.y / (near if near > 0.0 else zoom))
	_speed = Vector2.ZERO
	if jump or Detail.low:
		zoom = near if near > 0.0 else zoom
		_glide_zoom = 0.0
		middle = target
		_glide_to = null
		_place()
	else:
		_glide_to = target


## The first look at the city: all of it, from far off, then slowly in to the Nexus. A finger stops it.
func look_from_afar() -> void:
	zoom = AFAR
	middle = Plan.NEXUS
	_place()
	_glide_to = Plan.NEXUS
	_glide_zoom = START_ZOOM
	_hold = 1.1
	_pace = 2.4


func gliding() -> bool:
	return _glide_to != null


## The same, from near enough to see it well.
func look_closely(at: Vector2, share: float = 0.5, jump: bool = false) -> void:
	look_at_place(at, share, jump, maxf(zoom, CLOSE))


## The part of the base on the screen.
func shown() -> Rect2:
	return Rect2(to_base(_area.position), _area.size / zoom)


func _place() -> void:
	if scale.x != zoom:
		scale = Vector2.ONE * zoom
		for view: BuildingView in views.values():
			view.show_zoom(zoom)
		for plot: Node2D in _plots.values():
			for child in plot.get_children():
				(child as CanvasItem).queue_redraw()
	var half: Vector2 = _area.size / 2.0 / zoom
	var land := Rect2(Vector2.ZERO, Plan.SIZE) if Plan.old_look else Plan.AREA
	var least: Vector2 = land.position + half - ROOM
	var most: Vector2 = land.end - half + ROOM
	middle.x = clampf(middle.x, least.x, most.x) if least.x < most.x else land.get_center().x
	var aside: float = smoothstep(900.0, 1700.0, absf(middle.x - Plan.NEXUS.x))
	least.y = lerpf(least.y, SIDES[0] + half.y, aside)
	most.y = lerpf(most.y, SIDES[1] - half.y, aside)
	middle.y = clampf(middle.y, least.y, most.y) if least.y < most.y else (least.y + most.y) / 2.0
	position = (_area.get_center() - middle * zoom).round()


## Feeds touches from the base screen. Mouse events count as one finger.
func touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed:
			if _touches.is_empty():
				_moved = 0.0 if _speed.length() < FAST else 1000.0
			else:
				_moved = 1000.0  # two fingers never tap
			_touches[t.index] = t.position
			_speed = Vector2.ZERO
			_glide_to = null
			_hold = 0.0
			_pace = 9.0
		else:
			var tapped: bool = _touches.size() == 1 and _touches.has(t.index) and _moved < SLIP
			_touches.erase(t.index)
			if tapped and not t.canceled:
				_tap(to_base(t.position))
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event
		if not _touches.has(d.index):
			return
		var before: Dictionary = _touches.duplicate()
		_touches[d.index] = d.position
		_moved += d.relative.length()
		if _moved < SLIP:
			return
		if _touches.size() == 1:
			middle -= d.relative / zoom
			_speed = _speed.lerp(-d.velocity / zoom, 0.5)
		else:
			var keys: Array = _touches.keys()
			var was: float = (before[keys[0]] as Vector2).distance_to(before[keys[1]])
			var is_now: float = (_touches[keys[0]] as Vector2).distance_to(_touches[keys[1]])
			zoom_at(((_touches[keys[0]] as Vector2) + _touches[keys[1]]) / 2.0, is_now / maxf(was, 1.0))
		_place()
	elif event is InputEventMagnifyGesture:
		zoom_at((event as InputEventMagnifyGesture).position, (event as InputEventMagnifyGesture).factor)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_at(event.position, 1.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1)


func zoom_at(screen: Vector2, by: float) -> void:
	var held: Vector2 = to_base(screen)
	zoom = clampf(zoom * by, ZOOM[0], ZOOM[1])
	middle = held + (_area.get_center() - screen) / zoom
	_place()


func _tap(at: Vector2) -> void:
	for view: BuildingView in views.values():
		if view.hit_bubble(at):
			bubble.emit(view)
			return
	var best: BuildingView = null
	for view: BuildingView in views.values():
		if view.hit(at) and (best == null or view.position.y > best.position.y):
			best = view
	if best != null:
		picked.emit(best)
		return
	for type: String in _plots:
		if ((at - (_plots[type] as Node2D).position) / (Vector2(108, 96) * Dress.USUAL)).length() < 1.0:
			plot.emit(type)
			return
	if not Plan.old_look and Plan.foundation_at(at):
		sealed.emit()


## A flash where something just happened: a finished upgrade, a collected load.
func flash(view: BuildingView, color: Color) -> void:
	if view == null or Detail.low:
		return
	for cell: Rect2 in [Art.RING, Art.GLOW]:
		var light: Sprite2D = Art.light_sprite(cell)
		light.position = view.position + Vector2(0, -20)
		light.modulate = color
		light.scale = Vector2.ONE * 0.4
		_air.add_child(light)
		var tween: Tween = light.create_tween().set_parallel()
		tween.tween_property(light, "scale", Vector2(3.4, 2.7), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(light, "modulate:a", 0.0, 0.6)
		tween.chain().tween_callback(light.queue_free)


## An invasion's fight at the wall, from its report. Returns the show, which says when it's over.
func show_fight(report: Dictionary) -> WallFight:
	var was: Array = [middle, zoom]
	look_at_place(Plan.GATE + Vector2(0, 40), 0.5, false, CLOSE)
	var show := WallFight.new()
	show.z_index = 2
	add_child(show)
	show.start(report, rampart.front(), rampart.gun_spots())
	show.over.connect(func() -> void:
		if _touches.is_empty():  # back to where the player was, unless they're looking around
			look_at_place(was[0], 0.5, false, was[1]))
	return show


# --- Small life --------------------------------------------------------------------

func _add_life() -> void:
	var round_trip: PackedVector2Array = Ground.rounds()
	for i in HAULERS:
		var body := Sprite2D.new()
		body.texture = Plan.part(["container_alloy", "container_energy", "container_xenite"][i % 3])
		body.scale = Vector2.ONE * 0.36
		var light: Sprite2D = Art.light_sprite(Art.GLOW)
		light.scale = Vector2.ONE * 0.8
		light.modulate = Color(Palette.YOU, 0.55)
		light.show_behind_parent = true
		body.add_child(light)
		add_child(body)
		_haulers.append([body, round_trip, float(i) / HAULERS])
	for i in 3:
		var drone := Sprite2D.new()
		drone.texture = Plan.part("drone")
		drone.scale = Vector2.ONE * 0.5
		var shade := Sprite2D.new()
		shade.texture = drone.texture
		shade.modulate = Color(0, 0, 0, 0.3)
		shade.scale = drone.scale
		_stage.add_child(shade)
		shade.z_index = 1
		_air.add_child(drone)
		var spark: Sprite2D = Art.light_sprite(Art.SPARK)
		spark.modulate = Palette.HEAT
		spark.position = Vector2(0, 40)
		spark.scale = Vector2.ONE * 0.7
		drone.add_child(spark)
		_drones.append({"drone": drone, "shade": shade, "spark": spark, "at": Plan.NEXUS + Vector2(0, i * 60)})


func _process(delta: float) -> void:
	if _hold > 0.0:
		_hold -= delta
	elif _glide_to != null:
		var share: float = 1.0 - exp(-delta * _pace)
		middle = middle.lerp(_glide_to, share)
		if _glide_zoom > 0.0:
			zoom = lerpf(zoom, _glide_zoom, share)
		var near: bool = _glide_zoom <= 0.0 or absf(zoom - _glide_zoom) < 0.004
		var there: bool = near and middle.distance_to(_glide_to) < 1.0
		if there and _glide_zoom > 0.0:
			zoom = _glide_zoom
		var aimed: Vector2 = middle
		_place()
		var held: bool = near and _at == middle and aimed != middle
		_at = middle
		if there or held:  # there, or held back by the base's edge
			_glide_to = null
			_pace = 9.0
			_at = Vector2.INF
			if _glide_zoom > 0.0:
				zoom = _glide_zoom
				_glide_zoom = 0.0
				_place()
	elif _touches.is_empty() and _speed.length() > 12.0:
		middle += _speed * delta
		_speed *= exp(-delta * 4.5)
		_place()
	if Detail.low:
		return
	_time += delta
	_spills.modulate.a = 0.88 + 0.12 * sin(_time * 1.3)
	for h: Array in _haulers:
		var road: PackedVector2Array = h[1]
		var length: float = _length(road)
		var gone: float = fposmod(float(h[2]) * length + _time * HAULER_SPEED, length)
		(h[0] as Sprite2D).position = _along(road, gone) + Vector2(0, -4)
	_fly(delta)


## Builder drones work on whatever is being upgraded, or tour the colony.
func _fly(delta: float) -> void:
	var sites: Array = []
	for view: BuildingView in views.values():
		if view.upgrading():
			sites.append(view)
	for i in _drones.size():
		var d: Dictionary = _drones[i]
		var phase: float = _time * 0.8 + i * 2.1
		var target: Vector2
		var works: bool = not sites.is_empty() and i < 2
		if works:
			var site: BuildingView = sites[i % sites.size()]
			target = site.position + Vector2(cos(phase * 1.3), sin(phase * 1.3) * 0.7) * site.half() * 0.8 + Vector2(0, -50)
		else:
			target = Plan.NEXUS + Vector2(sin(phase * 0.21) * 620.0, 300.0 + cos(phase * 0.13 + i) * 900.0)
		d["at"] = (d["at"] as Vector2).lerp(target, 1.0 - exp(-delta * 1.6))
		var drone: Sprite2D = d["drone"]
		drone.position = d["at"] + Vector2(0, sin(phase * 5.0) * 3.0)
		drone.rotation = clampf((target.x - drone.position.x) * 0.003, -0.25, 0.25)
		(d["shade"] as Sprite2D).position = d["at"] + Vector2(18, 58)
		(d["spark"] as Sprite2D).visible = works and fposmod(_time * 7.0 + i * 1.7, 3.0) < 1.6


static func _length(path: PackedVector2Array) -> float:
	var out: float = 0.0
	for i in path.size() - 1:
		out += path[i].distance_to(path[i + 1])
	return out


static func _along(path: PackedVector2Array, distance: float) -> Vector2:
	var left: float = distance
	for i in path.size() - 1:
		var length: float = path[i].distance_to(path[i + 1])
		if left <= length:
			return path[i].lerp(path[i + 1], left / maxf(length, 0.001))
		left -= length
	return path[path.size() - 1]
