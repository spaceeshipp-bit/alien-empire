extends "res://game/world/map_base.gd"
## The map (docs/ART.md, "The region"): one stretch of torn land from a single fortress out to the whole
## world. It joins the land, its roads, places, armies and signs under one camera. One finger
## moves, two or the wheel zoom, a tap goes to pick_at(). It shows what it's handed and reports taps;
## scenes/world.gd holds the rules and the panels. Spots here are land units (land_plan.gd), and
## only what's near the screen costs anything, however big the world is.

const Enemies := preload("res://game/base/enemies.gd")
const Garrison := preload("res://game/base/garrison.gd")
const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const LandPlan := preload("res://game/region/land_plan.gd")
const RoadNet := preload("res://game/region/road_net.gd")
const Detail := preload("res://game/detail.gd")
const Places := preload("res://game/region/places.gd")
const Columns := preload("res://game/region/columns.gd")
const Paths := preload("res://game/region/paths.gd")
const Marks := preload("res://game/region/marks.gd")
const ThroneWar := preload("res://game/region/throne_war.gd")
const WorldPicture := preload("res://game/region/world_picture.gd")
const Detour := preload("res://game/region/detour.gd")
const BattleShow := preload("res://game/world/battle_show.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")
const Clock := preload("res://game/world/clock.gd")
const EmpireRun := preload("res://game/empire_run.gd")

const CLOSEST := 1.6
const FARTHEST := 0.19
const WHOLE := Vector2(0.28, 0.20)  # the whole world fades in between these zooms
const START := 0.52
const REGION := 0.42  # a tap on the whole world comes down to this
const LOW := 0.68  # how far down the screen what you look at is; most of the view lies ahead of it
const SLIP := 14.0  # a finger that moved less than this, in pixels, meant to tap
const TAP_REACH := 40.0
const ROADSIDE: Array = ["home", "rival", "guild", "deposit", "gate", "citadel"]
const CITADEL_WIDE := 2100.0
const BRINK := 125.0  # closer than this to a rim or a great road, a nest looks wrong
const OFF_EDGE := 190.0  # a nest is drawn at least this far from a canyon's rim, in land units
## How torn, how high, how many craters, and the shade of the rock.
const REGIONS: Dictionary = {
	"pale_waste": [0.45, 0.35, 0.1, Color(1.16, 1.12, 1.08)], "maze": [1.0, 0.75, 0.0, Color(0.92, 0.94, 1.0)], "glasswood": [0.65, 0.6, 0.0, Color(0.90, 1.0, 1.04)],
	"wound": [0.95, 0.5, 0.1, Color(1.02, 0.94, 0.94)], "ash_plains": [0.35, 0.25, 0.1, Color(0.86, 0.85, 0.86)], "crater_fields": [0.5, 0.35, 0.6, Color(1.04, 1.0, 0.92)],
	"no_mans_land": [0.75, 0.7, 0.3, Color(0.96, 0.92, 0.98)]}

var lens: Lens
var land := Land.new()
var places := Places.new()
var paths := Paths.new()
var columns := Columns.new()
var war := ThroneWar.new()
var marks := Marks.new()
var whole := WorldPicture.new()
var zoom: float = START:
	get:
		return lens.zoom
var _armies: Dictionary = {}  # march id -> its row for columns, paths and marks
var _size := Vector2.ONE  # of the world, in land units
var _bare: RoadNet  # the roads as they would run without nests
var _aside: Dictionary = {}  # spot of a nest or a stray pack by the rules -> where it's drawn, off a canyon's edge
var _lairs: Dictionary = {}  # the nests' part of it
var _fights: Dictionary = {}  # site id -> BattleShow
var _fight_layer := Node2D.new()
var _fingers: Dictionary = {}
var _pressed_at := Vector2.ZERO
var _dragged: bool = false
var _speed := Vector2.ZERO
var _goal: Variant = null  # the spot the camera glides to
var _goal_zoom: float = 0.0
var _detour: Detour
var _low: float = LOW  # where on the screen the eye is, as a share of its height
var _low_goal: float = LOW
var _stands: bool = false  # the land in sight has been there once


func _init() -> void:
	lens = land.lens
	lens.set_zoom(START)
	add_child(land)
	for one: Node2D in [paths, columns, places, war, _fight_layer, marks, whole]:
		add_child(one)
	for one: Node in [places, paths, columns, war, marks]:
		one.set("lens", lens)
	marks.places = places
	war.places = places
	places.citadels = land.citadels
	places.forts = land.forts


func _ready() -> void:
	_fit_detail()


func _exit_tree() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 1.0


func _fit_detail() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if Detail.low else Viewport.MSAA_2X
	get_viewport().scaling_3d_scale = 0.75 if Detail.low else 1.0


# --- What it's told ------------------------------------------------------------------------

func setup(unit_config: RefCounted, map: Dictionary) -> void:
	config = unit_config
	_size = Vector2(float(map["width"]), float(map["height"])) * LandPlan.TILE
	var plan := LandPlan.new(map)
	land.plan = plan
	for site: Dictionary in map["sites"]:
		if site["kind"] == "citadel":
			land.citadels.append([{"war_voice": "war", "ward_voice": "ward"}.get(site["id"], "ward"), plan.spot(Vector2(site["x"], site["y"])), CITADEL_WIDE])
	var colors: Array = []
	for region: Dictionary in map.get("regions", []):
		var look: Array = REGIONS.get(region["id"], [0.7, 0.5, 0.1, Color.WHITE])
		var at: Vector2 = land.plan.spot(Vector2(region["x"], region["y"]))
		plan.regions.append([at, look[0], look[1], look[2]])
		colors.append([at, look[3]])
		marks.regions.append([at, S.t("region." + String(region["id"]))])
	var roads := RoadNet.new(plan, _roadside, _nests)
	_bare = RoadNet.new(plan, _roadside)
	_detour = Detour.new(plan, _busy)
	land.set_land(plan, roads, _busy, colors)
	show_sites(map)
	whole.setup(map, self)
	if sites.has(home_id):
		lens.eye = spot_of(home_id)


func _roadside(around: Rect2) -> Array:
	var out: Array = []
	for site: Dictionary in places.within(around):
		if site["kind"] in ROADSIDE:
			out.append([site["at"], site["id"], Places.walls(site)])
	return out


## Where nests are drawn, cleared ones too: the Chorus comes back to them.
func _nests(around: Rect2) -> Array:
	return _lairs.values().filter(func(spot: Vector2) -> bool: return around.has_point(spot))


## Open ground, wherever something stands or drives.
func _busy(around: Rect2) -> PackedVector3Array:
	var out: PackedVector3Array = land.roads.busy(around)
	for site: Dictionary in places.within(around.grow(1700.0)):
		var room: float = Places.room(site)
		if around.grow(room).has_point(site["at"]):
			out.append(Vector3(site["at"].x, site["at"].y, room))
		# Rock may cover a base's side, never all of it
		var before: Vector2 = site["at"] + Vector2(0, room * 1.3)
		if site["kind"] != "citadel" and around.grow(room * 0.6).has_point(before):
			out.append(Vector3(before.x, before.y, room * 0.6))
	return out


func show_sites(map: Dictionary) -> void:
	_take_sites(map)
	var rows: Array = []
	for id: String in sites:
		var site: Dictionary = sites[id]
		var side: String = site_owner(id)
		if site["kind"] in ["nest", "monster"]:
			_step_aside(land.plan.spot(Vector2(site["x"], site["y"])), site["kind"] == "nest")
		if site["kind"] in ["gate", "citadel"] and side == WorldArt.CHORUS:
			side = ""
		if int(site.get("respawns", 0)) > 0 and site["kind"] in ["nest", "monster"]:
			continue  # cleared: nothing is there now
		rows.append({"id": id, "kind": site["kind"], "side": side, "level": int(site["level"]), "name": WorldText.site_name(site), "at": spot_of(id), "look": site.get("look", "")})
		if site["kind"] == "rival":
			rows[-1]["foe"] = Enemies.grade(site)
		elif site["kind"] == "gate" and Garrison.is_near(int(site.get("leaves_at", 0))):
			rows[-1]["time"] = S.t("garrison.mark", [Clock.ticking(int(site["leaves_at"]) - EmpireRun.now())])
		if site["kind"] == "wreck":
			var shut: bool = EmpireRun.now() < int(site["opens_at"])
			rows[-1]["piece"] = site["piece"]
			rows[-1]["time"] = S.t("world.wreck.opens" if shut else "world.wreck.left", [Clock.ticking(maxi(0, int(site["opens_at"] if shut else site["closes_at"]) - EmpireRun.now()))])
	var before: bool = not places.sites.is_empty()
	for change: Array in places.show_sites(rows):
		if before:
			land.reshape(change[0], change[1])
	paths.bars.clear()
	for i in (map.get("bridges", []) as Array).size():
		var holder: String = map["bridges"][i]["owner"]
		if not holder.is_empty() and not owners.get(holder, WorldArt.RIVAL) in [WorldArt.YOURS, WorldArt.GUILD]:
			paths.bars.append(land.plan.bridges[i] + [WorldArt.RIVAL])


## The rules know nothing of how the canyons wander. A nest of theirs on a brink or on a great road is drawn beside it, and so is whatever comes there.
func _step_aside(spot: Vector2, nest: bool) -> void:
	if (_lairs if nest else _aside).has(spot):
		return
	if not nest:  # a stray pack: roads are nothing to it, but it can't stand in a chasm
		_aside[spot] = land.plan.off_edge(spot, func(_at: Vector2, edge: float) -> float: return edge / BRINK, BRINK, 420.0)
		return
	# In a tight spot the rim comes first, for the road can swing past too
	_aside[spot] = land.plan.off_edge(spot, func(at: Vector2, edge: float) -> float:
		var free: float = edge / OFF_EDGE if edge > BRINK else 0.3 * edge / BRINK
		if free <= 0.3:
			return free
		var road: float = _bare.off_trunks(at, RoadNet.NEST)
		return minf(free, road / RoadNet.NEST if road > BRINK else 0.3 + 0.35 * road / BRINK), OFF_EDGE, 280.0)
	_lairs[spot] = _aside[spot]


## rows: what the empire's thrones() returns, after show_sites().
func show_thrones(rows: Array, now: int) -> void:
	war.show_thrones(rows, now)
	marks.notes = war.notes


## marches: what the empire returns. now: whole seconds.
func show_marches(marches: Array, now: int) -> void:
	_take_marches(marches)
	var left: Dictionary = _armies.duplicate()
	for march: Dictionary in marches:
		var id: Variant = march["id"]
		left.erase(id)
		var row: Dictionary = _armies.get(id, {})
		var route: Array = [march["from"], march["to"], march["phase"] == "back"]
		if row.is_empty() or row["route"] != route:
			var points := PackedVector2Array()
			for p: Array in march.get("path", [_thousandths(march["from"]), _thousandths(march["to"])]):
				points.append(land.plan.spot(Vector2(float(p[0]), float(p[1])) / 1000.0))
			if points.size() < 2:
				points = [_spot(march["from"]), _spot(march["to"])]
			for end: int in [0, points.size() - 1]:
				points[end] = _aside.get(points[end], points[end])
			var inside: Array = [_walls_at(march, "from", points[0]), _walls_at(march, "to", points[-1])]
			var path: PackedVector2Array = _detour.around(land.roads.between(points, inside[0], inside[1]))
			row = {"id": id, "route": route, "path": path, "far": Columns.lengths(path), "gone": 0.0, "next": 1, "at": path[0], "inside": inside}
			_armies[id] = row
		var whose: String = whose_march(march)
		row["side"] = whose
		row["order"] = march["order"]
		row["back"] = march["phase"] == "back"
		row["busy"] = march["phase"] == "busy"
		row["danger"] = incoming.has(id)
		row["swarm"] = whose == WorldArt.CHORUS
		row["count"] = _vehicles(march)
		row["leader"] = "" if whose == WorldArt.CHORUS else WorldArt.leader(config, march.get("army", {}))
		row["mix"] = [Columns.ROWS["hornet_gunship"]] if march["order"] == "scout" else Columns.machines(_supply(march), row["count"], march["order"] == "gather", march.get("army", {}))
		row["count"] = mini(row["count"], row["mix"].size()) if not _supply(march).is_empty() else row["count"]
		row["due"] = WorldText.due(march)
		row["words"] = "" if whose == WorldArt.CHORUS else S.t("world.march." + ("back" if row["back"] else String(march["order"]) + (".wreck" if row["busy"] and sites.get(march["to_site"], {}).get("kind", "") == "wreck" and march["order"] == "hold" else ".busy" if row["busy"] else "")))
	for id: Variant in left:
		_armies.erase(id)
	columns.armies = _armies.values()
	paths.armies = columns.armies
	marks.armies = columns.armies
	move(float(now))


## How wide the base is that a march leaves or comes to, 0 if it's none.
func _walls_at(march: Dictionary, end: String, spot: Vector2) -> float:
	for site: Dictionary in places.within(Rect2(spot, Vector2.ZERO).grow(4.0)):
		if String(march.get(end + "_site", site["id"])) in ["", site["id"]]:
			return Places.walls(site)
	return 0.0


## How long a column an army makes. One nobody has seen could be any size.
func _vehicles(march: Dictionary) -> int:
	if march["order"] == "scout":
		return 1
	var supply: int = 0
	for part: int in _supply(march).values():
		supply += part
	return 4 if supply == 0 else clampi(2 + supply / 12, 2, Columns.MOST)


## What each kind of unit in an army weighs, of those anyone knows.
func _supply(march: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for unit: String in march.get("army", {}):
		if config != null and config.unit_ids().has(unit) and int(march["army"][unit]) > 0:
			out[unit] = int(march["army"][unit]) * int(config.unit(unit).supply)
	return out


static func _thousandths(tile: Array) -> Array:
	return [int(tile[0]) * 1000, int(tile[1]) * 1000]


func _spot(tile: Array) -> Vector2:
	return spot_at(Vector2i(int(tile[0]), int(tile[1])))


## Puts every army where it is at this moment, in seconds with fractions, so they glide.
func move(clock: float) -> void:
	for march: Dictionary in _marches:
		var row: Dictionary = _armies.get(march["id"], {})
		if row.is_empty():
			continue
		var whole_way: float = maxf(1.0, float(march["arrives"]) - float(march["departs"]))
		row["left"] = maxi(0, int(row["due"]) - int(clock))
		if row["busy"]:
			row["at"] = _spot(march["to"])
		else:
			row["gone"] = float(row["far"][-1]) * clampf((clock - float(march["departs"])) / whole_way, 0.0, 1.0)
			var here: Array = Columns.along(row["path"], row["far"], row["gone"])
			row["at"] = here[0]
			row["next"] = here[2]
		# Whoever leaves a fight, or stays to work the place, is still in it while it plays. An
		# army standing at a site is the site's business, unless it's yours at work.
		var fighting: bool = march["phase"] != "out" and is_fighting(march.get("from_site" if row["back"] else "to_site", ""))
		row["hidden"] = fighting or row["busy"] and (row["side"] != WorldArt.YOURS or march["order"] == "camp")


# --- Fights ---------------------------------------------------------------------------------

## Plays a settled fight from its report, if its place is on the screen. Returns whether it does.
func show_battle(report: Dictionary) -> bool:
	var id: String = report["site"]
	var at: Vector2 = spot_at(Vector2i(int(report["x"]), int(report["y"])))
	if lens.zoom < WHOLE.x or lens.nearness(at) < 0.45 or not get_viewport_rect().grow(-40.0).has_point(to_screen(at)):
		return false
	if places.is_ship(places.sites.get(id, {"kind": ""})):
		at = places.beside_ship(places.sites[id])
	if _fights.has(id):
		_fights[id].free()
	var other: String = report["them"]["site"]
	var from: Vector2 = spot_of(home_id) if report["attacking"] and sites.has(home_id) else spot_of(other) if sites.has(other) else at - Vector2.RIGHT
	var show := BattleShow.new()
	_fight_layer.add_child(show)
	show.set_meta("at", at)
	show.play(report, (at - from) * Vector2(1.0, Lens.SQUASH), WorldArt.CHORUS if other.is_empty() else String(owners.get(other, WorldArt.RIVAL)), PackedStringArray(config.unit_ids()))
	_fights[id] = show
	show.tree_exiting.connect(func() -> void: _fights.erase(id))
	_place_fights()
	return true


func is_fighting(site_id: String) -> bool:
	return _fights.has(site_id) and _fights[site_id].fighting()


func _place_fights() -> void:
	for show: BattleShow in _fights.values():
		show.position = to_screen(show.get_meta("at"))
		show.scale = Vector2.ONE * clampf(lens.zoom * lens.nearness(show.get_meta("at")) * 1.6, 0.6, 1.25)


# --- Where things are ----------------------------------------------------------------------

func spot_at(tile: Vector2i) -> Vector2:
	var spot: Vector2 = land.plan.spot(Vector2(tile))
	return _aside.get(spot, spot)


func spot_of(site_id: String) -> Vector2:
	return spot_at(Vector2i(int(sites[site_id]["x"]), int(sites[site_id]["y"])))


## Where an army is. move() keeps it.
func where(march: Dictionary, clock: float) -> Vector2:
	move(clock)
	return _armies[march["id"]]["at"] if _armies.has(march.get("id")) else lens.eye


func to_screen(spot: Vector2) -> Vector2:
	return whole.to_screen(spot) if _from_orbit() else lens.to_screen(spot)


func _from_orbit() -> bool:
	return lens.zoom < (WHOLE.x + WHOLE.y) / 2.0


## Where an arrow to a spot should point. What's lost in the haze is still ahead, so past the top.
func sign_at(spot: Vector2) -> Vector2:
	if _from_orbit():
		return get_viewport_rect().size / 2.0  # all of it is in sight
	var at: Vector2 = lens.to_screen(spot)
	return at if lens.nearness(spot) > 0.3 else Vector2(clampf(at.x, 80.0, get_viewport_rect().size.x - 80.0), -200.0)


# --- What's picked -------------------------------------------------------------------------

func pick_site(id: String) -> void:
	pick_nothing()
	marks.chosen = id


func pick_march(id: Variant) -> void:
	pick_nothing()
	marks.army = id
	paths.chosen = id


func pick_tile(tile: Vector2i) -> void:
	pick_nothing()
	marks.tile = spot_at(tile)


func pick_nothing() -> void:
	marks.chosen = ""
	marks.army = null
	marks.tile = null
	paths.chosen = null
	_low_goal = LOW


## Picks the army, the site or the ground under a spot on the screen. An army wins over a site.
func pick_at(at: Vector2) -> void:
	if _from_orbit():
		_goal = whole.to_land(at).clamp(Vector2.ZERO, _size)
		_goal_zoom = REGION
		return
	for id: String in _fights:
		if Rect2(_fights[id].position - Vector2(120, 180), Vector2(240, 250)).has_point(at):
			battle_tapped.emit(String(_fights[id].report["id"]))
			return
	var best: float = TAP_REACH
	var hit: Variant = null
	for row: Dictionary in _armies.values():
		if row["hidden"] or lens.nearness(row["at"]) < 0.27:
			continue
		var spot: Vector2 = lens.to_screen(row["at"])
		# The vehicles, or the time over them. At a place of yours, only the time
		var away: float = spot.distance_to(at) if not row["busy"] else INF
		away = minf(away, spot.distance_to(at + Vector2(0, 50)))
		if away < best:
			best = away
			hit = row["id"]
	var best_share: float = 1.0
	var place: String = ""
	var beside: float = INF  # from the middle of that place
	for site: Dictionary in places.shown:
		var share: float = lens.to_screen(site["at"]).distance_to(at) / maxf(TAP_REACH, places.wide(site) * 0.45)
		if share < best_share:
			best_share = share
			place = site["id"]
			beside = lens.to_screen(site["at"]).distance_to(at)
	if hit != null and best < beside:  # an army just setting out doesn't hide its base
		march_tapped.emit(hit)
		return
	if not place.is_empty():
		site_tapped.emit(place)
		return
	var spot: Vector2 = lens.to_land(at)
	if lens.nearness(spot) < 0.3:
		return  # the sky and the haze
	var tile: Vector2i = land.plan.tile_at(land.plan.ashore(spot))
	if Rect2(Vector2.ZERO, _size / LandPlan.TILE).has_point(tile):
		ground_tapped.emit(tile)


# --- The camera ----------------------------------------------------------------------------

## Glides to a spot. lift: how far above the middle of the screen it should end up, in pixels, for
## a card that covers what's below.
func go_to(spot: Vector2, lift: float = 0.0) -> void:
	_speed = Vector2.ZERO
	_goal = spot
	_goal_zoom = maxf(lens.zoom, REGION)
	_low_goal = LOW if lift == 0.0 else clampf(0.5 - lift / get_viewport_rect().size.y, 0.25, LOW)


func look_at_land(at: Vector2, new_zoom: float) -> void:
	_goal = null
	lens.eye = at
	lens.set_zoom(new_zoom)


## Zooms while what's at a spot on the screen stays there.
func set_zoom(to: float, around: Vector2) -> void:
	var fixed: Vector2 = lens.to_land(around)
	lens.set_zoom(clampf(to, FARTHEST, CLOSEST))
	if not _from_orbit():
		lens.eye += (fixed - lens.to_land(around)).limit_length(900.0)
	_keep_in()


func _keep_in() -> void:
	var from: Vector2 = land.plan.middle
	lens.eye = from + (lens.eye - from).limit_length(land.plan.radius)


func _process(delta: float) -> void:
	if land.plan == null:
		return
	if _stands and Detail.watch(delta):
		_fit_detail()
	var ease_in: float = 1.0 - exp(-9.0 * delta)
	if _goal != null:
		lens.eye = lens.eye.lerp(_goal, ease_in)
		if absf(_goal_zoom - lens.zoom) > 0.002:
			lens.set_zoom(lerpf(lens.zoom, _goal_zoom, ease_in))
		elif lens.eye.distance_to(_goal) < 1.0:
			_goal = null
	elif _fingers.is_empty() and _speed.length() > 4.0:
		_drag(_speed * delta)
		_speed *= exp(-delta * 5.0)
	_low = lerpf(_low, _low_goal, ease_in) if absf(_low - _low_goal) > 0.001 else _low_goal
	var window: Vector2 = get_viewport_rect().size
	lens.middle = Vector2(window.x / 2.0, window.y * _low)
	var above: float = 1.0 - smoothstep(WHOLE.y, WHOLE.x, lens.zoom)  # how far out we are
	whole.modulate.a = above
	whole.visible = above > 0.0
	for one: Node in [land, paths, columns, places, war, marks, _fight_layer]:
		one.set("visible", above < 1.0)
	if above > 0.0:
		whole.queue_redraw()
	if above >= 1.0:
		return
	land.see(window, Time.get_ticks_msec() / 1000.0)
	_stands = _stands or land.ready_to_show()
	places.see(Rect2(Vector2.ZERO, window))
	for id: String in ["war_voice", "ward_voice"]:
		places.on_horizon[id] = land.horizon.get(id.trim_suffix("_voice"), Rect2())
	_place_fights()
	marks.fights = _fights.values().map(func(show: BattleShow) -> Rect2: return show.plate())
	marks.fights.append_array(_fights.values().map(func(show: BattleShow) -> Rect2: return show.field()))
	marks.fights.append_array(covered)
	columns.shine = places.shine()
	for one: Node2D in [paths, columns, marks]:
		one.queue_redraw()


func _drag(by: Vector2) -> void:
	if _from_orbit():
		return
	lens.eye += lens.to_land(lens.middle) - lens.to_land(lens.middle + by)
	_keep_in()


# --- Touch ---------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if _fingers.is_empty():
				_pressed_at = touch.position
				_dragged = false
				_speed = Vector2.ZERO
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
		var before: Vector2 = _fingers[drag.index]
		var others: Array = _fingers.keys().filter(func(i: int) -> bool: return i != drag.index)
		if others.is_empty():
			_drag(drag.position - before)
			_speed = drag.velocity.limit_length(3000.0)
		else:
			var other: Vector2 = _fingers[others[0]]
			_drag((drag.position - before) / 2.0)
			set_zoom(lens.zoom * maxf(20.0, drag.position.distance_to(other)) / maxf(20.0, before.distance_to(other)), (drag.position + other) / 2.0)
			_speed = Vector2.ZERO
		_fingers[drag.index] = drag.position
		return
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		set_zoom(lens.zoom * (1.12 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12), wheel.position)
