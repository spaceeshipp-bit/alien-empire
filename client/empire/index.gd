extends RefCounted
## Finds things without looking at every site or march, so the rules take as long
## on a map of thousands of colonies as on a small one (D-052): what stands near a
## tile, all sites of a kind, whose marches are where, and what is due next.
##
## Everything here follows from the empire's state and is never saved: rebuild()
## makes it after a restart. Whoever adds, moves or removes a site or a march, or
## changes when it's due, says so with site() or march(). Answers that hold more
## than one thing are in a fixed order, so a restart changes nothing.

const CELL := 8  # tiles
const SITE := 1 << 31  # after marches that are due at the same moment

var _s: Dictionary = {}  # the empire's state itself, not a copy
var _cells: Dictionary = {}  # cell -> {site id: true}
var _cell_of: Dictionary = {}  # site id -> its cell
var _kinds: Dictionary = {}  # kind -> {site id: true}
var _by: Dictionary = {}  # owner -> {march id: true}
var _by_of: Dictionary = {}  # march id -> its owner
var _to: Dictionary = {}  # site id -> {march id: true}
var _to_of: Dictionary = {}  # march id -> the site it's listed under
var _due := PackedInt64Array()  # a heap of moment << 32 | what
var _what: Dictionary = {}  # what -> site or march id


func rebuild(state: Dictionary) -> void:
	_s = state
	_cells = {}
	_cell_of = {}
	_kinds = {}
	_by = {}
	_by_of = {}
	_to = {}
	_to_of = {}
	_what = {}
	_due = PackedInt64Array()
	for id: String in _s["sites"]:
		site(id)
	for id: String in _s["marches"]:
		march(id)


# --- Keeping it up to date --------------------------------------------------

## A site is new, moved, gone, or due at another time.
func site(id: String) -> void:
	var row: Dictionary = _s["sites"].get(id, {})
	var cell: int = _cell(int(row["x"]) / CELL, int(row["y"]) / CELL) if not row.is_empty() else -1
	var was: int = _cell_of.get(id, -1)
	if was != cell:
		if was >= 0:
			_cells[was].erase(id)
		if cell >= 0:
			if not _cells.has(cell):
				_cells[cell] = {}
			_cells[cell][id] = true
			_cell_of[id] = cell
		else:
			_cell_of.erase(id)
	if row.is_empty():
		for kind: String in _kinds:
			_kinds[kind].erase(id)
		return
	if was < 0:
		if not _kinds.has(row["kind"]):
			_kinds[row["kind"]] = {}
		_kinds[row["kind"]][id] = true
	var at: int = _site_due(row)
	if at > 0:
		_push(at, SITE | _number(id), id)


## A march is new, turned, arrived, gone, or due at another time.
func march(id: String) -> void:
	var row: Dictionary = _s["marches"].get(id, {})
	var to: String = row.get("to_site", "")
	var was: String = _to_of.get(id, "")
	if was != "" and was != to:
		_to[was].erase(id)
		if _to[was].is_empty():
			_to.erase(was)
		_to_of.erase(id)
	if row.is_empty():
		var owner: String = _by_of.get(id, "")
		if owner != "":
			_by[owner].erase(id)
			if _by[owner].is_empty():
				_by.erase(owner)
			_by_of.erase(id)
		return
	if to != "" and was != to:
		if not _to.has(to):
			_to[to] = {}
		_to[to][id] = true
		_to_of[id] = to
	if not _by.has(row["owner"]):
		_by[row["owner"]] = {}
	_by[row["owner"]][id] = true
	_by_of[id] = row["owner"]
	_push(_march_due(row), _number(id), id)


static func _march_due(row: Dictionary) -> int:
	return row["ends"] if row["phase"] == "busy" else row["arrives"]


static func _site_due(row: Dictionary) -> int:
	if row.has("next_act"):
		return row["next_act"]
	return int(row["respawns"]) if int(row.get("respawns", 0)) > 0 else int(row.get("respawns_at", 0))


## Every id ends in a number of its own (empire.gd _new_id), except home and the citadels, which are never due.
static func _number(id: String) -> int:
	return int(id.lstrip("abcdefghijklmnopqrstuvwxyz_"))


static func _cell(x: int, y: int) -> int:
	return y << 16 | x


# --- What is due ------------------------------------------------------------

## When the next site or march is due.
func next_due() -> int:
	while not _due.is_empty():
		if _still(_due[0]):
			return _due[0] >> 32
		_pop()
	return 1 << 40


## Takes the next one due by now: [is a site, id], or [] when there are none.
func take(now: int) -> Array:
	if next_due() > now:
		return []
	var what: int = _pop() & 0xFFFFFFFF
	return [what >= SITE, _what[what]]


## Whether an entry of the heap still holds: things that changed were added again with their new time.
func _still(entry: int) -> bool:
	var what: int = entry & 0xFFFFFFFF
	var id: String = _what[what]
	if what >= SITE:
		return _s["sites"].has(id) and _site_due(_s["sites"][id]) == entry >> 32
	return _s["marches"].has(id) and _march_due(_s["marches"][id]) == entry >> 32


func _push(at: int, what: int, id: String) -> void:
	_what[what] = id
	var entry: int = at << 32 | what
	var i: int = _due.size()
	_due.append(entry)
	while i > 0:
		var up: int = (i - 1) / 2
		if _due[up] <= entry:
			break
		_due[i] = _due[up]
		i = up
	_due[i] = entry


func _pop() -> int:
	var first: int = _due[0]
	var last: int = _due[-1]
	var n: int = _due.size() - 1
	_due.resize(n)
	if n > 0:
		var i: int = 0
		while true:
			var down: int = i * 2 + 1
			if down >= n:
				break
			if down + 1 < n and _due[down + 1] < _due[down]:
				down += 1
			if _due[down] >= last:
				break
			_due[i] = _due[down]
			i = down
		_due[i] = last
	return first


# --- Finding things ---------------------------------------------------------

## Sites within a square of tiles, both corners included, in order of their ids.
func within(left: int, top: int, right: int, bottom: int) -> Array:
	var out: Array = []
	for cy in range(maxi(top, 0) / CELL, maxi(bottom, 0) / CELL + 1):
		for cx in range(maxi(left, 0) / CELL, maxi(right, 0) / CELL + 1):
			for id: String in _cells.get(_cell(cx, cy), {}):
				var row: Dictionary = _s["sites"][id]
				if int(row["x"]) >= left and int(row["x"]) <= right and int(row["y"]) >= top and int(row["y"]) <= bottom:
					out.append(id)
	out.sort()
	return out


func around(tile: Array, tiles: int) -> Array:
	return within(int(tile[0]) - tiles, int(tile[1]) - tiles, int(tile[0]) + tiles, int(tile[1]) + tiles)


func site_at(tile: Array) -> String:
	for id: String in _cells.get(_cell(int(tile[0]) / CELL, int(tile[1]) / CELL), {}):
		var row: Dictionary = _s["sites"][id]
		if int(row["x"]) == int(tile[0]) and int(row["y"]) == int(tile[1]):
			return id
	return ""


func of_kind(kind: String) -> Array:
	var out: Array = _kinds.get(kind, {}).keys()
	out.sort()
	return out


func count(kind: String) -> int:
	return (_kinds.get(kind, {}) as Dictionary).size()


## An owner's marches, oldest first.
func marches_by(owner: String) -> Array:
	return _marches(_by.get(owner, {}))


## Marches on their way to a site or busy there, and those going home to it, oldest first.
func marches_to(id: String) -> Array:
	return _marches(_to.get(id, {}))


func _marches(ids: Dictionary) -> Array:
	var out: Array = []
	for id: String in ids:
		out.append(_s["marches"][id])
	if out.size() > 1:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _number(a["id"]) < _number(b["id"]))
	return out
