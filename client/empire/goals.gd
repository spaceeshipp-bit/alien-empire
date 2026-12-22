extends RefCounted
## The guild's goal: the player picks one of three, each wanting the army for
## something else and paying in something else. Guildmates add a little. When one is
## done the next can be picked at once, and needs more until the day is over, so
## there's always one to work on and none that must be done. e is the empire.

const FULL := 10000
const DAY := 86400


static func start(e: RefCounted, now: int) -> void:
	e._s["goal"] = {"id": "", "done": 0, "yours": 0, "need": 0, "finished": 0, "starts": now}


static func _rule(e: RefCounted, id: String) -> Dictionary:
	for rule: Dictionary in e._c["goals"]["list"]:
		if rule["id"] == id:
			return rule
	return {}


static func _finished(e: RefCounted) -> int:
	return int(e._s["goal"]["finished"]) if int(e._s["clock"]) - int(e._s["goal"]["starts"]) < DAY else 0


static func _need(e: RefCounted, rule: Dictionary) -> int:
	return int(rule["need"]) * (FULL + int(e._c["goals"]["more_bp"]) * _finished(e)) / FULL


static func _reward(e: RefCounted, rule: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in rule["reward"]:
		if int(rule["reward"][id]) > 0:
			out[id] = int(rule["reward"][id]) * e.nexus() if id == "glass" else e._grow(rule["reward"][id], e._c["map"]["reward_growth_bp"], e.nexus() - 1)
	return out


static func blocked(e: RefCounted) -> String:
	return "locked" if e.nexus() < int(e._c["goals"]["from_nexus"]) else ""


static func status(e: RefCounted) -> Dictionary:
	var goal: Dictionary = e._s["goal"]
	var options: Array = []
	for rule: Dictionary in e._c["goals"]["list"]:
		options.append({"id": rule["id"], "need": _need(e, rule), "reward": _reward(e, rule), "speedup_s": int(rule["speedup_per_level_s"]) * e.nexus()})
	return {"blocked": blocked(e), "id": goal["id"], "done": goal["done"], "yours": int(goal.get("yours", 0)), "need": goal["need"], "finished": _finished(e), "options": options}


## Another goal can be picked at any time. What was done for the old one is lost.
static func pick(e: RefCounted, id: String) -> String:
	if blocked(e) != "":
		return blocked(e)
	var rule: Dictionary = _rule(e, id)
	if rule.is_empty():
		return "unknown"
	var goal: Dictionary = e._s["goal"]
	if goal["id"] == id:
		return "already_on"
	if _finished(e) == 0:
		goal["finished"] = 0
		goal["starts"] = e._s["clock"]
	goal["id"] = id
	goal["done"] = 0
	goal["yours"] = 0
	goal["need"] = _need(e, rule)
	return ""


## Something was done that counts for a goal. by is the site of who did it.
static func count(e: RefCounted, id: String, n: int, by: String) -> void:
	var goal: Dictionary = e._s["goal"]
	if goal["id"] != id or n <= 0:
		return
	var added: int = mini(n, int(goal["need"]) - int(goal["done"]))
	goal["done"] = int(goal["done"]) + added
	goal["yours"] = int(goal.get("yours", 0)) + (added if by == e.HOME else 0)
	if int(goal["done"]) < int(goal["need"]):
		return
	var rule: Dictionary = _rule(e, id)
	var got: Dictionary = e._gain(_reward(e, rule), "won")
	var speedup: int = int(rule["speedup_per_level_s"]) * e.nexus()
	if speedup > 0:
		e._win_speedup(speedup)
	goal["finished"] = _finished(e) + 1
	var yours: int = goal["yours"]
	goal["id"] = ""
	goal["done"] = 0
	goal["yours"] = 0
	goal["need"] = 0
	e._emit("goal_done", {"goal": id, "by": by, "yours": yours, "reward": got, "speedup_s": speedup})


## A guildmate does their part now and then.
static func helped(e: RefCounted, by: String) -> void:
	var goal: Dictionary = e._s["goal"]
	if goal["id"] != "" and e._roll(FULL) < int(e._c["goals"]["guild_bp"]):
		count(e, goal["id"], _rule(e, goal["id"])["guild_adds"], by)
