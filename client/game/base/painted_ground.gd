extends "res://game/base/colony_ground.gd"
## The same terraces, bridges and lots as the drawn ground, in painted stone and metal
## (client/art/base/, made by tools/art/base/finish.py). Light from the abyss, the
## Nexus and the rift falls on them, so everything stands in one place.

const Painted := preload("res://game/base/skin.gd")

const DECK := Vector2(420, 322)  # how many units a picture covers; the slant squeezes what lies flat
const CLIFF := 420.0
const DEEP := 1.35  # cliffs fade out this much further down than drawn ones
const ABYSS := Vector2(1500, 1200)


static func art(name: String) -> Texture2D:
	return Art.texture("res://art/base/%s.webp" % name)


func _build() -> void:
	var from: Vector2 = -BLEED
	var to: Vector2 = Plan.SIZE + BLEED
	var abyss := Painted.new()
	var far := Color(0.75, 0.7, 0.85)
	abyss.fill(PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)]), ABYSS, PackedColorArray([far, far, Color.WHITE, Color.WHITE]))
	add_child(abyss.node(art("abyss")))
	var deep := Sketch.new()
	for t: Dictionary in Plan.TERRACES:  # violet light wells up around every terrace
		deep.disc((t["at"] as Vector2) + Vector2(0, 110), (t["half"] as Vector2) * 1.65, Color(0.40, 0.12, 0.70, 0.40), Color(0.3, 0.08, 0.5, 0.0), 0.0, 28)
	_add(deep)
	_add_mists()
	for i: int in _far_first():
		_paint_terrace(i)
	for b: Array in Plan.BRIDGES:
		_paint_bridge(b[0], b[1])
	_paint_bridge(Plan.GATE - Vector2(0, 40), Plan.GATE + Vector2(0, 560))
	var light := Sketch.new()
	for path: PackedVector2Array in paths():
		_draw_path(light, path)
	for type: String in Plan.SPOTS:
		for at: Vector2 in Plan.SPOTS[type]:
			_etch(light, at, Dress.half(type) + 34.0, 0.16)
	for at: Vector2 in Plan.RESERVED:
		_etch(light, at, 150.0, 0.30)
	_add(light)
	_add_crystals()


func _paint_terrace(i: int) -> void:
	var rim: PackedVector2Array = _edges[i]
	var t: Dictionary = Plan.TERRACES[i]
	var at: Vector2 = t["at"]
	var n: int = rim.size()
	var deep: float = float(t["deep"]) * DEEP
	var cliff := Painted.new()
	for k in n:
		var a: Vector2 = rim[k]
		var b: Vector2 = rim[(k + 1) % n]
		var out: Vector2 = (b - a).normalized().orthogonal()
		if out.dot((a + b) / 2.0 - at) < 0.0:
			out = -out
		if out.y < -0.2:
			continue
		var lit: float = clampf(0.72 - out.x * 0.30, 0.36, 0.95)
		var high := Color(lit, lit, lit * 1.04)
		var mid := Color(lit * 0.62, lit * 0.52, lit * 0.80)
		var low := Color(0.42, 0.20, 0.70, 0.0)
		var half := Vector2(0, deep * 0.6)
		var all := Vector2(0, deep)
		cliff.quad([a, b, b + half, a + half], [Vector2(a.x / CLIFF, 0), Vector2(b.x / CLIFF, 0), Vector2(b.x / CLIFF, 0.6), Vector2(a.x / CLIFF, 0.6)], [high, high, mid, mid])
		cliff.quad([a + half, b + half, b + all, a + all], [Vector2(a.x / CLIFF, 0.6), Vector2(b.x / CLIFF, 0.6), Vector2(b.x / CLIFF, 1), Vector2(a.x / CLIFF, 1)], [mid, mid, low, low])
	add_child(cliff.node(art("cliff")))
	var deck := Painted.new()
	var tints := PackedColorArray()
	for p: Vector2 in rim:
		tints.append(_light_at(p) * Color(0.80, 0.80, 0.84))
	# Lit from the middle out: a ring inside the rim, so light changes over the terrace
	var inner := PackedVector2Array()
	var within := PackedColorArray()
	for p: Vector2 in rim:
		inner.append(p.lerp(at, 0.30))
		within.append(_light_at(p.lerp(at, 0.30)))
	for k in n:
		var m: int = (k + 1) % n
		deck.quad([rim[k], rim[m], inner[m], inner[k]], [rim[k] / DECK, rim[m] / DECK, inner[m] / DECK, inner[k] / DECK], [tints[k], tints[m], within[m], within[k]])
	var middle: Color = _light_at(at)
	for k in n:
		var m: int = (k + 1) % n
		deck.quad([inner[k], inner[m], at, at], [inner[k] / DECK, inner[m] / DECK, at / DECK, at / DECK], [within[k], within[m], middle, middle])
	add_child(deck.node(art("deck")))
	var edge := Sketch.new()
	var band := PackedVector2Array()
	for p: Vector2 in rim:
		band.append(p.move_toward(at, 13.0))
	edge.line(band, 24.0, Color(0.01, 0.012, 0.02, 0.45), true, 16.0)  # worn dark along the rim
	edge.line(rim, 2.4, Color(0.60, 0.66, 0.78, 0.55), true, 1.0)
	_add(edge)


## How the great lights of the base fall on its ground. Colors of a mesh end at 1.
static func _light_at(p: Vector2) -> Color:
	var core: float = clampf(1.0 - p.distance_to(Plan.NEXUS) / 1250.0, 0.0, 1.0)
	var rift: float = clampf(1.0 - p.distance_to(Plan.SPOTS["rift_gate"][0]) / 850.0, 0.0, 1.0)
	var out := Color(0.80, 0.84, 0.95)
	out = out.lerp(Color(0.66, 0.97, 1.0), core * 0.7)
	return out.lerp(Color(0.98, 0.70, 1.0), rift * 0.75)


func _paint_bridge(from: Vector2, to: Vector2) -> void:
	var shade := Sketch.new()  # what it hangs over is darker, and dim where it lands
	shade.line(PackedVector2Array([from + Vector2(0, 26), to + Vector2(0, 26)]), BRIDGE * 1.2, Color(0, 0, 0, 0.45), false, 30.0)
	_add(shade)
	var skin := Painted.new()
	var way: Vector2 = (to - from).normalized()
	var wide: float = BRIDGE * 1.25
	var side: Vector2 = way.orthogonal() * wide / 2.0
	var length: float = from.distance_to(to) / wide
	var a: Vector2 = from + side
	var d: Vector2 = from - side
	var b: Vector2 = to + side
	var c: Vector2 = to - side
	if absf(way.y) < 0.6:  # its near side shows, and what holds it up
		var under := Sketch.new()
		var near: Array = [a, b] if a.y > d.y else [d, c]
		under.quad(near[0], near[1], near[1] + Vector2(0, 34), near[0] + Vector2(0, 34), Color(0.13, 0.14, 0.17), Color(0.13, 0.14, 0.17), Color(0.05, 0.03, 0.09), Color(0.05, 0.03, 0.09))
		_add(under)
	var tint_a: Color = _light_at(from)
	var tint_b: Color = _light_at(to)
	skin.quad([d, a, b, c], [Vector2(0, 0), Vector2(1, 0), Vector2(1, length), Vector2(0, length)], [tint_a, tint_a, tint_b, tint_b])
	add_child(skin.node(art("bridge")))


## A thin strip of light let into the deck.
func _draw_path(sketch: Sketch, path: PackedVector2Array) -> void:
	sketch.line(path, 7.0, Color(0.02, 0.025, 0.035, 0.75), false, 2.0)
	for i in path.size() - 1:
		var way: Vector2 = path[i + 1] - path[i]
		var length: float = way.length()
		way /= maxf(length, 0.1)
		var at: float = 12.0
		while at + 46.0 < length:
			var strip := PackedVector2Array([path[i] + way * at, path[i] + way * (at + 46.0)])
			sketch.line(strip, 2.0, Color(0.35, 0.95, 1.0, 0.16), false, 9.0)
			sketch.line(strip, 2.2, Color(0.55, 0.95, 1.0, 0.8), false, 1.0)
			at += 96.0


## The outline of a lot, cut into the deck.
func _etch(sketch: Sketch, at: Vector2, half: float, strength: float) -> void:
	var shape: PackedVector2Array = Sketch.oval(at + Vector2(0, 8), Vector2(half, half * FLAT), PI / 8, 8)
	sketch.line(shape, 5.0, Color(0.01, 0.012, 0.02, 0.55), true, 1.5)
	for i in 8:
		sketch.line(PackedVector2Array([shape[i].lerp(shape[i - 1], 0.2), shape[i], shape[i].lerp(shape[(i + 1) % 8], 0.2)]), 1.8, Color(0.55, 0.92, 1.0, strength * 2.0), false, 1.5)


## Glass has taken hold on the rims, most of all by the rift.
func _add_crystals() -> void:
	var skin := Painted.new()
	var glow := Sketch.new()
	var spots: Array = []
	for i in _edges.size():
		var rift: bool = Plan.TERRACES[i]["id"] == "rift"
		var rim: PackedVector2Array = _edges[i]
		for k in range(0, rim.size(), 2 if rift else 5):
			if _rng.randf() < (0.50 if rift else 0.74):
				continue
			if Plan.BRIDGES.any(func(b: Array) -> bool: return Geometry2D.get_closest_point_to_segment(rim[k], b[0], b[1]).distance_to(rim[k]) < 90.0) or rim[k].distance_to(Plan.GATE) < 160.0:
				continue
			spots.append([rim[k].lerp(Plan.TERRACES[i]["at"], 0.06), _rng.randf_range(50, 135) if rift else _rng.randf_range(30, 62)])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for s: Array in spots:
		var foot: Vector2 = s[0]
		var wide: float = s[1]
		glow.disc(foot - Vector2(0, wide * 0.15), Vector2(wide * 1.25, wide), Color(0.62, 0.22, 1.0, 0.34), Color(0.5, 0.15, 0.9, 0.0), 0.0, 20)
		skin.stand(foot + Vector2(0, wide * 0.18), wide, wide * 1.05, Color(0.80, 0.80, 0.92) if _rng.randf() < 0.5 else Color(0.62, 0.62, 0.86), _rng.randf() < 0.5)
	_add(glow)
	add_child(skin.node(art("crystal")))
