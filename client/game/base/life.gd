extends Node2D
## What moves in the painted base: squads that drill and march, walkers on patrol, and above
## them the craft and barges. Nobody here can be tapped, and none of it means anything: numbers
## and orders are in the panels. Everything is drawn from one sheet, so each half costs one draw call.

const Kit := preload("res://art/base/kit.gd")
const Art := preload("res://game/art.gd")
const Plan := preload("res://game/base/plan.gd")
const Detail := preload("res://game/detail.gd")
const Ground := preload("res://game/base/colony_ground.gd")

const LOW := 0.6
const MARCH := 26.0  # base pixels a second
## There and back: from, to, ranks across, ranks deep.
const SQUADS := [
	[Vector2(850, 4030), Vector2(1080, 4170), 6, 4], [Vector2(1290, 3740), Vector2(1420, 4060), 5, 5], [Vector2(560, 3010), Vector2(1020, 3010), 7, 3],
	[Vector2(1240, 3010), Vector2(1700, 3010), 7, 3], [Vector2(560, 1100), Vector2(700, 1430), 4, 4], [Vector2(1080, 3480), Vector2(1220, 3600), 0, 0],
]
const WALKERS := [
	[Vector2(600, 4170), Vector2(840, 3740)], [Vector2(1480, 4180), Vector2(1700, 3900)], [Vector2(480, 3330), Vector2(900, 3370)], [Vector2(1400, 3370), Vector2(1800, 3330)],
	[Vector2(150, 1130), Vector2(280, 1440)], [Vector2(180, 560), Vector2(430, 680)], [Vector2(1860, 660), Vector2(2130, 540)],
]
## Over the painted terraces: fewer, and big enough to tell what they are.
const SQUADS_BUILT := [[Vector2(925, 3000), Vector2(985, 3000), 4, 2], [Vector2(1340, 3000), Vector2(1410, 3000), 4, 2]]
const WALKERS_BUILT := [[Vector2(945, 3130), Vector2(940, 3330)], [Vector2(1360, 3335), Vector2(1355, 3180)], [Vector2(985, 2385), Vector2(1050, 2405)]]
const GUNS_BUILT := [[Vector2(450, 3228), true], [Vector2(1849, 3228), false], [Vector2(600, 2572), true], [Vector2(1760, 2626), false]]
const BARGES := 5
const BARGE_SPEED := 58.0
const CRAFT := 4

var air: bool = false
var sites: Array = []  # where something is being rebuilt: drones work there
var _time: float = 0.0


func _process(delta: float) -> void:
	if Detail.low and _time > 0.0:
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	if air:
		_draw_air()
		return
	var all: Array = []  # [foot, name, wide, turned]
	var squads: Array = SQUADS_BUILT if Plan.built else SQUADS
	var big: float = 2.1 if Plan.built else 1.0
	for i in squads.size():
		var s: Array = squads[i]
		var step: Array = _there_and_back(s[0], s[1], MARCH, i * 5.3)
		var name: String = "trooper" if step[1].y >= -0.05 else "trooper_away"
		var turned: bool = (step[1].x > 0.05) == (name == "trooper")
		for a in int(s[2]):
			for b in int(s[3]):
				var hop: float = absf(sin(_time * 5.2 + b * 0.2 + i)) * 1.7 if step[2] else 0.0
				all.append([step[0] + Vector2((a - s[2] / 2.0) * 19.0 * big + (b % 2) * 5.0 * big, (b - s[3] / 2.0) * 35.0 * LOW * big), name, 13.5 * big, turned, hop])
	var walkers: Array = WALKERS_BUILT if Plan.built else WALKERS
	for i in walkers.size():
		var step: Array = _there_and_back(walkers[i][0], walkers[i][1], 19.0, i * 7.7)
		var name: String = "walker" if step[1].y >= 0.0 else "walker_away"
		all.append([step[0], name, 112.0 if Plan.built else 66.0, (step[1].x > 0.0) == (name == "walker"), absf(sin(_time * 3.1 + i)) * 2.0 if step[2] else 0.0])
	if Plan.built:
		for g: Array in GUNS_BUILT:
			_put("turret", g[0], 92.0, g[1])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for t: Array in all:
		var wide: float = t[2]
		_put("shade", t[0] + Vector2(wide * 0.12, wide * 0.3), wide * 1.5, false, Color(1, 1, 1, 0.75), 0.6)
	for t: Array in all:
		_put(t[1], t[0] - Vector2(0, t[4]), t[2], t[3])


func _draw_air() -> void:
	var road: PackedVector2Array = PackedVector2Array([Vector2(520, 2180), Vector2(780, 2180), Vector2(520, 2180), Vector2(400, 1860), Vector2(1900, 1860), Vector2(1520, 2180), Vector2(1960, 2500), Vector2(1960, 3700), Vector2(340, 3700), Vector2(340, 2500), Vector2(520, 2180)]) if Plan.built else Ground.rounds()
	var length: float = 0.0
	for i in road.size() - 1:
		length += road[i].distance_to(road[i + 1])
	var all: Array = []
	for i in BARGES:
		var gone: float = fposmod(float(i) / BARGES * length + _time * BARGE_SPEED, length)
		var at: Vector2 = _along(road, gone)
		var ahead: Vector2 = _along(road, fposmod(gone + 30.0, length)) - at
		all.append([at + Vector2(0, -34 + sin(_time * 1.4 + i) * 3.0), "barge", 120.0 if Plan.built else 70.0, ahead.x > 2.0, 34.0])
	for i in CRAFT:
		var turn: float = _time * (0.085 + 0.012 * i) * (1.0 if i % 2 else -1.0) + i * 1.9
		var reach := Vector2(760.0 + 130.0 * i, 620.0 + 240.0 * i)
		var at: Vector2 = Vector2(1150, 1900 + 330 * i) + Vector2(cos(turn), sin(turn)) * reach
		var way: Vector2 = Vector2(-sin(turn), cos(turn)) * reach * (1.0 if i % 2 else -1.0)
		var name: String = "craft" if way.y > 0.0 else "craft_away"
		all.append([at, name, 170.0 if Plan.built else 92.0, (way.x > 0.0) == (name == "craft"), 150.0])
	for i in 2:
		if sites.is_empty():
			break
		var site: Vector2 = sites[i % sites.size()]
		var phase: float = _time * 0.9 + i * PI
		all.append([site + Vector2(cos(phase) * 120.0, sin(phase) * 60.0 - 60.0), "drone", 34.0, cos(phase) < 0.0, 60.0])
	for t: Array in all:
		_put("shade", t[0] + Vector2(t[4] * 0.4, t[4]), float(t[2]) * 1.2, false, Color(1, 1, 1, 0.5), 0.6)
	for t: Array in all:
		_put(t[1], t[0], t[2], t[3])


## Something from the kit with its foot there.
func _put(name: String, foot: Vector2, wide: float, turned: bool, color: Color = Color.WHITE, squeeze: float = 1.0) -> void:
	var cell: Rect2 = Kit.CELLS[name]
	var size := Vector2(wide, wide * cell.size.y / cell.size.x * squeeze)
	var at := Rect2(foot - Vector2(size.x / 2.0, size.y), size)
	if turned:
		at.size.x = -size.x  # a negative width mirrors it in place
	draw_texture_rect_region(Art.texture("res://art/base/kit.webp"), at, cell, color)


## [where it is, which way it faces, whether it's moving], walking to the other end, resting there, and back.
func _there_and_back(from: Vector2, to: Vector2, speed: float, ahead: float) -> Array:
	var walk: float = from.distance_to(to) / speed
	var rest: float = 4.0
	var t: float = fposmod(_time + ahead, (walk + rest) * 2.0)
	var back: bool = t >= walk + rest
	t -= walk + rest if back else 0.0
	var share: float = clampf(t / walk, 0.0, 1.0)
	var way: Vector2 = (to - from).normalized() * (-1.0 if back else 1.0)
	return [to.lerp(from, share) if back else from.lerp(to, share), way, t < walk]


static func _along(path: PackedVector2Array, distance: float) -> Vector2:
	var left: float = distance
	for i in path.size() - 1:
		var length: float = path[i].distance_to(path[i + 1])
		if left <= length:
			return path[i].lerp(path[i + 1], left / maxf(length, 0.001))
		left -= length
	return path[path.size() - 1]
