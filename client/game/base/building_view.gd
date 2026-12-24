extends Node2D
## One building in the base: its sprite for its level, the parts that move, the
## scaffold while it's being upgraded, its name and level, and the bubble over it.
## Position is the middle of its footprint.

const Feet := preload("res://art/base/built/feet.gd")
const Glows := preload("res://art/base/glows.gd")
const Alive := preload("res://game/base/alive.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Info := preload("res://art/buildings/info.gd")
const Plan := preload("res://game/base/plan.gd")
const Dress := preload("res://game/base/dress.gd")
const Detail := preload("res://game/detail.gd")
const S := preload("res://game/strings.gd")
const Clock := preload("res://game/base/clock.gd")

const NOTE_COLORS := {"war_note": Color(1.0, 0.42, 0.30), "ward_note": Color(0.45, 0.95, 1.0), "": Color(0.78, 0.68, 1.0)}

const NAME_TEXT := 24  # on the screen: 12 sp
const NAMES_FROM := 0.5
const FRAMES_S := 12.0

var id: String = ""
var type: String = ""
var level: int = 0
var data: Dictionary = {}

var _behind := Node2D.new()
var _shadow := Sprite2D.new()  # under every building, whichever stands in front
var _body := Sprite2D.new()
var _light := Sprite2D.new()
var _anim := Sprite2D.new()
var _extras := Node2D.new()
var _work := Node2D.new()
var _tag := Label.new()
var _bubble: Node2D
var _bubble_text: String = "-"
var _lights: Array = []
var _time: float = 0.0
var _radar: Sprite2D
var _glass: Sprite2D
var _beam: Sprite2D
var _moves: Array = []  # [kind, sprite, strength, pace, scale]
var _rings: Array = []
var _rift: Array = []
var _stock: Array = []
var _bar: Node2D
var _upgrade_from: int = 0
var _zoom: float = 1.0


func _init() -> void:
	add_child(_shadow)
	add_child(_behind)
	_shadow.z_index = -1
	_light.material = Art.additive()
	for layer: Sprite2D in [_body, _anim, _light]:
		add_child(layer)
	add_child(_extras)
	add_child(_work)
	_tag.add_theme_font_size_override("font_size", NAME_TEXT)
	_tag.add_theme_color_override("font_color", Palette.TEXT)
	_tag.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.1, 0.95))
	_tag.add_theme_constant_override("outline_size", 8)
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.size = Vector2(300, 32)
	_tag.pivot_offset = Vector2(150, 0)
	add_child(_tag)
	_extras.z_index = 1  # over every building, so that the renderer can take them together
	_tag.z_index = 1
	_time = randf() * 10.0


## Shows the building as it is now. Cheap when nothing changed.
func show_building(b: Dictionary) -> void:
	var grew: bool = type != str(b["type"]) or Plan.look(level) != Plan.look(int(b["level"]))
	data = b
	id = b["id"]
	type = b["type"]
	level = int(b["level"])
	if grew:
		_body.texture = Plan.sprite(type, level)
		_body.scale = Vector2.ONE * Dress.scale(type, _body.texture)
		_body.position.y = Dress.middle(type, _body.texture)
		if Plan.built:
			_stand()
		_lay(_shadow, "shadow")
		if not Plan.stands_in(type, level) and _shadow.visible and _shadow.texture.resource_path.get_extension() == "svg":
			_shadow.visible = false  # drawn for the stand-in: colony_view.gd shades painted ones
		_lay(_light, "light")
		_lay(_anim, "anim")
		_make_extras()
	_tag.text = S.t("base.tag", [S.t("building." + type), level]) if level > 0 else S.t("building." + type)
	_tag.position = Vector2(-150, half() * 0.8 - 8.0)
	_show_work(int(b.get("upgrade_ends", 0)))
	_body.material = null if Detail.low or Plan.stands_in(type, level) else Alive.material(upgrading())


## Names and bubbles keep their size on the screen, however far out the player zooms;
## from very far the names would run into each other, and go.
func show_zoom(zoom: float) -> void:
	_zoom = zoom
	_tag.scale = Vector2.ONE / zoom
	_tag.visible = zoom >= NAMES_FROM
	if _bubble != null:
		_bubble.scale = Vector2.ONE * _bubble_size()


func _bubble_size() -> float:
	return clampf(0.85 / _zoom, 1.0, 1.9)


## Puts the picture of a layer over the body, on the same canvas.
func _lay(layer: Sprite2D, name: String) -> void:
	layer.texture = Plan.layer(type, level, name)
	layer.visible = layer.texture != null
	if not layer.visible:
		return
	layer.hframes = 1
	if name == "anim":  # as many frames as fit beside each other
		layer.hframes = maxi(1, roundi(layer.texture.get_size().aspect() / _body.texture.get_size().aspect()))
	layer.frame = 0
	layer.position = _body.position
	layer.scale = Vector2.ONE * float(Info.WIDE[type]) * Dress.size(type) * layer.hframes / layer.texture.get_width()


func half() -> float:
	return Dress.half(type)


func top() -> float:
	return Dress.top(type, _step()) if Plan.stands_in(type, level) else Dress.top_of(type, _body.texture)


func _step() -> int:
	return Info.LOOKS.find(Plan.look(level))


## Whether a tap at this point (in the base) is on the building.
func hit(at: Vector2) -> bool:
	var p: Vector2 = at - position
	var h: float = half()
	if absf(p.x) > h or p.y > h * 0.8 + 18.0 or p.y < top():
		return false
	return p.y > -h * 0.6 or absf(p.x) < h * 0.75


# --- What moves ---------------------------------------------------------------

func _make_extras() -> void:
	for child in _extras.get_children():
		child.queue_free()
	_lights.clear()
	_rings.clear()
	_rift.clear()
	_stock.clear()
	_radar = null
	_glass = null
	_beam = null
	_moves.clear()
	for child in _behind.get_children():
		child.queue_free()
	if not Plan.stands_in(type, level):
		_make_painted()
		return
	_extras.scale = Vector2.ONE * Dress.size(type)
	var step: int = _step()
	for l: Array in Dress.LIGHTS.get(type, []):
		var glow: Sprite2D = Art.light_sprite(Art.GLOW)
		glow.position = l[0]
		glow.modulate = l[2]
		glow.scale = Vector2.ONE * float(l[1]) * (1.0 + 0.12 * step)
		_extras.add_child(glow)
		_lights.append([glow, float(l[3]), glow.scale.x])
	match type:
		"command_nexus":
			var beam: Sprite2D = Art.light_sprite(Art.GLOW)
			beam.scale = Vector2(Dress.BEAM[1], Dress.BEAM[2])
			beam.position = Dress.BEAM[0] - Vector2(0, 100.0 * float(Dress.BEAM[2]) * 0.8)
			beam.modulate = Color(Palette.YOU, 0.8)
			_extras.add_child(beam)
			_beam = beam
		"watchtower":
			_radar = Sprite2D.new()
			_radar.texture = Plan.part("radar")
			_radar.scale = Vector2.ONE / Art.PX_PER_UNIT
			_radar.position = Dress.radar(step)
			_extras.add_child(_radar)
		"resonance_chamber":
			for i in 3:
				var ring: Sprite2D = Art.light_sprite(Art.RING)
				ring.position.y = -14
				_extras.add_child(ring)
				_rings.append(ring)
			var glow: Sprite2D = Art.light_sprite(Art.GLOW)
			glow.position = Dress.glass(step)
			_extras.add_child(glow)
			_lights.append([glow, 1.7, 0.75])
			_glass = Sprite2D.new()
			_glass.texture = Plan.part("glass_heart")
			_glass.scale = Vector2.ONE * 0.36
			_extras.add_child(_glass)
			show_note("")
		"rift_gate":
			for i in 2:
				var tear := Sprite2D.new()
				tear.texture = Plan.part("rift")
				tear.position = Dress.rift(step)
				tear.modulate.a = 1.0 if i == 0 else 0.55
				if i == 1:
					tear.material = Art.additive()
				_extras.add_child(tear)
				_rift.append(tear)
			var halo: Sprite2D = Art.light_sprite(Art.GLOW)
			halo.position = Dress.rift(0)
			halo.modulate = Palette.HIVE
			_extras.add_child(halo)
			_lights.append([halo, 1.3, 1.9])
	_move(0.0)


## Its picture without the old slab under it, with its shadow, on the plate of a painted terrace.
func _stand() -> void:
	var key: String = "%s_%d" % [type, Plan.look(level)]
	if not Feet.AT.has(key):
		return
	_body.texture = Art.texture("res://art/base/built/%s.webp" % key)
	_body.scale = Vector2.ONE / Feet.PX
	_body.position = (_body.texture.get_size() / 2.0 - Feet.AT[key]) / Feet.PX


## The Nexus's beam: a thin white core in a soft halo, thinning out upward.
const CORE := {"command_nexus_15": -152.0, "command_nexus_10": -152.0}  # how far above its foot the core hangs
const BEAM := """shader_type canvas_item;
render_mode blend_add, unshaded;
float bell(float x) { return exp(-min(x * x, 20.0)); }
void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float off = abs(UV.x - 0.5 + 0.004 * sin(up * 40.0 - TIME * 7.0) + 0.003 * sin(up * 93.0 + TIME * 11.0)) * 2.0;
	float core = bell(off / 0.034);
	float halo = bell(off / 0.14) * 0.50 + bell(off / 0.42) * 0.13;
	float edge = clamp((1.0 - off) * 4.0, 0.0, 1.0);
	float fade = UV.y * min(up * 30.0, 1.0) * edge * (0.90 + 0.10 * sin(TIME * 2.6));
	COLOR = vec4((vec3(0.80, 1.0, 1.0) * core + vec3(0.10, 0.72, 0.92) * halo) * fade, 1.0);
}"""


func _add_beam(foot: Vector2) -> void:
	var white: Image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var beam := Sprite2D.new()
	beam.texture = ImageTexture.create_from_image(white)
	beam.scale = Vector2(190, 1050) / 4.0
	beam.position = foot - Vector2(0, 525)
	beam.material = Alive.made(BEAM)
	_extras.add_child(beam)


## The light and the motion over a painted building. Its shadow and the light it throws on the
## ground are the colony's (colony_view.gd), all in one.
func _make_painted() -> void:
	_extras.scale = Vector2.ONE
	var how: Dictionary = Dress.PAINTED.get(type, {})
	if how.is_empty():
		return
	var big: float = Dress.size(type)
	var key: String = _body.texture.resource_path.get_file().get_basename()
	var at: Vector2 = (Glows.AT.get(key, Vector2.ZERO) as Vector2) * big
	if Plan.built and how.has("beam"):
		_add_beam(Vector2(0, CORE.get(key, -150.0)))
	if Plan.built:
		return
	if float(how["glow"]) > 0.0:
		var glow: Sprite2D = Art.light_sprite(Art.GLOW)
		glow.scale = Vector2.ONE * float(how["glow"]) * big / 200.0
		glow.position = at
		glow.modulate = how["color"]
		_extras.add_child(glow)
		_moves.append(["pulse", glow, 0.40, 1.3, glow.scale])
	if how.has("beam"):
		var side: float = float(how["beam"]) * big
		for wide: float in [0.10, 0.028]:
			var beam: Sprite2D = Art.light_sprite(Art.GLOW)
			beam.scale = Vector2(wide, 1.0) * side * 2.0 / 200.0
			beam.position = at - Vector2(0, side * 0.42)
			beam.modulate = Color(how["color"], 0.5) if wide > 0.05 else Color(0.85, 1.0, 1.0, 0.95)
			_behind.add_child(beam)
			_moves.append(["beam", beam, beam.modulate.a, 1.1, beam.scale])
	if type == "rift_gate":
		var tear_at: Array = Dress.TEAR.get(int(key.get_slice("_", 2)), Dress.TEAR[15])
		var side: float = float(tear_at[1]) * big
		var dark: Sprite2D = Art.light_sprite(Art.GLOW)
		dark.material = null
		dark.modulate = Color(0.10, 0.02, 0.20, 0.95)
		dark.scale = Vector2.ONE * side * 1.25 / 200.0
		dark.position = (tear_at[0] as Vector2) * big
		_behind.add_child(dark)
		for i in 2:
			var tear := Sprite2D.new()
			tear.texture = Art.texture("res://art/base/rift.webp")
			tear.material = Art.additive()
			tear.position = dark.position
			tear.scale = Vector2.ONE * side * 1.12 / tear.texture.get_width()
			_behind.add_child(tear)
			_moves.append(["still" if i == 0 else "turn", tear, 1.0, 0.10, tear.scale])
	_move(0.0)


func _move_painted() -> void:
	for m: Array in _moves:
		var shown: Sprite2D = m[1]
		var beat: float = sin(_time * float(m[3]))
		match m[0]:
			"beam":
				shown.modulate.a = float(m[2]) * (0.86 + 0.14 * sin(_time * float(m[3]) * 2.3))
				shown.scale.x = (m[4] as Vector2).x * (1.0 + 0.12 * beat)
			"still":
				shown.scale = (m[4] as Vector2) * (1.0 + 0.03 * sin(_time * 1.9))
				shown.modulate.a = 0.85 + 0.15 * sin(_time * 3.1)
			"turn":  # slower lightning behind the first
				shown.rotation = _time * float(m[3])
				shown.modulate.a = 0.35 + 0.2 * sin(_time * 1.7)
			_:
				shown.modulate.a = float(m[2]) * (0.8 + 0.2 * beat)
				shown.scale = (m[4] as Vector2) * (1.0 + 0.05 * beat)


func _process(delta: float) -> void:
	if not Detail.low:
		_move(delta)


func _move(delta: float) -> void:
	_time += delta
	for l: Array in _lights:
		var beat: float = sin(_time * float(l[1]))
		(l[0] as Sprite2D).modulate.a = 0.34 + 0.16 * beat
		(l[0] as Sprite2D).scale = Vector2.ONE * float(l[2]) * (1.0 + 0.06 * beat)
	_move_painted()
	if _light.visible:
		_light.modulate.a = 0.8 + 0.2 * sin(_time * 1.3)
	if _anim.visible:
		_anim.frame = int(_time * FRAMES_S) % _anim.hframes
	if _beam != null:
		_beam.modulate.a = 0.62 + 0.14 * sin(_time * 1.1)
	if _radar != null:
		_radar.scale.x = cos(_time * 0.9) / Art.PX_PER_UNIT
	if _glass != null:
		_glass.position = Dress.glass(_step()) + Vector2(0, sin(_time * 1.6) * 4.0)
		_glass.rotation = sin(_time * 0.7) * 0.10
		for i in _rings.size():
			var t: float = fposmod(_time * 0.32 + i / 3.0, 1.0)
			(_rings[i] as Sprite2D).scale = Vector2(1.0, 0.8) * lerpf(0.25, 1.15, t)
			(_rings[i] as Sprite2D).modulate.a = 0.7 * (1.0 - t)
	for i in _rift.size():
		var tear: Sprite2D = _rift[i]
		tear.rotation = _time * (0.25 if i == 0 else -0.4)
		tear.scale = Vector2(0.30, 0.33) * (1.0 + 0.05 * sin(_time * 1.9 + i))
	if _bubble != null:
		_bubble.position.y = _bubble_y() + sin(_time * 2.4) * 4.0


## Colors the Resonance Chamber's glass by the note that plays ("" for none).
func show_note(note: String) -> void:
	if _glass == null:
		return
	var color: Color = NOTE_COLORS.get(note, NOTE_COLORS[""])
	_glass.modulate = color.lightened(0.25)
	for ring: Sprite2D in _rings:
		ring.modulate = Color(color, ring.modulate.a)
	for l: Array in _lights:
		(l[0] as Sprite2D).modulate = Color(color, (l[0] as Sprite2D).modulate.a)


## Stacks containers in the Warehouse yard: kinds is {resource: 0.0 to 1.0 full}.
func show_stock(full: Dictionary) -> void:
	if type != "warehouse" or not Plan.stands_in(type, level):
		return
	var want: Array = []
	var column: int = 0
	for resource: String in ["alloy", "energy", "glass"]:
		var share: float = clampf(float(full.get(resource, 0.0)), 0.0, 1.0)
		var count: int = ceili(share * 8.0) if share > 0.0 else 0
		for i in count:  # two deep, two wide, two high
			var at: Vector2 = Dress.YARD[0] + Dress.YARD[1] * column + Dress.YARD[2] * (i % 2) + Dress.YARD[3] * (i / 2 % 2) + Dress.YARD[4] * (i / 4)
			want.append([{"alloy": "container_alloy", "energy": "container_energy", "glass": "container_xenite"}[resource], at])
		column += 1
	if want == _stock:
		return
	_stock = want
	for child in _extras.get_children():
		child.queue_free()
	for w: Array in want:
		var box := Sprite2D.new()
		box.texture = Plan.part(w[0])
		box.scale = Vector2.ONE * 0.45
		box.position = w[1]
		_extras.add_child(box)


# --- Upgrades and bubbles --------------------------------------------------------

func _show_work(ends: int) -> void:
	if ends <= 0:
		for child in _work.get_children():
			child.queue_free()
		_bar = null
		return
	if _bar == null:
		var scaffold := Sprite2D.new()
		scaffold.texture = Plan.part("scaffold")
		var wide: float = half() / 108.0
		scaffold.scale = Vector2.ONE * wide / Art.PX_PER_UNIT
		scaffold.position.y = -24.0 * wide
		if Plan.stands_in(type, level):
			_work.add_child(scaffold)
		else:
			scaffold.free()
		_bar = Node2D.new()
		_bar.draw.connect(_draw_bar)
		_bar.position = Vector2(0, -8)
		_bar.z_index = 2
		_work.add_child(_bar)
	_upgrade_from = ends - int(data.get("upgrade_s", 1))


## Called each second while it's being upgraded.
func show_time(now: int) -> void:
	if _bar != null:
		_bar.set_meta("now", now)
		_bar.queue_redraw()


func _draw_bar() -> void:
	if _bar == null:  # finished, and drawn once more before it goes
		return
	var now: int = _bar.get_meta("now", 0)
	var ends: int = int(data.get("upgrade_ends", 0))
	var part: float = clampf(float(now - _upgrade_from) / maxf(1.0, ends - _upgrade_from), 0.0, 1.0)
	var font: Font = ThemeDB.fallback_font
	_bar.draw_circle(Vector2.ZERO, 37, Color(0.03, 0.07, 0.14, 0.88))
	_bar.draw_arc(Vector2.ZERO, 32, 0, TAU, 40, Color(1, 1, 1, 0.14), 6.0, true)
	_bar.draw_arc(Vector2.ZERO, 32, -PI / 2, -PI / 2 + TAU * part, 40, Palette.HEAT, 6.0, true)
	_bar.draw_string(font, Vector2(-32, 6), Clock.short(ends - now), HORIZONTAL_ALIGNMENT_CENTER, 64, 17, Palette.TEXT)


func upgrading() -> bool:
	return int(data.get("upgrade_ends", 0)) > 0


## Floats an icon over the building: "" takes it away. loud: it's full or urgent.
func show_bubble(icon: String, loud: bool = false) -> void:
	var key: String = icon + str(loud)
	if key == _bubble_text:
		return
	_bubble_text = key
	if _bubble != null:
		_bubble.queue_free()
		_bubble = null
	if icon.is_empty():
		return
	_bubble = Node2D.new()
	_bubble.position.y = _bubble_y()
	_bubble.scale = Vector2.ONE * _bubble_size()
	var bubble: Node2D = _bubble  # its own: the one before may still be drawn once more
	bubble.draw.connect(func() -> void:
		var edge: Color = Palette.EYE if loud else Palette.YOU
		if loud:
			bubble.draw_circle(Vector2.ZERO, 38, Color(edge, 0.22))
		bubble.draw_colored_polygon(PackedVector2Array([Vector2(-10, 24), Vector2(10, 24), Vector2(0, 40)]), edge)
		bubble.draw_circle(Vector2.ZERO, 30, edge)
		bubble.draw_circle(Vector2.ZERO, 27, Color(0.05, 0.10, 0.19, 0.97))
		bubble.draw_texture_rect(Plan.icon(icon), Rect2(-19, -19, 38, 38), false)
	)
	add_child(_bubble)


func _bubble_y() -> float:
	return top() - 34.0 * _bubble_size()


func hit_bubble(at: Vector2) -> bool:
	return _bubble != null and (at - position - _bubble.position).length() < 46.0 * _bubble_size()
