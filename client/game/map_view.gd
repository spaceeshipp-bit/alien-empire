extends Node2D
## The battle as the player sees it. It only reads the sim (sim/core/battle.gd):
## after every tick it copies where aliens and towers are, turns the tick's
## events into light and motion, and between ticks it slides every alien from
## where it was to where it is, so the 20-tick sim looks smooth at 60 fps. It
## never feeds anything back, so what's drawn can't change a battle's result.

signal tile_tapped(tile: Vector2i)
## The sim skipped a command (kind: place, upgrade, sell or call_wave): the
## state couldn't take it when it applied.
signal command_refused(kind: String)
## A wave's last alien died or leaked (wave counted from 0); clean when none leaked.
signal wave_done(wave: int, clean: bool)
## The player called a wave early (counted from 0) and was paid bonus_x100.
signal wave_called(wave: int, bonus_x100: int)
## The commander's ability went off and hit this many aliens (0 for a Rally).
signal ability_used(hits: int)
## A finger is over this tile while aiming, or (done) let go of it.
signal aimed(tile: Vector2i, done: bool)

const Ground := preload("res://game/ground.gd")
const AlienView := preload("res://game/alien_view.gd")
const TowerView := preload("res://game/tower_view.gd")
const CoreView := preload("res://game/core_view.gd")
const FxLayer := preload("res://game/fx_layer.gd")
const ShotFx := preload("res://game/shot_fx.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")
const Detail := preload("res://game/detail.gd")
const TITAN_VIOLET := Color(0.72, 0.55, 1.0)
## How far in from the edge a Cathedral rises to its full height, in tiles: any nearer and its crown would be cut off.
const TITAN_RISES_AT := 0.8
const STRIDE := 10
## Values an alien in battle.status_view(): id, slow_bp, revealed, marked. It's read
## every tick, so what the player sees never lags the sim, but only while a tower that
## causes a status stands, or for as long after as the config lets one last.
const STATUS_STRIDE := 4
## Event kinds, as sim/core/battle.gd's Event: not preloaded here, so this
## script loads even where the sim library didn't.
const SHOT := 1
const KILL := 2
const LEAK := 3
const PLACED := 4
const UPGRADED := 5
const SOLD := 6
const REFUSED := 7
const WAVE_DONE := 8
const CALLED := 9
const ABILITY_USED := 21
const STRIKE := 1
const PULSE := 2
const RALLY := 3
const RALLY_BEAT := 8  # ticks between two pulses of light on a rallied tower

## Pixels a tile, and pixels a thousandth of a tile.
var tile_px: float = 80.0
var k: float = 0.08
## How far through the current tick the screen is, 0 to 1.
var alpha: float = 0.0
## The build tile the player picked, or (-1, -1).
var selected: Vector2i = Vector2i(-1, -1):
	set(value):
		selected = value
		_redraw_pads()
## A range to preview around the selected tile, in pixels (0 for none).
var preview_range: float = 0.0:
	set(value):
		preview_range = value
		_redraw_pads()

## The reach of the ability being aimed, in pixels (0 when none is), and the tile it's over.
var aim_radius: float = 0.0:
	set(value):
		aim_radius = value
		_aiming = false
		aim_tile = Vector2i(-1, -1)
var aim_tile: Vector2i = Vector2i(-1, -1):
	set(value):
		aim_tile = value
		if _aim != null:
			_aim.queue_redraw()
## Aliens the ability has hit so far, and those a strike of it killed.
var ability_hits: int = 0
var strike_kills: int = 0

var _aim: Node2D
var _aiming: bool = false  # a finger is down, aiming
var _reach_mt: int = 0
var _hold_ticks: int = 0
var _battle: RefCounted  # sim/core/battle.gd
var _config: SimConfig
var _stage: Dictionary
var _ground: Ground
var _pads: Node2D  # the pads' plates: drawn once
var _pad_lights: Node2D  # their cyan corners: redrawn when a tower comes or goes, pulsed by modulate
var _pick: Node2D  # the picked tile and its range
var _towers_layer: Node2D
var _aliens_layer: Node2D
var _fx: FxLayer
var _core: CoreView
var _aliens: Dictionary = {}  # alien id -> AlienView
var _pool: Array = []
var _tick: int = 0
var _towers: Dictionary = {}  # tower id -> TowerView
var _tower_state: Dictionary = {}  # tower id -> the tower's Dictionary from the sim
var _sold: Dictionary = {}  # tower ids sold, so the end screen can still name them
## Every tower ever built: id -> [type id, tile], for the end screen.
var built: Dictionary = {}
var _enemy_ids: PackedStringArray = PackedStringArray()
var _tower_ids: PackedStringArray = PackedStringArray()
var _build_tiles: Dictionary = {}  # Vector2i -> true
var _time: float = 0.0
var _origin: Vector2 = Vector2.ZERO
var _ticks: int = 0
var _status_towers: Dictionary = {}  # ids of the towers that slow, reveal or mark
var _status_linger: int = 0  # how many ticks an effect can outlast its tower
var _status_until: int = -1  # the tick until which slows, reveals and marks may still show
## Kills by tower id, for the end screen.
var kills_by_tower: Dictionary = {}
## Alien type -> how many reached the Core.
var leaks_by_type: Dictionary = {}


func setup(battle: RefCounted, config: SimConfig, stage: Dictionary, tile_size: float) -> void:
	_battle = battle
	_config = config
	_stage = stage
	tile_px = tile_size
	k = tile_size / 1000.0
	_enemy_ids = config.enemy_ids()
	_tower_ids = config.tower_ids()
	_status_towers.clear()
	_status_linger = config.reveal_ticks
	for id: String in _tower_ids:
		var type: SimConfig.TowerType = config.tower(id)
		if type.slow_bp > 0 or type.reveals or type.marks:
			_status_towers[id] = true
			_status_linger = maxi(_status_linger, type.slow_ticks)
	_status_linger += 1  # and one more look after the last of them ends
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for child in get_children():
		child.queue_free()
	_aliens.clear()
	_pool.clear()
	_towers.clear()
	_tower_state.clear()
	_build_tiles.clear()
	for t: Array in stage["build_tiles"]:
		_build_tiles[Vector2i(int(t[0]), int(t[1]))] = true
	_ground = Ground.new()
	add_child(_ground)
	_ground.setup(stage, tile_px)
	_pads = Node2D.new()
	_pads.draw.connect(_draw_pads)
	add_child(_pads)
	_pad_lights = Node2D.new()
	_pad_lights.draw.connect(_draw_pad_lights)
	add_child(_pad_lights)
	_pick = Node2D.new()
	_pick.draw.connect(_draw_pick)
	add_child(_pick)
	var core_at: Vector2 = (Vector2(float(stage["core"][0]), float(stage["core"][1])) + Vector2(0.5, 0.5)) * tile_px
	_core = CoreView.new()
	_core.position = core_at
	add_child(_core)
	_core.setup(tile_px)
	_towers_layer = Node2D.new()
	add_child(_towers_layer)
	_aliens_layer = Node2D.new()
	add_child(_aliens_layer)
	_fx = FxLayer.new()
	add_child(_fx)
	_aim = Node2D.new()
	_aim.z_index = 11
	_aim.draw.connect(_draw_aim)
	add_child(_aim)
	_origin = position


func size_px() -> Vector2:
	return _ground.size_px()


func alien_count() -> int:
	return _aliens.size()


func core_position() -> Vector2:
	return _core.position


## Copies the sim's state after a tick and turns its events into effects.
## credits_before is the player's credits (x100) before the tick.
func on_tick(credits_before: int) -> void:
	var view: PackedInt64Array = _battle.alien_view()
	_tick += 1
	for i in range(0, view.size(), STRIDE):
		var id: int = view[i]
		var at := Vector2(view[i + 4], view[i + 5]) * k
		var alien: AlienView = _aliens.get(id)
		if alien == null:
			alien = _take_view(id, view[i + 1], view[i + 2], view[i + 3] != 0)
			alien.from = at
			alien.born = _tick
			alien.entry = at
		else:
			alien.from = alien.to
		alien.to = at
		alien.tick = _tick
		var step: Vector2 = at - alien.from
		if step.length_squared() > 0.01:
			alien.heading = step.angle() - PI / 2.0
		if alien.is_titan() and at.distance_to(alien.entry) >= tile_px * TITAN_RISES_AT and alien.rise():
			_titan_arrives(at)
		var hp: int = view[i + 6]
		var shield: int = view[i + 8]
		if hp != alien.hp or shield != alien.shield:
			alien.hp = hp
			alien.shield = shield
			var max_shield: int = view[i + 9]
			if alien.set_health(hp / maxf(1.0, view[i + 7]), shield / maxf(1.0, max_shield), max_shield > 0):
				_titan_breaks(at)
	_sync_towers()
	_sync_status()
	_play_events(credits_before)
	if _battle.tick < _battle.rally_until and _ticks % RALLY_BEAT == 0:
		for tower: TowerView in _towers.values():
			_fx.ring(tower.position, tile_px * 0.35, tile_px * 0.8, Palette.EYE, 4.0, 0.45)
	if _aliens.size() > view.size() / STRIDE:
		for id: int in _aliens.keys():
			if (_aliens[id] as AlienView).tick != _tick:
				_release(id)


func _sync_status() -> void:
	_ticks += 1
	for tower: TowerView in _towers.values():
		if _status_towers.has(tower.tower_id):
			_status_until = _ticks + _status_linger
			break
	if _ticks > _status_until:
		return
	var status: PackedInt64Array = _battle.status_view()
	for i in range(0, status.size(), STATUS_STRIDE):
		var alien: AlienView = _aliens.get(status[i])
		if alien != null and alien.set_status(status[i + 1], status[i + 2] != 0, status[i + 3] != 0):
			# Not alien.position: a view fresh from the pool still stands where its last alien died.
			_fx.ring(alien.to + alien.stray(), tile_px * 0.2, tile_px * 0.75, Palette.YOU, 4.0, 0.4)


func _take_view(id: int, type_index: int, class_index: int, air: bool) -> AlienView:
	var alien: AlienView = _pool.pop_back() if not _pool.is_empty() else null
	if alien == null:
		alien = AlienView.new()
		_aliens_layer.add_child(alien)
	var type_id: String = _enemy_ids[type_index]
	alien.setup(id, type_id, SimConfig.CLASSES[class_index], air, tile_px, _config.enemy(type_id).speed_mtps)
	_aliens[id] = alien
	return alien


func _release(id: int) -> void:
	var alien: AlienView = _aliens[id]
	alien.visible = false
	_pool.append(alien)
	_aliens.erase(id)


func _sync_towers() -> void:
	var now: Dictionary = {}
	var changed: bool = false
	for t: Dictionary in _battle.towers:
		now[int(t.id)] = t
		var tower: TowerView = _towers.get(int(t.id))
		if tower == null:
			changed = true
			tower = TowerView.new()
			_towers_layer.add_child(tower)
			tower.setup(int(t.id), _tower_ids[int(t.type_index)], tile_px)
			tower.position = (Vector2(float(t.col), float(t.row)) + Vector2(0.5, 0.5)) * tile_px
			_towers[int(t.id)] = tower
			built[int(t.id)] = [_tower_ids[int(t.type_index)], Vector2i(int(t.col), int(t.row))]
		changed = changed or tower.level != int(t.level)
		tower.set_level(int(t.level))
		tower.set_range(float(t.range_mt) * k)
	for id: int in _towers.keys():
		if not now.has(id):
			changed = true
			_towers[id].queue_free()
			_towers.erase(id)
	_tower_state = now
	if changed:
		_redraw_pads()


## Every tower, as the sim had it after the last tick. battle.towers builds these
## anew each time it's asked, so what draws every frame reads them here.
func towers() -> Array:
	return _tower_state.values()


func tower_at(tile: Vector2i) -> Dictionary:
	for t: Dictionary in _tower_state.values():
		if int(t.col) == tile.x and int(t.row) == tile.y:
			return t
	return {}


func is_build_tile(tile: Vector2i) -> bool:
	return _build_tiles.has(tile)


func _play_events(credits_before: int) -> void:
	var events: PackedInt64Array = _battle.events()
	var kills: Array = []
	var commands: bool = false
	var bonus_x100: int = 0  # wave bonuses paid this tick, kept out of the kill numbers
	for i in range(0, events.size(), 5):
		var kind: int = events[i]
		var at := Vector2(float(events[i + 3]), float(events[i + 4])) * k
		match kind:
			SHOT:
				_shot(int(events[i + 1]), int(events[i + 2]), at)
			KILL:
				var killer: int = int(events[i + 2])
				if killer == 0:
					strike_kills += 1
				else:
					kills_by_tower[killer] = int(kills_by_tower.get(killer, 0)) + 1
				var alien: AlienView = _aliens.get(int(events[i + 1]))
				if alien != null:
					at += alien.stray()
				var color: Color = alien.color if alien != null else Palette.TEXT
				if alien != null and alien.is_titan():
					_titan_falls(alien, at)
				elif Art.FACTION == "chorus":
					_fx.shatter(at, color, 10, tile_px * 4.2, tile_px * 0.42, 0.65)
					_fx.burst(at, Palette.EYE, 5, tile_px * 1.8, tile_px * 0.06, 0.35)
				else:
					_fx.burst(at, color, 12, tile_px * 2.2, tile_px * 0.09, 0.45)
				_fx.ring(at, tile_px * 0.1, tile_px * 0.5, color, 3.0, 0.3)
				kills.append(at)
			LEAK:
				var through: AlienView = _aliens.get(int(events[i + 1]))
				if through != null:
					leaks_by_type[through.kind] = int(leaks_by_type.get(through.kind, 0)) + 1
				Input.vibrate_handheld(60)
				_core.hit()
				_fx.shake = 1.0
				_fx.ring(_core.position, tile_px * 0.4, tile_px * 1.6, Palette.DANGER, 5.0, 0.5)
			PLACED:
				commands = true
				_fx.ring(at, tile_px * 0.2, tile_px * 0.8, Palette.YOU, 4.0, 0.4)
				_fx.burst(at, Palette.YOU, 10, tile_px * 1.6, tile_px * 0.06, 0.35)
			UPGRADED:
				commands = true
				_fx.ring(at, tile_px * 0.3, tile_px * 0.9, Palette.YOU, 5.0, 0.45)
				_fx.burst(at, Palette.EYE, 14, tile_px * 1.8, tile_px * 0.06, 0.45)
			REFUSED:
				var logged: Array = _battle.command_log()
				var index: int = int(events[i + 1])
				command_refused.emit(String(logged[index]["type"]) if index >= 0 and index < logged.size() else "")
			SOLD:
				commands = true
				_fx.burst(at, Palette.YOU, 18, tile_px * 2.4, tile_px * 0.07, 0.5)
				_sold[int(events[i + 1])] = true
			WAVE_DONE:
				var clean: bool = events[i + 2] != 0
				if clean:
					var paid: int = int(_stage.get("clean_wave_credits", 0))
					bonus_x100 += paid * 100
					_fx.ring(_core.position, tile_px * 0.5, tile_px * 2.2, Palette.YOU, 6.0, 0.8)
					_fx.burst(_core.position, Palette.EYE, 20, tile_px * 2.6, tile_px * 0.08, 0.7)
					if paid > 0:
						_fx.text(_core.position + Vector2(0, -tile_px * 0.8), "+%d" % paid, Palette.EYE)
				wave_done.emit(int(events[i + 1]), clean)
			CALLED:
				bonus_x100 += int(events[i + 2])
				for lane: Dictionary in _stage["lanes"]:
					var start: Array = lane["ground"][0]
					var entry := Vector2(float(start[0]), float(start[1])) * k + Vector2(0, tile_px * 0.4)
					_fx.ring(entry, tile_px * 0.2, tile_px * 1.4, Palette.HIVE, 5.0, 0.6)
				wave_called.emit(int(events[i + 1]), int(events[i + 2]))
			ABILITY_USED:
				_ability(int(events[i + 1]), at)
				ability_hits += int(events[i + 2])
				ability_used.emit(int(events[i + 2]))
	# Kill credits float up from the kills: what the credits gained this tick,
	# less any wave bonus, shared between them. In the rare tick that also ran a
	# build command, the gain mixes in its cost, so the numbers are skipped
	# rather than guessed.
	if not kills.is_empty() and not commands:
		var each: int = int(round(float(_battle.credits_x100 - credits_before - bonus_x100) / kills.size() / 100.0))
		if each > 0:
			for at: Vector2 in kills:
				_fx.text(at, "+%d" % each, Palette.EYE)


## The commander steps in: it must be plain at a glance what happened, and where.
func _ability(kind: int, at: Vector2) -> void:
	Input.vibrate_handheld(60)
	var radius: float = _reach_mt * k
	match kind:
		STRIKE:
			for i in 3:  # a column of light out of the sky
				var x: float = tile_px * 0.16 * (i - 1)
				_fx.tracer(at + Vector2(x, -tile_px * 11.0), at + Vector2(x, 0), Color.WHITE if i == 1 else Palette.HEAT, 26.0 - 8.0 * absf(i - 1), 0.55)
			_fx.flak(at, radius * 0.75, Palette.HEAT, 0.7)
			_fx.ring(at, radius * 0.2, radius, Color.WHITE, 6.0, 0.35)
			_fx.ring(at, radius * 0.3, radius * 1.15, Palette.HEAT, 6.0, 0.7)
			_fx.burst(at, Palette.HEAT, 26, radius * 2.6, tile_px * 0.14, 0.7)
			_fx.shake = 1.0
		PULSE:
			for i in 3:
				_fx.ring(at, radius * 0.1, radius * (1.0 - 0.18 * i), Color.WHITE if i == 0 else (Palette.YOU if i == 1 else Palette.ION), 6.0, 0.4 + 0.15 * i)
			_fx.flak(at, tile_px * 0.8, Palette.ION, 0.5)
			var bolts: int = 0
			for alien: AlienView in _aliens.values():
				if bolts < 14 and alien.to.distance_to(at) <= radius:
					bolts += 1
					_fx.bolt(at, alien.to + alien.stray(), Palette.YOU, 5.0, 0.35)
			_fx.shake = 0.6
			_status_until = maxi(_status_until, _ticks + _hold_ticks + 1)  # it holds them with no tower's help
		RALLY:
			for i in 3:
				_fx.ring(_core.position, tile_px * 0.5, tile_px * (4.0 + 4.0 * i), Palette.EYE, 6.0, 0.6 + 0.2 * i)
			for tower: TowerView in _towers.values():
				_fx.tracer(_core.position, tower.position, Palette.EYE, 6.0, 0.4)
				_fx.burst(tower.position, Palette.EYE, 10, tile_px * 1.8, tile_px * 0.1, 0.5)
				tower.pop()


## The ability's reach and hold, from the battle's spec.
func set_ability(radius_mt: int, duration_ms: int) -> void:
	_reach_mt = radius_mt
	_hold_ticks = duration_ms / 50


## Where it would land: everything in the circle is hit.
func _draw_aim() -> void:
	if aim_radius <= 0.0:
		return
	_aim.draw_rect(Rect2(Vector2.ZERO, size_px()), Color(0.0, 0.02, 0.06, 0.28))
	if aim_tile.x < 0:
		return
	var at: Vector2 = (Vector2(aim_tile) + Vector2(0.5, 0.5)) * tile_px
	_aim.draw_circle(at, aim_radius, Color(Palette.HEAT, 0.22))
	_aim.draw_arc(at, aim_radius, 0.0, TAU, 72, Palette.HEAT, 5.0, true)
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_aim.draw_line(at + way * tile_px * 0.2, at + way * tile_px * 0.6, Color.WHITE, 4.0, true)


## The Cathedral comes: rings of its song roll out over the ground and crystal is thrown up, for about a second.
func _titan_arrives(at: Vector2) -> void:
	var foot: Vector2 = at + Vector2(0, tile_px * 0.3)
	for i in (1 if Detail.low else 3):
		_fx.ring(foot, tile_px * 0.3, tile_px * (2.2 + 0.9 * i), Palette.CLASS_COLORS["titan"], 3.0 - 0.6 * i, 0.7 + 0.15 * i)
	_fx.shatter(foot, TITAN_VIOLET, 14, tile_px * 6.0, tile_px * 0.4, 0.9)
	_fx.burst(foot, Palette.HEAT, 10, tile_px * 3.0, tile_px * 0.09, 0.7)
	_fx.shake = maxf(_fx.shake, 0.7)
	Input.vibrate_handheld(40)


## Its health fell through another quarter: a spire goes.
func _titan_breaks(at: Vector2) -> void:
	var crown: Vector2 = at - Vector2(0, tile_px * 0.7)
	_fx.shatter(crown, TITAN_VIOLET, 12, tile_px * 4.5, tile_px * 0.5, 0.8)
	_fx.burst(crown, Palette.HEAT, 8, tile_px * 2.4, tile_px * 0.1, 0.5)
	_fx.ring(crown, tile_px * 0.2, tile_px * 1.2, Palette.HEAT, 3.0, 0.4)
	_fx.shake = maxf(_fx.shake, 0.4)


## It falls: big pieces fly, its ruin sinks, and the Chimes it held fly out of it.
func _titan_falls(titan: AlienView, at: Vector2) -> void:
	titan.leave_ruin(_aliens_layer)
	_fx.flak(at, tile_px * 0.95, Palette.HEAT, 0.6)
	_fx.ring(at, tile_px * 0.3, tile_px * 1.7, Palette.CLASS_COLORS["titan"], 4.0, 0.45)
	_fx.shatter(at - Vector2(0, tile_px * 0.4), TITAN_VIOLET, 18, tile_px * 8.5, tile_px * 0.8, 1.0)
	_fx.shatter(at, Palette.CLASS_COLORS["titan"], 10, tile_px * 5.5, tile_px * 0.35, 0.8)
	_fx.ring(at, tile_px * 0.4, tile_px * 3.0, TITAN_VIOLET, 4.0, 0.7)
	_fx.shake = 1.0
	Input.vibrate_handheld(80)
	# The sim puts what it releases where it fell, on this same tick.
	var released: Array = _aliens.values().filter(func(other: AlienView) -> bool:
		return other.born == _tick and other.to.distance_to(at) < tile_px * 0.5)
	for i in released.size():
		(released[i] as AlienView).burst_out(i, released.size(), tile_px)


func _shot(tower_id: int, target_id: int, impact: Vector2) -> void:
	var tower: TowerView = _towers.get(tower_id)
	if tower == null:
		return
	var target: AlienView = _aliens.get(target_id)
	if target != null:
		impact += target.stray()  # hit it where it is drawn
	var angle: float = (impact - tower.position).angle()
	tower.fire(angle)
	var from: Vector2 = tower.muzzle()
	if target != null:
		target.hit()
	var splash: float = float(_config.tower(tower.tower_id).splash_mt) * k
	ShotFx.tower(_fx, tower.tower_id, from, impact, splash, tile_px, Palette.YOU)
	if splash > 0.0:
		_flash_splash(impact, splash, tower.tower_id == "flak_battery")


func _flash_splash(impact: Vector2, radius: float, air: bool) -> void:
	for other: AlienView in _aliens.values():
		if other.air == air and other.position.distance_to(impact) <= radius:
			other.hit()


func _process(delta: float) -> void:
	_time += delta
	var turn: float = minf(1.0, delta * 12.0)
	for id: int in _aliens:
		var alien: AlienView = _aliens[id]
		if alien.facing != alien.heading:
			alien.facing = lerp_angle(alien.facing, alien.heading, turn)
			if absf(angle_difference(alien.facing, alien.heading)) < 0.01:
				alien.facing = alien.heading
		alien.position = alien.from.lerp(alien.to, alpha) + alien.stray()
		alien.animate(_time, delta)
	for tower: TowerView in _towers.values():
		var state: Dictionary = _tower_state.get(tower.id, {})
		var target_id: int = int(state.get("target_id", 0))
		var target: AlienView = _aliens.get(target_id)
		tower.has_target = target != null
		if target != null:
			tower.aim = (target.position - tower.position).angle()
		tower.animate(delta)
	_core.animate(delta)
	position = _origin + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 6.0 * _fx.shake * _fx.shake
	_pad_lights.modulate = Color(1.0, 1.0, 1.0, 0.72 + 0.28 * sin(_time * 3.0))


func _redraw_pads() -> void:
	if _pad_lights != null:
		_pad_lights.queue_redraw()
		_pick.queue_redraw()


func _pad_rect(tile: Vector2i) -> Rect2:
	return Rect2(Vector2(tile) * tile_px, Vector2(tile_px, tile_px))


func _draw_pads() -> void:
	for tile: Vector2i in _build_tiles:
		_pads.draw_texture_rect(Art.pad(), _pad_rect(tile), false)


## A free pad's corners shine; a taken one's are dim, so the free ones stand out.
func _draw_pad_lights() -> void:
	for tile: Vector2i in _build_tiles:
		var free: bool = tower_at(tile).is_empty()
		_pad_lights.draw_texture_rect(Art.pad_light(), _pad_rect(tile), false, Color(1.0, 1.0, 1.0, 1.0 if free else 0.45))


func _draw_pick() -> void:
	if selected.x < 0:
		return
	var center: Vector2 = (Vector2(selected) + Vector2(0.5, 0.5)) * tile_px
	if is_build_tile(selected):
		_pick.draw_rect(_pad_rect(selected).grow(-tile_px * 0.08), Color(Palette.YOU, 0.22))
		_pick.draw_texture_rect(Art.pad_light(), _pad_rect(selected).grow(tile_px * 0.05), false)
	var radius: float = preview_range
	var tower: Dictionary = tower_at(selected)
	if not tower.is_empty():
		radius = float(tower.range_mt) * k
	if radius > 0.0:
		_pick.draw_circle(center, radius, Color(Palette.YOU, 0.08))
		var dashes: int = 48
		for i in range(0, dashes, 2):
			_pick.draw_arc(center, radius, TAU * i / dashes, TAU * (i + 1) / dashes, 4, Color(Palette.YOU, 0.8), 2.0, true)


## While aiming, a finger moves the circle and letting go fires; a quick tap does both.
## Sliding off the map fires nothing.
func _aim_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	var moved := event as InputEventMouseMotion
	if (press == null or press.button_index != MOUSE_BUTTON_LEFT) and (moved == null or not _aiming):
		return
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouse).position
	var tile := Vector2i(floori(local.x / tile_px), floori(local.y / tile_px))
	var on_map: bool = Rect2(Vector2.ZERO, size_px()).has_point(local)
	if press != null and press.pressed:
		_aiming = on_map
	if not _aiming:
		return
	get_viewport().set_input_as_handled()
	aim_tile = tile if on_map else Vector2i(-1, -1)
	var done: bool = press != null and not press.pressed
	if done:
		_aiming = false
	if on_map:
		aimed.emit(tile, done)


func _unhandled_input(event: InputEvent) -> void:
	if aim_radius > 0.0:
		_aim_input(event)
		return
	var press := event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * press.position
	var tile := Vector2i(floori(local.x / tile_px), floori(local.y / tile_px))
	if local.x < 0 or local.y < 0 or local.x >= size_px().x or local.y >= size_px().y:
		return
	get_viewport().set_input_as_handled()
	tile_tapped.emit(tile)
