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
## Your own site's id on the map, and the owner of your marches.
const HOME := "home"
const SAVE := "user://empire.json"
const TRIAL_SAVE := "user://trial.json"
const TRIALS := {7: "res://data/trial_day_7.json", 21: "res://data/trial_day_21.json"}
const BASE_SCENE := "res://scenes/base.tscn"
const WORLD_SCENE := "res://scenes/world.tscn"

## Hand-overs across a scene change, cleared by the screen that uses them: the site
## the map centers on, and what the base opens ("reports", or a building's id).
static var focus_site: String = ""
static var open_panel: String = ""
## The Rift level the battle screen is playing, {"level", "commander"}, or {} for a plain stage.
static var rift_run: Dictionary = {}
## Why the colony saved before couldn't be used ("save_version", "save_damaged"), until the player was told; else "".
static var lost: String = ""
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

## The day of the ready-made colony being tried, or 0 for the player's own. Closing the app ends it.
static var trial: int = 0

static var _empire: RefCounted
static var _rules: Dictionary = {}
static var _config: Dictionary = {}
static var _supply: Dictionary = {}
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


## The Rift level being played was cleared: returns what it paid.
static func finish_rift(stars: int) -> Dictionary:
	var paid: Dictionary = current().finish_rift(int(rift_run["level"]), str(rift_run["commander"]), {"cleared": true, "stars": stars})
	save()
	return paid


## Remembers something the guide or a one-time message waits for.
static func mark_done(what: String) -> void:
	did[what] = true
	save()


static func restart_guide() -> void:
	did.clear()
	save()


## How much of the army limit one of a unit takes.
static func supply(unit: String) -> int:
	rules()
	return int(_supply.get(unit, 1))


## How long this colony has been going, in seconds.
static func age() -> int:
	return now() - int(current()._s["started"])


## A building type's entry in the rules.
static func rule_of(type: String) -> Dictionary:
	for rule: Dictionary in rules()["buildings"]:
		if str(rule["id"]) == type:
			return rule
	return {}


## The empire's numbers from config/balance/empire.json, for what the screens explain.
static func rules() -> Dictionary:
	if _rules.is_empty():
		var file: Dictionary = JsonFile.read_dict(BUNDLE)
		if file["ok"]:
			var data: Dictionary = file["data"]["data"]
			_config = data
			_rules = data["empire"]
			for unit: Dictionary in data["raids"]["units"]:
				_supply[unit["id"]] = int(unit["supply"])
			for unit: Dictionary in _rules["units"]:  # some take another share on the map
				_supply[unit["id"]] = int(unit.get("supply", _supply[unit["id"]]))
	return _rules


## Every balance table, by file name: "enemies", "raids", "counters".
static func config() -> Dictionary:
	rules()
	return _config


static func has_read(report: Dictionary) -> bool:
	return bool(report["read"])


static func mark_read(report: Dictionary) -> void:
	current().read_report(str(report["id"]))
	save()


## Tests and the developer menu: as if this many more seconds had passed.
static func skip(seconds: int) -> void:
	skew += seconds


## {unit: how many are at the base}, to give back with keep_army().
static func army() -> Dictionary:
	var out: Dictionary = {}
	for unit: String in current()._s["units"]:
		out[unit] = _at_base(unit)
	return out


## Only in a trial: after skipping a day the army is still there. A swarm in that day can put nearly all of it in the Hospital, and the war is what's being tried.
static func keep_army(had: Dictionary) -> void:
	if trial == 0:
		return
	for unit: String in had:
		var row: Dictionary = current()._s["units"][unit]
		row["home"] = maxi(int(had[unit]), _at_base(unit)) - int(row["sheltered"])
		row["wounded"] = 0
	current()._s["healing"] = {"units": {}, "ends": 0}


static func _at_base(unit: String) -> int:
	var row: Dictionary = current()._s["units"][unit]
	return int(row["home"]) + int(row["wounded"]) + int(row["sheltered"]) + int(current()._s["healing"]["units"].get(unit, 0))


static func save() -> void:
	if _empire == null:
		return
	var failed: String = SaveFile.write(_path, {"at": now(), "skew": skew, "empire": _empire.save(), "did": did.keys(), "lost": lost})
	if not failed.is_empty():
		push_warning("empire: can't save: " + failed)


## The player has read that the old colony is gone.
static func lost_told() -> void:
	lost = ""
	save()


## Starts again from nothing. The next current() makes a new game.
static func reset() -> void:
	var path: String = _path
	close(path)
	for file: String in [path, path + ".new", path + ".old"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


## Developer menu: a ready-made colony, as after so many days of play, moved to now. The player's own save isn't touched.
static func try_day(day: int) -> bool:
	var file: Dictionary = JsonFile.read_dict(TRIALS[day])
	if not file["ok"]:
		push_warning("empire: no trial of day %d: %s" % [day, file["error"]])
		return false
	if trial == 0:
		save()
	close(TRIAL_SAVE)
	trial = day
	var state: Dictionary = file["data"]
	SaveFile.write(TRIAL_SAVE, {"at": now(), "skew": 0, "empire": state, "did": ["guide_closed", "swarm_seen"], "lost": ""})
	if current() == null or not lost.is_empty():
		end_trial()
		return false
	save()
	return true


## Back to the player's own colony, where they left it.
static func end_trial() -> void:
	reset()
	trial = 0
	close()


## Lets go of the empire without saving; the next current() reads the save again. path: tests only.
static func close(path: String = SAVE) -> void:
	_empire = null
	did = {}
	_path = path
	_last = 0
	skew = 0
	problem = ""
	lost = ""
	focus_site = ""
	open_panel = ""
	news = []
	rift_run = {}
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
	var was_there: bool = FileAccess.file_exists(_path)
	var saved: Dictionary = SaveFile.read(_path)
	if typeof(saved.get("empire")) == TYPE_DICTIONARY:
		skew = maxi(0, int(saved.get("skew", 0)))
		_last = int(saved.get("at", 0))
		var before: int = _last
		for what: Variant in saved.get("did", []):
			did[str(what)] = true
		var failed: String = made.restore(saved["empire"], now())
		if failed.is_empty():
			_empire = made
			lost = str(saved.get("lost", ""))
			away_seconds = now() - before
			away_events = made.advance(now())
			save()
			return
		push_warning("empire: the save can't be used, starting over: " + failed)
		made = rules.new()
		lost = failed
		did = {}
	elif was_there:
		lost = "save_damaged"
	if not lost.is_empty():
		DirAccess.copy_absolute(_path, _path + ".old")  # kept, in case it can be repaired
	made.new_game(file["data"], int(Time.get_ticks_usec()) % 1000000 + 1, now())
	_empire = made
	save()
