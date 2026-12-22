extends Node2D
## A raid as the player sees it: the rival's base (game/base_view.gd) with your
## cyan units on their way in and the garrison coming out. Like the battle's
## map, it only reads the sim: after each tick it copies what stands where and
## turns the tick's events into effects, and between ticks it slides every unit.

## The player tapped a lane, by its index, or somewhere that names none:
## NO_LANE, or SHARED where lanes run together.
signal lane_tapped(lane: int)

const BaseView := preload("res://game/base_view.gd")
const TowerView := preload("res://game/tower_view.gd")
const UnitView := preload("res://game/unit_view.gd")
const FxLayer := preload("res://game/fx_layer.gd")
const ShotFx := preload("res://game/shot_fx.gd")
const Glide := preload("res://game/glide.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")

const NO_LANE := -1
const SHARED := -2
## How near a lane a tap must be, and how much nearer than any other, in tiles.
const TAP_REACH := 1.0
const TAP_CLEAR := 0.35
const STRIDE := 14
const STATUS_EVERY := 3
## Units on one lane keep beside each other rather than on top: sideways and forward, in tiles, by id.
const RANKS := [Vector2(-0.17, 0.0), Vector2(0.17, 0.05), Vector2(0.0, -0.06)]
const FLIGHT_RANKS := [Vector2(-0.3, 0.0), Vector2(0.3, 0.0), Vector2(0.0, 0.1)]
## How heavy each unit's shot looks, against a tile.
const SHOT_WIDTH := {"breacher_titan": 0.2, "bulwark_mech": 0.09}
## Event kinds, as sim/core/battle.gd's Event: not preloaded here, so this
## script loads even where the sim library didn't.
enum { SHOT = 1, KILL = 2, REFUSED = 7, UNIT_SHOT = 11, TOWER_HIT = 12, WALL_HIT = 13, CORE_HIT = 14, DEPLOYED = 15,
	EMERGED = 16, FELL = 17, TOWER_DOWN = 18, WALL_DOWN = 19, TOWER_DISABLED = 20 }

## How far through the current tick the screen is, 0 to 1.
var alpha: float = 0.0
## What the result screen tells: your units lost by type, what killed them
## ("tower.railgun" or "unit.bulwark_mech", the string keys), and what fell.
var lost: Dictionary = {}
var killers: Dictionary = {}
var towers_down: int = 0
var garrison_beaten: int = 0

var _battle: RefCounted
var _config: SimConfig
var _base: BaseView
var _fx: FxLayer
var _units_layer: Node2D
var _lanes: Node2D  # the lane just used lights up, and the ways in pulse
var _paths: Array = []  # each lane's ground path in pixels
var _lit: Array = []  # how brightly each lane is lit, 0 to 1
var _units: Dictionary = {}  # unit id -> UnitView
var _pool: Array = []
var _glide := Glide.new()
var _way: Dictionary = {}  # unit id -> the angle it last walked at
var _aim: Dictionary = {}  # unit id -> where it last shot, in pixels
var _types: Dictionary = {}  # every unit ever seen: id -> [type id, side]
var _off_until: Dictionary = {}  # tower id -> [tick it works again, ticks it was off]
var _commands_run: int = 0  # how many deploy commands the events have accounted for
var _tick: int = 0
var _time: float = 0.0
var _origin: Vector2 = Vector2.ZERO
var _inviting: bool = false


func setup(battle: RefCounted, config: SimConfig, base: Dictionary, tile_px: float) -> void:
	_battle = battle
	_config = config
	_base = BaseView.new()
	add_child(_base)
	_base.setup(config, base, tile_px)
	for lane: Dictionary in base["lanes"]:
		var path := PackedVector2Array()
		for p: Array in lane["ground"]:
			path.append(Vector2(float(p[0]), float(p[1])) * _base.k)
		_paths.append(path)
		_lit.append(0.0)
	_lanes = Node2D.new()
	_lanes.material = Art.additive()
	_lanes.draw.connect(_draw_lanes)
	add_child(_lanes)
	_units_layer = Node2D.new()
	add_child(_units_layer)
	_fx = FxLayer.new()
	add_child(_fx)
	_origin = position


## Whether the ways in pulse, asking for units.
func invite(on: bool) -> void:
	_inviting = on
	_lanes.queue_redraw()


## Copies the sim's state after a tick and turns its events into effects.
func on_tick() -> void:
	_tick += 1
	var view: PackedInt64Array = _battle.unit_view()
	var present: Dictionary = {}
	for i in range(0, view.size(), STRIDE):
		var id: int = view[i]
		present[id] = true
		var unit: UnitView = _units.get(id)
		if unit == null:
			unit = _take_view(id, _config.unit_ids()[view[i + 2]], Art.RIVAL if view[i + 1] == 1 else Art.YOURS)
		_glide.move(id, Vector2(float(view[i + 5]), float(view[i + 6])) * _base.k)
		var max_shield: float = float(view[i + 10])
		unit.set_health(float(view[i + 7]) / maxf(1.0, float(view[i + 8])), float(view[i + 9]) / maxf(1.0, max_shield), max_shield > 0.0)
		var type: SimConfig.UnitType = _config.unit(unit.unit_id)
		if type.aura_radius_mt > 0:
			unit.set_dome(type.aura_radius_mt * _base.k, float(view[i + 9]) / maxf(1.0, max_shield))
		if unit.side == Art.RIVAL:
			unit.set_status(view[i + 11], false, false)
		if view[i + 13] == 0:
			_aim.erase(id)
	_sync_structures()
	if _tick % STATUS_EVERY == 0:
		_sync_status()
	_play_events()
	for id: int in _units.keys():
		if not present.has(id):
			_release(id)


func _sync_structures() -> void:
	for t: Dictionary in _battle.towers:
		var tower: TowerView = _base.towers[int(t.id) - 1]
		if tower.destroyed:
			continue
		tower.set_health(float(t.hp_x100) / maxf(1.0, float(t.max_hp_x100)))
		tower.set_meta("target", int(t.target_id) if not t.disabled else 0)
		if _off_until.has(int(t.id)):
			var off: Array = _off_until[int(t.id)]
			tower.set_disabled(float(off[0] - _tick) / off[1] if t.disabled else 0.0)
			if not t.disabled:
				_off_until.erase(int(t.id))
	var walls: Array = _battle.walls
	for i in walls.size():
		if not walls[i].down:
			_base.walls[i].set_health(float(walls[i].hp_x100) / float(walls[i].max_hp_x100))
	_base.core.set_health(float(_battle.core_hp_x100) / maxf(1.0, float(_battle.core_max_hp_x100)))


## Slows, reveals and marks on your units come from battle.aliens, which builds a
## Dictionary for each: read now and then.
func _sync_status() -> void:
	for a: Dictionary in _battle.aliens:
		var unit: UnitView = _units.get(int(a.id))
		if unit != null and unit.set_status(int(a.slow_bp), bool(a.revealed), bool(a.marked)):
			_fx.ring(_glide.now(int(a.id)), _base.tile_px * 0.2, _base.tile_px * 0.75, Palette.RIVAL, 4.0, 0.4)


func _take_view(id: int, type_id: String, side: String) -> UnitView:
	var unit: UnitView = _pool.pop_back() if not _pool.is_empty() else null
	if unit == null:
		unit = UnitView.new()
		_units_layer.add_child(unit)
	unit.setup(id, type_id, _base.tile_px, side)
	_units[id] = unit
	_types[id] = [type_id, side]
	return unit


func _release(id: int) -> void:
	_units[id].visible = false
	_pool.append(_units[id])
	_units.erase(id)
	_glide.drop(id)
	_way.erase(id)
	_aim.erase(id)


## Where a unit is drawn, or at if it isn't on screen yet.
func _spot(id: int, at: Vector2) -> Vector2:
	if _glide.has(id):
		return _glide.now(id) + _stray(id)
	return at


func _stray(id: int) -> Vector2:
	var type: String = _types[id][0]
	if type == "breacher_titan":
		return Vector2.ZERO
	var ranks: Array = FLIGHT_RANKS if _config.unit(type).air else RANKS
	return (ranks[id % ranks.size()] * _base.tile_px).rotated(float(_way.get(id, 0.0)))


func _play_events() -> void:
	var tile: float = _base.tile_px
	var events: PackedInt64Array = _battle.events()
	for i in range(0, events.size(), 5):
		var a: int = events[i + 1]
		var b: int = events[i + 2]
		var at := Vector2(float(events[i + 3]), float(events[i + 4])) * _base.k
		match events[i]:
			SHOT:
				_tower_shot(_base.towers[a - 1], b, at)
			KILL:
				_unit_lost(a, "tower." + _base.towers[b - 1].tower_id, at)
			FELL:
				if String(_type_of(a)[1]) == Art.RIVAL:
					garrison_beaten += 1
					_fx.explode(_spot(a, at), Palette.RIVAL, tile * 0.7)
				else:
					_unit_lost(a, "unit." + String(_type_of(b)[0]), at)
			UNIT_SHOT:
				_unit_shot(a, _spot(b, at))
				if _units.has(b):
					_units[b].hit()
			TOWER_HIT, WALL_HIT:
				_unit_shot(a, at)
			CORE_HIT:
				_unit_shot(a, at)
				_base.core.hit()
			DEPLOYED:
				_name_deployed(a)
				_commands_run += 1
				_fx.ring(at + Vector2(0, tile * 0.3), tile * 0.2, tile * 0.9, Palette.YOU, 4.0, 0.45)
			REFUSED:
				_commands_run += 1
			EMERGED:
				_fx.ring(_base.core.position, tile * 0.4, tile * 1.5, Palette.RIVAL, 4.0, 0.5)
			TOWER_DOWN:
				towers_down += 1
				_off_until.erase(a)
				_base.towers[a - 1].destroy()
				_fx.explode(at, Palette.RIVAL, tile * 1.3)
				_fx.shake = 0.8
			WALL_DOWN:
				_base.walls[a].destroy()
				_fx.explode(at, Palette.RIVAL, tile * 0.9)
			TOWER_DISABLED:
				var ticks: int = _config.unit(_type_of(b)[0]).disable_ticks
				_off_until[a] = [_tick + ticks, ticks]
				_base.towers[a - 1].set_disabled(1.0)
				_fx.bolt(_spot(b, at), at, Palette.ION, tile * 0.12, 0.35)
				_fx.ring(at, tile * 0.2, tile * 0.9, Palette.ION, 4.0, 0.5)


## A unit shot down on the very tick it was deployed is never in unit_view, but
## its deploy command says what it was: the events answer the commands in order.
func _name_deployed(id: int) -> void:
	if not _types.has(id):
		_types[id] = [String(_battle.command_log()[_commands_run]["args"]["unit"]), Art.YOURS]


func _type_of(id: int) -> Array:
	return _types.get(id, ["trooper_squad", Art.RIVAL])


func _unit_lost(id: int, killer: String, at: Vector2) -> void:
	var type: String = _type_of(id)[0]
	lost[type] = int(lost.get(type, 0)) + 1
	killers[killer] = int(killers.get(killer, 0)) + 1
	_fx.explode(_spot(id, at), Palette.YOU, _base.tile_px * (1.4 if type == "breacher_titan" else 0.7))


func _tower_shot(tower: TowerView, target: int, at: Vector2) -> void:
	var impact: Vector2 = _spot(target, at)
	tower.fire((impact - tower.position).angle())
	var splash: float = float(_config.tower(tower.tower_id).splash_mt) * _base.k
	ShotFx.tower(_fx, tower.tower_id, tower.muzzle(), impact, splash, _base.tile_px, Palette.RIVAL)
	if _units.has(target):
		_units[target].hit()


func _unit_shot(id: int, impact: Vector2) -> void:
	var unit: UnitView = _units.get(id)
	if unit == null:
		return
	_aim[id] = impact
	unit.fire()
	var width: float = float(SHOT_WIDTH.get(unit.unit_id, 0.055)) * _base.tile_px
	_fx.tracer(unit.muzzle(), impact, unit.color, width, 0.18 if width > _base.tile_px * 0.1 else 0.1)
	_fx.burst(impact, unit.color, 6 if width > _base.tile_px * 0.1 else 3, _base.tile_px, _base.tile_px * 0.05, 0.18)


func fall() -> void:
	_base.core.fall()
	_fx.shake = 1.0


func _process(delta: float) -> void:
	_time += delta
	for id: int in _units:
		var unit: UnitView = _units[id]
		var step: Vector2 = _glide.step(id)
		if step.length_squared() > 0.01:
			_way[id] = step.angle() - PI / 2.0
		unit.position = _glide.at(id, alpha) + _stray(id)
		var toward: float = float(_way.get(id, unit.facing))
		if step.length_squared() <= 0.01 and _aim.has(id):
			toward = ((_aim[id] as Vector2) - unit.position).angle() - PI / 2.0
		unit.facing = lerp_angle(unit.facing, toward, minf(1.0, delta * 10.0))
		unit.animate(_time, delta)
	for tower: TowerView in _base.towers:
		var target: UnitView = _units.get(int(tower.get_meta("target", 0)))
		tower.has_target = target != null
		if target != null:
			tower.aim = (target.position - tower.position).angle()
	var glowing: bool = _inviting
	for i in _lit.size():
		if _lit[i] > 0.0:
			_lit[i] = maxf(0.0, _lit[i] - delta * 1.6)
			glowing = true
	if glowing:
		_lanes.queue_redraw()
	position = _origin + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 6.0 * _fx.shake * _fx.shake


func light_lane(lane: int) -> void:
	_lit[lane] = 1.0


func _draw_lanes() -> void:
	var tile: float = _base.tile_px
	for i in _paths.size():
		var path: PackedVector2Array = _paths[i]
		if _lit[i] > 0.0:
			_lanes.draw_polyline(path, Color(Palette.YOU, 0.45 * _lit[i]), tile * 0.5)
		if _inviting:  # arrows walking in from the edge
			for n in 3:
				var along: float = fposmod(_time * 0.9 + n / 3.0, 1.0)
				var at: Vector2 = path[0].move_toward(path[1], tile * (0.2 + 1.8 * along))
				var way: Vector2 = (path[1] - path[0]).normalized()
				var side: Vector2 = way.orthogonal() * tile * 0.24
				_lanes.draw_polyline(PackedVector2Array([at - way * tile * 0.18 + side, at, at - way * tile * 0.18 - side]),
						Color(Palette.YOU, sin(along * PI)), tile * 0.09, true)


## The lane a tap at a point means.
func lane_at(point: Vector2) -> int:
	var best: int = NO_LANE
	var distances: Array = []
	for path: PackedVector2Array in _paths:
		var nearest: float = INF
		for i in path.size() - 1:
			nearest = minf(nearest, point.distance_to(Geometry2D.get_closest_point_to_segment(point, path[i], path[i + 1])))
		distances.append(nearest / _base.tile_px)
	for i in distances.size():
		if distances[i] <= TAP_REACH and (best < 0 or distances[i] < distances[best]):
			best = i
	for i in distances.size():
		if best >= 0 and i != best and distances[i] - distances[best] < TAP_CLEAR:
			return SHARED
	return best


func _unhandled_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	lane_tapped.emit(lane_at(get_global_transform_with_canvas().affine_inverse() * press.position))
