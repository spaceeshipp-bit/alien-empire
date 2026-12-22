extends Node2D
## One raid unit on screen, pooled and shaped like alien_view.gd: setup(), then
## each frame set position and facing and call animate(). It walks by how far it
## is moved: soldiers march one by one, walkers swing their legs, the Hornet's
## rotors turn, the Breacher's treads and drill run. Yours are cyan and a
## rival's amber, by one shared material (docs/ART.md).

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const DamageView := preload("res://game/damage_view.gd")
const Detail := preload("res://game/detail.gd")

const FLYERS := ["hornet_gunship"]
const Z_GLOW := 1
const Z_BODY := {"breacher_titan": 2, "bulwark_mech": 3, "aegis_walker": 4, "ghost_infiltrator": 5, "trooper_squad": 6, "hornet_gunship": 8}
const Z_BARS := 9
## Under every unit: what stands inside a dome, or two, is never behind it.
const Z_DOME := 1
const FLASH_S := 0.09
## With more than this many on screen, each one moves its body every other frame,
## half of them at a time. They still travel every frame.
const CROWD := 40
## The units whose parts move within the sprite; the rest only turn and shift, without redrawing.
const WALKERS := ["trooper_squad", "aegis_walker", "bulwark_mech"]
const MACHINES := ["hornet_gunship", "breacher_titan"]
const SHADOW := Color(0.0, 0.0, 0.02, 0.4)
const SLOW_TINT := Color(0.62, 0.86, 1.35)
const THREAD := Color(0.11, 0.165, 0.27)
## Where guns fire from, in units of a hundredth of a tile, in the sprite's own up-facing space.
const MUZZLES := {"trooper_squad": Vector2(5, -46), "hornet_gunship": Vector2(0, -46), "aegis_walker": Vector2(27, -38),
		"ghost_infiltrator": Vector2(3, -40), "bulwark_mech": Vector2(0, -40), "breacher_titan": Vector2(0, -84)}

static var _frame: int = -1
static var _seen: int = 0
static var _crowd: int = 0

var id: int = 0
var unit_id: String = ""
var side: String = Art.YOURS
var color: Color = Color.WHITE  # its side's color, for effects
var facing: float = 0.0  # as for aliens: 0 walks down the screen
var hp_ratio: float = 1.0
var shield_ratio: float = 0.0
var has_shield: bool = false
var air: bool = false
var flash: float = 0.0
var _body: Node2D  # draws the unit itself, facing up in its own space, in hundredths of a tile
var _light: Node2D
var _dome: Sprite2D
var _dome_px: float = 0.0
var _px: float = 0.8  # pixels per hundredth of a tile, scaled for this unit
var _radius: float = 20.0
var _gait: float = 0.0  # steps taken, in radians
var _moving: float = 0.0
var _clock: float = 0.0
var _last: Vector2 = Vector2.INF
var _kick: float = 0.0
var _slow: float = 0.0
var _revealed: bool = false
var _marked: bool = false
var _owed: float = 0.0  # time since it last moved its body
var _walks: bool = false
var _runs: bool = false
var _drawn_gait: float = INF
var _drawn_turn: float = 0.0
var _drawn_low: bool = false
var _lit: bool = false  # the glow was drawn with a muzzle flash or a slow in it


func _init() -> void:
	z_index = Z_BARS
	_light = Node2D.new()
	_light.material = Art.additive()
	_light.z_as_relative = false
	_light.z_index = Z_GLOW
	_light.draw.connect(_draw_light)
	add_child(_light)
	_body = Node2D.new()
	_body.z_as_relative = false
	_body.draw.connect(_draw_body)
	add_child(_body)


func setup(new_id: int, type_id: String, tile_px: float, new_side: String = Art.YOURS) -> void:
	id = new_id
	unit_id = type_id
	side = new_side
	color = Art.side_color(side)
	air = type_id in FLYERS
	_walks = type_id in WALKERS
	_runs = type_id in MACHINES
	_drawn_gait = INF
	_owed = 0.0
	var scale_by: float = float(Palette.UNIT_SCALE[type_id])
	_px = tile_px / 100.0 * scale_by
	_radius = tile_px * 0.36 * scale_by * float(Palette.UNIT_UNITS[type_id]) / 100.0
	_body.material = Art.unit_livery(side)
	_body.z_index = int(Z_BODY[type_id])
	_body.position = Vector2.ZERO
	_body.scale = Vector2(_px, _px)
	_body.modulate = Color.WHITE
	facing = 0.0
	hp_ratio = 1.0
	shield_ratio = 1.0
	has_shield = false
	flash = 0.0
	_gait = float(new_id % 7)
	_clock = float(new_id % 11) * 0.6
	_moving = 0.0
	_last = Vector2.INF
	_kick = 0.0
	_slow = 0.0
	_revealed = false
	_marked = false
	_dome_px = 0.0
	if _dome != null:
		_dome.visible = false
	visible = true
	_light.queue_redraw()
	_body.queue_redraw()
	queue_redraw()


## Shares of full health and shield, 0 to 1. A Trooper Squad shows as many soldiers as it has left.
func set_health(hp: float, shield: float, shielded: bool) -> void:
	if unit_id == "trooper_squad" and ceili(hp * 4.0 - 0.001) != ceili(hp_ratio * 4.0 - 0.001):
		_body.queue_redraw()
	if not is_equal_approx(hp, hp_ratio) or not is_equal_approx(shield, shield_ratio) or shielded != has_shield:
		hp_ratio = hp
		shield_ratio = shield
		has_shield = shielded
		queue_redraw()


## As alien_view.gd: returns true when a cloaked unit was just revealed.
func set_status(slow_bp: int, revealed: bool, marked: bool) -> bool:
	var fresh: bool = revealed and not _revealed
	_slow = slow_bp / 10000.0
	if marked != _marked:
		queue_redraw()
	_revealed = revealed
	_marked = marked
	return fresh


## The Aegis dome at its real radius in pixels, or 0 for none. strength (0 to 1) is how much shield it has left.
func set_dome(radius_px: float, strength: float = 1.0) -> void:
	if radius_px <= 0.0:
		_dome_px = 0.0
		if _dome != null:
			_dome.visible = false
		return
	if _dome == null:
		_dome = Sprite2D.new()
		_dome.texture = Art.dome()
		_dome.z_as_relative = false
		_dome.z_index = Z_DOME
		add_child(_dome)
	_dome.material = Art.livery(side)
	_dome_px = radius_px
	_dome.visible = true
	_dome.modulate.a = 0.35 + 0.65 * clampf(strength, 0.0, 1.0)


func hit() -> void:
	flash = FLASH_S


## It fires: a kick back and a flash at its gun.
func fire() -> void:
	_kick = 1.0


## Where its shots leave from, in the parent's coordinates.
func muzzle() -> Vector2:
	return position + (MUZZLES[unit_id] as Vector2).rotated(facing + PI) * _px


func animate(_t: float, delta: float) -> void:
	var frame: int = Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_crowd = _seen
		_seen = 0
	_seen += 1
	if _crowd > CROWD or Detail.low:
		_owed += delta
		if (frame + id) % 2 != 0:
			return
		delta = _owed
	_owed = 0.0
	_clock += delta
	var moved: float = position.distance_to(_last) if _last != Vector2.INF else 0.0
	_last = position
	if moved > _radius * 2.0:
		moved = 0.0  # placed somewhere new, not walked there
	_gait += moved / maxf(1.0, _radius) * 3.4
	_moving = lerpf(_moving, 1.0 if moved > 0.0 else 0.0, minf(1.0, delta * 10.0))
	_kick = maxf(0.0, _kick - delta * 7.0)
	var back: Vector2 = Vector2.UP.rotated(facing)
	_body.rotation = facing + PI
	_body.position = back * _kick * _radius * 0.16
	match unit_id:
		"aegis_walker", "bulwark_mech":
			_body.rotation += sin(_gait) * 0.05 * _moving
		"ghost_infiltrator":
			_body.rotation += sin(_gait * 1.4) * 0.07 * _moving
		"hornet_gunship":
			_body.rotation += sin(_clock * 1.9) * 0.07
			_body.position += Vector2(sin(_clock * 1.3), sin(_clock * 2.1)) * _radius * 0.07
	# Redraw only what has changed inside the sprite: legs that stepped, turning
	# machinery, or a shadow that would point the wrong way.
	if _runs or (_walks and absf(_gait - _drawn_gait) > 0.12) or absf(_body.rotation - _drawn_turn) > 0.12 or _drawn_low != Detail.low:
		_body.queue_redraw()
	var lit: bool = _slow > 0.0 or _kick > 0.0
	if _kick > 0.0 or lit != _lit:
		_lit = lit
		_light.queue_redraw()
	if _dome_px > 0.0:
		_dome.scale = Vector2.ONE * _dome_px * (1.0 + 0.012 * sin(_clock * 3.0)) / (96.0 * Art.PX_PER_UNIT)
		_dome.rotation = _clock * 0.12
	var alpha: float = 1.0
	if unit_id == "ghost_infiltrator" and not _revealed:
		# You see your own Ghosts well enough to follow them; a rival's barely show.
		alpha = (0.62 if side == Art.YOURS else 0.34) + 0.1 * sin(_clock * 3.1) + 0.12 * sin(_clock * 17.0) * maxf(0.0, sin(_clock * 0.9))
	var tint: Color = Color(1.0, 1.0, 1.0, alpha) if _slow <= 0.0 else Color(SLOW_TINT, alpha)
	if flash > 0.0:
		flash -= delta
		var f: float = 1.0 + 2.0 * clampf(flash / FLASH_S, 0.0, 1.0)
		tint = Color(f, f, f, maxf(alpha, 0.8))
	if _body.modulate != tint:
		_body.modulate = tint


func _draw_body() -> void:
	_drawn_gait = _gait
	_drawn_turn = _body.rotation
	_drawn_low = Detail.low
	var texture: Texture2D = Art.unit(unit_id)
	var units: float = float(Palette.UNIT_UNITS[unit_id])
	var whole := Rect2(-units / 2.0, -units / 2.0, units, units)
	# Its own outline as a shadow, cast to the lower right whichever way it turns.
	var cast: Vector2 = (Vector2(22, 26) if air else Vector2(3, 5)).rotated(-_body.rotation)
	if unit_id != "trooper_squad" and unit_id != "ghost_infiltrator" and (air or not _drawn_low):
		_body.draw_texture_rect(texture, Rect2(whole.position + cast, whole.size), false, SHADOW)
	match unit_id:
		"trooper_squad":
			var left: int = clampi(ceili(hp_ratio * 4.0 - 0.001), 1, 4)
			for i in left:
				var quarter := Vector2(i % 2, i / 2) * 50.0
				var step := Vector2(sin(_gait * 1.3 + i * 1.9) * 1.4, -absf(cos(_gait * 1.3 + i * 1.9)) * 4.0) * _moving
				var from := Rect2(quarter * Art.PX_PER_UNIT, Vector2(50, 50) * Art.PX_PER_UNIT)
				if not _drawn_low:
					_body.draw_texture_rect_region(texture, Rect2(quarter - Vector2(50, 50) + cast, Vector2(50, 50)), from, SHADOW)
				_body.draw_texture_rect_region(texture, Rect2(quarter - Vector2(50, 50) + step, Vector2(50, 50)), from)
		"aegis_walker":
			_draw_legs(2, 1)
			_body.draw_texture_rect(texture, whole, false)
		"bulwark_mech":
			_draw_legs(2, 2)
			_body.draw_texture_rect(texture, whole, false)
		"hornet_gunship":
			_body.draw_texture_rect(texture, whole, false)
			for s in [-1.0, 1.0]:
				_body.draw_set_transform(Vector2(s * 32.0, -4.0), _clock * 21.0 * s, Vector2(0.32, 0.32))
				_body.draw_texture_rect(Art.unit_part("hornet_rotor"), Rect2(-50, -50, 100, 100), false)
			_body.draw_set_transform(Vector2.ZERO)
		"breacher_titan":
			_body.draw_texture_rect(texture, whole, false)
			_draw_machinery()
		_:
			_body.draw_texture_rect(texture, whole, false)


## Leg sprites cut into halves or quarters, opposite corners swinging together.
func _draw_legs(columns: int, rows: int) -> void:
	var legs: Texture2D = Art.unit_part(unit_id + "_legs")
	var piece := Vector2(100.0 / columns, 100.0 / rows)
	for row in rows:
		for column in columns:
			var at := Vector2(column, row) * piece
			var swing: float = sin(_gait * 1.2 + (0.0 if (column + row) % 2 == 0 else PI)) * 6.0 * _moving
			_body.draw_texture_rect_region(legs, Rect2(at - Vector2(50, 50) + Vector2(0, swing), piece), Rect2(at * Art.PX_PER_UNIT, piece * Art.PX_PER_UNIT))


## The Breacher's running treads and turning drill: there is at most one a raid, so lines are fine.
func _draw_machinery() -> void:
	var run: float = fposmod(_gait * 7.0, 8.0)
	for s in [-1.0, 1.0]:
		for i in 11:
			var y: float = -23.0 + i * 8.0 + run
			if (y > 5.5 and y < 54.5) or y > 62.0:
				continue  # under the armor
			_body.draw_line(Vector2(s * 44.0 - 10.5, y), Vector2(s * 44.0 + 10.5, y), Color(0.42, 0.5, 0.62), 2.6)
	var twist: float = fposmod(_clock * 2.2, 1.0)
	for i in 6:
		var up: float = (i + 1.0 - twist) / 6.0
		var wide: float = lerpf(15.0, 2.0, up)
		var y: float = lerpf(-44.0, -80.0, up)
		_body.draw_line(Vector2(-wide, y + 2.0), Vector2(wide, y - 2.5), THREAD, 2.6)


func _draw_light() -> void:
	var light: Texture2D = Art.light()
	var cloaked: bool = unit_id == "ghost_infiltrator" and not _revealed
	_light.draw_texture_rect_region(light, _square(_radius * 3.2), Art.GLOW, Color(color, 0.12 if cloaked else 0.34))
	if _slow > 0.0:
		_light.draw_texture_rect_region(light, _square(_radius * 3.0), Art.GLOW, Color(Palette.ION, 0.6))
	if _kick > 0.0:
		var at: Vector2 = muzzle() - position
		var size: float = _radius * 1.5 * _kick
		_light.draw_texture_rect_region(light, Rect2(at - Vector2(size, size) / 2.0, Vector2(size, size)), Art.SPARK, Color(color, 1.0))


static func _square(size: float) -> Rect2:
	return Rect2(-size / 2.0, -size / 2.0, size, size)


func _draw() -> void:
	if _marked:
		draw_texture_rect_region(Art.light(), _square(_radius * 3.0), Art.MARK, Color(Palette.DANGER if side == Art.YOURS else Palette.YOU, 0.75))
	if hp_ratio >= 0.999 and (not has_shield or shield_ratio >= 0.999):
		return
	var top := Vector2(0, -_radius * 1.42)
	DamageView.draw_bar(self, top, _radius * 1.7, hp_ratio)
	if has_shield:
		DamageView.draw_bar(self, top - Vector2(0, 6), _radius * 1.7, shield_ratio, 3.0, Palette.CLASS_COLORS["shielded"])
