extends "empire_pace.gd"
## Makes the colonies behind "Try day 7" and "Try day 21" in the developer menu: the sensible player of
## empire_pace.gd plays that long, 4 hours a day. Day 21 stops a minute before the first war is announced.
## Run it again whenever the save's version or the numbers change:
##
##   godot --headless --path client -s "$PWD/tools/empire_trials.gd" -- seeds=0
##
## With day=7 or day=21 it makes only that one, and with from=3 it starts at the third colony, so both can run at once.
## The times in the files are far in the future, so loading one moves them back to the phone's clock.

const LATER := 2200000000
const TRIES := 6
const OUT := "res://data/trial_day_%d.json"


func _init() -> void:
	var only: Dictionary = {}
	for arg: String in OS.get_cmdline_user_args():
		only[arg.get_slice("=", 0)] = int(arg.get_slice("=", 1))
	for day: int in [7, 21]:
		if only.get("day", day) != day:
			continue
		var which: int = int(only.get("from", 1))  # the first colony worth showing: far enough along, with its army at home
		while which <= TRIES and not _make(day, 7 * DAY + 60 if day == 7 else 0, which):
			which += 1
		if which > TRIES:
			push_error("day %d: no colony of %d was fit to show" % [day, TRIES])


## Plays colony number `which` and writes it if it's worth showing.
func _make(day: int, until: int, which: int) -> bool:
	_play(which, day - 1 if until == 0 else day, 4 * HOUR)
	if until == 0:  # the evening before, then to the minute before the war is announced
		until = 1 << 40
		for war: String in _e._s["wars"]:
			until = mini(until, int(_e._s["wars"][war]["next_at"]) - START - 60)
	_visit(until - 2 * HOUR)
	_visit(until)
	for unit: String in _e._s["units"]:  # rested, so there's an army to go with
		_e._s["units"][unit]["home"] += int(_e._s["units"][unit]["wounded"]) + int(_e._s["healing"]["units"].get(unit, 0))
		_e._s["units"][unit]["wounded"] = 0
	_e._s["healing"] = {"units": {}, "ends": 0}
	var ready: int = 0
	for unit: String in _e.troops():
		ready += int(_e.troops()[unit]["home"]) * int(_e._units[unit]["supply"])
	print("day %d, colony %d: nexus %d, %d supply at home of %d" % [day, which, _e.nexus(), ready, _e.status()["army_limit"]])
	if _e.nexus() < mini(day - 1, 9) or ready * 10 < int(_e.status()["army_limit"]) * 8:
		return false
	for report: Dictionary in _e._s["reports"]:
		report["read"] = true
	_e._shift(_e._s, LATER)
	var file := FileAccess.open(OUT % day, FileAccess.WRITE)
	file.store_string(JSON.stringify(_e.save(), "", true) + "\n")
	file.close()
	print("day %d: nexus %d, army %d of %d, %d KB" % [day, _e.nexus(), _e.status()["army_supply"], _e.status()["army_limit"], FileAccess.get_file_as_string(OUT % day).length() / 1024])
	return true


## Done as soon as the files are written.
func _process(_delta: float) -> bool:
	return true
