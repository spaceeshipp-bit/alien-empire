extends RefCounted
## The raids on offer (config/balance/raids.json), the army the player last built
## for each base, and the best result against each, kept on this phone until the
## server keeps them (M5).

const SaveFile := preload("res://game/save_file.gd")
const SAVE := "user://raids.json"

## The base to attack, set by the scouting screen; "" for the first.
static var chosen: String = ""
## base id -> {unit id: count}: kept while the game runs, so "Change army" starts from the last one.
static var armies: Dictionary = {}


static func bases(bundle: Dictionary) -> Array:
	return bundle.get("data", {}).get("raids", {}).get("bases", [])


## The base's sample attack, or {}.
static func plan_for(bundle: Dictionary, base_id: String) -> Dictionary:
	for plan: Dictionary in bundle.get("data", {}).get("raids", {}).get("attack_plans", []):
		if plan["base"] == base_id:
			return plan
	return {}


## Best results by base id: {"breached", "seconds", "core_left" (percent), "towers", "lost"}.
static func load_best(path: String = SAVE) -> Dictionary:
	var out: Dictionary = {}
	var saved: Variant = SaveFile.read(path).get("best", {})
	if typeof(saved) == TYPE_DICTIONARY:
		for id: String in saved:
			var one: Variant = saved[id]
			if typeof(one) == TYPE_DICTIONARY and ["breached", "seconds", "core_left", "towers", "lost"].all(
					func(key: String) -> bool: return typeof(one.get(key)) in [TYPE_BOOL, TYPE_FLOAT, TYPE_INT]):
				out[id] = {"breached": bool(one["breached"])}
				for key: String in ["seconds", "core_left", "towers", "lost"]:
					out[id][key] = int(one[key])
	return out


## A breach beats none, and a quicker one a slower one; without a breach, the
## less of the Core left the better.
static func better(new: Dictionary, old: Dictionary) -> bool:
	if old.is_empty():
		return true
	if new["breached"] != old["breached"]:
		return new["breached"]
	if new["breached"]:
		return new["seconds"] < old["seconds"] or (new["seconds"] == old["seconds"] and new["lost"] < old["lost"])
	return new["core_left"] < old["core_left"]


## Keeps the better result. Returns {"best": whether this one is, "problem": "" or what went wrong}.
static func record(base_id: String, result: Dictionary, path: String = SAVE) -> Dictionary:
	var best: Dictionary = load_best(path)
	if not better(result, best.get(base_id, {})):
		return {"best": false, "problem": ""}
	best[base_id] = result
	return {"best": true, "problem": SaveFile.write(path, {"best": best})}


# --- Building an army ------------------------------------------------------------


static func supply_used(config: RefCounted, army: Dictionary) -> int:
	var used: int = 0
	for id: String in army:
		used += config.unit(id).supply * int(army[id])
	return used


## Whether one more of this unit fits: the supply limit, and a type's own limit.
static func can_add(config: RefCounted, army: Dictionary, id: String, nexus_level: int) -> bool:
	var type: RefCounted = config.unit(id)
	if type.max_per_army > 0 and int(army.get(id, 0)) >= type.max_per_army:
		return false
	return supply_used(config, army) + type.supply <= config.supply_limit(nexus_level)


## {unit id: count} as the spec's army.
static func spec_army(army: Dictionary, nexus_level: int) -> Dictionary:
	var units: Array = []
	for id: String in army:
		if int(army[id]) > 0:
			units.append({"unit": id, "count": int(army[id])})
	return {"nexus_level": nexus_level, "units": units}


# --- Auto-deploy ---------------------------------------------------------------------


## When and where auto-deploy sends each unit still to go: the base's plan as far
## as the army has its units, starting now, then the rest one a second down the
## plan's main lane, the heaviest first. [{"tick", "unit", "lane"}, ...] in order.
static func schedule(config: RefCounted, plan_commands: Array, left: Dictionary, now: int, fallback_lane: String) -> Array:
	var rest: Dictionary = left.duplicate()
	var out: Array = []
	var lanes: Dictionary = {}
	var first: int = -1
	for c: Dictionary in plan_commands:
		var id: String = c["args"]["unit"]
		var lane: String = c["args"]["lane"]
		lanes[lane] = int(lanes.get(lane, 0)) + 1
		if int(rest.get(id, 0)) <= 0:
			continue
		rest[id] = int(rest[id]) - 1
		if first < 0:
			first = int(c["tick"])
		out.append({"tick": now + int(c["tick"]) - first, "unit": id, "lane": lane})
	var main: String = fallback_lane
	for lane: String in lanes:
		if int(lanes[lane]) > int(lanes.get(main, 0)):
			main = lane
	var ids: Array = rest.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return config.unit(a).supply > config.unit(b).supply or (config.unit(a).supply == config.unit(b).supply and a < b))
	var tick: int = now if out.is_empty() else int(out[-1]["tick"]) + 20
	for id: String in ids:
		for n in int(rest[id]):
			out.append({"tick": tick, "unit": id, "lane": main})
			tick += 20
	return out
