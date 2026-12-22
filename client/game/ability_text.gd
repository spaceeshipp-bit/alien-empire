extends RefCounted
## What a commander brings to a Rift level, in words: read from what the rules hand the
## battle (Empire.rift_battle) and, for a level not reached yet, worked out as they do.

const EmpireRun := preload("res://game/empire_run.gd")
const Rift := preload("res://empire/rift.gd")
const S := preload("res://game/strings.gd")


## {"all_bp", "own_bp", "strike_x100"} of a commander at a level.
static func at_level(id: String, level: int) -> Dictionary:
	var rules: Dictionary = EmpireRun.rules()["commanders"]
	for row: Dictionary in rules["list"]:
		if str(row["id"]) == id:
			var all: int = int(rules["rift_tower_bp_per_level"]) * (level - 1)
			return {"all_bp": all, "own_bp": Rift.passive_at(rules, row, level),
				"strike_x100": int(rules["abilities"][row["ability"]]["damage_x100"]) * (10000 + all) / 10000}
	return {}


## The ability's one number that matters most.
static func short(ability: Dictionary) -> String:
	match str(ability["type"]):
		"orbital_strike":
			return _number(float(ability["damage_x100"]) / 100.0)
		"emp_pulse":
			return S.t("rift.fact.holds", [_number(float(ability["duration_ms"]) / 1000.0)])
	return "+%s%%" % percent(int(ability["rate_bp"]))


static func bonus(at: Dictionary, towers: Array) -> String:
	var own: String = S.t("rift.adds_own", [names(towers), percent(int(at["own_bp"]))])
	return own if int(at["all_bp"]) == 0 else S.t("rift.adds_all", [percent(int(at["all_bp"])), own])


static func names(towers: Array) -> String:
	return ", ".join(towers.map(func(t: Variant) -> String: return S.t("tower." + str(t))))


## What the ability does, with its numbers: the "ability" part of a battle's "rift".
static func does(ability: Dictionary) -> String:
	return S.t("ability.%s.about" % ability["type"], [_number(float(ability["damage_x100"]) / 100.0), _number(float(ability["radius_mt"]) / 1000.0),
		_number(float(ability["duration_ms"]) / 1000.0), percent(int(ability["rate_bp"])), _number(float(ability["cooldown_ms"]) / 1000.0)])


static func percent(bp: int) -> String:
	return _number(bp / 100.0)


static func _number(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0")
