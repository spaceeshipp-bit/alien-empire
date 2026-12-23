extends Node2D
## The war for a throne, seen on the land: the wall around a citadel and what is broken of it, each
## guild's siege lines before it, the fire between them, and the ruler's banners. Drawn from what the
## empire's thrones() says; nothing here decides anything.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const Places := preload("res://game/region/places.gd")
const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")
const Clock := preload("res://game/world/clock.gd")
const S := preload("res://game/strings.gd")

const PIECES := 18  # of wall, along the side that can be seen
## The order in which pieces of the wall last, the last to stand first: it breaks open in a few wide breaches.
const HOLDS: Array = [0, 17, 9, 1, 16, 8, 10, 2, 7, 15, 11, 3, 14, 6, 12, 4, 13, 5]
const COURT := Vector2(1080, 760)  # how far the wall stands from the citadel
const LINES := Vector2(1560, 1290)  # and the besiegers
const HIGH := 125.0  # land units
const OURS := Color(0.42, 0.92, 0.6)
const GUILDS: Array = [Color(1.0, 0.62, 0.25), Color(1.0, 0.36, 0.30), Color(0.98, 0.84, 0.38), Color(0.96, 0.52, 0.74), Color(0.62, 0.66, 1.0)]
const FIRE := Color(1.0, 0.45, 0.12)
## red: how clear the air is, green: how much light falls on it
const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform vec3 haze : source_color;
varying vec2 air;
void vertex() { air = COLOR.rg; }
void fragment() {
	vec4 look = texture(TEXTURE, UV);
	COLOR = vec4(mix(haze, look.rgb * air.g, air.r), look.a * smoothstep(0.0, 0.3, air.r));
}
"""

var lens: Lens
var places: Places
var thrones: Array = []
var notes: Array = []  # for the signs: [spot, words, color, whether it's ours]
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _letters: Array = []
var _stone := Node2D.new()
var _fire := Node2D.new()
var _rock: Texture2D = load(Land.DIR + "cliff.webp")


func _init() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = SHADER
	paint.set_shader_parameter("haze", Land.HAZE)
	_stone.material = paint
	_stone.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_stone.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_stone.show_behind_parent = true
	_stone.draw.connect(_draw_stone)
	_fire.material = Art.additive()
	_fire.draw.connect(_draw_fire)
	add_child(_stone)
	add_child(_fire)


## A guild's color is always the same. Its first letter stands on its banner, so no color stands alone.
static func color_of(guild: String) -> Color:
	return OURS if guild == "ours" else GUILDS[absi(hash(guild)) % GUILDS.size()]


## rows: what the empire's thrones() returns. now: whole seconds.
func show_thrones(rows: Array, now: int) -> void:
	thrones = rows.filter(func(one: Dictionary) -> bool: return places.sites.has(one["id"]))
	notes.clear()
	for one: Dictionary in thrones:
		var site: Dictionary = places.sites[one["id"]]
		var words: PackedStringArray = []
		var ruler: String = one.get("ruler", "")
		if not ruler.is_empty():
			notes.append([site["at"] + Vector2(0, COURT.y + 130), S.t("world.throne.ruler", [one["ruler_name"]]), color_of(ruler), ruler == "ours"])
		if one["state"] == "open":
			words.append(S.t("world.throne.wall", [ceili(100.0 * _whole(one))]))
			words.append(S.t("world.throne.round", [Clock.ticking(maxi(0, int(one.get("next_round", now)) - now))]))
		elif one["state"] in ["announced", "between"]:
			words.append(S.t("world.throne.opens", [Clock.ticking(maxi(0, int(one["opens_at"]) - now))]))
		elif one["state"] == "sealed":
			words.append(S.t("world.throne.sealed"))
		site["time"] = "  ".join(words)
		site["side"] = "guild" if ruler == "ours" else "rival" if not ruler.is_empty() else ""
		for camp: Array in _lines(one):
			if camp[2] == 0:
				notes.append([camp[0] + Vector2(0, 110), "%s  %d" % [camp[1]["name"], int(camp[1]["supply"])], color_of(camp[1]["guild"]), camp[1]["guild"] == "ours"])


static func _whole(one: Dictionary) -> float:
	return clampf(float(one["wall"]) / maxf(1.0, float(one["wall_max"])), 0.0, 1.0)


## Every camp before a citadel: [spot, the side it's of, its number there, the angle].
func _lines(one: Dictionary) -> Array:
	var out: Array = []
	var here: Array = (one.get("sides", []) as Array).filter(func(side: Dictionary) -> bool: return int(side["supply"]) > 0)
	for i in here.size():
		var many: int = clampi(ceili(float(here[i]["supply"]) / 90.0), 1, 4)
		var share: float = PI * 0.9 / here.size()
		for k in many:
			var angle: float = PI * 0.05 + share * (i + (k + 0.5) / many * 0.8 + 0.1)
			out.append([_spot(one) + Vector2.from_angle(angle) * LINES * (1.0 + 0.07 * (k % 2)), here[i], k, angle])
	return out


func _spot(one: Dictionary) -> Vector2:
	return places.sites[one["id"]]["at"]


func _in_sight(one: Dictionary) -> bool:
	var at: Vector2 = _spot(one)
	return lens.nearness(at) > 0.3 and Rect2(Vector2.ZERO, get_viewport_rect().size).grow(LINES.x * lens.zoom).has_point(lens.to_screen(at))


func _clear(at: Vector2) -> float:
	var far: float = 1.0 - smoothstep(0.17, 0.72, lens.nearness(at))
	return 1.0 - far * far * 0.5


static func _is_broken(one: Dictionary, k: int) -> bool:
	return float(HOLDS.find(k)) / PIECES >= _whole(one)


func _process(_delta: float) -> void:
	queue_redraw()
	_stone.queue_redraw()
	_fire.queue_redraw()


func _draw_stone() -> void:
	_points.clear()
	_colors.clear()
	_uvs.clear()
	for one: Dictionary in thrones:
		if _in_sight(one) and one["state"] != "sealed":
			_draw_wall(one)
	if not _points.is_empty():  # all of it in one draw
		RenderingServer.canvas_item_add_triangle_array(_stone.get_canvas_item(), _order(_points.size() / 4), _points, _colors, _uvs, PackedInt32Array(), PackedFloat32Array(), _rock.get_rid())
	for one: Dictionary in thrones:
		if not _in_sight(one) or one["state"] == "sealed":
			continue
		for camp: Array in _lines(one):
			var spot: Vector2 = camp[0]
			var size: float = 290.0 * lens.zoom * lens.nearness(spot)
			var piece: Rect2 = places.piece("camp")
			var tall: float = size * piece.size.y / piece.size.x
			_stone.draw_texture_rect_region(places.sheet(), Rect2(lens.to_screen(spot) - Vector2(size, tall) / 2.0, Vector2(size, tall)), piece, Color(_clear(spot), 0.85, 1))


## Two triangles for every four points.
static func _order(quads: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in quads:
		out.append_array([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3])
	return out


func _draw_wall(one: Dictionary) -> void:
	for k in PIECES:
		var at: Vector2 = _spot(one)
		var from: float = PI * (1.06 - 1.12 * k / PIECES)
		var a: Vector2 = at + Vector2.from_angle(from) * COURT
		var b: Vector2 = at + Vector2.from_angle(from - PI * 1.12 / PIECES) * COURT
		if _is_broken(one, k):
			for part in 3:  # stumps
				var high: float = HIGH * [0.30, 0.10, 0.20][(part + k) % 3]
				_slab(a.lerp(b, part / 3.0), a.lerp(b, (part + 0.85) / 3.0), high, high * [0.5, 1.3, 0.8][(part + k) % 3], 46.0, 0.72)
		else:
			_slab(a, b, HIGH, HIGH, 60.0, 1.0)
		if k % 3 == 0 and not (_is_broken(one, k) and _is_broken(one, maxi(0, k - 1))):
			_slab(a - Vector2(62, -16), a + Vector2(62, 16), HIGH * 1.75, HIGH * 1.75, 110.0, 1.05)


## A length of wall: its face, and its top as deep as it's thick. Lit from the left, like the land.
func _slab(a: Vector2, b: Vector2, high_a: float, high_b: float, thick: float, light: float) -> void:
	var px_a: float = lens.zoom * lens.nearness(a) * Lens.SQUASH
	var px_b: float = lens.zoom * lens.nearness(b) * Lens.SQUASH
	var foot_a: Vector2 = lens.to_screen(a)
	var foot_b: Vector2 = lens.to_screen(b)
	var top_a: Vector2 = foot_a - Vector2(0, high_a * px_a)
	var top_b: Vector2 = foot_b - Vector2(0, high_b * px_b)
	var clear: float = _clear(a)
	var run: Vector2 = (b - a).normalized()
	var lit: float = light * (0.55 + 0.5 * maxf(0.0, Vector2(-run.y, run.x).dot(Vector2(-0.8, 0.6))))
	var u: float = a.x / 420.0
	var wide: float = a.distance_to(b) / 420.0
	var dark := Color(clear, lit * 0.45, 1)
	var bright := Color(clear, lit, 1)
	_points.append_array([foot_a, foot_b, top_b, top_a])
	_colors.append_array([dark, dark, bright, bright])
	_uvs.append_array([Vector2(u, 0.3), Vector2(u + wide, 0.3), Vector2(u + wide, 0), Vector2(u, 0)])
	var top := Color(clear, light * 1.25, 1)
	_points.append_array([top_a, top_b, top_b - Vector2(0, thick * px_b), top_a - Vector2(0, thick * px_a)])
	_colors.append_array([top, top, top, top])
	_uvs.append_array([Vector2(u, 0.5), Vector2(u + wide, 0.5), Vector2(u + wide, 0.6), Vector2(u, 0.6)])


func _flare(at: Vector2, wide: float, color: Color) -> void:
	_fire.draw_texture_rect(Art.halo(), Rect2(at - Vector2.ONE * wide / 2.0, Vector2.ONE * wide), false, color)


func _draw_fire() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	for one: Dictionary in thrones:
		if one["state"] == "open":
			_far_off(one, clock)
		if not _in_sight(one) or one["state"] == "sealed":
			continue
		var px: float = lens.zoom * lens.nearness(_spot(one))
		for k in PIECES:
			if _is_broken(one, k) and k % (2 if Detail.low else 1) == 0:
				var at: Vector2 = lens.to_screen(_spot(one) + Vector2.from_angle(PI * (1.03 - 1.12 * k / PIECES)) * COURT)
				_flare(at - Vector2(0, 30 * px), 300.0 * px, Color(FIRE, 0.36 + 0.16 * sin(clock * 9.0 + k * 2.0) + 0.1 * sin(clock * 23.0 + k)))
		for camp: Array in _lines(one):
			var from: Vector2 = lens.to_screen(camp[0])
			_flare(from, 420.0 * px, Color(color_of(camp[1]["guild"]), 0.22))
			if one["state"] != "open":
				continue
			var to: Vector2 = lens.to_screen(_spot(one) + Vector2.from_angle(camp[3]) * COURT) - Vector2(0, HIGH * 0.5 * px)
			for shot in 1 if Detail.low else 2:
				var t: float = fposmod(clock * 0.55 + float(camp[3]) * 3.7 + shot * 0.43, 1.0)
				var aim: Vector2 = to + Vector2(sin(floorf(clock * 0.55 + float(camp[3]) * 3.7 + shot * 0.43) * 5.1) * 150.0 * px, 0)
				if t < 0.12:
					_flare(from - Vector2(0, 20 * px), 330.0 * px * (1.0 - t * 5.0), Color(1.0, 0.8, 0.5, 0.9))
				if t < 0.62:  # a shell on its way, high over the ground between
					var way: float = t / 0.62
					var tail: float = maxf(0.0, way - 0.07)
					var rise: float = 330.0 * px
					_fire.draw_line(from.lerp(aim, tail) - Vector2(0, 4.0 * rise * tail * (1.0 - tail)), from.lerp(aim, way) - Vector2(0, 4.0 * rise * way * (1.0 - way)), Color(1.0, 0.72, 0.4, 0.9), maxf(1.5, 9.0 * px), true)
				elif t < 0.85:
					var burst: float = (t - 0.62) / 0.23
					_flare(aim, (180.0 + 420.0 * burst) * px, Color(FIRE.lightened(0.3), 0.95 * (1.0 - burst)))
			# And what the wall answers
			var back: float = fposmod(clock * 0.8 + float(camp[3]) * 5.3, 1.0)
			if back < 0.10:
				_fire.draw_line(to - Vector2(0, HIGH * 0.8 * px), from, Color(1.0, 0.3, 0.2, 0.85) if one["id"] == "war_voice" else Color(0.6, 0.85, 1.0, 0.85), maxf(1.5, 7.0 * px), true)
				_flare(from, 260.0 * px, Color(1.0, 0.7, 0.4, 0.8))


## From anywhere on the land: fire flickers at the foot of a citadel that is being fought for.
func _far_off(one: Dictionary, clock: float) -> void:
	var at: Vector2 = _spot(one)
	if lens.nearness(at) > 0.3 or not places.on_horizon.has(one["id"]):
		return
	var foot: Rect2 = places.on_horizon[one["id"]]
	for k in 5:
		var beat: float = fposmod(clock * (0.5 + 0.13 * k) + k * 0.37, 1.0)
		if beat < 0.45:
			_flare(foot.position + foot.size * Vector2(0.1 + 0.2 * k, 0.66 + 0.05 * (k % 2)), foot.size.x * (0.35 + 0.5 * beat), Color(1.0, 0.55, 0.25, 0.8 * (1.0 - beat / 0.45)))


## The ruler's banners stand on the wall, and a small one in each camp.
func _draw() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	_points.clear()
	_colors.clear()
	_letters.clear()
	for one: Dictionary in thrones:
		if not _in_sight(one) or one["state"] == "sealed":
			continue
		if not String(one.get("ruler", "")).is_empty():
			for angle: float in [0.94, 0.72, 0.28, 0.06]:
				_banner(_spot(one) + Vector2.from_angle(PI * angle) * COURT, HIGH * 1.75, 330.0, color_of(one["ruler"]), one["ruler_name"], clock + angle * 9.0)
		for camp: Array in _lines(one):
			_banner(camp[0] + Vector2(70, -30), 0.0, 210.0, color_of(camp[1]["guild"]), camp[1]["name"], clock + float(camp[3]) * 7.0)
	if not _points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _order(_points.size() / 4), _points, _colors)
	for one: Array in _letters:
		draw_string(ThemeDB.fallback_font, one[0], one[1], HORIZONTAL_ALIGNMENT_LEFT, -1, one[2], one[3])


func _patch(corners: Array, colors: Array) -> void:
	_points.append_array(corners)
	_colors.append_array(colors)


## A long war banner on a pole with a crossbar: dark cloth, the guild's color along its edge and foot, its letter in it.
func _banner(at: Vector2, lift: float, tall: float, color: Color, guild: String, clock: float) -> void:
	var px: float = lens.zoom * lens.nearness(at)
	var foot: Vector2 = lens.to_screen(at) - Vector2(0, lift * px * Lens.SQUASH)
	var top: Vector2 = foot - Vector2(0, tall * px)
	var thin: float = maxf(0.8, 3.5 * px)
	var wide: float = tall * 0.25 * px
	var long: float = tall * 0.66 * px
	var air: float = _clear(at)
	var wood: Color = Land.HAZE.lerp(Color(0.09, 0.085, 0.09), air)
	_patch([top - Vector2(thin, thin * 5.0), top + Vector2(thin, -thin * 5.0), foot + Vector2(thin, 0), foot - Vector2(thin, 0)], [wood, wood, wood, wood])
	_patch([top + Vector2(-thin * 3.0, -thin), top + Vector2(wide * 1.12, -thin), top + Vector2(wide * 1.12, thin), top + Vector2(-thin * 3.0, thin)], [wood, wood, wood, wood])
	for i in 6:
		var rows: Array = []
		for share: float in [i / 6.0, (i + 1) / 6.0]:
			var sway: float = sin(clock * 2.1 - share * 3.4) * wide * 0.13 * share
			rows.append([top + Vector2(wide * 0.04 + sway, long * share), top + Vector2(wide * 1.04 + sway * 1.25, long * share), 0.72 + 0.22 * sin(clock * 2.1 - share * 5.0) * share])
		var cloth: Array = []
		for row: Array in rows:
			cloth.append(Land.HAZE.lerp(Color(color * 0.34 * row[2], 1.0), air))
		if i == 5:  # cut to a point
			var tip: Vector2 = (rows[1][0] + rows[1][1]) / 2.0 + Vector2(0, wide * 0.35)
			_patch([rows[0][0], rows[0][1], tip, tip], [cloth[0], cloth[0], cloth[1], cloth[1]])
			continue
		_patch([rows[0][0], rows[0][1], rows[1][1], rows[1][0]], [cloth[0], cloth[0], cloth[1], cloth[1]])
		var edge: Color = Land.HAZE.lerp(Color(color * 0.85 * rows[0][2], 1.0), air)
		for side: Array in [[0.0, 0.13], [0.87, 1.0]] if i > 0 else [[0.0, 1.0]]:
			var a: Vector2 = rows[0][0]
			var b: Vector2 = rows[1][0]
			_patch([a.lerp(rows[0][1], side[0]), a.lerp(rows[0][1], side[1]), b.lerp(rows[1][1], side[1]), b.lerp(rows[1][1], side[0])], [edge, edge, edge, edge])
	if wide > 9.0:
		var letter: String = guild.trim_prefix("The ").left(1)
		var size: int = int(wide * 0.78)
		var space: float = ThemeDB.fallback_font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_letters.append([top + Vector2(wide * 0.55 - space / 2.0, long * 0.42 + size * 0.36), letter, size, Color(color.lightened(0.25), air)])
