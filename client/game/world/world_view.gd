extends Node2D
## The sector map itself (D-048): ground, sites, and armies on the way, under one
## camera. One finger drags, two pinch, a tap goes to pick_at(). It only shows
## what it's handed and reports taps; scenes/world.gd holds the rules and the panels.

signal tapped(at: Vector2)
signal site_tapped(site_id: String)
signal march_tapped(march_id: Variant)
signal battle_tapped(report_id: String)
signal ground_tapped(tile: Vector2i)

const Palette := preload("res://art/palette.gd")
const Abyss := preload("res://game/world/abyss.gd")
const WorldGround := preload("res://game/world/world_ground.gd")
const WorldArt := preload("res://game/world/world_art.gd")
const WorldText := preload("res://game/world/world_text.gd")
const SiteMark := preload("res://game/world/site_mark.gd")
const MarchLines := preload("res://game/world/march_lines.gd")
const MarchMark := preload("res://game/world/march_mark.gd")

const BattleShow := preload("res://game/world/battle_show.gd")

const TILE := 100.0
const ZOOM_MIN := 0.3
const ZOOM_MAX := 1.7
const ZOOM_START := 0.95
## A finger that moved less than this, in pixels, meant to tap.
const SLIP := 18.0
const TAP_REACH := 44.0  # how near a site or an army a tap must be, in screen pixels
const GLIDE := 5.0  # how fast a flick dies down

var config: RefCounted
var zoom: float = ZOOM_START
var center := Vector2.ZERO  # the middle of the screen, in map pixels
var sites: Dictionary = {}  # id -> site
var owners: Dictionary = {}  # site id of a base -> "yours", "guild" or "rival"
var home_id: String = ""
## Ids of armies on their way to attack you.
var incoming: Array = []
var _size := Vector2.ONE  # the map, in pixels at zoom 1
var _marches: Array = []
var _abyss := Abyss.new()
var _board := Node2D.new()
var _ground := WorldGround.new()
var _ring := Node2D.new()
var _lines := MarchLines.new()
var _site_layer := Node2D.new()
var _march_layer := Node2D.new()
var _marks: Dictionary = {}  # site id -> SiteMark
var _movers: Dictionary = {}  # march id -> MarchMark
var _fingers: Dictionary = {}  # touch index -> where it is
var _pressed_at := Vector2.ZERO
var _dragged: bool = false
var _fling := Vector2.ZERO
var _goal: Variant = null  # where the camera is gliding to
var _picked: Variant = null  # a site id, a march id or a Vector2i tile
var _picked_kind: String = ""
var _time: float = 0.0
var _shows: Dictionary = {}  # site id -> BattleShow
var _show_layer := Node2D.new()
var _shown := Vector4.INF
var _more_ground: bool = false


func _init() -> void:
	add_child(_abyss)
	add_child(_board)
	for layer: Node in [_ground, _ring, _lines, _site_layer, _march_layer, _show_layer]:
		_board.add_child(layer)
	_ring.draw.connect(_draw_ring)


func setup(unit_config: RefCounted, map: Dictionary) -> void:
	config = unit_config
	_size = Vector2(float(map["width"]), float(map["height"])) * TILE
	show_sites(map)
	_ground.setup(map)
	if sites.has(home_id):
		center = spot_of(home_id)
	_apply(true)


func show_sites(map: Dictionary) -> void:
	sites.clear()
	owners.clear()
	for site: Dictionary in map["sites"]:
		sites[String(site["id"])] = site
		if site["kind"] in ["home", "guild", "rival"]:
			owners[String(site["id"])] = WorldArt.whose_site(site, owners)
			if site["kind"] == "home":
				home_id = site["id"]
	for id: String in _marks.keys():
		if not sites.has(id):
			_marks[id].queue_free()
			_marks.erase(id)
	for id: String in sites:
		if not _marks.has(id):
			_marks[id] = SiteMark.new()
			_site_layer.add_child(_marks[id])
		_marks[id].show_site(sites[id], WorldArt.whose_site(sites[id], owners), WorldText.site_name(sites[id]))
		_marks[id].set_zoom(zoom)
	_ring.queue_redraw()


## marches: what the empire returns. now: whole seconds.
func show_marches(marches: Array, now: int) -> void:
	_marches = marches
	incoming.clear()
	var mine: Dictionary = {}  # tiles where your armies stand
	for march: Dictionary in marches:
		if whose_march(march) == WorldArt.YOURS and march["phase"] == "busy":
			mine[Vector2i(int(march["to"][0]), int(march["to"][1]))] = true
	var seen: Dictionary = {}
	for march: Dictionary in marches:
		var id: Variant = march["id"]
		seen[id] = true
		var whose: String = whose_march(march)
		var to: String = march.get("to_site", "")
		if whose == WorldArt.RIVAL and march["order"] == "attack" and march["phase"] == "out":
			if to == home_id or sites.has(to) and site_owner(to) == WorldArt.YOURS or mine.has(Vector2i(int(march["to"][0]), int(march["to"][1]))):
				incoming.append(id)
		if not _movers.has(id):
			_movers[id] = MarchMark.new()
			_march_layer.add_child(_movers[id])
		var mover: MarchMark = _movers[id]
		mover.show_march(march, whose, incoming.has(id), WorldArt.leader(config, march.get("army", {})), now, _picked_kind == "march" and _picked == id)
		mover.face(_target(march) - _start(march))
		# An army standing at a site is the site's business, unless it's yours at work.
		mover.visible = march["phase"] != "busy" or whose == WorldArt.YOURS and march["order"] != "camp"
	for id: Variant in _movers.keys():
		if not seen.has(id):
			_movers[id].queue_free()
			_movers.erase(id)
	move(float(now))


## Puts every army where it is at this moment, in seconds with fractions, so they glide.
func move(clock: float) -> void:
	var lines: Array = []
	for march: Dictionary in _marches:
		var mover: MarchMark = _movers.get(march["id"])
		if mover == null:
			continue
		# Whoever leaves a fight, or stays to work the place, is still in it while it plays.
		var fighting: bool = march["phase"] != "out" and is_fighting(march.get("from_site" if march["phase"] == "back" else "to_site", ""))
		if march["phase"] == "back":
			mover.visible = not fighting
		if fighting:
			mover.visible = false
			continue
		var at: Vector2 = where(march, clock)
		mover.position = at + (Vector2(0, -46) / zoom if march["phase"] == "busy" else Vector2.ZERO)
		mover.scale = Vector2.ONE / zoom * clampf(zoom * 1.5, 0.62, 1.0)  # a little smaller from far off
		if march["phase"] == "busy":
			continue
		var whose: String = whose_march(march)
		lines.append({"a": at, "b": _target(march), "order": march["order"], "back": march["phase"] == "back",
			"color": WorldArt.color(whose), "danger": incoming.has(march["id"]), "chosen": _picked_kind == "march" and _picked == march["id"]})
	_lines.marches = lines


# --- Fights ---------------------------------------------------------------------------------

## Plays a settled fight from its report, if its place is on the screen. Returns whether it does.
func show_battle(report: Dictionary) -> bool:
	var id: String = report["site"]
	var at: Vector2 = (Vector2(float(report["x"]), float(report["y"])) + Vector2(0.5, 0.5)) * TILE
	if not get_viewport_rect().grow(-40.0).has_point(to_screen(at)):
		return false
	if _shows.has(id):
		_shows[id].free()
	var other: String = report["them"]["site"]
	var from: Vector2 = spot_of(home_id) if report["attacking"] and sites.has(home_id) else spot_of(other) if sites.has(other) else at - Vector2.RIGHT
	var show := BattleShow.new()
	_show_layer.add_child(show)
	show.position = at
	show.scale = Vector2.ONE / zoom
	show.play(report, at - from, WorldArt.CHORUS if other.is_empty() else String(owners.get(other, WorldArt.RIVAL)), PackedStringArray(config.unit_ids()))
	_shows[id] = show
	_mark_fight(id, true)
	show.finished.connect(_mark_fight.bind(id, false))
	show.tree_exiting.connect(func() -> void:
		_shows.erase(id)
		_mark_fight(id, false)
	)
	return true


func is_fighting(site_id: String) -> bool:
	return _shows.has(site_id) and _shows[site_id].fighting()


func _mark_fight(id: String, on: bool) -> void:
	if _marks.has(id) and is_instance_valid(_marks[id]):
		_marks[id].fighting = on


func whose_march(march: Dictionary) -> String:
	var owner_id: String = str(march["owner"])
	return owners.get(owner_id, WorldArt.YOURS if owner_id in ["", "you", "player"] else WorldArt.RIVAL)


func site_owner(id: String) -> String:
	return WorldArt.whose_site(sites[id], owners) if sites.has(id) else ""


func find_march(id: Variant) -> Dictionary:
	for one: Dictionary in _marches:
		if one["id"] == id:
			return one
	return {}


## Where an army is, in map pixels.
func where(march: Dictionary, clock: float) -> Vector2:
	if march["phase"] == "busy":
		return _target(march)
	var whole: float = maxf(1.0, float(march["arrives"]) - float(march["departs"]))
	return _start(march).lerp(_target(march), clampf((clock - float(march["departs"])) / whole, 0.0, 1.0))


func _start(march: Dictionary) -> Vector2:
	return (Vector2(float(march["from"][0]), float(march["from"][1])) + Vector2(0.5, 0.5)) * TILE


func _target(march: Dictionary) -> Vector2:
	return (Vector2(float(march["to"][0]), float(march["to"][1])) + Vector2(0.5, 0.5)) * TILE


func spot_of(site_id: String) -> Vector2:
	return (Vector2(float(sites[site_id]["x"]), float(sites[site_id]["y"])) + Vector2(0.5, 0.5)) * TILE


# --- What's picked ----------------------------------------------------------------------

func pick_site(id: String) -> void:
	_pick("site", id)


func pick_march(id: Variant) -> void:
	_pick("march", id)


func pick_tile(tile: Vector2i) -> void:
	_pick("tile", tile)


func pick_nothing() -> void:
	_pick("", null)


func _pick(kind: String, what: Variant) -> void:
	_picked_kind = kind
	_picked = what
	_ring.queue_redraw()


func _draw_ring() -> void:
	var beat: float = 0.5 + 0.5 * sin(_time * 4.0)
	if sites.has(home_id) and not incoming.is_empty():  # your base, while someone is coming
		var at: Vector2 = spot_of(home_id)
		for i in 2:
			var share: float = fposmod(_time * 0.6 + i * 0.5, 1.0)
			_ring.draw_arc(at, lerpf(230.0, 95.0, share), 0.0, TAU, 56, Color(Palette.DANGER, share * 0.9), 6.0 / zoom, true)
	if _picked_kind == "site" and sites.has(_picked):
		var reach: float = maxf(52.0, (_marks[_picked] as SiteMark).reach() * 0.9)
		_brackets(spot_of(_picked), reach + 6.0 * beat, Palette.EYE if site_owner(_picked) == WorldArt.NOBODY else WorldArt.color(site_owner(_picked)))
	elif _picked_kind == "tile":
		var tile := Vector2(_picked as Vector2i) * TILE
		_ring.draw_rect(Rect2(tile + Vector2(8, 8), Vector2(84, 84)), Color(Palette.YOU, 0.16 + 0.1 * beat))
		_brackets(tile + Vector2(50, 50), 46.0 + 3.0 * beat, Palette.YOU)


func _brackets(at: Vector2, reach: float, color: Color) -> void:
	var lines := PackedVector2Array()
	for turn: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var corner: Vector2 = at + turn * reach
		lines.append_array(PackedVector2Array([corner, corner - Vector2(turn.x * reach * 0.36, 0), corner, corner - Vector2(0, turn.y * reach * 0.36)]))
	_ring.draw_multiline(lines, Color(0.02, 0.03, 0.08, 0.8), 9.0 / zoom)
	_ring.draw_multiline(lines, color, 4.0 / zoom)


# --- The camera ----------------------------------------------------------------------------

func to_screen(map_px: Vector2) -> Vector2:
	return (map_px - center) * zoom + get_viewport_rect().size / 2.0


func to_map(screen: Vector2) -> Vector2:
	return (screen - get_viewport_rect().size / 2.0) / zoom + center


## Glides to a spot. lift: how far above the middle of the screen it should end up, in pixels.
func go_to(map_px: Vector2, lift: float = 0.0) -> void:
	_fling = Vector2.ZERO
	_goal = map_px + Vector2(0, lift / zoom)


func set_zoom(to: float, around: Vector2) -> void:
	var fixed: Vector2 = to_map(around)
	zoom = clampf(to, ZOOM_MIN, ZOOM_MAX)
	center += fixed - to_map(around)


func _process(delta: float) -> void:
	_time += delta
	if _goal != null:
		center = center.lerp(_goal, 1.0 - exp(-9.0 * delta))
		if center.distance_to(_goal) < 1.0:
			_goal = null
	elif _fingers.is_empty() and _fling.length() > 4.0:
		center -= _fling * delta / zoom
		_fling *= exp(-GLIDE * delta)
	_apply(false)
	if not _picked_kind.is_empty() or not incoming.is_empty():
		_ring.queue_redraw()


func _apply(all: bool) -> void:
	center = center.clamp(Vector2.ONE * -TILE, _size + Vector2.ONE * TILE)
	var screen: Vector2 = get_viewport_rect().size
	var now := Vector4(center.x, center.y, zoom, screen.x + screen.y * 7.0)
	var view := Rect2(to_map(Vector2.ZERO), screen / zoom)
	if now != _shown:
		if _shown.z != zoom:
			for mark: SiteMark in _marks.values():
				mark.set_zoom(zoom)
			_lines.zoom = zoom
			for show: BattleShow in _shows.values():
				show.scale = Vector2.ONE / zoom
			_ring.queue_redraw()
		_shown = now
		_board.scale = Vector2.ONE * zoom
		_board.position = to_screen(Vector2.ZERO)
		_abyss.follow(_board.position)
		_lines.view = view
		_more_ground = true
	if _more_ground:
		_more_ground = _ground.show_around(view, all)


# --- Touch ---------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if _fingers.is_empty():
				_pressed_at = touch.position
				_dragged = false
				_fling = Vector2.ZERO
			else:
				_dragged = true
			_fingers[touch.index] = touch.position
			_goal = null
		elif _fingers.has(touch.index):
			_fingers.erase(touch.index)
			if _fingers.is_empty() and not _dragged and not touch.canceled:
				tapped.emit(touch.position)
		return
	var drag := event as InputEventScreenDrag
	if drag != null and _fingers.has(drag.index):
		if not _dragged and drag.position.distance_to(_pressed_at) < SLIP:
			return
		_dragged = true
		var others: Array = _fingers.keys().filter(func(i: int) -> bool: return i != drag.index)
		if others.is_empty():
			center -= (drag.position - _fingers[drag.index]) / zoom
			_fling = drag.velocity.limit_length(3500.0)
		else:
			var other: Vector2 = _fingers[others[0]]
			var before: Vector2 = _fingers[drag.index]
			center -= (drag.position - before) / 2.0 / zoom
			set_zoom(zoom * maxf(20.0, drag.position.distance_to(other)) / maxf(20.0, before.distance_to(other)), (drag.position + other) / 2.0)
			_fling = Vector2.ZERO
		_fingers[drag.index] = drag.position
		return
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		set_zoom(zoom * (1.12 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12), wheel.position)


## Picks the army, the site or the ground under a spot on the screen. An army wins over a site.
func pick_at(at: Vector2) -> void:
	for id: String in _shows:
		if Rect2(to_screen(_shows[id].position) - Vector2(120, 180), Vector2(240, 250)).has_point(at):
			battle_tapped.emit(String(_shows[id].report["id"]))
			return
	var best: float = TAP_REACH
	var hit: Variant = null
	for id: Variant in _movers:
		var mover: MarchMark = _movers[id]
		var away: float = to_screen(mover.position).distance_to(at)
		if mover.visible and away < minf(best, 36.0):
			best = away
			hit = id
	if hit != null:
		march_tapped.emit(hit)
		return
	var best_share: float = 1.0
	var place: String = ""
	for id: String in sites:
		var mark: SiteMark = _marks[id]
		var share: float = to_screen(mark.position).distance_to(at) / maxf(TAP_REACH, mark.reach() * zoom * 0.95)
		if share < best_share:
			best_share = share
			place = id
	if not place.is_empty():
		site_tapped.emit(place)
		return
	var tile := Vector2i((to_map(at) / TILE).floor())
	if Rect2(Vector2.ZERO, _size / TILE).has_point(tile):
		ground_tapped.emit(tile)
