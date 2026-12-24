extends Node2D
## Armies on the march: columns of tanks, carriers and trucks along the road, each turned the
## way it drives, trailing dust. All of it comes from one picture, so any number is one draw or two.
## The Chorus comes as a swarm that spreads over the ground.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const Detail := preload("res://game/detail.gd")

const CELL := 96.0
const TURNS := 16
const LONG := 92.0  # land units a cell shows
const GAP := 74.0  # from one vehicle to the next
const MOST := 9
const WITHIN := 0.56  # of a base's width: closer to its middle, its rock hides what drives
const PUFFS := 3  # behind each vehicle
const DUST := Color(0.80, 0.68, 0.55)
const HAZE := Land.HAZE

const BEASTS := 26  # in a swarm
const BEAST := 84.0  # land units long
const CHORUS_DUST := Color(0.52, 0.30, 0.80)

var lens: Lens
## [{"path": PackedVector2Array, "far": how far along it each point is, "gone": how far the head is, "count", "mix": [kinds], "swarm"}]
var armies: Array = []
var _sheet: Texture2D = load(Land.DIR + "vehicles.webp")
var _beast: Texture2D = load(Land.DIR + "swarm.webp")


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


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
	var seen: Array = []  # [spot on screen, size, direction, kind, seed]
	var beasts: Array = []  # [spot on screen, size, whether it goes right, nearness]
	for army: Dictionary in armies:
		if army.get("hidden", false) or army["busy"] or lens.nearness(army["at"]) < 0.2 or not window.grow(400.0).has_point(lens.to_screen(army["at"])):
			continue
		if army["swarm"]:
			_swarm(army, clock, window, seen, beasts)
			continue
		for i in mini(int(army["count"]), MOST):
			var gone: float = float(army["gone"]) - i * GAP
			if gone < 0.0:
				break
			if gone < army["inside"][0] * WITHIN or gone > float(army["far"][-1]) - army["inside"][1] * WITHIN:
				continue
			var here: Array = along(army["path"], army["far"], gone)
			var at: Vector2 = lens.to_screen(here[0] + (here[1] as Vector2).orthogonal() * (7.0 if i % 2 == 0 else -7.0))
			var near: float = lens.nearness(here[0])
			if near < 0.24 or not window.has_point(at):
				continue
			seen.append([at, near * lens.zoom * (1.0 + 0.45 * smoothstep(0.85, 0.45, near)), here[1], army["mix"][i % army["mix"].size()], i * 1.7, near])
	seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	# Dust under all of them, then the vehicles. Close up it would hide what they drive past
	var thin: float = 1.0 - 0.55 * smoothstep(0.7, 1.5, lens.zoom)
	for one: Array in seen:
		var back: Vector2 = Vector2(-one[2].x, -one[2].y * Lens.SQUASH) * one[1]
		var puffs: int = 1 if Detail.low or one[1] < 0.2 else 2 if one[1] < 0.32 else PUFFS
		for k in puffs:
			var life: float = fposmod(clock * 0.55 + one[4] + float(k) / puffs, 1.0)
			var at: Vector2 = one[0] + back * (24.0 + 130.0 * life * thin) + Vector2(sin(one[4] * 9.0 + k) * 16.0, -34.0 * life) * one[1]
			var size: float = (80.0 + 190.0 * life) * one[1] * thin
			var alpha: float = (1.0 - life) * minf(1.0, life * 6.0) * smoothstep(0.24, 0.5, one[5]) * thin
			draw_texture_rect_region(_sheet, Rect2(at - Vector2.ONE * size / 2.0, Vector2.ONE * size), Rect2(0, CELL * 3.0, CELL, CELL), Color(DUST if one[3] >= 0 else CHORUS_DUST, alpha))
	for one: Array in seen:
		if one[3] < 0:
			continue
		var turn: int = posmod(roundi((one[2] as Vector2).angle() / TAU * TURNS), TURNS)
		var size: float = LONG * one[1]
		var fade: float = smoothstep(0.24, 0.6, one[5])
		draw_texture_rect_region(_sheet, Rect2(one[0] - Vector2.ONE * size / 2.0, Vector2.ONE * size), Rect2(turn * CELL, one[3] * CELL, CELL, CELL),
			Color(1.35, 1.32, 1.3).lerp(HAZE * 1.6, 0.7 * (1.0 - fade)) * Color(1, 1, 1, 0.35 + 0.65 * fade))
	beasts.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for one: Array in beasts:
		var size := Vector2(BEAST, BEAST / 2.0) * float(one[1])
		draw_set_transform(one[0], 0.0, Vector2(1.0 if one[2] else -1.0, 1.0))
		draw_texture_rect(_beast, Rect2(-size / 2.0, size), false, Color(1.5, 1.4, 1.7).lerp(HAZE * 1.6, 0.5 * smoothstep(0.6, 0.3, one[3])))
	draw_set_transform(Vector2.ZERO)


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
