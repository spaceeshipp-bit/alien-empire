extends Node2D
## The places of the region: fortresses, mines, nests, camps and gates, standing on the ground in
## its light and haze, with fires and lamps that flicker.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")
const JsonFile := preload("res://sim/core/json_file.gd")

## kind: [picture, width in land units, how far its picture's middle stands above its spot, as a share of its width]
const LOOKS: Dictionary = {"home": ["home", 420.0, 0.0], "rival": ["rival", 340.0, 0.12], "guild": ["guild", 330.0, 0.10], "deposit": ["mine", 235.0, 0.0],
	"nest": ["nest", 195.0, 0.12], "camp": ["camp", 180.0, 0.02], "gate": ["gate", 270.0, 0.16], "rift": ["rift", 250.0, 0.02], "wreck": ["wreck_hull", 300.0, 0.02], "monster": ["stray", 135.0, 0.0],
	"citadel": ["", 700.0, 0.0]}  # a citadel is part of the horizon (land.gd)
## The second look of a kind: every other rival has it.
const OTHER: Dictionary = {"rival": "rival_b"}
## Colonies grow with their level, up to this one.
const GROWN := 20.0
const CELL := 4096.0
const LEAST := 0.5  # a picture that would shrink more than this makes way instead
const SMALL := 24.0  # pixels: what matters less isn't drawn when it's smaller
## Side: the light it throws on the land around it.
const SHINE: Dictionary = {"yours": Color(0.20, 0.55, 0.75), "guild": Color(0.14, 0.62, 0.30), "rival": Color(0.85, 0.36, 0.10), "chorus": Color(0.48, 0.20, 0.80), "": Color(0.62, 0.48, 0.30)}
## kind: [[where in the picture (from its middle, in widths), size in widths, color, how unsteady]]
const LAMPS: Dictionary = {
	"home": [[Vector2(0.0, -0.05), 0.34, Color(0.25, 0.85, 1.0), 0.12], [Vector2(-0.30, 0.17), 0.07, Color(1.0, 0.6, 0.25), 0.5], [Vector2(0.31, 0.17), 0.07, Color(1.0, 0.6, 0.25), 0.5]],
	"rival": [[Vector2(0.24, 0.10), 0.20, Color(1.0, 0.45, 0.12), 0.55], [Vector2(-0.18, 0.12), 0.18, Color(1.0, 0.45, 0.12), 0.55], [Vector2(0.06, -0.12), 0.24, Color(1.0, 0.5, 0.2), 0.2]],
	"guild": [[Vector2(-0.05, -0.05), 0.30, Color(0.25, 1.0, 0.45), 0.1], [Vector2(0.24, 0.14), 0.18, Color(0.25, 1.0, 0.45), 0.2]],
	"deposit": [[Vector2(-0.08, 0.05), 0.10, Color(1.0, 0.65, 0.3), 0.9], [Vector2(0.12, 0.08), 0.08, Color(1.0, 0.65, 0.3), 0.9]],
	"nest": [[Vector2(0.02, 0.03), 0.62, Color(1.0, 0.5, 0.18), 0.22], [Vector2(0.0, 0.0), 1.0, Color(0.45, 0.2, 0.9), 0.1]],
	"wreck": [[Vector2(0.0, 0.0), 0.7, Color(1.0, 0.42, 0.5), 0.35]],
	"rift": [[Vector2(0.0, 0.0), 0.7, Color(0.72, 0.25, 1.0), 0.3]], "monster": [], "citadel": [],
	"camp": [[Vector2(0.08, 0.05), 0.2, Color(1.0, 0.7, 0.4), 0.3]],
	"gate": [[Vector2(0.0, -0.1), 0.75, Color(1.0, 0.75, 0.3), 0.15]],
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
var citadels: Array = []  # as in land.gd
var on_horizon: Dictionary = {}  # citadel id -> where it stands on the screen (land.gd keeps it)
var sites: Dictionary = {}  # id -> {"id", "kind", "side", "level", "name", "at"}
var shown: Array = []  # the ones in sight, far ones first
var ground := Node2D.new()  # what lies under places and armies: light and shadow
var _cells: Dictionary = {}  # cell of land -> ids
var _sprites: Array = []  # as many as were ever in sight at once
var _glow := Node2D.new()
var _paint := ShaderMaterial.new()
var _sheet: Texture2D = load(Land.DIR + "places.webp")
var _spots: Dictionary = JsonFile.read_dict(Land.DIR + "places.json")["data"]
var _pictures: Dictionary = {}
var _fits: Dictionary = {}  # id -> how big it's drawn, as a share of what it would be alone
var _beside: Dictionary = {}  # id -> the ids of those that could ever be in its way


func _init() -> void:
	_paint.shader = Shader.new()
	_paint.shader.code = SHADER
	_paint.set_shader_parameter("haze", Land.HAZE)
	_glow.material = Art.additive()
	_glow.draw.connect(_draw_glow)
	_glow.z_index = 1
	ground.material = Art.additive()
	ground.draw.connect(_draw_ground)
	add_child(_glow)


## Takes the places as they are now. Returns [spot, room] of each that is new, moved or gone.
func show_sites(now: Array) -> Array:
	var changed: Array = []
	var left: Dictionary = sites.duplicate()
	for site: Dictionary in now:
		if not LOOKS.has(site["kind"]):
			continue  # new in the rules, not drawn yet
		var id: String = site["id"]
		left.erase(id)
		var before: Dictionary = sites.get(id, {})
		if before.is_empty() or before["at"] != site["at"] or before["kind"] != site["kind"]:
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
	if not changed.is_empty():
		_beside.clear()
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


## How wide a place is on the land.
static func width(site: Dictionary) -> float:
	var out: float = LOOKS[site["kind"]][1]
	return out * lerpf(0.84, 1.16, clampf(float(site["level"]) / GROWN, 0.0, 1.0)) if site["kind"] in ["home", "rival", "guild"] else out


## How much open ground a place needs around it.
static func room(site: Dictionary) -> float:
	return 1650.0 if site["kind"] == "citadel" else width(site) * 0.5  # armies camp around a citadel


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
	for site: Dictionary in all:
		var fit: float = 1.0
		var others: Array = []
		for id: String in _near_to(site):
			if _fits.has(id):
				var share: float = _share(site, sites[id])
				if share < 1.0:
					others.append([id, share])
					fit = minf(fit, share)
		if fit < LEAST and site["kind"] != "home":
			continue
		_fits[site["id"]] = fit
		for one: Array in others:
			_fits[one[0]] = minf(_fits[one[0]], one[1])
		out.append(site)
	return out


static func _weight(site: Dictionary) -> int:
	return 9 if site["kind"] == "home" else (5 if site["side"] == "yours" else 0) + int({"citadel": 8, "gate": 4, "wreck": 4, "rival": 3, "guild": 3, "nest": 2, "rift": 2, "camp": 2, "deposit": 1}.get(site["kind"], 0))


## How big two places can be drawn, as a share of what they'd be alone, before they touch.
func _share(a: Dictionary, b: Dictionary) -> float:
	var front: Dictionary = a if a["at"].y > b["at"].y else b
	var back: Dictionary = b if front == a else a
	var off: Vector2 = (lens.to_screen(front["at"]) - lens.to_screen(back["at"])).abs()
	var front_wide: float = _alone(front)
	var back_wide: float = _alone(back)
	var up: float = front_wide * (_tall(front) / 2.0 + float(LOOKS[front["kind"]][2]))
	var down: float = back_wide * (_tall(back) / 2.0 - float(LOOKS[back["kind"]][2]))
	return maxf(off.x / ((front_wide + back_wide) / 2.0), off.y / maxf(up + down, 1.0))


func _tall(site: Dictionary) -> float:
	var size: Vector2 = _picture(site).get_size()
	return size.y / size.x


func _near_to(site: Dictionary) -> Array:
	if not _beside.has(site["id"]):
		_beside[site["id"]] = within(Rect2(site["at"], Vector2.ZERO).grow_individual(900, 5000, 900, 5000)).filter(
			func(one: Dictionary) -> bool: return one["id"] != site["id"] and one["kind"] != "citadel").map(func(one: Dictionary) -> String: return one["id"])
	return _beside[site["id"]]


func sheet() -> Texture2D:
	return _sheet


## Where a picture is on the sheet.
func piece(name: String) -> Rect2:
	return Rect2(_spots[name][0], _spots[name][1], _spots[name][2], _spots[name][3])


func _picture(site: Dictionary) -> Texture2D:
	var name: String = LOOKS[site["kind"]][0]
	if OTHER.has(site["kind"]) and hash(site["id"]) % 2 == 1:
		name = OTHER[site["kind"]]
	if site.get("piece", "") == "core":
		name = "wreck_core"
	if not _pictures.has(name):
		var part := AtlasTexture.new()
		part.atlas = _sheet
		part.region = piece(name)
		_pictures[name] = part
	return _pictures[name]


func see(window: Rect2) -> void:
	var all: Array = []
	for site: Dictionary in within(lens.seen(window.size).grow(300.0)):
		var near: float = lens.nearness(site["at"])
		if _alone(site) < SMALL and site["kind"] in ["monster", "nest", "deposit", "camp"] and site["side"] != "yours":
			continue
		if near > 0.2 and not _behind(site) and window.grow(_alone(site)).has_point(lens.to_screen(site["at"])):
			all.append(site)
	shown = _make_room(all)
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"].y < b["at"].y)
	while _sprites.size() < shown.size():
		var sprite := Sprite2D.new()
		sprite.material = _paint
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(sprite)
		_sprites.append(sprite)
	for i in _sprites.size():
		var sprite: Sprite2D = _sprites[i]
		sprite.visible = i < shown.size() and shown[i]["kind"] != "citadel"
		if sprite.visible:
			var site: Dictionary = shown[i]
			var size: float = wide(site)
			sprite.texture = _picture(site)
			sprite.position = lens.to_screen(site["at"]) - Vector2(0, float(LOOKS[site["kind"]][2]) * size)
			sprite.scale = Vector2.ONE * size / sprite.texture.get_width()
			var far: float = 1.0 - smoothstep(0.17, 0.72, lens.nearness(site["at"]))
			sprite.self_modulate = Color(1.0 - far * far * 0.5, 1, 1)
	_glow.queue_redraw()
	ground.queue_redraw()


## Whether a citadel stands before it: those are part of the 3D land, under everything drawn here.
func _behind(site: Dictionary) -> bool:
	for citadel: Array in citadels:
		var foot: Vector2 = lens.to_screen(citadel[1])
		var wide_px: float = float(citadel[2]) * lens.zoom * lens.nearness(citadel[1])
		var at: Vector2 = lens.to_screen(site["at"])
		if site["at"].y < citadel[1].y - 10.0 and absf(at.x - foot.x) < wide_px * 0.36 and foot.y - at.y < wide_px:
			return true
	return false


func _draw_ground() -> void:
	for i in shown.size():
		if _sprites[i].visible:
			var size: float = wide(shown[i]) * 1.9
			ground.draw_texture_rect(Art.halo(), Rect2(lens.to_screen(shown[i]["at"]) - Vector2(size, size * 0.62) / 2.0, Vector2(size, size * 0.62)), false, Color(SHINE[shown[i]["side"]], 0.34))


func _draw_glow() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	for i in shown.size():
		var size: float = wide(shown[i])
		if not _sprites[i].visible or size < 40.0 and Detail.low:
			continue
		var odd: float = hash(shown[i]["id"]) % 100
		for lamp: Array in LAMPS[shown[i]["kind"]]:
			var beat: float = 0.5 + 0.25 * sin(clock * 7.3 + odd + lamp[0].x * 40.0) + 0.25 * sin(clock * 17.1 + odd)
			var wide_px: float = size * float(lamp[1])
			_glow.draw_texture_rect(Art.halo(), Rect2(_sprites[i].position + lamp[0] * size - Vector2.ONE * wide_px / 2.0, Vector2.ONE * wide_px), false,
				Color(lamp[2], (0.5 + 0.35 * smoothstep(0.8, 0.4, lens.nearness(shown[i]["at"]))) * (1.0 - float(lamp[3]) * beat) * _sprites[i].self_modulate.r))
