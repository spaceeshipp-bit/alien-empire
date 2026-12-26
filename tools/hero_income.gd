extends "empire_pace.gd"
## What a colony earns that heroes could be paid with, a day at a time: experience, goals done, wins over worthy
## foes, invasions beaten, the deepest Rift level and war points. tools/hero_growth.py starts from these numbers.
##
##   godot --headless --path client -s "$PWD/tools/hero_income.gd" -- days=14 seeds=1 hours=4

var _today: Dictionary = {}
var _goals: int = 0
var _worthy: int = 0
var _xp: int = 0
var _points: Array = []


func _play(seed: int, days: int, active: int) -> void:
	_goals = 0
	_worthy = 0
	_xp = 0
	_points = []
	super(seed, days, active)


func _visit(t: int) -> void:
	super(t)
	for report: Dictionary in _e.reports():
		if report.get("kind", "") == "war" and not _points.any(func(row: Array) -> bool: return row[0] == report["id"]):
			_points.append([report["id"], int(report.get("points", 0))])
	var goals: int = int(_e._s["goal"]["finished"])
	_today["goals"] = maxi(int(_today.get("goals", 0)), goals)
	_today["worthy"] = maxi(int(_today.get("worthy", 0)), int(_e._today().get("worthy", 0)))


func _day(day: int, sittings: Array, from: int, before: Dictionary) -> void:
	var xp: int = 0
	var levels: Array = []
	for row: Dictionary in _e.commanders():
		var reached: int = int(row["xp"])
		for level: int in range(1, int(row["level"])):
			reached += _e.Rift._xp_next(_e, level)
		xp += reached
		levels.append(row["level"])
	print("HERO day %d nexus %d levels %s xp %d goals %d worthy %d beaten %d rift %d war %s" % [day + 1, _e.nexus(), str(levels), xp - _xp,
		_today.get("goals", 0), _today.get("worthy", 0), _raids["beaten"], _e.rift()["best"], str(_points.map(func(row: Array) -> int: return row[1]))])
	_xp = xp
	_today = {}
