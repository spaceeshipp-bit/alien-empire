extends RefCounted
## Which land piece lies where. The land is a grid of pieces, PIECE land units wide. Each corner
## of the grid belongs to a plateau, and a ravine runs wherever neighboring corners belong to
## different ones. So a world of any size needs only its corners, and no picture of the world.

const PIECE := 1024.0  # 8 tiles
## How many pictures there are for each way a ravine can run (tools/art/region/pieces.py).
const KINDS: Dictionary = {"open": 12, "ns": 5, "ew": 5, "ne": 2, "es": 2, "sw": 2, "nw": 2, "nes": 1, "esw": 1, "nsw": 1, "new": 1, "nesw": 1}
const PLAIN: Array = [1, 2, 11, 12]  # open pieces with nothing in the middle, for places and roads
const BRIDGES: Array = [4, 5]  # of the straight ones

var _rows: PackedStringArray = []
var _busy: Dictionary = {}  # pieces that need a plain middle: Vector2i -> true
var _bridges: Dictionary = {}


## corners: rows of letters, one for each corner. Past its edges the land goes on as at the edge.
func _init(corners: PackedStringArray, busy: Array, bridges: Array) -> void:
	_rows = corners
	for at: Vector2i in busy:
		_busy[at] = true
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


## The name of the picture for a piece. The same piece always gets the same one.
func piece(at: Vector2i) -> String:
	var way: String = ravine(at)
	var pick: int = posmod(hash(Vector2i(at.x * 7919 + 13, at.y * 104729 + 7)), 1 << 20)
	if way.is_empty():
		return "open_%d" % (PLAIN[pick % PLAIN.size()] if _busy.has(at) else 1 + pick % int(KINDS["open"]))
	if way == "ns" or way == "ew":
		return "%s_%d" % [way, BRIDGES[pick % BRIDGES.size()] if _bridges.has(at) else 1 + pick % (BRIDGES[0] - 1)]
	return "%s_%d" % [way, 1 + pick % int(KINDS[way])]
