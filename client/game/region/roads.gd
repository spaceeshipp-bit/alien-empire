extends RefCounted
## The shape of roads. land.gd draws them.

## A smooth line through points (Catmull-Rom), a point about every 40 units.
static func smooth(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var a: Vector2 = points[maxi(i - 1, 0)]
		var b: Vector2 = points[i]
		var c: Vector2 = points[i + 1]
		var d: Vector2 = points[mini(i + 2, points.size() - 1)]
		var steps: int = maxi(2, int(b.distance_to(c) / 40.0))
		for k in steps:
			out.append(b.cubic_interpolate(c, a, d, float(k) / steps))
	out.append(points[-1])
	return out
