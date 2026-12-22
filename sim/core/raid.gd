extends RefCounted
## Raids from a config bundle (config/balance/raids.json, D-044): the battle spec
## of an attack on a base, as tools/raids.py builds it; the GDScript tests check
## both agree.
##
## Usage:
##   var base := Raid.find(bundle, "bases", "twin_forks")
##   var army := {"nexus_level": 3, "units": [{"unit": "trooper_squad", "count": 8}]}
##   spec.parse(Raid.build_spec(bundle, base, army, battle_seed))

const Stage := preload("res://sim/core/stage.gd")
const MS_PER_TICK: int = 50


## The bundle's base ("bases") or sample attack ("attack_plans") with this id, or {}.
static func find(bundle: Dictionary, part: String, id: String) -> Dictionary:
	var data: Dictionary = bundle.get("data", {})
	var raids: Dictionary = data.get("raids", {})
	for item: Variant in raids.get(part, []):
		if typeof(item) == TYPE_DICTIONARY and item.get("id", "") == id:
			return item
	return {}


## The army a plan needs, its units in the order it first names them.
static func plan_army(plan: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for d: Dictionary in plan.get("deployments", []):
		counts[d["unit"]] = int(counts.get(d["unit"], 0)) + int(d["count"])
	var units: Array = []
	for id: String in counts:
		units.append({"unit": id, "count": counts[id]})
	return {"nexus_level": int(plan.get("nexus_level", 0)), "units": units}


## A plan as deploy commands, in tick order; units due together keep the plan's order.
static func plan_commands(plan: Dictionary) -> Array:
	var by_tick: Dictionary = {}
	for d: Dictionary in plan.get("deployments", []):
		for n in int(d["count"]):
			var tick: int = (int(d["at_ms"]) + n * int(d["interval_ms"])) / MS_PER_TICK
			var due: Array = by_tick.get_or_add(tick, [])
			due.append({"tick": tick, "type": "deploy", "args": {"unit": d["unit"], "lane": d["lane"]}})
	var ticks: Array = by_tick.keys()
	ticks.sort()
	var out: Array = []
	for tick: int in ticks:
		out.append_array(by_tick[tick])
	return out


## The battle spec for an attack on a base. Whole numbers come out as ints, as in stage.gd.
static func build_spec(bundle: Dictionary, base: Dictionary, army: Dictionary, battle_seed: int, commands: Array = [],
		battle_id: String = "") -> Dictionary:
	var data: Dictionary = bundle.get("data", {})
	var raids: Dictionary = data.get("raids", {})
	var layout := {}
	for key: String in ["core", "core_hp_x100", "lanes", "towers", "walls", "garrison"]:
		layout[key] = Stage.whole(base.get(key))
	return {
		"battle_id": battle_id if not battle_id.is_empty() else String(base.get("id", "")),
		"mode": "raid",
		"seed": battle_seed,
		"max_ms": Stage.whole(raids.get("time_limit_ms", 0)),
		"base": layout,
		"army": Stage.whole(army),
		"commands": Stage.whole(commands),
	}
