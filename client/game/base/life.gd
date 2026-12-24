extends Node2D
## What moves in the painted base: squads that drill and march, walkers on patrol, and above
## them the craft and barges. Nobody here can be tapped, and none of it means anything: numbers
## and orders are in the panels. Everything is drawn from one sheet, so each half costs one draw call.

const Kit := preload("res://art/base/kit.gd")
const Art := preload("res://game/art.gd")
const Detail := preload("res://game/detail.gd")

const LOW := 0.6
const MARCH := 26.0  # base pixels a second
## There and back: from, to, ranks across, ranks deep.
const SQUADS := [[Vector2(945, 3022), Vector2(972, 3022), 4, 2], [Vector2(1362, 3022), Vector2(1378, 3022), 4, 2], [Vector2(990, 4150), Vector2(1030, 4190), 4, 3], [Vector2(1300, 4190), Vector2(1270, 4150), 4, 3]]
const WALKERS := [
	[Vector2(915, 3130), Vector2(905, 3330)], [Vector2(1340, 3340), Vector2(1350, 3180)], [Vector2(985, 2385), Vector2(1050, 2405)], [Vector2(640, 1210), Vector2(600, 1500)],
	[Vector2(1740, 1480), Vector2(1735, 1180)], [Vector2(690, 2330), Vector2(600, 2450)], [Vector2(880, 720), Vector2(980, 790)], [Vector2(620, 4120), Vector2(850, 4130)],
]
const BIG := 2.1
## The way the barges go, through the gaps between the terraces.
const ROAD: Array[Vector2] = [Vector2(1010, 1060), Vector2(1000, 1760), Vector2(560, 1715), Vector2(20, 1700), Vector2(20, 2690), Vector2(330, 2730), Vector2(300, 3560), Vector2(960, 3560), Vector2(1350, 3560), Vector2(2010, 3600), Vector2(1990, 2690), Vector2(2280, 2600),
		Vector2(2280, 1700), Vector2(1730, 1715), Vector2(1310, 1760), Vector2(1310, 1060), Vector2(1010, 1060)]
const TEAM := Color(0.25, 0.92, 1.0)
const BARGES := 4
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
	var squads: Array = SQUADS
	for i in squads.size():
		var s: Array = squads[i]
		var step: Array = _there_and_back(s[0], s[1], MARCH, i * 5.3)
		var name: String = "trooper" if step[1].y >= -0.05 else "trooper_away"
		var turned: bool = (step[1].x > 0.05) == (name == "trooper")
		for a in int(s[2]):
			for b in int(s[3]):
				var hop: float = absf(sin(_time * 5.2 + b * 0.2 + i)) * 1.7 if step[2] else 0.0
				all.append([step[0] + Vector2((a - s[2] / 2.0) * 19.0 * BIG + (b % 2) * 5.0 * BIG, (b - s[3] / 2.0) * 35.0 * LOW * BIG), name, 13.5 * BIG, turned, hop])
	var walkers: Array = WALKERS
	for i in walkers.size():
		var step: Array = _there_and_back(walkers[i][0], walkers[i][1], 19.0, i * 7.7)
		var name: String = "walker" if step[1].y >= 0.0 else "walker_away"
		all.append([step[0], name, 116.0, (step[1].x > 0.0) == (name == "walker"), absf(sin(_time * 3.1 + i)) * 2.0 if step[2] else 0.0])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for t: Array in all:
		var wide: float = t[2]
		_put("shade", t[0] + Vector2(wide * 0.12, wide * 0.3), wide * 1.5, false, Color(1, 1, 1, 0.75), 0.6)
	for t: Array in all:  # their lamps on the ground, so that they stand out from it
		_put("light", t[0] + Vector2(0, float(t[2]) * 0.55), float(t[2]) * 1.9, false, Color(TEAM, 0.22), 0.6)
	for t: Array in all:
		var wide: float = t[2]
		var foot: Vector2 = t[0] - Vector2(0, t[4])
		_put(t[1], foot, wide, t[3])
		if wide > 60.0:  # a walker's lamp
			_put("light", foot - Vector2(0, wide * 0.42), wide * 0.34, false, Color(TEAM, 0.9))
		elif str(t[1]) == "trooper":
			_put("light", foot - Vector2(0, wide * 1.15), wide * 0.55, false, Color(TEAM, 0.85))


func _draw_air() -> void:
	var road := PackedVector2Array(ROAD)
	var length: float = 0.0
	for i in road.size() - 1:
		length += road[i].distance_to(road[i + 1])
	var all: Array = []
	for i in BARGES:
		var gone: float = fposmod(float(i) / BARGES * length + _time * BARGE_SPEED, length)
		var at: Vector2 = _along(road, gone)
		var ahead: Vector2 = _along(road, fposmod(gone + 30.0, length)) - at
		all.append([at + Vector2(0, -34 + sin(_time * 1.4 + i) * 3.0), "barge", 112.0, ahead.x > 2.0, 34.0])
	for i in CRAFT:
		var turn: float = _time * (0.085 + 0.012 * i) * (1.0 if i % 2 else -1.0) + i * 1.9
		var reach := Vector2(760.0 + 130.0 * i, 620.0 + 240.0 * i)
		var at: Vector2 = Vector2(1150, 1900 + 330 * i) + Vector2(cos(turn), sin(turn)) * reach
		var way: Vector2 = Vector2(-sin(turn), cos(turn)) * reach * (1.0 if i % 2 else -1.0)
		var name: String = "craft" if way.y > 0.0 else "craft_away"
		all.append([at, name, 170.0, (way.x > 0.0) == (name == "craft"), 150.0])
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
