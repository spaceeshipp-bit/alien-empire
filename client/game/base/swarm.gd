extends RefCounted
## The Chorus coming for the base itself, as the screens need it. Never a rival: it has
## no name, takes nothing from the stores, and there's nobody to strike back at.

const EmpireRun := preload("res://game/empire_run.gd")
const S := preload("res://game/strings.gd")


## The one on its way, or {}.
static func coming() -> Dictionary:
	var i: Dictionary = EmpireRun.current().invasion()
	return i if bool(i["coming"]) else {}


static func is_one(report: Dictionary) -> bool:
	return bool(report.get("invasion", false))


## The report an event is about, if it's of an invasion, or {}.
static func report_of(event: Dictionary) -> Dictionary:
	if str(event["kind"]) != "invasion":
		return {}
	for r: Dictionary in EmpireRun.current().reports():
		if str(r["id"]) == str(event.get("report", "")):
			return r
	return {}


## Your strength now, as a percent of theirs.
static func share(i: Dictionary) -> int:
	return int(i["strength"]["you"]) * 100 / maxi(1, int(i["strength"]["them"]))
