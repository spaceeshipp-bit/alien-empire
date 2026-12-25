extends Node2D
## The whole world from orbit: one picture of the very land you play on (tools/art/region/world.gd takes
## it), with only what matters from up here marked on it. A tap comes down there.

const Land := preload("res://game/region/land.gd")
const LandPlan := preload("res://game/region/land_plan.gd")
const Ink := preload("res://game/region/ink.gd")
const Marks := preload("res://game/region/marks.gd")
const S := preload("res://game/strings.gd")

const EDGE := 6.0  # around the round land, in pixels
const VOICES: Dictionary = {"war_voice": Color(1.0, 0.42, 0.32), "ward_voice": Color(0.70, 0.88, 1.0)}

static var SHIP: Array = [PackedVector2Array([Vector2(-4, -11), Vector2(4, -11), Vector2(5.5, 0), Vector2(-5.5, 0)]),  # its stern, the decks on its sides, and the bow that broke off
	PackedVector2Array([Vector2(-9.5, -6.5), Vector2(9.5, -6.5), Vector2(9.5, -1.5), Vector2(-9.5, -1.5)]),
	PackedVector2Array([Vector2(-6.5, 3.8), Vector2(4, 2.2), Vector2(4.6, 8), Vector2(1.5, 11), Vector2(-3, 10.5)])]

var _view: Node2D  # region_view.gd
var _size: float = 1.0  # of the world, in land units
var _seen: float = 1.0  # as much of it as fits the screen
var _picture: Texture2D
var _ink := Ink.new()


func setup(map: Dictionary, view: Node2D) -> void:
	_view = view
	_size = float(map["width"]) * LandPlan.TILE
	_seen = 2.0 * view.land.plan.radius
	_picture = load(Land.DIR + "world.webp")


func _scale() -> float:
	return (get_viewport_rect().size.x - 2.0 * EDGE) / _seen


func to_screen(spot: Vector2) -> Vector2:
	return get_viewport_rect().size / 2.0 + (spot - Vector2.ONE * _size / 2.0) * _scale()


func to_land(at: Vector2) -> Vector2:
	return (at - get_viewport_rect().size / 2.0) / _scale() + Vector2.ONE * _size / 2.0


func _draw() -> void:
	var window: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, window), Color(0.008, 0.012, 0.022))
	draw_texture_rect(_picture, Rect2(to_screen(Vector2.ZERO), Vector2.ONE * _size * _scale()), false)
	var font: Font = ThemeDB.fallback_font
	var words: Array = []
	# Bases as dots; only yours, your guild's and what everyone fights over get a sign
	var danger: bool = not (_view.incoming as Array).is_empty()
	for site: Dictionary in _view.places.sites.values():
		var at: Vector2 = to_screen(site["at"])
		match String(site["kind"]):
			"rival" when _view.places.is_ship(site):
				_ship(at, "rival", Marks.SIDES["rival"])
			"guild" when _view.places.is_ship(site):
				_ship(at, "guild", Marks.SIDES["guild"])
			"rival":
				_ink.box(Rect2(at - Vector2.ONE * 1.6, Vector2.ONE * 3.2), Color(Marks.SIDES["rival"], 0.85))
			"guild", "camp":
				_sign(at, site["side"], 4.0)
			"gate":
				_sign(at, "gate" if site["side"] == "" else site["side"], 6.0)
			"citadel":
				words.append([at + Vector2(0, -44), site["name"], 21, VOICES.get(site["id"], Color.WHITE)])
				_ink.line(at + Vector2(0, -34), at + Vector2(0, -10), 1.5, Color(VOICES.get(site["id"], Color.WHITE), 0.85))
				_ink.outline(_around(at, 9.0, 4), 2.0, VOICES.get(site["id"], Color.WHITE))
	for army: Dictionary in _view.columns.armies:
		if army["busy"] or army["side"] not in ["yours", "chorus"] and not army["danger"]:
			continue
		var color: Color = Marks.Palette.DANGER if army["danger"] else Marks.SIDES[army["side"]]
		var before: Vector2 = to_screen(army["at"])
		_ink.outline(_around(before, 3.0, 4), 2.0, color)
		for i in range(int(army["next"]), (army["path"] as PackedVector2Array).size(), 6):
			var here: Vector2 = to_screen(army["path"][i])
			_ink.line(before, here, 1.5, Color(color, 0.8))
			before = here
	if _view.sites.has(_view.home_id):
		var home: Vector2 = to_screen(_view.spot_of(_view.home_id))
		var color: Color = Marks.Palette.DANGER if danger else Marks.SIDES["yours"]
		var ship: bool = _view.places.is_ship(_view.places.sites[_view.home_id])
		if ship:
			_ship(home, "", color)
		else:
			_ink.shape(_around(home, 5.0, 6), color)
		_ink.outline(_around(home, 14.0 if ship else 10.0, 6), 2.0, color)
		words.append([home + Vector2(0, 30 if ship else 24), S.t("world.home"), 16, Marks.SIDES["yours"]])
	for region: Array in _view.marks.regions:
		words.append([to_screen(region[0]), region[1], 15, Color(0.88, 0.89, 0.94)])
	var taken: Array = []
	for one: Array in words:
		var wide: float = font.get_string_size(one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, one[2]).x
		var px: float = one[2]
		var at: Vector2 = one[0]
		at.x = clampf(at.x, wide / 2.0 + 14.0, window.x - wide / 2.0 - 14.0)
		var box := Rect2(at - Vector2(wide / 2.0 + 8.0, px * 0.8), Vector2(wide + 16.0, px * 1.45))
		while taken.any(func(other: Rect2) -> bool: return box.grow(2.0).intersects(other)):
			box.position.y += 6.0
		taken.append(box)
		_ink.box(box, Marks.INK)
		_ink.box(Rect2(box.position + Vector2(0, box.size.y - 1.5), Vector2(box.size.x, 1.5)), Color(one[3], 0.9))
		one[0] = box.position + Vector2(8.0, px * 1.13)
	_ink.flush(self)
	for one: Array in words:
		draw_string(font, one[0], one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, one[2], (one[3] as Color).lightened(0.25))


static func _around(at: Vector2, r: float, corners: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in corners:
		out.append(at + Vector2.from_angle(TAU * i / corners) * r)
	return out


## A Fallen Ship is a landmark even from here: a small warship, broken in two, in the sign of its owner.
func _ship(at: Vector2, side: String, color: Color) -> void:
	_ink.shape(_around(at, 15.0, 12), Marks.INK)
	if side != "":
		var points: PackedVector2Array = Marks.sign_of(side, 14.0)
		for i in points.size():
			points[i] += at
		_ink.outline(points, 1.4, Color(color, 0.75))
	for part: PackedVector2Array in SHIP:
		_ink.shape(Transform2D(0.4, at) * part, color.lightened(0.2))


func _sign(at: Vector2, side: String, r: float) -> void:
	var points: PackedVector2Array = Marks.sign_of(side, r)
	for i in points.size():
		points[i] += at
	_ink.shape(_around(at, r + 3.0, 8), Marks.INK)
	_ink.outline(points, 1.6, Marks.SIDES[side])
