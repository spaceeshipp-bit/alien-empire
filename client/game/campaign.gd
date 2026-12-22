extends RefCounted
## The story stages as the player meets them: their order (the config bundle's),
## which are unlocked, and the best stars for each, kept on this phone in
## user:// until the server keeps them (M4). A stage unlocks when the one before
## it is cleared. The stage to play next is handed to the battle screen here,
## because changing scenes carries nothing over.

const JsonFile := preload("res://sim/core/json_file.gd")

const BUNDLE := "res://data/config_bundle.json"
const SAVE := "user://campaign.json"
const MAX_STARS := 3

## The stage the battle screen plays: set by the stage select and "Next stage".
static var chosen: String = ""


## Every stage in the bundle, in order.
static func stages(bundle: Dictionary) -> Array:
	var data: Dictionary = bundle.get("data", {})
	return data.get("stages", {}).get("stages", [])


static func ids(bundle: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for stage: Dictionary in stages(bundle):
		out.append(String(stage["id"]))
	return out


## Best stars by stage id. A missing or damaged save reads as nothing cleared.
static func load_stars(path: String = SAVE) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		push_warning("campaign: %s can't be read; starting over" % path)
		return {}
	var saved: Variant = parser.data.get("stars", {})
	var out: Dictionary = {}
	if typeof(saved) == TYPE_DICTIONARY:
		for id: String in saved:
			if typeof(saved[id]) == TYPE_FLOAT or typeof(saved[id]) == TYPE_INT:
				out[id] = clampi(int(saved[id]), 0, MAX_STARS)
	return out


## Keeps the better of the saved stars and these. Returns "" or what went wrong.
## The new save is written beside the old one and renamed into place, so a phone
## that dies halfway keeps the old one.
static func record(id: String, stars: int, path: String = SAVE) -> String:
	var best: Dictionary = load_stars(path)
	if stars <= int(best.get(id, 0)):
		return ""
	best[id] = mini(stars, MAX_STARS)
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null:
		return error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify({"stars": best}))
	file.close()
	var renamed: int = DirAccess.rename_absolute(path + ".new", path)
	return "" if renamed == OK else error_string(renamed)


## The first stage is always open; the others open once the one before is cleared.
static func unlocked(order: PackedStringArray, id: String, stars: Dictionary) -> bool:
	var at: int = order.find(id)
	return at == 0 or (at > 0 and int(stars.get(order[at - 1], 0)) > 0)


## The stage after this one, or "" after the last.
static func next_after(order: PackedStringArray, id: String) -> String:
	var at: int = order.find(id)
	return order[at + 1] if at >= 0 and at + 1 < order.size() else ""


## The aliens a stage sends, in order of appearance.
static func aliens(stage: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for wave: Dictionary in stage["waves"]:
		for group: Dictionary in wave["groups"]:
			if not out.has(String(group["enemy"])):
				out.append(String(group["enemy"]))
	return out


## What a stage has that no stage before it had: {"aliens": [...], "towers": [...]}.
static func debuts(all: Array, index: int) -> Dictionary:
	var seen: Dictionary = {}
	for i in index:
		for id: String in aliens(all[i]):
			seen[id] = true
		for id: String in all[i]["towers"]:
			seen[id] = true
	return {
		"aliens": Array(aliens(all[index])).filter(func(id: String) -> bool: return not seen.has(id)),
		"towers": (all[index]["towers"] as Array).filter(func(id: String) -> bool: return not seen.has(id)),
	}


## Stars for lives kept (build prompt, Story campaign): all three for 90% or
## more, two for half or more, one for clearing.
static func stars_for(cleared: bool, lives: int, start_lives: int) -> int:
	if not cleared:
		return 0
	return 3 if lives * 10 >= start_lives * 9 else (2 if lives * 2 >= start_lives else 1)
