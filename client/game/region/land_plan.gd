extends RefCounted
## Where the ravines run. The land is a grid of pieces, PIECE units (8 tiles) wide. Each corner of the
## grid belongs to a plateau, and a ravine runs wherever neighboring corners belong to different
## ones. So a world of any size needs only its corners. Nothing here looks like a grid: the lines
## wander inside their pieces, and bend() bows the whole land, places and roads with it.

const PIECE := 1024.0
const MIDDLE := Vector2(PIECE, PIECE) / 2.0
const SIDES: Dictionary = {"n": Vector2(0, -1), "e": Vector2(1, 0), "s": Vector2(0, 1), "w": Vector2(-1, 0)}

var _rows: PackedStringArray = []
var _bridges: Dictionary = {}
var _lines: Dictionary = {}  # piece -> pairs of points


## corners: rows of letters, one for each corner. Past its edges the land goes on as at the edge.
func _init(corners: PackedStringArray, bridges: Array) -> void:
	_rows = corners
	for at: Vector2i in bridges:
		_bridges[at] = true


func plateau(x: int, y: int) -> String:
	var row: String = _rows[clampi(y, 0, _rows.size() - 1)]
	return row[clampi(x, 0, row.length() - 1)]


## The sides a ravine crosses, in the order north, east, south, west. "" where there's none.
func ravine(at: Vector2i) -> String:
	var nw: String = plateau(at.x, at.y)
	var ne: String = plateau(at.x + 1, at.y)
	var sw: String = plateau(at.x, at.y + 1)
	var se: String = plateau(at.x + 1, at.y + 1)
	return ("n" if nw != ne else "") + ("e" if ne != se else "") + ("s" if sw != se else "") + ("w" if nw != sw else "")


func is_bridge(at: Vector2i) -> bool:
	return _bridges.has(at)


## The middle line of a piece's ravines: pairs of points, each pair a straight bit. They enter at the
## middle of an edge, and in the piece they wander, with a side gully here and there.
func lines(at: Vector2i) -> PackedVector2Array:
	if _lines.has(at):
		return _lines[at]
	var out := PackedVector2Array()
	var way: String = ravine(at)
	if not way.is_empty():
		var luck := RandomNumberGenerator.new()
		luck.seed = hash(at * 31 + Vector2i(7, 3))
		var corner: Vector2 = Vector2(at) * PIECE
		var bridge: bool = is_bridge(at)
		var hub: Vector2 = corner + MIDDLE + (Vector2.ZERO if bridge else Vector2(luck.randf_range(-90, 90), luck.randf_range(-90, 90)))
		for side: String in way:
			var end: Vector2 = corner + MIDDLE + (SIDES[side] as Vector2) * PIECE / 2.0
			var between: Vector2 = (end + hub) / 2.0 + (SIDES[side] as Vector2).orthogonal() * luck.randf_range(-70, 70) * (0.3 if bridge else 1.0)
			out.append_array([end, between, between, hub])
		if not bridge:
			for side: String in SIDES:  # gullies end blind in the plateau
				if not way.contains(side) and luck.randf() < 0.6:
					out.append_array([hub, hub + (SIDES[side] as Vector2) * luck.randf_range(170, 330) + (SIDES[side] as Vector2).orthogonal() * luck.randf_range(-120, 120)])
	_lines[at] = out
	return out


## The land's bow: where a spot of the rules' straight grid is drawn. No line on it stays straight.
static func bend(at: Vector2) -> Vector2:
	return at + Vector2(150.0 * sin(at.y * 0.0021 + 1.3) + 58.0 * sin(at.y * 0.0057 + at.x * 0.0013),
		130.0 * sin(at.x * 0.0024 + 0.7) + 52.0 * sin(at.x * 0.0061 - at.y * 0.0011 + 2.0))


static func unbend(at: Vector2) -> Vector2:
	var out: Vector2 = at
	for i in 12:
		out += (at - bend(out)) * 0.8
	return out
