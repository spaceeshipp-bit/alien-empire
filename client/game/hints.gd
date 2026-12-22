extends RefCounted
## First-play help: which one-time hint is due, and which the player has seen,
## kept on this phone in user://. A hint is seen once the player dismisses it or
## does what it says. The battle screen describes the moment; the strings are
## hint.<id> in en.json.

const JsonFile := preload("res://sim/core/json_file.gd")
const SAVE := "user://hints.json"
## In order of importance: the first one due shows.
const ALL := ["pad", "card", "hidden", "air", "call"]

var _seen: Dictionary = {}
var _path: String


func _init(path: String = SAVE) -> void:
	_path = path
	if not FileAccess.file_exists(path):
		return
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		push_warning("hints: %s can't be read; showing them again" % path)
		return
	var saved: Variant = parser.data.get("seen", [])
	if typeof(saved) == TYPE_ARRAY:
		for id: Variant in saved:
			_seen[str(id)] = true


## The hint to show now, or "". moment: which hints fit this moment, {id: bool}.
func due(moment: Dictionary) -> String:
	for id: String in ALL:
		if moment.get(id, false) and not _seen.has(id):
			return id
	return ""


func seen(id: String) -> bool:
	return _seen.has(id)


## Marks these as seen and saves. A save that fails only means a hint shows again.
func finish(ids: Array) -> void:
	var before: int = _seen.size()
	for id: String in ids:
		_seen[id] = true
	if _seen.size() == before:
		return
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		push_warning("hints: can't write %s: %s" % [_path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify({"seen": _seen.keys()}))
	file.close()
