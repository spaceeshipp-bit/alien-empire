extends Control
## A hero's portrait with round corners and a frame, and the tile that picks one, for every screen that shows heroes. All
## portraits are cells of one picture, made by tools/art/heroes.py. One the player doesn't have is dark, under a lock.

const Art := preload("res://game/art.gd")
const Look := preload("res://game/base/look.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

const SHEET := "res://art/portraits/heroes.webp"
const ORDER := ["bastion", "tempest", "harrier", "millstone", "hark", "tally", "keystone", "suture", "undertow", "cairn", "latch", "knell", "quorum", "loom"]
const GRID := Vector2(5, 3)
## Corners and frame are drawn here too, so that a portrait is one draw. Cells are whole parts of the picture, so UV tells where in one we are.
const SHADER := "shader_type canvas_item;
uniform vec3 frame : source_color;
uniform bool locked;
void fragment() {
	vec2 at = UV * vec2(5.0, 3.0);
	vec4 c = texture(TEXTURE, UV);
	if (locked) {
		c.rgb = vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))) * vec3(0.42, 0.48, 0.60);
	}
	float px = fwidth(at.x);
	at = fract(at);
	float round_by = 0.09;
	vec2 q = abs(at - 0.5) - 0.5 + round_by;
	float off = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_by;
	float line = max(0.022, 1.5 * px);
	c.rgb = mix(c.rgb, frame, smoothstep(-line - px, -line, off) * 0.85);
	COLOR = vec4(c.rgb, (1.0 - smoothstep(-px, 0.0, off)) * COLOR.a);
}"

static var _materials: Dictionary = {}  # [frame, locked] -> its material

var _hero: String = ""
var _locked: bool = false


static func make(hero: String, side: float, locked: bool = false, frame: Color = Palette.YOU) -> Control:
	var out: Control = new()
	out._hero = hero
	out._locked = locked
	out.name = "Portrait"
	out.custom_minimum_size = Vector2(side, side)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture := Control.new()
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.material = _material(Palette.MUTED if locked else frame, locked)
	picture.draw.connect(func() -> void: picture.draw_texture_rect_region(Art.texture(SHEET), out._square(), cell(hero)))
	out.add_child(picture)
	if locked:
		var lock := Control.new()
		lock.set_anchors_preset(Control.PRESET_FULL_RECT)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.draw.connect(func() -> void: _draw_lock(lock, out._square()))
		out.add_child(lock)
	return out


## Its place on the sheet, in pixels.
static func cell(hero: String) -> Rect2:
	var side: Vector2 = Art.texture(SHEET).get_size() / GRID
	var i: int = maxi(ORDER.find(hero), 0)
	return Rect2(Vector2(i % int(GRID.x), i / int(GRID.x)) * side, side)


## For a button's icon.
static func icon(hero: String) -> Texture2D:
	var out := AtlasTexture.new()
	out.atlas = Art.texture(SHEET)
	out.region = cell(hero)
	return out


## A button with a hero on it: who, how far, and what they are for or that they're away. c: a row of Empire.commanders() or heroes().
static func tile(c: Dictionary, on: bool, pick: Callable, side: float, role: bool = true) -> Button:
	var id: String = c["id"]
	var out: Button = Look.button("", pick, Palette.YOU if on else Palette.MUTED)
	out.name = "Commander_" + id
	out.disabled = not str(c["busy"]).is_empty()
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column: VBoxContainer = Look.column(2)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(column)
	var picture: Control = make(id, side, bool(c.get("locked", false)), Palette.EYE if on else Palette.YOU)
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picture.modulate.a = 0.5 if out.disabled else 1.0
	column.add_child(picture)
	var lines: Array = [[S.t("commander." + id), Palette.TEXT if not bool(c.get("locked", false)) else Palette.MUTED]]
	if not bool(c.get("locked", false)):
		lines.append([S.t("commander.busy") if out.disabled else S.t("commander.level", [int(c["level"])]), Palette.MUTED if out.disabled else Palette.EYE])
	if role:
		lines.append([S.t("hero.%s.role" % id), Palette.MUTED])
	for line: Array in lines:
		var text: Label = Look.label(line[0], Look.MIN_TEXT, line[1])
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.clip_text = true
		column.add_child(text)
	out.custom_minimum_size.y = side + 12 + 33 * lines.size()
	return out


func _square() -> Rect2:
	var side: float = minf(size.x, size.y)
	return Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))


static func _material(frame: Color, locked: bool) -> ShaderMaterial:
	var key: Array = [frame, locked]
	if not _materials.has(key):
		var out := ShaderMaterial.new()
		if _materials.is_empty():
			out.shader = Shader.new()
			out.shader.code = SHADER
		else:
			out.shader = _materials.values()[0].shader
		out.set_shader_parameter("frame", frame)
		out.set_shader_parameter("locked", locked)
		_materials[key] = out
	return _materials[key]


## A small padlock in the lower right corner.
static func _draw_lock(on: Control, box: Rect2) -> void:
	var s: float = box.size.x * 0.13
	var c: Vector2 = box.end - Vector2(s, s) * 1.45
	on.draw_circle(c, s * 1.25, Color(0.03, 0.05, 0.10, 0.88))
	on.draw_arc(c + Vector2(0, -s * 0.18), s * 0.40, PI, TAU, 16, Palette.TEXT, maxf(s * 0.17, 1.5), true)
	on.draw_rect(Rect2(c + Vector2(-s * 0.58, -s * 0.18), Vector2(s * 1.16, s * 0.84)), Palette.TEXT)
