extends RefCounted
## First-play help: which one-time hint is due, and which the player has seen,
## kept on this phone in user://. A hint is seen once the player dismisses it or
## does what it says. The battle screen describes the moment; the strings are
## hint.<id> in en.json.

const SaveFile := preload("res://game/save_file.gd")
const SAVE := "user://hints.json"
## In order of importance: the first one due shows, once the one showing is done.
const ALL := ["pad", "card", "boss", "hidden", "air", "ability", "call",
		"raid_scout", "raid_army", "raid_deploy", "raid_ghost", "raid_wall", "raid_garrison"]

## Saved in place of a hint's id once the player wants no more, so that a hint
## added in a later version doesn't show either.
const NO_MORE := "*"

var _seen: Dictionary = {}
var _path: String
var _showing: String = ""


func _init(path: String = SAVE) -> void:
	_path = path
	var saved: Variant = SaveFile.read(path).get("seen", [])
	if typeof(saved) == TYPE_ARRAY:
		for id: Variant in saved:
			_seen[str(id)] = true


## The hint to show now, or "". moment: which hints fit this moment, {id: bool}.
## The one showing stays while it still fits, however important the next one is:
## swapped mid-read, it would take the "Got it" meant for the first.
func due(moment: Dictionary) -> String:
	if _seen.has(NO_MORE):
		return ""
	if moment.get(_showing, false) and not _seen.has(_showing):
		return _showing
	_showing = ""
	for id: String in ALL:
		if moment.get(id, false) and not _seen.has(id):
			_showing = id
			break
	return _showing


func seen(id: String) -> bool:
	return _seen.has(id)


## Marks these as seen and saves. A save that fails only means a hint shows again.
func finish(ids: Array) -> void:
	var before: int = _seen.size()
	for id: String in ids:
		_seen[id] = true
	if ids == ALL:
		_seen[NO_MORE] = true
	if _seen.size() == before:
		return
	var problem: String = SaveFile.write(_path, {"seen": _seen.keys()})
	if not problem.is_empty():
		push_warning("hints: can't write %s: %s" % [_path, problem])
