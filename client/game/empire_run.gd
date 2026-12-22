extends RefCounted
## The one running Empire (client/empire/empire.gd), shared by every screen of the
## empire game: the base, the map and whatever opens over them. Statics, so it
## lives on while scenes change. A screen reads current() for state, sends its
## commands through command(), and hears events from the shell
## (game/base/shell.gd), which calls tick() for the screen it's on. The save is on
## this phone until the server keeps it (M4).

const SaveFile := preload("res://game/save_file.gd")
const JsonFile := preload("res://sim/core/json_file.gd")
const RULES := "res://empire/empire.gd"
const BUNDLE := "res://data/config_bundle.json"
const SAVE := "user://empire.json"
const BASE_SCENE := "res://scenes/base.tscn"
const WORLD_SCENE := "res://scenes/world.tscn"

## Hand-overs across a scene change, cleared by the screen that uses them: the site
## the map centers on, and what the base opens ("reports", or a building's id).
static var focus_site: String = ""
static var open_panel: String = ""
## Why there is no empire, when current() is null.
static var problem: String = ""
## The events of the last tick() that had any.
static var news: Array = []
## What happened while the app was closed, for the base to sum up once.
static var away_events: Array = []
static var away_seconds: int = 0
static var away_told: bool = false
## Every kind of command that ever went through ("collect", "send_scout"), for the guide.
static var did: Dictionary = {}
## Added to the phone's clock: tests and the developer menu move time on with skip().
static var skew: int = 0

static var _empire: RefCounted
static var _rules: Dictionary = {}
static var _supply: Dictionary = {}
static var _read: Dictionary = {}  # ids of the reports the player opened
static var _last: int = 0
static var _path: String = SAVE


## The running empire, loaded or started on first use; null if that failed (see problem).
static func current() -> RefCounted:
	if _empire == null and problem.is_empty():
		_open()
	return _empire


## Whole seconds, never going back, even if the phone's clock does.
static func now() -> int:
	_last = maxi(_last, int(Time.get_unix_time_from_system()) + skew)
	return _last


## Moves the empire to now. Returns the events since the last call, and saves if there were any.
static func tick() -> Array:
	if current() == null:
		return []
	var events: Array = _empire.advance(now())
	if not events.is_empty():
		news = events
		save()
	return events


## Sends a command, e.g. command("send", ["scout", "rival_3", {}]). Returns "" or a
## reason key (text: "reason.<key>"), and saves when it was accepted.
static func command(what: String, args: Array = []) -> String:
	if current() == null:
		return "no_empire"
	var refused: String = str(_empire.callv(what, args))
	if refused.is_empty():
		did[what + ("_" + str(args[0]) if what == "send" else "")] = true
		save()
	return refused


## Remembers something the guide or a one-time message waits for.
static func mark_done(what: String) -> void:
	did[what] = true
	save()


static func restart_guide() -> void:
	did.clear()
	save()


## Your own site's id.
static func home() -> String:
	for site: Dictionary in current().world()["sites"]:
		if str(site["kind"]) == "home":
			return str(site["id"])
	return "home"


## How much of the army limit one of a unit takes.
static func supply(unit: String) -> int:
	rules()
	return int(_supply.get(unit, 1))


## The empire's numbers from config/balance/empire.json, for what the screens explain.
static func rules() -> Dictionary:
	if _rules.is_empty():
		var file: Dictionary = JsonFile.read_dict(BUNDLE)
		if file["ok"]:
			_rules = file["data"].get("empire", {})
			for unit: Dictionary in file["data"]["raids"]["units"]:
				_supply[unit["id"]] = int(unit["supply"])
	return _rules


static func has_read(report: Dictionary) -> bool:
	return _read.has(str(report["id"]))


static func mark_read(report: Dictionary) -> void:
	_read[str(report["id"])] = true


## Tests and the developer menu: as if this many more seconds had passed.
static func skip(seconds: int) -> void:
	skew += seconds


static func save() -> void:
	if _empire == null:
		return
	var failed: String = SaveFile.write(_path, {"at": now(), "skew": skew, "empire": _empire.save(), "read": _still_there(), "did": did.keys()})
	if not failed.is_empty():
		push_warning("empire: can't save: " + failed)


## Which of the reports still kept were read, so the list doesn't grow for ever.
static func _still_there() -> Array:
	return _empire.reports().filter(has_read).map(func(r: Dictionary) -> String: return str(r["id"]))


## Starts again from nothing. The next current() makes a new game.
static func reset() -> void:
	var path: String = _path
	close(path)
	for file: String in [path, path + ".new"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


## Lets go of the empire without saving; the next current() reads the save again. path: tests only.
static func close(path: String = SAVE) -> void:
	_empire = null
	_read = {}
	did = {}
	_path = path
	_last = 0
	skew = 0
	problem = ""
	focus_site = ""
	open_panel = ""
	news = []
	away_events = []
	away_seconds = 0
	away_told = false


static func _open() -> void:
	var file: Dictionary = JsonFile.read_dict(BUNDLE)
	if not file["ok"]:
		problem = file["error"]
		return
	var rules: GDScript = load(RULES) if ResourceLoader.exists(RULES) else null
	if rules == null or not rules.can_instantiate():
		problem = RULES + " is missing or doesn't compile"
		return
	var made: RefCounted = rules.new()
	var saved: Dictionary = SaveFile.read(_path)
	if typeof(saved.get("empire")) == TYPE_DICTIONARY:
		skew = maxi(0, int(saved.get("skew", 0)))
		_last = int(saved.get("at", 0))
		var before: int = _last
		for id: Variant in saved.get("read", []):
			_read[str(id)] = true
		for what: Variant in saved.get("did", []):
			did[str(what)] = true
		var failed: String = made.restore(saved["empire"], now())
		if failed.is_empty():
			_empire = made
			away_seconds = now() - before
			away_events = made.advance(now())
			save()
			return
		push_warning("empire: the save can't be used, starting over: " + failed)
		made = rules.new()
	made.new_game(file["data"], int(Time.get_ticks_usec()) % 1000000 + 1, now())
	_empire = made
	save()
