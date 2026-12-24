extends "res://game/base/colony_ground.gd"
## The same terraces, bridges and lots as the drawn ground, in painted stone and metal
## (client/art/base/, made by tools/art/base/finish.py), seen from the same height as the
## buildings: a circle on it is 0.6 times as tall as wide. The deck is wet, and the light of
## the Nexus, the rift and the abyss falls on it, so everything stands in one place.

const Painted := preload("res://game/base/skin.gd")

const LOW := 0.6  # how much the painted camera squeezes the ground
const DECK := Vector2(540, 228)  # how many units a picture covers
const CLIFF := 460.0
const DEEP := 1.7  # cliffs reach this much further down than drawn ones
const ABYSS := Vector2(1150, 900)
## bridge_far.webp from its far end to its near one, in shares of its height, and bridge_side.webp in shares of both.
const FAR := {"wide": 182.0, "tall": 436.0, "head": 0.165, "from": 0.186, "each": 0.0748, "times": 7, "foot": 0.807, "floor": 0.901, "end": 0.968, "pylon": 0.145}
const SIDE := {"size": Vector2(369, 189), "head": Vector2(0.138, 0.634), "from": 0.377, "to": 0.615, "top": 0.10, "road": 0.284}
## What stands about on the terraces: from the kit, where, how wide.
const THINGS := [
	["cells", Vector2(905, 2700), 52], ["tanks", Vector2(1385, 2700), 60], ["conduit", Vector2(560, 2950), 56], ["cells", Vector2(1765, 2960), 52], ["mast", Vector2(945, 3085), 32], ["hatch", Vector2(1350, 3100), 62], ["broken", Vector2(520, 3130), 78], ["conduit", Vector2(1780, 3260), 56],
	["barrier", Vector2(860, 4120), 70], ["barrier", Vector2(1440, 4120), 70], ["cells", Vector2(620, 3800), 56], ["cells", Vector2(690, 3830), 48], ["tanks", Vector2(1660, 3790), 66], ["hatch", Vector2(1000, 3760), 62], ["broken", Vector2(1330, 3790), 80], ["mast", Vector2(560, 4060), 34], ["conduit", Vector2(1740, 4030), 56],
	["beacon", Vector2(1650, 1090), 32], ["beacon", Vector2(2110, 1090), 32], ["beacon", Vector2(1700, 1500), 32], ["tanks", Vector2(2080, 1470), 60], ["conduit", Vector2(620, 1180), 56], ["hatch", Vector2(300, 1480), 62], ["broken", Vector2(800, 1250), 78], ["mast", Vector2(700, 1500), 34],
	["cells", Vector2(200, 2310), 54], ["conduit", Vector2(640, 2310), 56], ["broken", Vector2(210, 1930), 74], ["tanks", Vector2(2110, 2320), 60], ["hatch", Vector2(1660, 2320), 60], ["conduit", Vector2(2060, 1900), 54],
	["barrier", Vector2(200, 760), 66], ["hatch", Vector2(420, 480), 60], ["cells", Vector2(2080, 770), 54], ["broken", Vector2(1880, 470), 78], ["beacon", Vector2(860, 760), 32], ["beacon", Vector2(1440, 760), 32], ["conduit", Vector2(800, 420), 56], ["broken", Vector2(1480, 400), 78],
	["beacon", Vector2(960, 2060), 30], ["beacon", Vector2(1340, 2060), 30],
]
## Rain lies on the plates: what is bright shines, slowly changing as the clouds go over.
const WET := """shader_type canvas_item;
varying vec4 tint;
varying vec2 at;
void vertex() { tint = COLOR; at = VERTEX; }
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float shine = smoothstep(0.30, 0.62, dot(c, vec3(0.333)));
	float sky = 0.55 + 0.45 * sin(at.x * 0.012 + at.y * 0.021 + TIME * 0.45) * sin(at.y * 0.017 - at.x * 0.006 - TIME * 0.31);
	COLOR = vec4(c * tint.rgb * 1.55 + tint.rgb * shine * sky * 0.30, tint.a);
}"""


static func art(name: String) -> Texture2D:
	return Art.texture("res://art/base/%s.webp" % name)


func _build() -> void:
	var from: Vector2 = -BLEED
	var to: Vector2 = Plan.SIZE + BLEED
	var abyss := Painted.new()
	var far := Color(0.74, 0.70, 0.82)
	abyss.fill(PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)]), ABYSS, PackedColorArray([far, far, Color.WHITE, Color.WHITE]))
	add_child(abyss.node(art("abyss")))
	_add_mists()
	var order: Array = _far_first()
	var cliff := Painted.new()
	for i: int in order:
		_paint_cliff(cliff, i)
	add_child(cliff.node(art("cliff")))
	var bridges: Array = Plan.BRIDGES + [[Plan.GATE - Vector2(0, 30), Plan.GATE + Vector2(0, 760)]]
	var under := Sketch.new()
	for b: Array in bridges:  # its shadow on the depths
		var way: Vector2 = (b[1] - b[0]).normalized()
		under.line(PackedVector2Array([b[0] - way * 30.0 + Vector2(26, 34), b[1] + way * 30.0 + Vector2(26, 34)]), 110.0, Color(0, 0, 0, 0.55), false, 40.0)
	_add(under)
	var deck := Painted.new()
	var edge := Sketch.new()
	for i: int in order:
		_paint_deck(deck, edge, i)
	var shown: MeshInstance2D = deck.node(art("deck"))
	shown.material = ShaderMaterial.new()
	(shown.material as ShaderMaterial).shader = Shader.new()
	(shown.material as ShaderMaterial).shader.code = WET
	add_child(shown)
	for path: PackedVector2Array in paths():
		_draw_path(edge, path)
	for at: Vector2 in Plan.RESERVED:
		_etch(edge, at, 140.0)
	_add(edge)
	var ahead := Painted.new()
	var beside := Painted.new()
	for b: Array in bridges:
		if absf((b[1] as Vector2).y - (b[0] as Vector2).y) > absf((b[1] as Vector2).x - (b[0] as Vector2).x):
			_bridge_ahead(ahead, b[0], b[1])
		else:
			_bridge_beside(beside, b[0], b[1])
	add_child(beside.node(art("bridge_side")))
	add_child(ahead.node(art("bridge_far")))
	_add_things()


func _paint_cliff(cliff: Painted, i: int) -> void:
	var rim: PackedVector2Array = _edges[i]
	var t: Dictionary = Plan.TERRACES[i]
	var deep: float = float(t["deep"]) * DEEP
	var n: int = rim.size()
	for k in n:
		var a: Vector2 = rim[k]
		var b: Vector2 = rim[(k + 1) % n]
		var out: Vector2 = (b - a).normalized().orthogonal()
		if out.dot((a + b) / 2.0 - (t["at"] as Vector2)) < 0.0:
			out = -out
		if out.y < -0.2:
			continue
		var lit: float = clampf(0.80 - out.x * 0.26, 0.45, 1.0)
		var high := Color(lit, lit, lit)
		var mid := Color(lit * 0.62, lit * 0.50, lit * 0.80)
		var low := Color(0.55, 0.24, 0.95, 0.0)
		var half := Vector2(0, deep * 0.6)
		var all := Vector2(0, deep)
		cliff.quad([a, b, b + half, a + half], [Vector2(a.x / CLIFF, 0), Vector2(b.x / CLIFF, 0), Vector2(b.x / CLIFF, 0.6), Vector2(a.x / CLIFF, 0.6)], [high, high, mid, mid])
		cliff.quad([a + half, b + half, b + all, a + all], [Vector2(a.x / CLIFF, 0.6), Vector2(b.x / CLIFF, 0.6), Vector2(b.x / CLIFF, 1), Vector2(a.x / CLIFF, 1)], [mid, mid, low, low])


## In rings from the rim to the middle, so that light can change over it.
func _paint_deck(deck: Painted, edge: Sketch, i: int) -> void:
	var rim: PackedVector2Array = _edges[i]
	var at: Vector2 = Plan.TERRACES[i]["at"]
	var n: int = rim.size()
	var shares: Array = [0.0, 0.05, 0.35, 0.7, 1.0]
	for r in shares.size() - 1:
		for k in n:
			var m: int = (k + 1) % n
			var p: Array = [rim[k].lerp(at, shares[r]), rim[m].lerp(at, shares[r]), rim[m].lerp(at, shares[r + 1]), rim[k].lerp(at, shares[r + 1])]
			var colors: Array = p.map(func(q: Vector2) -> Color: return _light_at(q))
			if r == 0:
				colors[0] *= Color(0.5, 0.5, 0.55)
				colors[1] *= Color(0.5, 0.5, 0.55)
			deck.quad(p, p.map(func(q: Vector2) -> Vector2: return q / DECK), colors)
	edge.line(rim, 5.0, Color(0.03, 0.035, 0.05, 0.9), true, 2.0)
	edge.line(rim, 2.2, Color(0.72, 0.80, 0.92, 0.75), true, 1.0)


## How the great lights of the base fall on its ground. Colors of a mesh end at 1.
static func _light_at(p: Vector2) -> Color:
	var core: float = clampf(1.0 - p.distance_to(Plan.NEXUS) / 900.0, 0.0, 1.0)
	var rift: float = clampf(1.0 - p.distance_to(Plan.SPOTS["rift_gate"][0]) / 800.0, 0.0, 1.0)
	var out := Color(0.62, 0.66, 0.74)
	out = out.lerp(Color(0.58, 0.88, 0.94), core * 0.8)
	return out.lerp(Color(0.86, 0.58, 1.0), rift * 0.8)


## A bridge that leads away from the player: its far end, as much of its road as it needs, and its near end.
func _bridge_ahead(skin: Painted, from: Vector2, to: Vector2) -> void:
	if from.y > to.y:
		var other: Vector2 = from
		from = to
		to = other
	var tone: Color = Color(0.86, 0.88, 0.94)
	var x := func(y: float) -> float: return lerpf(from.x, to.x, (y - from.y) / (to.y - from.y)) - FAR["wide"] / 2.0
	var part := func(y: float, tall: float, cell: Rect2, left: float = 0.0) -> void:
		var low: float = x.call(y + tall)
		skin.patch(Rect2(low + left * FAR["wide"], y, cell.size.x * FAR["wide"], tall), cell, tone, Vector2(x.call(y) - low, 0))
	var road: float = from.y - 18.0 + FAR["head"] * FAR["tall"]
	var end: float = to.y - 38.0
	var most: float = FAR["each"] * FAR["times"]
	while road < end:
		var tall: float = minf(end - road, most * FAR["tall"])
		part.call(road, tall, Rect2(0, FAR["from"], 1, tall / FAR["tall"]))
		road += tall
	part.call(from.y - 18.0, FAR["head"] * FAR["tall"], Rect2(0, 0, 1, FAR["head"]))
	part.call(end, (FAR["floor"] - FAR["foot"]) * FAR["tall"], Rect2(0, FAR["foot"], 1, FAR["floor"] - FAR["foot"]))
	for left: float in [0.0, 1.0 - FAR["pylon"]]:  # they reach further down than the road, which ends level with the deck
		part.call(end + (FAR["floor"] - FAR["foot"]) * FAR["tall"], (FAR["end"] - FAR["floor"]) * FAR["tall"], Rect2(left, FAR["floor"], FAR["pylon"], FAR["end"] - FAR["floor"]), left)


## One that crosses the player's view: a block on either terrace and the arch between them.
func _bridge_beside(skin: Painted, from: Vector2, to: Vector2) -> void:
	if from.x > to.x:
		var other: Vector2 = from
		from = to
		to = other
	var size: Vector2 = SIDE["size"]
	var lean: float = (to.y - from.y) / (to.x - from.x)
	var head: Vector2 = SIDE["head"]
	var wide: float = head.x * size.x
	var left: float = from.x + 34.0
	var right: float = to.x - 34.0
	var top := func(at: float) -> float: return from.y + (at - from.x) * lean - SIDE["road"] * size.y
	var tone := Color(0.86, 0.88, 0.94)
	skin.patch(Rect2(left - 6.0, top.call(left) + SIDE["top"] * size.y, right - left + 12.0, (1.0 - SIDE["top"]) * size.y), Rect2(SIDE["from"], SIDE["top"], SIDE["to"] - SIDE["from"], 1.0 - SIDE["top"]), tone, Vector2(0, (right - left) * lean))
	skin.patch(Rect2(left - wide, top.call(left - wide), wide, head.y * size.y), Rect2(0, 0, head.x, head.y), tone, Vector2(0, wide * lean))
	skin.patch(Rect2(right, top.call(right), wide, head.y * size.y), Rect2(1.0 - head.x, 0, head.x, head.y), tone, Vector2(0, wide * lean))


## A channel of light let into the deck.
func _draw_path(sketch: Sketch, path: PackedVector2Array) -> void:
	sketch.line(path, 15.0, Color(0.02, 0.03, 0.045, 0.62), false, 2.0)
	sketch.line(path, 6.0, Color(0.20, 0.85, 1.0, 0.16), false, 20.0)
	sketch.line(path, 3.0, Color(0.30, 0.80, 0.95, 0.42), false, 2.0)
	sketch.line(path, 17.5, Color(0.55, 0.62, 0.72, 0.16), false, 1.0)
	for i in path.size() - 1:
		var way: Vector2 = path[i + 1] - path[i]
		var length: float = way.length()
		way /= maxf(length, 0.1)
		var at: float = 12.0
		while at + 60.0 < length:
			var strip := PackedVector2Array([path[i] + way * at, path[i] + way * (at + 60.0)])
			sketch.line(strip, 3.4, Color(0.62, 0.97, 1.0, 0.95), false, 1.2)
			at += 84.0


## The outline of a lot kept free, cut into the deck.
func _etch(sketch: Sketch, at: Vector2, half: float) -> void:
	for r: float in [1.0, 0.66]:
		var shape := PackedVector2Array()
		for i in 8:
			shape.append(at + Vector2.from_angle(TAU * (i + 0.5) / 8) * Vector2(half, half * LOW) * r)
		sketch.line(shape, 5.0, Color(0.01, 0.012, 0.02, 0.6), true, 1.5)
		for i in 8:
			sketch.line(PackedVector2Array([shape[i].lerp(shape[i - 1], 0.24), shape[i], shape[i].lerp(shape[(i + 1) % 8], 0.24)]), 2.0, Color(1.0, 0.72, 0.30, 0.5), false, 1.5)


## Machines on the terraces, and the glass that has taken hold on the rims, most of all by the rift.
func _add_things() -> void:
	var skin := Painted.new()
	var all: Array = THINGS.duplicate()
	for i in _edges.size():
		var rift: bool = Plan.TERRACES[i]["id"] == "rift"
		var rim: PackedVector2Array = _edges[i]
		for k in range(0, rim.size(), 2 if rift else 5):
			if _rng.randf() < (0.50 if rift else 0.70):
				continue
			if Plan.BRIDGES.any(func(b: Array) -> bool: return Geometry2D.get_closest_point_to_segment(rim[k], b[0], b[1]).distance_to(rim[k]) < 120.0) or rim[k].distance_to(Plan.GATE) < 220.0:
				continue
			all.append(["crystal", rim[k].lerp(Plan.TERRACES[i]["at"], 0.06), _rng.randf_range(50, 120) if rift else _rng.randf_range(30, 60)])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[1].y < b[1].y)
	for t: Array in all:
		var wide: float = t[2]
		skin.shade(t[1] + Vector2(wide * 0.08, -wide * 0.12), Vector2(wide * 1.7, wide * 0.95))
		skin.thing(t[0], t[1] + Vector2(0, wide * 0.1), wide, Color(0.92, 0.92, 0.96), t[0] == "crystal" and _rng.randf() < 0.5)
	add_child(skin.node(art("kit")))
