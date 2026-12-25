extends Node2D
## The places of the region: which of them are seen, how big, and the light that drifts over them.
## Bases, pits, nests and the rest are models in the land (forts.gd); only packs of strays are pictures.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const Art := preload("res://game/art.gd")
const Forts := preload("res://game/region/forts.gd")
const Detail := preload("res://game/detail.gd")
const JsonFile := preload("res://sim/core/json_file.gd")

## kind: [width in land units, how tall it looks, how far its middle stands above its spot], the last two as shares of its width.
const LOOKS: Dictionary = {"home": [420.0, 0.86, 0.06], "rival": [340.0, 0.88, 0.09], "guild": [330.0, 0.80, 0.04], "deposit": [235.0, 0.74, 0.0], "nest": [195.0, 0.95, 0.16],
	"gate": [270.0, 0.95, 0.24], "camp": [180.0, 0.68, 0.0], "rift": [250.0, 0.66, 0.02], "wreck": [300.0, 0.52, 0.05], "monster": [135.0, 0.70, 0.0],
	"citadel": [700.0, 0.0, 0.0]}  # a citadel is part of the horizon (land.gd)
## A base that is a Fallen Ship: how much wider than a crater, its picture's shape as in LOOKS, and its lamps as in LAMPS.
const SHIP := "fallen_ship"
const SHIP_WIDE := 1.36
const SHIP_LOOK: Array = [0.0, 0.92, 0.09]
## Its lamps lie where each way to lie has its reactor, as big as the ring in its torn face.
const SHIP_LAMPS: Dictionary = {
	"ship": [[Vector2(0.055, -0.16), 0.42, Color(0.06, 0.28, 0.37), 0.12], [Vector2(0.03, -0.08), 1.0, Color(0.03, 0.17, 0.23), 0.15]],
	"broadside": [[Vector2(-0.13, -0.10), 0.42, Color(0.06, 0.28, 0.37), 0.12], [Vector2(-0.07, -0.04), 1.0, Color(0.03, 0.17, 0.23), 0.15]]}
## Colonies grow with their level, up to this one.
const GROWN := 20.0
const CELL := 4096.0
const LEAST := 0.5  # a picture that would shrink more than this makes way instead
const SMALL := 24.0  # pixels: what matters less isn't drawn when it's smaller
## The light a pack of strays throws on the land around it.
const SHINE := Color(0.48, 0.20, 0.80, 0.34)
## kind: [[where, from its spot, in widths, size in widths, color, how unsteady]]
const LAMPS: Dictionary = {
	"home": [[Vector2(0.0, -0.10), 0.34, Color(0.07, 0.36, 0.48), 0.12], [Vector2(0.0, 0.03), 0.62, Color(0.03, 0.16, 0.22), 0.2]],
	"rival": [[Vector2(-0.02, 0.06), 0.40, Color(0.40, 0.14, 0.03), 0.45], [Vector2(0.10, -0.24), 0.14, Color(0.5, 0.22, 0.07), 0.55]],
	"guild": [[Vector2(0.0, 0.0), 0.36, Color(0.03, 0.22, 0.09), 0.15]],
	"deposit": [[Vector2(-0.2, -0.08), 0.12, Color(0.5, 0.32, 0.13), 0.9], [Vector2(-0.1, 0.1), 0.10, Color(0.5, 0.32, 0.13), 0.9]],
	"nest": [[Vector2(0.0, 0.03), 0.16, Color(0.55, 0.20, 0.12), 0.22], [Vector2(0.0, -0.12), 0.8, Color(0.08, 0.03, 0.18), 0.1]],
	"wreck": [[Vector2(0.03, 0.0), 0.26, Color(0.5, 0.2, 0.07), 0.35]],
	"rift": [[Vector2(0.0, 0.0), 0.6, Color(0.16, 0.05, 0.28), 0.3]], "monster": [], "citadel": [],
	"camp": [[Vector2(0.08, 0.05), 0.2, Color(0.5, 0.35, 0.2), 0.3]],
	"gate": [[Vector2(0.0, -0.26), 0.6, Color(0.36, 0.22, 0.07), 0.15]],
}
## Sprites pass how clear the air is in their color's red.
const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform vec3 haze : source_color;
varying float clear;
void vertex() { clear = COLOR.r; }
void fragment() {
	vec4 look = texture(TEXTURE, UV);
	COLOR = vec4(mix(haze, look.rgb * mix(1.7, 1.12, clear), clear), look.a * smoothstep(0.0, 0.3, clear));
}
"""

var lens: Lens
var _lies: Dictionary = {}  # id -> [spot, which of the ships it is]
var forts: Forts  # in the land; it draws the models
var citadels: Array = []  # as in land.gd
var on_horizon: Dictionary = {}  # citadel id -> where it stands on the screen (land.gd keeps it)
var sites: Dictionary = {}  # id -> {"id", "kind", "side", "level", "name", "at"}
var shown: Array = []  # the ones in sight, far ones first
var _cells: Dictionary = {}  # cell of land -> ids
var _sprites: Array = []  # as many as were ever in sight at once
var _glow := Node2D.new()
var _paint := ShaderMaterial.new()
var _sheet: Texture2D = load(Land.DIR + "places.webp")
var _spots: Dictionary = JsonFile.read_dict(Land.DIR + "places.json")["data"]
var _seen_from: Array = []
var _new: bool = true  # places changed since they were last laid out
var _fits: Dictionary = {}  # id -> how big it's drawn, as a share of what it would be alone


func _init() -> void:
	_paint.shader = Shader.new()
	_paint.shader.code = SHADER
	_paint.set_shader_parameter("haze", Land.HAZE)
	_glow.material = Art.additive()
	_glow.draw.connect(_draw_glow)
	_glow.z_index = 1
	add_child(_glow)


## Takes the places as they are now. Returns [spot, room] of each that is new, moved or gone.
func show_sites(now: Array) -> Array:
	_new = true
	var changed: Array = []
	var left: Dictionary = sites.duplicate()
	for site: Dictionary in now:
		if not LOOKS.has(site["kind"]):
			continue  # new in the rules, not drawn yet
		var id: String = site["id"]
		left.erase(id)
		var before: Dictionary = sites.get(id, {})
		if before.is_empty() or before["at"] != site["at"] or before["kind"] != site["kind"] or is_ship(before) != is_ship(site):
			if not before.is_empty():
				_take_away(before)
				changed.append([before["at"], room(before)])
			var cell := Vector2i((site["at"] as Vector2 / CELL).floor())
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(id)
			changed.append([site["at"], room(site)])
		sites[id] = site
	for id: String in left:
		_take_away(left[id])
		changed.append([left[id]["at"], room(left[id])])
		sites.erase(id)
	return changed


func _take_away(site: Dictionary) -> void:
	_cells[Vector2i((site["at"] as Vector2 / CELL).floor())].erase(site["id"])


## The places in a stretch of land.
func within(around: Rect2) -> Array:
	var out: Array = []
	for y in range(floori(around.position.y / CELL), floori(around.end.y / CELL) + 1):
		for x in range(floori(around.position.x / CELL), floori(around.end.x / CELL) + 1):
			for id: String in _cells.get(Vector2i(x, y), []):
				if around.has_point(sites[id]["at"]):
					out.append(sites[id])
	return out


## Whether a base has the rare look. The rules say so; without a word from them it's a crater.
static func is_ship(site: Dictionary) -> bool:
	return site.get("look", "") == SHIP and site["kind"] in ["home", "rival", "guild"]


static func shape(site: Dictionary) -> Array:
	return SHIP_LOOK if is_ship(site) else LOOKS[site["kind"]]


## The model a place has in the land.
func body(site: Dictionary) -> String:
	if not is_ship(site):
		return site["kind"]
	var known: Array = _lies.get(site["id"], [])
	if known.is_empty() or known[0] != site["at"]:
		known = [site["at"], forts.lie(site["at"], width(site), hash(site["id"]))]
		_lies[site["id"]] = known
	return known[1]


## How wide a place is on the land.
static func width(site: Dictionary) -> float:
	var out: float = LOOKS[site["kind"]][0] if not is_ship(site) else LOOKS["home"][0] * SHIP_WIDE
	return out * lerpf(0.84, 1.16, clampf(float(site["level"]) / GROWN, 0.0, 1.0)) if site["kind"] in ["home", "rival", "guild"] else out


## The same for a base with gates, 0 for any other place.
static func walls(site: Dictionary) -> float:
	return width(site) if site["kind"] in ["home", "rival", "guild"] else 0.0


## Where a fight for a Fallen Ship shows: a hull fills the hole, so on the open ground behind it, on the side the
## furrow leaves free. In front of it a card or a notice would cover the fight.
func beside_ship(site: Dictionary) -> Vector2:
	return site["at"] + Vector2(0.45 if body(site) == "broadside" else -0.45, -0.72) * width(site)


## How much open ground a place needs around it.
static func room(site: Dictionary) -> float:
	return 1650.0 if site["kind"] == "citadel" else width(site) * (0.9 if is_ship(site) else 0.66)  # armies camp around a citadel


## How wide a site looks now, in pixels.
func wide(site: Dictionary) -> float:
	return _alone(site) * float(_fits.get(site["id"], 1.0))


## The same if nothing stood beside it. In the distance it's drawn bigger than it is, to stay a landmark.
func _alone(site: Dictionary) -> float:
	var near: float = lens.nearness(site["at"])
	return width(site) * lens.zoom * near * (1.1 + 0.75 * smoothstep(0.85, 0.45, near))


## No two pictures ever cover each other: those that would share the room between them. Far away, where
## that leaves too little, the one that matters less isn't drawn. Takes sites that may be seen, returns those that are.
func _make_room(all: Array) -> Array:
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _weight(a) > _weight(b) if _weight(a) != _weight(b) else a["id"] < b["id"])
	var out: Array = []
	_fits.clear()
	var boxes: Array = []  # of those that stay: [id, spot on the screen, width, how far up from the spot, how far down]
	for site: Dictionary in all:
		var at: Vector2 = lens.to_screen(site["at"])
		var wide_px: float = _alone(site)
		var look: Array = shape(site)
		var half: float = 0.0 if site["kind"] == "citadel" else float(look[1]) / 2.0
		var up: float = wide_px * (half + float(look[2]))
		var down: float = wide_px * (half - float(look[2]))
		var fit: float = 1.0
		var others: Array = []
		if site["kind"] != "citadel":
			for box: Array in boxes:
				var aside: float = absf(at.x - box[1].x) / ((wide_px + float(box[2])) / 2.0)
				if aside >= 1.0:
					continue
				var off: float = at.y - box[1].y
				var share: float = maxf(aside, off / (up + float(box[4])) if off > 0.0 else -off / (down + float(box[3])))
				if share < 1.0:
					others.append([box[0], share])
					fit = minf(fit, share)
			if fit < LEAST and site["kind"] != "home":
				continue
			boxes.append([site["id"], at, wide_px, up, down])
		_fits[site["id"]] = fit
		for one: Array in others:
			_fits[one[0]] = minf(_fits[one[0]], one[1])
		out.append(site)
	return out


static func _weight(site: Dictionary) -> int:
	return 9 if site["kind"] == "home" else (5 if site["side"] == "yours" else 0) + int({"citadel": 8, "gate": 4, "wreck": 4, "rival": 3, "guild": 3, "nest": 2, "rift": 2, "camp": 2, "deposit": 1}.get(site["kind"], 0)) + int(is_ship(site))


func sheet() -> Texture2D:
	return _sheet


## Where a picture is on the sheet.
func piece(name: String) -> Rect2:
	return Rect2(_spots[name][0], _spots[name][1], _spots[name][2], _spots[name][3])


## Where a place shown now is on the screen.
func box(site: Dictionary) -> Rect2:
	var look: Array = shape(site)
	var size: Vector2 = Vector2(1.0, look[1]) * wide(site)
	return Rect2(lens.to_screen(site["at"]) - Vector2(size.x / 2.0, size.y / 2.0 + float(look[2]) * size.x), size)


func see(window: Rect2) -> void:
	_glow.queue_redraw()
	var from: Array = [lens.eye, lens.zoom, lens.middle, window]
	if from == _seen_from and not _new:
		return  # all stands where it stood
	_seen_from = from
	_new = false
	var all: Array = []
	for site: Dictionary in within(lens.seen(window.size).grow(300.0)):
		var near: float = lens.nearness(site["at"])
		if _alone(site) < SMALL and site["kind"] in ["monster", "nest", "deposit", "camp"] and site["side"] != "yours":
			continue
		if near > 0.2 and not _behind(site) and window.grow(_alone(site)).has_point(lens.to_screen(site["at"])):
			all.append(site)
	shown = _make_room(all)
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"].y < b["at"].y)
	forts.stand(shown.filter(func(site: Dictionary) -> bool: return Forts.MODELS.has(site["kind"])).map(func(site: Dictionary) -> Array:
		return [body(site), site["at"], wide(site) / (lens.zoom * lens.nearness(site["at"])), wide(site), float(hash(site["id"]) % 97) / 97.0, int(site["level"]), site["side"]]))
	while _sprites.size() < shown.size():
		var sprite := Sprite2D.new()
		sprite.material = _paint
		sprite.texture = _sheet
		sprite.region_enabled = true
		sprite.region_rect = piece("stray")
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(sprite)
		_sprites.append(sprite)
	for i in _sprites.size():
		var sprite: Sprite2D = _sprites[i]
		sprite.visible = i < shown.size() and shown[i]["kind"] == "monster"
		if sprite.visible:
			var site: Dictionary = shown[i]
			var size: float = wide(site)
			sprite.position = lens.to_screen(site["at"])
			sprite.scale = Vector2.ONE * size / sprite.region_rect.size.x
			var far: float = 1.0 - smoothstep(0.17, 0.72, lens.nearness(site["at"]))
			sprite.self_modulate = Color(1.0 - far * far * 0.5, 1, 1)


## Whether a citadel stands before it: those are part of the 3D land, under everything drawn here.
func _behind(site: Dictionary) -> bool:
	for citadel: Array in citadels:
		var foot: Vector2 = lens.to_screen(citadel[1])
		var wide_px: float = float(citadel[2]) * lens.zoom * lens.nearness(citadel[1])
		var at: Vector2 = lens.to_screen(site["at"])
		if site["at"].y < citadel[1].y - 10.0 and absf(at.x - foot.x) < wide_px * 0.36 and foot.y - at.y < wide_px:
			return true
	return false


## The light on the ground under places. The armies' layer draws it, with their picture, in the same draw.
func shine() -> Array:  # [box, color]
	var out: Array = []
	for i in shown.size():
		if _sprites[i].visible:
			var size: float = wide(shown[i]) * 1.9
			out.append([Rect2(lens.to_screen(shown[i]["at"]) - Vector2(size, size * 0.62) / 2.0, Vector2(size, size * 0.62)), SHINE])
	return out


## A ship's lamps are blue as baked, or in its owner's color.
static func _tinted(color: Color, site: Dictionary) -> Color:
	return Forts.TONES[site["side"]] * color.b if is_ship(site) and Forts.TONES.has(site["side"]) else color


func _draw_glow() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	for i in shown.size():
		var size: float = wide(shown[i])
		if shown[i]["kind"] == "citadel" or size < 40.0 and Detail.low:
			continue
		var odd: float = hash(shown[i]["id"]) % 100
		for lamp: Array in (SHIP_LAMPS[body(shown[i])] if is_ship(shown[i]) else LAMPS[shown[i]["kind"]]):
			var beat: float = 0.5 + 0.25 * sin(clock * 7.3 + odd + lamp[0].x * 40.0) + 0.25 * sin(clock * 17.1 + odd)
			var wide_px: float = size * float(lamp[1])
			_glow.draw_texture_rect(Art.halo(), Rect2(lens.to_screen(shown[i]["at"]) + lamp[0] * size - Vector2.ONE * wide_px / 2.0, Vector2.ONE * wide_px), false,
				Color(_tinted(lamp[2], shown[i]), (0.5 + 0.35 * smoothstep(0.8, 0.4, lens.nearness(shown[i]["at"]))) * (1.0 - float(lamp[3]) * beat)))
