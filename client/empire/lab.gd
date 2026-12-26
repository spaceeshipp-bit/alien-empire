extends RefCounted
## The Research Lab (build prompt, "Research"): four branches of three nodes, ten
## levels each, one queue of its own that no builder waits for. Weapons, Defense and
## Raid go into the soft-capped pool; Economy works directly. e is the empire.

const FULL := 10000
const HOME := "home"


static func fresh() -> Dictionary:
	return {"levels": {}, "node": "", "starts": 0, "ends": 0}


## What a node gives an owner, before the pool. A rival has what a colony of its level usually has.
static func bonus(e: RefCounted, owner: String, node: String) -> int:
	var rules: Dictionary = e._c["lab"]
	if owner == HOME:
		return worth(e, int(e._s["lab"]["levels"].get(node, 0)))
	if owner == "":
		return 0
	return worth(e, mini(e._owner_level(owner) / int(rules["lab_per_level"]), rules["levels"])) * int(rules["rival_share_bp"]) / FULL


## What a node at this level gives in all: the first levels are worth the most.
static func worth(e: RefCounted, level: int) -> int:
	var out: int = 0
	for i in level:
		out += int(e._c["lab"]["bp_by_level"][i])
	return out


## The Weapons bonus of one kind of unit.
static func weapon(e: RefCounted, owner: String, unit: String) -> int:
	for node: Dictionary in e._c["lab"]["weapons"]:
		if node["units"].has(unit):
			return bonus(e, owner, node["id"])
	return 0


static func _cost(e: RefCounted, level: int) -> Dictionary:
	var out: Dictionary = {}
	for resource: String in e._c["lab"]["cost_first"]:
		out[resource] = e._grow(e._c["lab"]["cost_first"][resource], e._c["lab"]["growth_bp"], level - 1)
	return out


static func _seconds(e: RefCounted, level: int) -> int:
	var rules: Dictionary = e._c["lab"]
	return maxi(e._grow(rules["time_first_s"], rules["growth_bp"], level - 1) * FULL / (FULL + int(rules["speed_per_lab_level_bp"]) * e._level_of("research_lab")) * (FULL - e.Rift.at_home(e, HOME, "build")) / FULL, 1)


static func blocked(e: RefCounted, node: String) -> String:
	var next: int = int(e._s["lab"]["levels"].get(node, 0)) + 1
	var lab: int = e._level_of("research_lab")
	if lab < 1:
		return "locked"
	if next > int(e._c["lab"]["levels"]):
		return "max_level"
	if lab < next * int(e._c["lab"]["lab_per_level"]):
		return "lab_level"
	if int(e._s["lab"]["ends"]) > 0:
		return "queue_busy"
	return e._lacks(_cost(e, next))


static func begin(e: RefCounted, node: String) -> String:
	if not e._c["lab"]["nodes"].any(func(row: Dictionary) -> bool: return row["id"] == node):
		return "unknown"
	var why: String = blocked(e, node)
	if why != "":
		return why
	var next: int = int(e._s["lab"]["levels"].get(node, 0)) + 1
	e._pay(_cost(e, next))
	e._s["lab"]["node"] = node
	e._s["lab"]["starts"] = e._s["clock"]
	e._s["lab"]["ends"] = int(e._s["clock"]) + _seconds(e, next)
	return ""


static func step(e: RefCounted, now: int) -> void:
	var lab: Dictionary = e._s["lab"]
	if int(lab["ends"]) == 0 or int(lab["ends"]) > now:
		return
	var node: String = lab["node"]
	lab["levels"][node] = int(lab["levels"].get(node, 0)) + 1
	lab["node"] = ""
	lab["starts"] = 0
	lab["ends"] = 0
	e._emit("researched", {"node": node, "level": lab["levels"][node]})


static func status(e: RefCounted) -> Dictionary:
	var rules: Dictionary = e._c["lab"]
	var lab: Dictionary = e._s["lab"]
	var nodes: Array = []
	for row: Dictionary in rules["nodes"]:
		var level: int = lab["levels"].get(row["id"], 0)
		var top: bool = level >= int(rules["levels"])
		var units: Array = []
		for weapon_row: Dictionary in rules["weapons"]:
			if weapon_row["id"] == row["id"]:
				units = weapon_row["units"].duplicate()
		nodes.append({"id": row["id"], "branch": row["branch"], "units": units, "level": level, "most": rules["levels"], "bonus_bp": worth(e, level), "step_bp": 0 if top else int(rules["bp_by_level"][level]),
			"cost": {} if top else _cost(e, level + 1), "seconds": 0 if top else _seconds(e, level + 1), "needs_lab": 0 if top else (level + 1) * int(rules["lab_per_level"]), "blocked": blocked(e, row["id"])})
	return {"level": e._level_of("research_lab"), "node": lab["node"], "starts": lab["starts"], "ends": lab["ends"], "nodes": nodes}
