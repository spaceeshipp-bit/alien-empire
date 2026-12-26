extends RefCounted
## The Rift, the tower defense inside the base, and the commanders who fight
## there and lead marches (docs/GAME_DIRECTION.md, "Proposed: the Rift"). A
## level's difficulty depends on the level alone, never on the commander. The
## battle itself runs in the lane sim: the screens play it and hand the result
## to finish(). e is the empire.

const FULL := 10000
const HOUR := 3600
const DAY := 86400
const HOME := "home"


## A new colony has the first few. The others are locked in every colony until there's a way to win them (D-124).
static func start(e: RefCounted) -> void:
	for row: Dictionary in e._c["commanders"]["list"]:
		if row["from_start"]:
			join(e, row["id"])


## A commander becomes the player's, at level 1. Nothing in the game calls this for the locked ones yet.
static func join(e: RefCounted, id: String) -> void:
	if not e._s["commanders"].has(id) and not _row(e, id).is_empty():
		e._s["commanders"][id] = {"level": 1, "xp": 0}


static func _row(e: RefCounted, id: String) -> Dictionary:
	for row: Dictionary in e._c["commanders"]["list"]:
		if row["id"] == id:
			return row
	return {}


static func _top_level(e: RefCounted) -> int:
	return mini(e._c["commanders"]["max_level"], int(e._c["commanders"]["levels_per_nexus"]) * e.nexus())


static func _xp_next(e: RefCounted, level: int) -> int:
	return e._grow(e._c["commanders"]["xp_base"], e._c["commanders"]["xp_growth_bp"], level - 1)


static func _passive_bp(e: RefCounted, id: String) -> int:
	return passive_at(e._c["commanders"], _row(e, id), e._s["commanders"][id]["level"])


## A passive at a level: felt from the first, and a step more every few levels. rules is the config's "commanders", for screens too.
static func passive_at(rules: Dictionary, row: Dictionary, level: int) -> int:
	var passive: Dictionary = row["passive"]
	return mini(int(passive["first_bp"]) + level / int(rules["passive_step_levels"]) * int(passive["step_bp"]), passive["max_bp"])


## The player's own.
static func commanders(e: RefCounted) -> Array:
	return everyone(e).filter(func(row: Dictionary) -> bool: return not row["locked"])


## All there are, in the config's order. A locked one is shown as it would join: level 1.
static func everyone(e: RefCounted) -> Array:
	var out: Array = []
	for row: Dictionary in e._c["commanders"]["list"]:
		var id: String = row["id"]
		var locked: bool = not e._s["commanders"].has(id)
		var mine: Dictionary = {"level": 1, "xp": 0} if locked else e._s["commanders"][id]
		var top: bool = int(mine["level"]) >= _top_level(e)
		out.append({"id": id, "locked": locked, "level": mine["level"], "xp": mine["xp"], "xp_next": 0 if top else _xp_next(e, mine["level"]), "max_level": _top_level(e),
			"passive": {"kind": row["passive"]["kind"], "class": row["passive"].get("class", ""), "towers": row["passive"]["towers"].duplicate(), "bp": passive_at(e._c["commanders"], row, mine["level"])},
			"ability": row["ability"], "busy": _march_of(e, id)})
	return out


## The march this commander leads, or "".
static func _march_of(e: RefCounted, id: String) -> String:
	for march: Dictionary in e._index.marches_by(HOME):
		if march["commander"] == id:
			return march["id"]
	return ""


static func commander_blocked(e: RefCounted, id: String) -> String:
	if not e._s["commanders"].has(id):
		return "unknown"
	return "commander_busy" if _march_of(e, id) != "" else ""


## What the commander leading an owner's march adds to units of a class, for the bonus pool. where is the kind of fight it is,
## for those who are at their best in only one: "ambush", "hold", "chorus", "guild" or "".
static func passive(e: RefCounted, owner: String, commander: String, unit_class: String, where: String = "") -> int:
	if owner != HOME or not e._s["commanders"].has(commander):
		return 0
	var skill: Dictionary = _row(e, commander)["passive"]
	return _passive_bp(e, commander) if skill.get("class", "") == unit_class or (where != "" and skill["kind"] == where) else 0


## What the commander leading an owner's march adds to what only one kind of them does: "siege", "speed", "gather", "healing", "loot".
static func skill(e: RefCounted, owner: String, commander: String, kind: String) -> int:
	return _passive_bp(e, commander) if owner == HOME and e._s["commanders"].has(commander) and _row(e, commander)["passive"]["kind"] == kind else 0


## The same of one who works at the base, as long as they lead nobody: "home_defense", "build", "chorus".
static func at_home(e: RefCounted, owner: String, kind: String) -> int:
	if owner != HOME:
		return 0
	for id: String in e._s["commanders"]:
		if _row(e, id)["passive"]["kind"] == kind and _march_of(e, id) == "":
			return _passive_bp(e, id)
	return 0


static func learn(e: RefCounted, id: String, xp: int) -> void:
	var mine: Dictionary = e._s["commanders"][id]
	mine["xp"] = int(mine["xp"]) + xp
	while int(mine["level"]) < _top_level(e) and int(mine["xp"]) >= _xp_next(e, mine["level"]):
		mine["xp"] = int(mine["xp"]) - _xp_next(e, mine["level"])
		mine["level"] = int(mine["level"]) + 1
	if int(mine["level"]) >= _top_level(e):
		mine["xp"] = mini(int(mine["xp"]), _xp_next(e, mine["level"]) - 1)


# --- The levels -------------------------------------------------------------

static func difficulty_bp(e: RefCounted, level: int) -> int:
	return FULL + int(e._c["rift"]["difficulty_step_bp"]) * (level - 1)


## The map a level is played on: the stages in turn, and the boss's every few levels.
static func stage(e: RefCounted, level: int) -> String:
	var rules: Dictionary = e._c["rift"]
	if level % int(rules["boss_every"]) == 0:
		return rules["boss_stage"]
	return rules["stages"][(level - 1) % (rules["stages"] as Array).size()]


## What a level's battle needs from the empire: the stage to play, and the "rift" part of the lane sim's battle spec (D-054):
## the level's difficulty, and what the commander brings. Their level adds damage to every tower, in the Rift only, and to
## an Orbital Strike; their passive adds to its towers.
static func battle(e: RefCounted, level: int, commander: String) -> Dictionary:
	var rules: Dictionary = e._c["commanders"]
	var spec: Dictionary = {"difficulty_bp": difficulty_bp(e, level), "all_towers_bp": 0, "tower_bonus_bp": {}}
	if e._s["commanders"].has(commander):
		var row: Dictionary = _row(e, commander)
		spec["all_towers_bp"] = int(rules["rift_tower_bp_per_level"]) * (int(e._s["commanders"][commander]["level"]) - 1)
		for tower: String in row["passive"]["towers"]:
			spec["tower_bonus_bp"][tower] = _passive_bp(e, commander)
		var ability: Dictionary = (rules["abilities"][row["ability"]] as Dictionary).duplicate()
		ability["type"] = ability["kind"]
		ability.erase("kind")
		ability["damage_x100"] = int(ability["damage_x100"]) * (FULL + int(spec["all_towers_bp"])) / FULL
		spec["ability"] = ability
	return {"stage": stage(e, level), "rift": spec}


static func _first(e: RefCounted, level: int) -> Dictionary:
	var rules: Dictionary = e._c["rift"]
	var out: Dictionary = {}
	var steps: int = mini(level, rules["first_clear_growth_levels"]) - 1
	for id: String in rules["first_clear"]:
		out[id] = int(rules["first_clear"][id]) if id == "glass" else e._grow(rules["first_clear"][id], rules["first_clear_growth_bp"], steps)
	return out


static func _repeat(e: RefCounted, level: int) -> Dictionary:
	var out: Dictionary = e._scale(_first(e, level), e._c["rift"]["repeat_bp"] if _repeats_left(e) > 0 else e._c["rift"]["tired_repeat_bp"])
	out.erase("glass")
	return out


static func _repeats_left(e: RefCounted) -> int:
	var rift: Dictionary = e._s["rift"]
	var used: int = 0 if int(e._s["clock"]) - int(rift["day_start"]) >= DAY else int(rift["repeats"])
	return maxi(int(e._c["rift"]["repeats_per_day"]) - used, 0)


static func _per_hour(e: RefCounted) -> Dictionary:
	var rules: Dictionary = e._c["rift"]
	var levels: int = mini(e._s["rift"]["best"], rules["yield_levels_max"])
	var out: Dictionary = {}
	for id: String in rules["yield_per_level"]:
		out[id] = int(rules["yield_per_level"][id]) * levels
	return out


static func _waiting(e: RefCounted) -> Dictionary:
	var rules: Dictionary = e._c["rift"]
	var s: int = mini(int(e._s["clock"]) - int(e._s["rift"]["yield_at"]), int(rules["yield_hours_max"]) * HOUR)
	var out: Dictionary = {}
	var rate: Dictionary = _per_hour(e)
	for id: String in rate:
		out[id] = int(e._s["rift"]["waiting"].get(id, 0)) + int(rate[id]) * s / HOUR
	return out


## The next level to clear: "level" is best + 1. "repeat" is what clearing the best level again pays now: the first few a day
## pay more ("repeats_left"), and later ones little, but never nothing.
static func status(e: RefCounted) -> Dictionary:
	var best: int = e._s["rift"]["best"]
	var level: int = best + 1
	return {"level": level, "best": best, "stage": stage(e, level), "difficulty_bp": difficulty_bp(e, level), "first_clear": _first(e, level),
		"repeat": _repeat(e, maxi(best, 1)), "repeats_left": _repeats_left(e), "yield_per_hour": _per_hour(e), "waiting": _waiting(e), "waiting_hours_max": e._c["rift"]["yield_hours_max"],
		"blocked": "" if e._level_of("rift_gate") > 0 else "locked"}


## A battle ended. result is {"cleared": bool, "stars": int}. Returns what it earned: {"blocked", "first", "cleared", "resources", "xp"}.
static func finish(e: RefCounted, level: int, commander: String, result: Dictionary) -> Dictionary:
	var rift: Dictionary = e._s["rift"]
	var out: Dictionary = {"blocked": "", "first": false, "cleared": bool(result.get("cleared", false)), "resources": {}, "xp": 0}
	if e._level_of("rift_gate") < 1:
		out["blocked"] = "locked"
	elif level < 1 or level > int(rift["best"]) + 1:
		out["blocked"] = "too_deep"
	elif commander != "" and not e._s["commanders"].has(commander):
		out["blocked"] = "unknown"
	if out["blocked"] != "" or not out["cleared"]:
		return out
	var pay: Dictionary
	if level > int(rift["best"]):
		out["first"] = true
		pay = _first(e, level)
		rift["waiting"] = _waiting(e)
		rift["yield_at"] = e._s["clock"]
		rift["best"] = level
	else:
		pay = _repeat(e, level)
		if int(e._s["clock"]) - int(rift["day_start"]) >= DAY:
			rift["day_start"] = e._s["clock"]
			rift["repeats"] = 0
		rift["repeats"] = int(rift["repeats"]) + 1
	out["xp"] = pay["xp"]
	pay.erase("xp")
	out["resources"] = e._gain(pay, "rift")
	if commander != "":
		learn(e, commander, out["xp"])
	return out


## Brings the Rift Gate's hourly yield into the stores.
static func collect(e: RefCounted) -> String:
	var waiting: Dictionary = _waiting(e)
	var any: int = 0
	for id: String in waiting:
		any += int(waiting[id])
	if any == 0:
		return "nothing_waiting"
	var got: Dictionary = e._gain(waiting, "rift")
	if got.is_empty():
		return "storage_full"
	e._s["rift"]["waiting"] = e._minus(waiting, got)
	e._s["rift"]["yield_at"] = e._s["clock"]
	return ""
