extends Node2D
## Names, times and signs on the map: thin lines, small letters, one color and one shape for each side.
## Nothing here is cute, no color stands alone, and no sign covers another.

const Lens := preload("res://game/region/lens.gd")
const Places := preload("res://game/region/places.gd")
const Columns := preload("res://game/region/columns.gd")
const Ink := preload("res://game/region/ink.gd")
const Clock := preload("res://game/world/clock.gd")
const Palette := preload("res://art/palette.gd")
const WorldArt := preload("res://game/world/world_art.gd")

const SIDES: Dictionary = {"yours": Color(0.45, 0.86, 1.0), "guild": Color(0.42, 0.92, 0.6), "rival": Color(1.0, 0.62, 0.25), "chorus": Color(0.82, 0.55, 1.0), "": Color(0.80, 0.78, 0.74), "gate": Color(1.0, 0.82, 0.42)}
const INK := Color(0.02, 0.02, 0.035, 0.82)
const PX := 16
const FACE := 42.0  # the picture of the unit that leads an army
## Where each unit is on badges.webp (tools/art/units.py), and how wide a cell is there, with its room.
const FACES := ["trooper_squad", "aegis_walker", "bulwark_mech", "breacher_titan", "ghost_infiltrator", "hornet_gunship"]
const CELL := 80.0
const FACE_SHADER := "shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lit = clamp((min(c.g, c.b) - c.r) * 4.0 - 0.3, 0.0, 1.0);
	COLOR = vec4(mix(c.rgb * 1.35, tint.rgb * max(c.g, c.b) * 1.2, lit), c.a);
}"
const TALL := 23.0
## What is named first when there's no room for all.
const RANK: Dictionary = {"home": 0, "citadel": 1, "camp": 2, "rival": 3, "guild": 3, "gate": 3, "wreck": 2, "nest": 4, "deposit": 5, "rift": 5, "monster": 6}

var lens: Lens
var places: Places
var armies: Array = []
var regions: Array = []  # [middle, name]
var notes: Array = []  # siege lines: [spot, words, color, whether ours]
var fights: Array = []  # what being fought over covers
var chosen: String = ""  # a place's id
var army: Variant = null  # or an army's
var tile: Variant = null  # or the middle of a tile
static var _widths: Dictionary = {}  # words and size -> pixels
var _ink := Ink.new()
var _words: Array = []  # [where, words, size, color]
var _taken: Array = []
var _faces: Array = []  # [box, which, lights]
var _face_layer := Node2D.new()
var _badges: Texture2D = load("res://art/portraits/badges.webp")


func _init() -> void:
	var lights := ShaderMaterial.new()
	lights.shader = Shader.new()
	lights.shader.code = FACE_SHADER
	_face_layer.material = lights
	_face_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face_layer.draw.connect(_draw_faces)
	add_child(_face_layer)


## How high the machine at the head of an army stands over its spot, in pixels.
func _leads(one: Dictionary) -> float:
	if one["busy"] or one["swarm"]:
		return 12.0
	return Columns.LONG * Columns.SIZES[one["mix"][0]] * Columns.scale_at(lens, one["at"]) * 0.42


func _draw_faces() -> void:
	for one: Array in _faces:
		_face_layer.draw_texture_rect_region(_badges, one[0], Rect2(CELL * one[1] + 4.0, 4.0, CELL - 8.0, CELL - 8.0), one[2])


func _draw() -> void:
	var window: Rect2 = get_viewport_rect()
	_taken.clear()
	_taken.append_array(fights)
	_words.clear()
	_faces.clear()
	if places.sites.has(chosen):
		var site: Dictionary = places.sites[chosen]
		_ring(site["at"], Places.width(site) * 0.56, SIDES[site["side"]])
	elif tile != null:
		_ring(tile, 84.0, SIDES["yours"])
	var order: Array = armies.filter(func(one: Dictionary) -> bool: return not one.get("hidden", false))
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _urgent(a) > _urgent(b))
	for one: Dictionary in order:  # no sign covers the machine at the head of a column
		if not one["busy"] and not one["swarm"]:
			_taken.append(Rect2(lens.to_screen(one["at"]), Vector2.ZERO).grow(_leads(one) * 0.8))
	for one: Dictionary in order:  # armies first: their times matter most
		var spot: Vector2 = one["at"]
		var at: Vector2 = lens.to_screen(spot)
		if lens.nearness(spot) < 0.27 or not window.has_point(at):
			continue
		var color: Color = Palette.DANGER if one["danger"] else SIDES[one["side"]]
		var picked: bool = army != null and one["id"] == army
		if picked:
			_ring(spot, 90.0, color)
		var words: String = Clock.ticking(int(one["left"])) if int(one["left"]) > 0 else ""
		var high: float = _leads(one)
		var lift: float = high + FACE / 2.0 + 14.0
		if one["busy"]:
			lift = 58.0
		var box: Rect2 = _plate(at, [Vector2(0, -lift), Vector2(0, -lift - 26), Vector2(52, -lift - 4), Vector2(-52, -lift - 4)], "danger" if one["danger"] else one["side"], color, words + ("  " + one["words"] if picked else ""), one["danger"] or picked, 0, String(one.get("leader", "")))
		if box.has_area():
			_ink.box(Rect2(at.x - 0.75, box.end.y, 1.5, maxf(0.0, at.y - high - box.end.y)), Color(color, 0.8))
	var near: Array = places.shown.duplicate()
	for site: Dictionary in near:  # nothing is written across your own base
		if site["kind"] == "home":
			var wide: float = places.wide(site)
			_taken.append(Rect2(lens.to_screen(site["at"]) - Vector2(wide * 0.36, wide * 0.3), Vector2(wide * 0.72, wide * 0.6)))
	near.reverse()
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b))
	for site: Dictionary in near:
		var size: float = places.wide(site)
		var at: Vector2 = lens.to_screen(site["at"])
		if size < 34.0 or not window.grow(-8.0).has_point(at):
			continue
		var side: String = "gate" if site["kind"] == "gate" and site["side"] == "" else site["side"]
		var level: String = str(site["level"]) if int(site["level"]) > 0 and site["kind"] != "citadel" else ""
		var foe: int = site.get("foe", 0)
		var must: bool = site["id"] == chosen or site["kind"] in ["home", "citadel"]
		var words: String = site["name"] if must or size > (66.0 if RANK[site["kind"]] < 4 else 128.0) else ""
		if site.has("time"):
			words = (words + "  " + site["time"]).strip_edges()
		size = minf(size, 110.0) if site["kind"] == "citadel" else size
		var ways: Array = [Vector2(0, size * 0.36 + 12), Vector2(0, size * 0.36 + 38), Vector2(0, -size * 0.42 - 6), Vector2(size * 0.42 + 30, 0), Vector2(-size * 0.42 - 30, 0)]
		if not _plate(at, ways, side, SIDES[side], (level + "  " + words).strip_edges(), must, foe).has_area() and not words.is_empty():
			_plate(at, ways, side, SIDES[side], level, false, foe)
	for note: Array in notes:
		var at: Vector2 = lens.to_screen(note[0])
		if lens.nearness(note[0]) > 0.45 and window.has_point(at):
			_plate(at, [Vector2.ZERO, Vector2(0, 26), Vector2(0, -26)], "guild" if note[3] else "rival", note[2], note[1], false)
	_name_regions(window)
	_ink.flush(self)
	_face_layer.queue_redraw()
	var font: Font = ThemeDB.fallback_font
	for one: Array in _words:
		draw_string(font, one[0], one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, one[2], one[3])


static func _urgent(one: Dictionary) -> int:
	return 2 if one["danger"] else 1 if one["side"] == "yours" else 0


func _rank(site: Dictionary) -> float:
	return -1.0 if site["id"] == chosen else float(RANK[site["kind"]]) + (0.0 if site["side"] == "yours" else 0.4) - 0.6 * int(site.get("foe", 0)) - lens.nearness(site["at"])


## The region's name lies wide over its land, seen from farther up.
func _name_regions(window: Rect2) -> void:
	var clear: float = smoothstep(0.62, 0.5, lens.zoom)
	for one: Array in regions:
		var at: Vector2 = lens.to_screen(one[0])
		var near: float = lens.nearness(one[0])
		if clear <= 0.0 or near < 0.22 or not window.grow(100.0).has_point(at):
			continue
		var px: int = int(clampf(52.0 * near, 15.0, 34.0))
		var words: String = String(one[1]).to_upper()
		var gap: float = px * 0.42
		var wide: float = _wide(words, px) + gap * (words.length() - 1)
		var box := Rect2(at - Vector2(wide / 2.0, px * 0.7), Vector2(wide, px * 1.4))
		if _is_taken(box):
			continue
		_taken.append(box)
		var x: float = box.position.x
		for letter: String in words:
			_words.append([Vector2(x, at.y + px * 0.35), letter, px, Color(0.92, 0.88, 0.96, 0.62 * clear)])
			x += _wide(letter, px) + gap


func _is_taken(box: Rect2) -> bool:
	for other: Rect2 in _taken:
		if box.intersects(other):
			return true
	return false


## How wide words are; measuring them anew each frame costs more than drawing them.
static func _wide(words: String, px: int) -> float:
	var key: int = hash(words) * 100 + px
	if not _widths.has(key):
		if _widths.size() > 3000:
			_widths.clear()
		_widths[key] = ThemeDB.fallback_font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return _widths[key]


## One line of text beside its side's sign, over a thin rule in the side's color, at the first of
## these places where it covers nothing. Returns where it went, or an empty box. must: it takes the
## first place if there is none. foe: 1 for an enemy's place, 2 for a sworn one's; they carry crossed blades.
## leader: the unit whose picture stands before the words, framed in the color of its owner.
func _plate(at: Vector2, ways: Array, side: String, color: Color, words: String, must: bool, foe: int = 0, leader: String = "") -> Rect2:
	var wide: float = 24.0 + (_wide(words, PX) + 8.0 if not words.is_empty() else 0.0) + (24.0 if foe > 0 else 0.0)
	var face: float = FACE - 4.0 if FACES.has(leader) else 0.0
	wide += face
	var box := Rect2()
	for way: Vector2 in ways:
		var here := Rect2(at + way - Vector2(wide / 2.0 - signf(way.x) * (wide / 2.0 - 24.0), 11), Vector2(wide, TALL))
		if not _is_taken(here.grow(2.0 if face == 0.0 else 7.0)):
			box = here
			break
	if not box.has_area():
		if not must:
			return box
		box = Rect2(at + (ways[0] as Vector2) - Vector2(wide / 2.0, 11), Vector2(wide, TALL))
		while _is_taken(box):
			box.position.y += TALL + 2.0
	_taken.append(box)
	_ink.box(box, Color(0.22, 0.02, 0.03, 0.9) if side == "danger" else INK)
	_ink.box(Rect2(box.position + Vector2(0, TALL - 1.5), Vector2(wide, 1.5)), Color(color, 0.95))
	if face > 0.0:
		var frame := Rect2(box.position + Vector2(-4.0, (TALL - FACE) / 2.0), Vector2.ONE * FACE)
		_taken.append(frame)
		_ink.box(frame, color)
		_faces.append([frame.grow(-2.0), FACES.find(leader), WorldArt.LIGHTS["rival" if side == "danger" else side]])
	_sign(box.position + Vector2(13 + face, 11), 6.0, side, color)
	if foe > 0:
		_blades(Vector2(box.end.x - 13.0, box.position.y + 11.0), foe > 1)
	if not words.is_empty():
		_words.append([box.position + Vector2(25 + face, 11 + PX * 0.36), words, PX, Color(0.93, 0.93, 0.95)])
	return box


func _sign(at: Vector2, r: float, side: String, color: Color) -> void:
	var points: PackedVector2Array = sign_of(side, r)
	for i in points.size():
		points[i] += at
	if side == "yours" or side == "danger":
		_ink.shape(points, color)
	_ink.outline(points, 1.6, color)


## Crossed blades for an enemy; for a sworn one they are cut out of a red plate.
func _blades(at: Vector2, sworn: bool) -> void:
	var color: Color = Palette.DANGER.lightened(0.15)
	if sworn:
		_ink.box(Rect2(at - Vector2(10, 9.5), Vector2(20, 19)), color)
		color = Color(0.06, 0.0, 0.01)
	for way: float in [-1.0, 1.0]:
		_ink.line(at + Vector2(-6.0 * way, 6.0), at + Vector2(6.0 * way, -6.0), 2.6, color)
		_ink.line(at + Vector2(-6.5 * way, 1.5), at + Vector2(-1.5 * way, 6.5), 2.0, color)  # its hilt


## The shape that stands for a side.
static func sign_of(side: String, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	match side:
		"yours":
			for i in 6:
				points.append(Vector2.from_angle(TAU * i / 6.0) * r)
		"guild":
			points = [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r * 0.25), Vector2(0, r * 1.15), Vector2(-r, r * 0.25)]
		"rival":
			for i in 8:
				points.append(Vector2.from_angle(TAU * i / 8.0 - PI / 2.0) * (r * 1.2 if i % 2 == 0 else r * 0.45))
		"chorus":
			points = [Vector2(0, -r * 1.25), Vector2(r * 0.65, 0), Vector2(0, r * 1.25), Vector2(-r * 0.65, 0)]
		"danger":
			points = [Vector2(0, -r * 1.1), Vector2(r * 1.15, r * 0.9), Vector2(-r * 1.15, r * 0.9)]
		"gate":
			for i in 14:
				points.append(Vector2.from_angle(TAU * i / 14.0) * r * 0.95)
		_:
			points = [Vector2(-r, -r * 0.8), Vector2(r, -r * 0.8), Vector2(r, r * 0.8), Vector2(-r, r * 0.8)]
	return points


## A thin broken ring on the ground around what's chosen.
func _ring(at: Vector2, r: float, color: Color) -> void:
	for part in 4:
		var before := Vector2.INF
		for i in 13:
			var here: Vector2 = lens.to_screen(at + Vector2.from_angle(TAU * (part + 0.1 + i / 15.0) / 4.0) * r)
			if before != Vector2.INF:
				_ink.line(before, here, 2.5, Color(color, 0.95))
			before = here
