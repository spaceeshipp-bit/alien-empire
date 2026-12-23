extends Node2D
## The performance screen (M1 done-when: 60 fps on a low-end phone). It plays
## the worst cases at full detail, then again at low detail:
##
##   wave   a real battle on the battle screen's own map: about 290 aliens of
##          every kind held at the build prompt's ceiling of 300 entities, 13
##          towers of all six kinds slowing, revealing, marking and firing, with
##          kills, splinters and splashes. The sim runs too, as in play.
##   raid   60 units a side in a rival's base, with domes, walls, damaged and
##          disabled towers, about 90 shots and 3 explosions a second.
##
##   base   the whole base at its highest look, under attack: every building,
##          the guns and beacons, drones and haulers, two upgrades running.
##
##   region, map_far   the new world map with 30 armies marching, moving over the land,
##          as it opens and from as far out as the land is drawn.
##
## It shows each one's frame times at the 50th, 95th and 99th percentile, the
## time spent in scripts, and one RESULT line, so a screenshot is the evidence.
##
##   --perf-seconds <n>   measure for n seconds in all instead of 60 (CI)
##   --quit-at-end        print the report and quit when done

const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")
const Ground := preload("res://game/ground.gd")
const MapView := preload("res://game/map_view.gd")
const TowerView := preload("res://game/tower_view.gd")
const UnitView := preload("res://game/unit_view.gd")
const WallView := preload("res://game/wall_view.gd")
const CoreView := preload("res://game/core_view.gd")
const FxLayer := preload("res://game/fx_layer.gd")
const JsonFile := preload("res://sim/core/json_file.gd")
const Stage := preload("res://sim/core/stage.gd")
const SimLibrary := preload("res://ui/sim_library.gd")
const ColonyView := preload("res://game/base/colony_view.gd")
const Plan := preload("res://game/base/plan.gd")
const Palette := preload("res://art/palette.gd")
const RegionView := preload("res://game/region/region_view.gd")
const EmpireRun := preload("res://game/empire_run.gd")

## Each run: which case, and whether at low detail.
const RUNS := [["wave", false], ["raid", false], ["base", false], ["region", false], ["map_far", false], ["wave", true], ["raid", true], ["base", true], ["region", true], ["map_far", true]]
const STAGE := "landfall_02"
## 60 fps and 30 fps, with a little room for the jitter of a frame that did make its slot.
const FPS60_MS := 18.0
const FPS30_MS := 35.0
## Frames at the start of a run that only load and warm up.
const WARM_FRAMES := 20
const TICK := 0.05
const TOP := 330.0  # room for the report

## The wave: how many of each kind to keep on the map.
const CROWD := {"swarmer": 70, "skimmer": 38, "shield_drone": 38, "phaser": 40, "carapace_brute": 34, "hive_carrier": 13}
const WARM_UP_S := 58  # until the slowest have filled their lane
const TOWER_KINDS := ["ion_disruptor", "sensor_beacon", "plasma_torch", "railgun", "flak_battery", "pulse_turret"]
## The raid: each side's 60 units.
const ARMY := {"trooper_squad": 24, "hornet_gunship": 10, "aegis_walker": 4, "ghost_infiltrator": 8, "bulwark_mech": 13, "breacher_titan": 1}
const UNIT_SPEED := {"trooper_squad": 1.6, "hornet_gunship": 1.6, "aegis_walker": 1.0, "ghost_infiltrator": 1.4, "bulwark_mech": 0.7, "breacher_titan": 0.5}


## Processes after every other node, then waits its turn behind the redraws they asked for.
class Tail:
	extends Node
	var done: Callable

	func _process(_delta: float) -> void:
		done.call_deferred()


var _stage: Dictionary = {}
var _config: RefCounted
var _seconds: float = 15.0  # for each run
var _run: int = -1
var _case: Node2D
var _step: Callable
var _entities: int = 0
var _elapsed: float = 0.0
var _skip: int = 0
var _frames := PackedFloat32Array()
var _scripts := PackedFloat32Array()
var _results: Array = []  # [case, low, entities, frame p50, p95, p99, script p50, p95]
var _started_usec: int = 0
var _draws: int = 0
var _triangles: int = 0
var _textures: int = 0  # bytes
var _label: Label
var _verdict: Label
var _switch: Button
var _tile: float = 60.0
var _origin: Vector2 = Vector2.ZERO
# The wave
var _battle: RefCounted
var _map: MapView
var _accumulator: float = 0.0
# The raid
var _routes: Array = []  # [points, length]
var _soldiers: Array = []  # [UnitView, route, distance, speed, direction]
var _raid_towers: Array = []
var _walls: Array = []
var _core: CoreView
var _fx: FxLayer
var _time: float = 0.0
var _next: int = 0


func _ready() -> void:
	process_priority = -1000  # first, so the script time counts everything after
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--perf-seconds")
	if at >= 0 and at + 1 < args.size():
		_seconds = float(args[at + 1]) / RUNS.size()
	var last := Tail.new()
	last.process_priority = 1000
	last.done = _scripts_done
	add_child(last)
	_build_report()
	var bundle: Dictionary = JsonFile.read_dict("res://data/config_bundle.json")["data"]
	_stage = Stage.whole(Stage.find(bundle, STAGE))
	if SimLibrary.loaded():
		_config = load("res://sim/core/sim_config.gd").new()
		if not _config.load_bundle(bundle):
			_config = null
	var view: Vector2 = get_viewport().get_visible_rect().size
	_tile = floorf(minf(view.x / float(_stage["width"]), (view.y - TOP) / float(_stage["height"])))
	_origin = Vector2((view.x - _tile * float(_stage["width"])) / 2.0, TOP).floor()
	_next_run()


func _exit_tree() -> void:
	Detail.release()


func _build_report() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	back.color = Color(Palette.GROUND, 0.94)
	back.size = Vector2(get_viewport().get_visible_rect().size.x, TOP)
	layer.add_child(back)
	_verdict = Label.new()
	_verdict.position = Vector2(16, 10)
	_verdict.add_theme_font_size_override("font_size", 27)
	layer.add_child(_verdict)
	_label = Label.new()
	_label.position = Vector2(16, 50)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Palette.TEXT)
	layer.add_child(_label)
	var close := Button.new()
	close.text = "Back"
	close.position = Vector2(back.size.x - 116, TOP - 72)
	close.custom_minimum_size = Vector2(100, 60)
	close.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/boot.tscn"))
	layer.add_child(close)
	_switch = Button.new()
	_switch.position = Vector2(back.size.x - 356, TOP - 72)
	_switch.custom_minimum_size = Vector2(228, 60)
	_switch.visible = false
	_switch.pressed.connect(func() -> void:
		Detail.set_mode((Detail.mode + 1) % 3 as Detail.Mode)
		_show_switch()
	)
	layer.add_child(_switch)


func _show_switch() -> void:
	_switch.visible = true
	_switch.text = "Detail: " + ["automatic", "full", "low"][Detail.mode]


# --- Running the cases ------------------------------------------------------------------

func _next_run() -> void:
	if _case != null:
		_case.queue_free()
	_run += 1
	_frames.clear()
	_scripts.clear()
	_elapsed = 0.0
	_draws = 0
	_triangles = 0
	_textures = 0
	_skip = WARM_FRAMES
	_case = Node2D.new()
	_case.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_case)
	var kind: String = RUNS[mini(_run, RUNS.size() - 1)][0]
	if _run >= RUNS.size():
		Detail.release()
	else:
		Detail.hold(RUNS[_run][1])
	seed(20261222)  # the same sparks each time
	if kind == "wave" and _config != null:
		_step = _start_wave()
	elif kind == "base":
		_step = _start_base()
	elif kind == "region" or kind == "map_far":
		_step = _start_region(0.42 if kind == "region" else 0.285)
	else:
		_step = _start_raid()


func _process(delta: float) -> void:
	_started_usec = Time.get_ticks_usec()
	_step.call(delta)
	if _run >= RUNS.size():
		return
	if _skip > 0:
		_skip -= 1
		return
	_frames.append(delta * 1000.0)
	_elapsed += delta
	if _elapsed >= _seconds:
		_finish_run()
	elif _frames.size() % 30 == 1:
		_show()


## Every script of the frame has run and every changed node has redrawn; the renderer is next.
func _scripts_done() -> void:
	if _skip <= 0 and _run < RUNS.size() and _started_usec > 0:
		_scripts.append((Time.get_ticks_usec() - _started_usec) / 1000.0)
		_textures = maxi(_textures, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)))
		_triangles = maxi(_triangles, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		_draws = maxi(_draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))


func _finish_run() -> void:
	_frames.sort()
	_scripts.sort()
	_results.append([RUNS[_run][0], RUNS[_run][1], _entities, _percentile(_frames, 0.5), _percentile(_frames, 0.95),
			_percentile(_frames, 0.99), _percentile(_scripts, 0.5), _percentile(_scripts, 0.95), _draws, _textures, _triangles])
	_next_run()
	_show()
	if _results.size() == RUNS.size():
		_show_switch()
		print(_verdict.text + "\n" + _label.text)
		if OS.get_cmdline_user_args().has("--quit-at-end"):
			get_tree().quit(0)


static func _percentile(sorted_ms: PackedFloat32Array, p: float) -> float:
	return 0.0 if sorted_ms.is_empty() else sorted_ms[mini(sorted_ms.size() - 1, int(p * sorted_ms.size()))]


## The worse p95 of the two cases, at full or low detail.
func _worst(low: bool) -> float:
	var worst: float = 0.0
	for r: Array in _results:
		if r[1] == low:
			worst = maxf(worst, r[4])
	return worst


func _show() -> void:
	var done: bool = _results.size() == RUNS.size()
	var color: Color = Palette.TEXT
	if not done:
		_verdict.text = "Measuring %d of %d: %s, %s detail" % [_run + 1, RUNS.size(), RUNS[_run][0], "low" if RUNS[_run][1] else "full"]
	elif _worst(false) <= FPS60_MS:
		_verdict.text = "RESULT: PASS (60 fps at full detail)"
		color = Color(0.55, 1.0, 0.55)
	elif _worst(true) <= FPS60_MS:
		_verdict.text = "RESULT: PASS IN LOW DETAIL (60 fps)"
		color = Palette.HEAT
	elif _worst(true) <= FPS30_MS:
		_verdict.text = "RESULT: FAIL (30 fps, not 60, in low detail)"
		color = Palette.DANGER
	else:
		_verdict.text = "RESULT: FAIL (under 30 fps in low detail)"
		color = Palette.DANGER
	_verdict.add_theme_color_override("font_color", color)
	var hertz: int = roundi(DisplayServer.screen_get_refresh_rate())
	var lines := PackedStringArray(["%s · %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name()],
			"%d×%d%s · Godot %s%s" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y,
			" at %d Hz" % hertz if hertz > 0 else "", Engine.get_version_info()["string"],
			"" if not OS.is_debug_build() else " · debug build, slower"],
			"ms a frame: p50 / p95 / p99 · scripts p50 / p95 · draws · thousand triangles · texture MB"])
	for r: Array in _results:
		lines.append("%s %s (%d): %.1f / %.1f / %.1f · %.1f / %.1f · %d · %d · %d · %s" % [String(r[0]).capitalize(), "low" if r[1] else "full",
				r[2], r[3], r[4], r[5], r[6], r[7], r[8], int(r[10]) / 1000, int(r[9]) >> 20,
				"60 fps" if r[4] <= FPS60_MS else ("30 fps" if r[4] <= FPS30_MS else "too slow")])
	_label.text = "\n".join(lines)


# --- The base: everything built, under attack ----------------------------------------------

func _start_base() -> Callable:
	var colony := ColonyView.new()
	_case.add_child(colony)
	var view: Vector2 = get_viewport().get_visible_rect().size
	colony.set_area(Rect2(0, TOP, view.x, view.y - TOP))
	var buildings: Array = []
	for type: String in Plan.SPOTS:
		for i in (Plan.SPOTS[type] as Array).size():
			var works: int = 3600 if type in ["barracks", "alloy_extractor"] and i == 0 else 0
			buildings.append({"id": "%s_%d" % [type, i], "type": type, "level": 20, "slot": buildings.size(), "upgrade_ends": works, "upgrade_s": 7200})
	colony.show_buildings(buildings, {})
	for id: String in colony.views:
		colony.views[id].show_stock({"alloy": 1.0, "energy": 1.0, "glass": 1.0})
		colony.views[id].show_bubble("up")
	colony.rampart.show_towers({"pulse_turret": 5, "flak_battery": 3, "railgun": 3, "plasma_torch": 2, "ion_disruptor": 2})
	colony.rampart.alarm(true)
	_entities = colony.views.size()
	_time = 0.0
	return func(delta: float) -> void:  # pans end to end, so every building is drawn
		_time += delta
		colony.zoom = 0.68
		colony.look_at_place(Vector2(Plan.SIZE.x / 2.0, Plan.SIZE.y * (0.5 + 0.5 * sin(_time))), 0.5, true)


# --- The new world map ----------------------------------------------------------------------

## The player's own world, and thirty armies on the roads around the base.
func _start_region(zoom: float) -> Callable:
	var region := RegionView.new()
	_case.add_child(region)
	var world: Dictionary = EmpireRun.current().world()
	region.setup(_config, world.merged({"regions": EmpireRun.rules()["map"]["regions"]}))
	var home: Vector2 = region.spot_of(region.home_id)
	var near: Array = (world["sites"] as Array).duplicate()
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return region.spot_of(a["id"]).distance_to(home) < region.spot_of(b["id"]).distance_to(home))
	var marches: Array = []
	for i in 30:
		var from: Dictionary = near[(i * 7) % 24]
		var to: Dictionary = near[(i * 7 + 5 + i % 3) % 24]
		marches.append({"id": i, "owner": ["home", "x", "x"][i % 3], "order": ["attack", "gather", "camp", "reinforce", "scout"][i % 5], "phase": "out", "from": [from["x"], from["y"]], "to": [to["x"], to["y"]],
			"to_site": region.home_id if i == 1 else "", "departs": -40 * (i % 4), "arrives": 120 + i, "army": {"trooper_squad": 40}})
	region.show_marches(marches, 0)
	_entities = marches.size()
	_time = 0.0
	var stands := [false]  # measure only once all the land in sight is there
	return func(delta: float) -> void:  # slowly north and back, so new land is always being shaped
		_time += delta
		region.move(_time)
		region.look_at_land(home + Vector2(600.0 * sin(_time * 0.5), -2600.0 * absf(sin(_time * 0.25))), zoom)
		stands[0] = stands[0] or _time > 0.0 and region.land.ready_to_show()
		if not stands[0]:
			_time = 0.001
			_skip = maxi(_skip, 2)


# --- The wave: a real battle, crowded -----------------------------------------------------

func _start_wave() -> Callable:
	_battle = load("res://sim/core/battle.gd").new()
	var spec: RefCounted = load("res://sim/core/battle_spec.gd").new()
	if not spec.parse(_wave_spec()) or not _battle.setup(_config, spec):
		printerr("perf: ", spec.errors, _battle.errors)
		return _start_raid()
	for i in int(WARM_UP_S / TICK):
		_battle.advance()
	_map = MapView.new()
	_map.position = _origin
	_case.add_child(_map)
	_map.setup(_battle, _config, _stage, _tile)
	_map.on_tick(_battle.credits_x100)
	_accumulator = 0.0
	return _step_wave


func _step_wave(delta: float) -> void:
	# As battle.gd plays it.
	_accumulator += delta
	var steps: int = 0
	while _accumulator >= TICK and steps < 4:
		_accumulator -= TICK
		steps += 1
		var before: int = _battle.credits_x100
		_battle.advance()
		_map.on_tick(before)
	if steps == 4:
		_accumulator = 0.0
	_map.alpha = clampf(_accumulator / TICK, 0.0, 1.0)
	_entities = _map.alien_count() + _map.towers().size()


## A stream of each kind, spaced so the lanes stay full, tough enough to reach
## the Core, and a thin one that dies on the way, for the splinters.
func _wave_spec() -> Dictionary:
	var play: Dictionary = Stage.build_spec(_stage, 1, "perf")
	var towers: Array = []
	for kind: String in TOWER_KINDS:
		towers.append(kind)
	towers.sort_custom(func(a: String, b: String) -> bool: return _config.tower(a).index < _config.tower(b).index)
	var last_ms: int = (WARM_UP_S + 90) * 1000
	var tough: Array = []
	var weak: Array = []
	for kind: String in CROWD:
		var lanes: Array = _stage["lanes"]
		for lane: Dictionary in lanes:
			var route: Array = lane["air"] if kind == "skimmer" else lane["ground"]
			var length: float = 0.0
			for i in route.size() - 1:
				length += Vector2(route[i][0], route[i][1]).distance_to(Vector2(route[i + 1][0], route[i + 1][1]))
			# Slowed for part of the way, so a little longer than its speed says.
			var crossing_ms: float = length / float(_config.enemy(kind).speed_mtps) * 1000.0 * 1.15
			var interval: int = maxi(50, int(crossing_ms * lanes.size() / float(CROWD[kind]) / 50.0) * 50)
			_stream(tough, kind, lane["id"], interval, last_ms)
			if kind == "swarmer":
				_stream(weak, kind, lane["id"], 300, last_ms)
	play["waves"] = [{"start_ms": 0, "hp_bp": 1000000, "credits_bp": 0, "groups": tough}, {"start_ms": 50, "hp_bp": 10000, "credits_bp": 10000, "groups": weak}]
	play["towers"] = towers
	play["lives"] = 1000000
	play["credits"] = 1000000
	play["max_ms"] = last_ms + 600000
	var tick: int = 0
	for tile: Array in _stage["build_tiles"]:
		play["commands"].append({"tick": tick, "type": "place", "args": {"tile": tile, "tower": TOWER_KINDS[tick % TOWER_KINDS.size()]}})
		tick += 1
	return play


## One kind coming down one lane for the whole test, in groups the spec allows.
static func _stream(groups: Array, kind: String, lane: String, interval: int, last_ms: int) -> void:
	var at: int = 0
	while at < last_ms:
		var count: int = mini(400, ceili(float(last_ms - at) / interval))
		groups.append({"enemy": kind, "lane": lane, "count": count, "offset_ms": at, "interval_ms": interval, "jitter_ms": 0})
		at += count * interval


# --- The raid: 60 a side --------------------------------------------------------------------

func _start_raid() -> Callable:
	_routes.clear()
	_soldiers.clear()
	_raid_towers.clear()
	_walls.clear()
	_time = 0.0
	_next = 0
	var field := Node2D.new()
	field.position = _origin
	_case.add_child(field)
	var ground := Ground.new()
	field.add_child(ground)
	ground.setup(_stage, _tile, Ground.RIVAL_BASE)
	for kind: String in ["ground", "air"]:
		for lane: Dictionary in _stage["lanes"]:
			var points := PackedVector2Array()
			var length: float = 0.0
			for p: Array in lane[kind]:
				points.append(Vector2(float(p[0]), float(p[1])) * _tile / 1000.0)
			for i in points.size() - 1:
				length += points[i].distance_to(points[i + 1])
			_routes.append([points, length])
	_core = CoreView.new()
	_core.position = (Vector2(float(_stage["core"][0]), float(_stage["core"][1])) + Vector2(0.5, 0.5)) * _tile
	field.add_child(_core)
	_core.setup(_tile, Art.RIVAL)
	_core.set_health(0.45)
	var tiles: Array = _stage["build_tiles"]
	for i in tiles.size():
		var tower := TowerView.new()
		field.add_child(tower)
		tower.setup(i, TOWER_KINDS[i % TOWER_KINDS.size()], _tile, Art.RIVAL)
		tower.position = (Vector2(float(tiles[i][0]), float(tiles[i][1])) + Vector2(0.5, 0.5)) * _tile
		tower.set_range(_tile * 3.0)
		tower.set_health([1.0, 0.75, 0.45, 0.2][i % 4])
		if i % 6 == 5:
			tower.destroy()
		_raid_towers.append(tower)
	for i in 4:
		var wall := WallView.new()
		field.add_child(wall)
		var route: Array = _routes[i % 2]
		var at: float = float(route[1]) * (0.35 + 0.15 * i)
		wall.position = _point(route[0], at)
		wall.setup(_tile, (_point(route[0], at + 1.0) - wall.position).angle() - PI / 2.0, Art.RIVAL)
		wall.set_health(1.0 - 0.25 * i)
		_walls.append(wall)
	for side: String in [Art.YOURS, Art.RIVAL]:
		for kind: String in ARMY:
			for i in int(ARMY[kind]):
				var n: int = _soldiers.size()
				var unit := UnitView.new()
				field.add_child(unit)
				unit.setup(n, kind, _tile, side)
				unit.set_health(0.25 + 0.75 * fmod(n * 0.37, 1.0), fmod(n * 0.61, 1.0), kind == "aegis_walker")
				unit.set_status(3000 if n % 3 == 0 else 0, n % 4 == 0, n % 5 < 2)
				if kind == "aegis_walker":
					unit.set_dome(_tile * 1.3, 0.4 + 0.15 * i)
				var route: int = n % 2 + (2 if kind == "hornet_gunship" else 0)
				_soldiers.append([unit, route, fmod(n * 137.0, float(_routes[route][1])), float(UNIT_SPEED[kind]) * _tile, 1.0 if side == Art.YOURS else -1.0])
	_fx = FxLayer.new()
	field.add_child(_fx)
	_entities = _soldiers.size() + _raid_towers.size() + _walls.size()
	return _step_raid


func _step_raid(delta: float) -> void:
	_time += delta
	for s: Array in _soldiers:
		var route: Array = _routes[s[1]]
		s[2] = fposmod(s[2] + s[3] * s[4] * delta, route[1])
		var unit: UnitView = s[0]
		var at: Vector2 = _point(route[0], s[2])
		var ahead: Vector2 = _point(route[0], clampf(s[2] + 3.0 * s[4], 0.0, route[1]))
		unit.position = at
		if ahead != at:
			unit.facing = lerp_angle(unit.facing, (ahead - at).angle() - PI / 2.0, minf(1.0, delta * 12.0))
		unit.animate(_time, delta)
	# About 90 shots a second from the units, 25 from the towers, and 3 explosions.
	while _next < int(_time * 90.0):
		_next += 1
		var from: UnitView = _soldiers[_next * 7 % _soldiers.size()][0]
		var to: UnitView = _soldiers[_next * 13 % _soldiers.size()][0]
		from.fire()
		to.hit()
		if from.position.distance_to(to.position) < _tile * 6.0:
			_fx.tracer(from.muzzle(), to.position, from.color, _tile * 0.06, 0.1)
		_fx.burst(to.position, from.color, 3, _tile, _tile * 0.05, 0.2)
		if _next % 30 == 0:
			_fx.explode(to.position, to.color, _tile)
	for i in _raid_towers.size():
		var tower: TowerView = _raid_towers[i]
		if tower.destroyed:
			continue
		var target: UnitView = _soldiers[(i * 5 + int(_time)) % _soldiers.size()][0]
		tower.has_target = true
		tower.aim = (target.position - tower.position).angle()
		if i % 6 == 3:
			tower.set_disabled(1.0 - fmod(_time / 5.0, 1.0))
		elif fmod(_time + i * 0.07, 0.45) < delta:
			tower.fire(tower.aim)
			_fx.tracer(tower.muzzle(), target.position, Palette.RIVAL, _tile * 0.08, 0.1)
		tower.animate(delta)
	for wall: WallView in _walls:
		wall.animate(delta)
	_core.animate(delta)


static func _point(points: PackedVector2Array, distance: float) -> Vector2:
	var left: float = distance
	for i in points.size() - 1:
		var length: float = points[i].distance_to(points[i + 1])
		if left <= length:
			return points[i].lerp(points[i + 1], left / maxf(length, 0.001))
		left -= length
	return points[points.size() - 1]
