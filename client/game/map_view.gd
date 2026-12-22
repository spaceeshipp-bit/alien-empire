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

const Ground := preload("res://game/ground.gd")
const AlienView := preload("res://game/alien_view.gd")
const TowerView := preload("res://game/tower_view.gd")
const FxLayer := preload("res://game/fx_layer.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")
const STRIDE := 10
const CORE_SCALE := 1.05
## Slows, reveals and marks come from battle.aliens, which builds a Dictionary for
## every alien: read only while a tower that causes them stands, or for as long
## after as the config lets them last, and only every STATUS_EVERY ticks.
const STATUS_EVERY := 3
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
var _core: Sprite2D
var _core_glow: Sprite2D
var _aliens: Dictionary = {}  # alien id -> AlienView
var _pool: Array = []
var _prev: Dictionary = {}  # alien id -> Vector2, before the last tick
var _cur: Dictionary = {}  # alien id -> Vector2, after it
var _towers: Dictionary = {}  # tower id -> TowerView
var _tower_state: Dictionary = {}  # tower id -> the tower's Dictionary from the sim
var _sold: Dictionary = {}  # tower ids sold, so the end screen can still name them
## Every tower ever built: id -> [type id, tile], for the end screen.
var built: Dictionary = {}
var _enemy_ids: PackedStringArray = PackedStringArray()
var _tower_ids: PackedStringArray = PackedStringArray()
var _build_tiles: Dictionary = {}  # Vector2i -> true
var _time: float = 0.0
var _core_hit: float = 0.0
var _origin: Vector2 = Vector2.ZERO
var _ticks: int = 0
var _status_towers: Dictionary = {}  # ids of the towers that slow, reveal or mark
var _status_linger: int = 0  # how many ticks an effect can outlast its tower
var _status_until: int = -1  # the tick until which slows, reveals and marks may still show
## Kills by tower id, for the end screen.
var kills_by_tower: Dictionary = {}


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
	_status_linger += STATUS_EVERY + 1  # and one more look after the last of them ends
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for child in get_children():
		child.queue_free()
	_aliens.clear()
	_pool.clear()
	_prev.clear()
	_cur.clear()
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
	_core_glow = Sprite2D.new()
	_core_glow.texture = Art.halo()
	_core_glow.material = Art.additive()
	_core_glow.position = core_at
	_core_glow.modulate = Color(Palette.YOU, 0.45)
	add_child(_core_glow)
	_core = Sprite2D.new()
	_core.texture = Art.core()
	_core.position = core_at
	_core.scale = Vector2.ONE * Art.sprite_scale(tile_px) * CORE_SCALE
	add_child(_core)
	_towers_layer = Node2D.new()
	add_child(_towers_layer)
	_aliens_layer = Node2D.new()
	add_child(_aliens_layer)
	_fx = FxLayer.new()
	add_child(_fx)
	_origin = position


func size_px() -> Vector2:
	return _ground.size_px()


func core_position() -> Vector2:
	return _core.position


## Copies the sim's state after a tick and turns its events into effects.
## credits_before is the player's credits (x100) before the tick.
func on_tick(credits_before: int) -> void:
	var view: PackedInt64Array = _battle.alien_view()
	var present: Dictionary = {}
	for i in range(0, view.size(), STRIDE):
		var id: int = view[i]
		present[id] = true
		var at := Vector2(float(view[i + 4]), float(view[i + 5])) * k
		var alien: Variant = _aliens.get(id)
		if alien == null:
			alien = _take_view(id, view[i + 1], view[i + 2], view[i + 3] != 0)
			_prev[id] = at
		else:
			_prev[id] = _cur[id]
		_cur[id] = at
		var max_hp: float = maxf(1.0, float(view[i + 7]))
		var max_shield: int = view[i + 9]
		alien.set_health(float(view[i + 6]) / max_hp, float(view[i + 8]) / maxf(1.0, float(max_shield)), max_shield > 0)
	_sync_towers()
	_sync_status()
	_play_events(credits_before)
	for id: int in _aliens.keys():
		if not present.has(id):
			_release(id)


func _sync_status() -> void:
	_ticks += 1
	for tower: TowerView in _towers.values():
		if _status_towers.has(tower.tower_id):
			_status_until = _ticks + _status_linger
			break
	if _ticks > _status_until or _ticks % STATUS_EVERY != 0:
		return
	for a: Dictionary in _battle.aliens:
		var alien: AlienView = _aliens.get(int(a.id))
		if alien != null and alien.set_status(int(a.slow_bp), bool(a.revealed), bool(a.marked)):
			# Not alien.position: a view fresh from the pool still stands where its last alien died.
			_fx.ring(_cur[int(a.id)] + alien.stray(), tile_px * 0.2, tile_px * 0.75, Palette.YOU, 4.0, 0.4)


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
	_prev.erase(id)
	_cur.erase(id)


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
				kills_by_tower[killer] = int(kills_by_tower.get(killer, 0)) + 1
				var alien: AlienView = _aliens.get(int(events[i + 1]))
				if alien != null:
					at += alien.stray()
				var color: Color = alien.color if alien != null else Palette.TEXT
				if Art.FACTION == "chorus":
					_fx.shatter(at, color, 10, tile_px * 4.2, tile_px * 0.42, 0.65)
					_fx.burst(at, Palette.EYE, 5, tile_px * 1.8, tile_px * 0.06, 0.35)
				else:
					_fx.burst(at, color, 12, tile_px * 2.2, tile_px * 0.09, 0.45)
				_fx.ring(at, tile_px * 0.1, tile_px * 0.5, color, 3.0, 0.3)
				kills.append(at)
			LEAK:
				Input.vibrate_handheld(60)
				_core_hit = 1.0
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
	# Kill credits float up from the kills: what the credits gained this tick,
	# less any wave bonus, shared between them. In the rare tick that also ran a
	# build command, the gain mixes in its cost, so the numbers are skipped
	# rather than guessed.
	if not kills.is_empty() and not commands:
		var each: int = int(round(float(_battle.credits_x100 - credits_before - bonus_x100) / kills.size() / 100.0))
		if each > 0:
			for at: Vector2 in kills:
				_fx.text(at, "+%d" % each, Palette.EYE)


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
	match tower.tower_id:
		"railgun":
			_fx.tracer(from, impact, Palette.YOU, tile_px * 0.16, 0.22)
			_fx.ring(impact, tile_px * 0.05, tile_px * 0.35, Palette.YOU, 3.0, 0.25)
		"plasma_torch":
			var splash: float = float(_config.tower("plasma_torch").splash_mt) * k
			_fx.jet(from, impact, Palette.HEAT, 9, tile_px * 0.13, 0.26)
			_fx.ring(impact, tile_px * 0.1, splash, Palette.HEAT, 4.0, 0.3)
			_fx.burst(impact, Palette.HEAT, 6, tile_px * 1.2, tile_px * 0.07, 0.25)
			_flash_splash(impact, splash, false)
		"ion_disruptor":
			_fx.bolt(from, impact, Palette.ION, tile_px * 0.1, 0.2)
			_fx.ring(impact, tile_px * 0.1, tile_px * 0.45, Palette.ION, 4.0, 0.28)
			_fx.burst(impact, Palette.ION, 4, tile_px * 1.4, tile_px * 0.05, 0.22)
		"flak_battery":
			var spread: float = float(_config.tower("flak_battery").splash_mt) * k
			_fx.jet(from, impact, Palette.HEAT, 4, tile_px * 0.07, 0.16)
			_fx.flak(impact, spread, Palette.HEAT, 0.42)
			_fx.ring(impact, spread * 0.3, spread, Palette.HEAT, 3.0, 0.3)
			_flash_splash(impact, spread, true)
		_:
			_fx.tracer(from, impact, Palette.YOU, tile_px * 0.06, 0.09)
			_fx.burst(impact, Palette.YOU, 3, tile_px * 0.8, tile_px * 0.04, 0.15)


func _flash_splash(impact: Vector2, radius: float, air: bool) -> void:
	for other: AlienView in _aliens.values():
		if other.air == air and other.position.distance_to(impact) <= radius:
			other.hit()


func _process(delta: float) -> void:
	_time += delta
	for id: int in _aliens:
		var alien: AlienView = _aliens[id]
		var from: Vector2 = _prev[id]
		var to: Vector2 = _cur[id]
		alien.position = from.lerp(to, alpha) + alien.stray()
		var step: Vector2 = to - from
		if step.length_squared() > 0.01:
			alien.facing = lerp_angle(alien.facing, step.angle() - PI / 2.0, minf(1.0, delta * 12.0))
		alien.animate(_time, delta)
	for tower: TowerView in _towers.values():
		var state: Dictionary = _tower_state.get(tower.id, {})
		var target_id: int = int(state.get("target_id", 0))
		var target: AlienView = _aliens.get(target_id)
		tower.has_target = target != null
		if target != null:
			tower.aim = (target.position - tower.position).angle()
		tower.animate(delta)
	_core_hit = maxf(0.0, _core_hit - delta * 2.0)
	var pulse: float = 1.0 + 0.04 * sin(_time * 2.2)
	_core.scale = Vector2.ONE * Art.sprite_scale(tile_px) * CORE_SCALE * pulse
	_core.modulate = Color.WHITE.lerp(Color(2.0, 0.5, 0.5), _core_hit)
	var glow_px: float = tile_px * (2.6 + 0.3 * sin(_time * 2.2) + 1.2 * _core_hit)
	_core_glow.scale = Vector2.ONE * glow_px / (100.0 * Art.PX_PER_UNIT)
	_core_glow.modulate = Color(Palette.YOU, 0.45).lerp(Color(Palette.DANGER, 0.7), _core_hit)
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


func _unhandled_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * press.position
	var tile := Vector2i(floori(local.x / tile_px), floori(local.y / tile_px))
	if local.x < 0 or local.y < 0 or local.x >= size_px().x or local.y >= size_px().y:
		return
	get_viewport().set_input_as_handled()
	tile_tapped.emit(tile)
