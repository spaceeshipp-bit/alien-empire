extends Node2D
## Armies on the march: the machines the army is made of, along the road, each turned the way it drives,
## trailing dust, with its owner's color in its lamps and on the ground under it. All of it comes from one
## picture (tools/art/region/vehicles.py), so any number is one draw.
## The Chorus comes as a swarm that spreads over the ground.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const Detail := preload("res://game/detail.gd")
const WorldArt := preload("res://game/world/world_art.gd")

const CELL := 96.0
const TURNS := 16
const LONG := 67.0  # land units a cell shows
## The rows of the picture. Infiltrators ride as the troopers do; a turret stands for any gun in a battle.
const ROWS := {"trooper_squad": 0, "ghost_infiltrator": 0, "bulwark_mech": 1, "breacher_titan": 2, "aegis_walker": 3, "hornet_gunship": 4, "turret": 5, "hauler": 6, "scout": 7}
const EXTRAS := 7  # the row of the dust and the beast
## The walker that takes steps (tools/art/region/walker.py): its picture has all of the above, and under it a row for each
## frame of a step. The owner chose it over the still one (D-121); off shows that one.
static var walks: bool = true
const WALK_ROW := 8
const FRAMES := 32
const STEP := 14.4  # land units one step covers, for a machine of size 1
## The scout, a four-legged runner (tools/art/region/scout.py), has the same frames in the right half of that picture (D-122).
const LEAP := 25.2  # land units one bound of it covers
## How large each of them is drawn. None is more than a fifth of a base across: the sign beside a column says what the machines are too small to.
const SIZES := [1.0, 1.1, 1.35, 1.05, 1.15, 1.0, 1.0, 1.05]
## The machines' tint is their owner's lights, its alpha how near they are; dust and beasts are drawn as they come.
## Light is added to what it falls on: its tint has LIGHT added, to tell it from dust.
const LIGHT := 4.0
const SHADER := "shader_type canvas_item;
render_mode blend_premul_alpha;
uniform vec3 haze;
uniform float rows = 8.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float row = floor(UV.y * rows);
	if (row == 7.0) {
		float light = step(3.5, tint.r);
		vec3 color = c.rgb * (tint.rgb - vec3(4.0 * light));
		COLOR = vec4(color * c.a * tint.a, c.a * tint.a * (1.0 - light));
	} else {
		float lamp = max(min(c.g, c.b) - c.r - 0.03, 0.0);
		float fade = clamp((tint.a - 0.35) / 0.65, 0.0, 1.0);
		vec3 steel = (c.rgb - vec3(0.0, lamp, lamp)) * mix(vec3(1.0, 0.97, 0.94), haze, 0.7 * (1.0 - fade));
		COLOR = vec4((steel + tint.rgb * lamp + 0.12 * smoothstep(0.75, 0.95, lamp)) * c.a * tint.a, c.a * tint.a);
	}
}"
const GAP := 52.0  # from one vehicle to the next, for those of size 1
const MOST := 9
const WITHIN := 0.56  # of a base's width: closer to its middle, its rock hides what drives
const PUFFS := 3  # behind each vehicle
const DUST := Color(0.62, 0.51, 0.41)
const HAZE := Land.HAZE

const BEASTS := 26  # in a swarm
const BEAST := 84.0  # land units long
const CHORUS_DUST := Color(0.52, 0.30, 0.80)

var lens: Lens
## [{"path": PackedVector2Array, "far": how far along it each point is, "gone": how far the head is, "count", "mix": [kinds], "swarm"}]
var armies: Array = []
var _sheet: Texture2D = sheet()
var shine: Array = []  # [box, color]: light under places
static var _material: ShaderMaterial = null


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material = lamps()


static func lamps() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = Shader.new()
		_material.shader.code = SHADER
		_material.set_shader_parameter("haze", Vector3(HAZE.r, HAZE.g, HAZE.b) * 1.6)
	_material.set_shader_parameter("rows", float(WALK_ROW + FRAMES) if walks else 8.0)
	return _material


static func sheet() -> Texture2D:
	return load(Land.DIR + ("vehicles_walk.webp" if walks else "vehicles.webp"))


## Which frame of its step a machine is in after some way over the land, so that its feet stay where they're put.
static func frame_of(kind: int, gone: float) -> int:
	return posmod(floori(gone / ((LEAP if kind == ROWS["scout"] else STEP) * SIZES[kind]) * FRAMES), FRAMES)


## The machines of a column, the heaviest first: as many of each kind as its share of the army, one at least.
## Never more of a kind than the army has, if it says how many.
## Haulers come with whoever gathers. An army nobody has seen is a column of carriers.
static func machines(supply: Dictionary, count: int, hauls: bool, army: Dictionary = {}) -> Array:
	if supply.is_empty():
		return [ROWS["hauler"]] if hauls else [ROWS["trooper_squad"]]
	var out: Array = []
	var kinds: Array = supply.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return supply[a] > supply[b])
	kinds = kinds.slice(0, count)
	var of: Dictionary = {}
	for kind: String in kinds:
		of[kind] = 1
	for i in count - kinds.size():
		var most: String = ""
		for kind: String in kinds:
			if of[kind] < int(army.get(kind, count)) and (most.is_empty() or float(supply[kind]) / of[kind] > float(supply[most]) / of[most]):
				most = kind
		if most.is_empty():
			break
		of[most] += 1
	kinds.sort_custom(func(a: String, b: String) -> bool: return SIZES[ROWS[a]] > SIZES[ROWS[b]])
	for kind: String in kinds:
		for i: int in of[kind]:
			out.append(ROWS[kind])
	if hauls:  # every other one
		for i in range(1, out.size(), 2):
			out[i] = ROWS["hauler"]
	return out


## Which of the pictures shows a machine that faces this way over the land.
static func turn_of(way: Vector2) -> int:
	return posmod(roundi(way.angle() / TAU * TURNS), TURNS)


## How many pixels a land unit of a machine takes at a spot. Far ones are drawn a little larger than they are.
static func scale_at(by: Lens, spot: Vector2) -> float:
	var near: float = by.nearness(spot)
	return near * by.zoom * (1.0 + 0.45 * smoothstep(0.85, 0.45, near))


## The dark where it touches the ground, which keeps it from floating.
static func draw_contact(on: CanvasItem, sheet: Texture2D, at: Vector2, size: float, fade: float) -> void:
	var wide := Vector2(1.15, 0.62) * size
	on.draw_texture_rect_region(sheet, Rect2(at + Vector2(size * 0.05, size * 0.1) - wide / 2.0, wide), Rect2(0, CELL * EXTRAS, CELL, CELL), Color(0.02, 0.015, 0.02, 0.6 * fade))


## Its light on the ground, then the machine.
static func draw_glow(on: CanvasItem, sheet: Texture2D, at: Vector2, size: float, lights: Color, strong: float) -> void:
	var wide := Vector2(1.5, 1.05) * size
	on.draw_texture_rect_region(sheet, Rect2(at + Vector2(0, size * 0.06) - wide / 2.0, wide), Rect2(0, CELL * EXTRAS, CELL, CELL), Color(lights.r + LIGHT, lights.g + LIGHT, lights.b + LIGHT, strong))


static func draw_machine(on: CanvasItem, sheet: Texture2D, at: Vector2, size: float, kind: int, turn: int, lights: Color, fade: float, frame: int = 0) -> void:
	size *= SIZES[kind]
	var runs: bool = kind == ROWS["scout"]
	var row: int = WALK_ROW + frame if walks and (runs or kind == ROWS["aegis_walker"]) else ROWS["hornet_gunship"] if runs else kind
	turn += TURNS if walks and runs else 0
	on.draw_texture_rect_region(sheet, Rect2(at - Vector2.ONE * size / 2.0, Vector2.ONE * size), Rect2(turn * CELL, row * CELL, CELL, CELL), Color(lights, 0.35 + 0.65 * fade))


static func draw_beast(on: CanvasItem, sheet: Texture2D, at: Vector2, long: float, right: bool, tint: Color) -> void:
	var size := Vector2(long, long / 2.0)
	on.draw_set_transform(at, 0.0, Vector2(1.0 if right else -1.0, 1.0))
	on.draw_texture_rect_region(sheet, Rect2(-size / 2.0, size), Rect2(CELL, CELL * EXTRAS, CELL * 2.0, CELL), tint)
	on.draw_set_transform(Vector2.ZERO)


## How far along a path each of its points is.
static func lengths(path: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		out.append(out[-1] + path[i].distance_to(path[i - 1]))
	return out


## Where something this far along a path is, and which way it goes: [spot, direction, the next point].
static func along(path: PackedVector2Array, far: PackedFloat32Array, gone: float) -> Array:
	var next: int = clampi(far.bsearch(gone, false), 1, path.size() - 1)
	var step: float = maxf(far[next] - far[next - 1], 0.01)
	return [path[next - 1].lerp(path[next], clampf((gone - far[next - 1]) / step, 0.0, 1.0)), (path[next] - path[next - 1]).normalized(), next]


func _draw() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	var window: Rect2 = get_viewport_rect().grow(60.0)
	var seen: Array = []  # [spot on screen, size, direction, kind, seed, nearness, lights, frame of its step]
	var beasts: Array = []  # [spot on screen, size, whether it goes right, nearness]
	for army: Dictionary in armies:
		if army.get("hidden", false) or army["busy"] or lens.nearness(army["at"]) < 0.2 or not window.grow(400.0).has_point(lens.to_screen(army["at"])):
			continue
		if army["swarm"]:
			_swarm(army, clock, window, seen, beasts)
			continue
		var behind: float = 0.0
		var before: float = 0.0  # the size of the one ahead
		for i in mini(int(army["count"]), MOST):
			var size: float = SIZES[army["mix"][i % army["mix"].size()]]
			behind += GAP * (before + size) / 2.0 if i > 0 else 0.0
			before = size
			var gone: float = float(army["gone"]) - behind
			if gone < 0.0:
				break
			if gone < army["inside"][0] * WITHIN or gone > float(army["far"][-1]) - army["inside"][1] * WITHIN:
				continue
			var here: Array = along(army["path"], army["far"], gone)
			var at: Vector2 = lens.to_screen(here[0] + (here[1] as Vector2).orthogonal() * (5.0 if i % 2 == 0 else -5.0))
			var near: float = lens.nearness(here[0])
			if near < 0.24 or not window.has_point(at):
				continue
			seen.append([at, scale_at(lens, here[0]), here[1], army["mix"][i % army["mix"].size()], i * 1.7, near, WorldArt.LIGHTS[army["side"]], frame_of(army["mix"][i % army["mix"].size()], gone + i * STEP * 0.37)])
	seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for one: Array in shine:
		draw_texture_rect_region(_sheet, one[0], Rect2(0, CELL * EXTRAS, CELL, CELL), Color(one[1].r + LIGHT, one[1].g + LIGHT, one[1].b + LIGHT, one[1].a))
	# Dust under all of them, then the vehicles. Close up it would hide what they drive past
	var thin: float = 1.0 - 0.55 * smoothstep(0.7, 1.5, lens.zoom)
	for one: Array in seen:
		var back: Vector2 = Vector2(-one[2].x, -one[2].y * Lens.SQUASH) * one[1]
		var puffs: int = 1 if Detail.low or one[1] < 0.2 else 2 if one[1] < 0.32 else PUFFS
		for k in puffs:
			var life: float = fposmod(clock * 0.55 + one[4] + float(k) / puffs, 1.0)
			var at: Vector2 = one[0] + back * (16.0 + 95.0 * life) + Vector2(sin(one[4] * 9.0 + k) * 6.0, -16.0 * life) * one[1]
			var size: float = (26.0 + 74.0 * life) * one[1] * (1.0 if one[3] >= 0 else 1.6)
			var alpha: float = (1.0 - life) * minf(1.0, life * 6.0) * smoothstep(0.24, 0.5, one[5]) * thin * 0.85
			draw_texture_rect_region(_sheet, Rect2(at - Vector2.ONE * size / 2.0, Vector2.ONE * size), Rect2(0, CELL * EXTRAS, CELL, CELL), Color(DUST if one[3] >= 0 else CHORUS_DUST, alpha))
	for one: Array in seen:
		if one[3] >= 0:
			draw_glow(self, _sheet, one[0], LONG * one[1], one[6], 0.14 * smoothstep(0.24, 0.6, one[5]))
			draw_contact(self, _sheet, one[0], LONG * one[1] * SIZES[one[3]], smoothstep(0.24, 0.6, one[5]))
	for one: Array in seen:
		if one[3] >= 0:
			draw_machine(self, _sheet, one[0], LONG * one[1], one[3], turn_of(one[2]), one[6], smoothstep(0.24, 0.6, one[5]), one[7])
	beasts.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for one: Array in beasts:
		draw_beast(self, _sheet, one[0], BEAST * float(one[1]), one[2], Color(1.5, 1.4, 1.7).lerp(HAZE * 1.6, 0.5 * smoothstep(0.6, 0.3, one[3])))


## Beasts run beside and behind each other, never in line.
func _swarm(army: Dictionary, clock: float, window: Rect2, seen: Array, beasts: Array) -> void:
	for i in BEASTS if not Detail.low else BEASTS / 2:
		var gone: float = float(army["gone"]) - absf(sin(i * 12.9)) * 460.0
		if gone < 0.0:
			continue
		var here: Array = along(army["path"], army["far"], gone)
		var way: Vector2 = here[1]
		var spot: Vector2 = here[0] + way.orthogonal() * (sin(i * 78.2) * 150.0 + sin(clock * 1.3 + i) * 16.0) + way * sin(clock * 2.1 + i * 2.7) * 14.0
		var at: Vector2 = lens.to_screen(spot)
		var near: float = lens.nearness(spot)
		if near < 0.24 or not window.has_point(at):
			continue
		var big: float = near * lens.zoom * (1.0 + 0.45 * smoothstep(0.85, 0.45, near)) * (0.8 + 0.4 * absf(sin(i * 5.1)))
		beasts.append([at + Vector2(0, absf(sin(clock * 9.0 + i)) * -5.0 * big), big, way.x >= 0.0, near])
		if i % 3 == 0:
			seen.append([at, big, way, -1, i * 1.7, near])
