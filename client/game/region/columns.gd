extends Node2D
## Armies on the march: columns of tanks, carriers and trucks along the road, each turned the
## way it drives, trailing dust. All of it comes from one picture, so any number is one draw or two.

const Lens := preload("res://game/region/lens.gd")
const Land := preload("res://game/region/land.gd")
const Detail := preload("res://game/detail.gd")

const CELL := 96.0
const TURNS := 16
const LONG := 92.0  # land units a cell shows
const GAP := 74.0  # from one vehicle to the next
const MOST := 9
const PUFFS := 3  # behind each vehicle
const DUST := Color(0.80, 0.68, 0.55)
const HAZE := Land.HAZE

var lens: Lens
## [{"path": PackedVector2Array, "gone": how far the head is along it, "count", "mix": [kinds], "color"}]
var armies: Array = []
var _sheet: Texture2D = load(Land.DIR + "vehicles.webp")


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Where something this far along a path is, and which way it goes: [spot, direction].
static func along(path: PackedVector2Array, gone: float) -> Array:
	for i in path.size() - 1:
		var far: float = path[i].distance_to(path[i + 1])
		if gone <= far or i == path.size() - 2:
			return [path[i].lerp(path[i + 1], clampf(gone / maxf(far, 0.01), 0.0, 1.0)), (path[i + 1] - path[i]).normalized()]
		gone -= far
	return [path[0], Vector2.RIGHT]


func _draw() -> void:
	var clock: float = Time.get_ticks_msec() / 1000.0
	var window: Rect2 = get_viewport_rect().grow(60.0)
	var seen: Array = []  # [spot on screen, size, direction, kind, seed]
	for army: Dictionary in armies:
		for i in mini(int(army["count"]), MOST):
			var gone: float = float(army["gone"]) - i * GAP
			if gone < 0.0:
				break
			var here: Array = along(army["path"], gone)
			var at: Vector2 = lens.to_screen(here[0] + (here[1] as Vector2).orthogonal() * (7.0 if i % 2 == 0 else -7.0))
			var near: float = lens.nearness(here[0])
			if near < 0.24 or not window.has_point(at):
				continue
			seen.append([at, near * lens.zoom * (1.0 + 0.45 * smoothstep(0.85, 0.45, near)), here[1], army["mix"][i % army["mix"].size()], i * 1.7, near])
	seen.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	# Dust under all of them, then the vehicles
	for one: Array in seen:
		var back: Vector2 = Vector2(-one[2].x, -one[2].y * Lens.SQUASH) * one[1]
		for k in PUFFS if not Detail.low else 1:
			var life: float = fposmod(clock * 0.55 + one[4] + float(k) / PUFFS, 1.0)
			var at: Vector2 = one[0] + back * (24.0 + 130.0 * life) + Vector2(sin(one[4] * 9.0 + k) * 16.0, -34.0 * life) * one[1]
			var size: float = (80.0 + 190.0 * life) * one[1]
			var alpha: float = (1.0 - life) * minf(1.0, life * 6.0) * smoothstep(0.24, 0.5, one[5])
			draw_texture_rect_region(_sheet, Rect2(at - Vector2.ONE * size / 2.0, Vector2.ONE * size), Rect2(0, CELL * 3.0, CELL, CELL), Color(DUST, alpha))
	for one: Array in seen:
		var turn: int = posmod(roundi((one[2] as Vector2).angle() / TAU * TURNS), TURNS)
		var size: float = LONG * one[1]
		var fade: float = smoothstep(0.24, 0.6, one[5])
		draw_texture_rect_region(_sheet, Rect2(one[0] - Vector2.ONE * size / 2.0, Vector2.ONE * size), Rect2(turn * CELL, one[3] * CELL, CELL, CELL),
			Color(1.35, 1.32, 1.3).lerp(HAZE * 1.6, 0.7 * (1.0 - fade)) * Color(1, 1, 1, 0.35 + 0.65 * fade))
