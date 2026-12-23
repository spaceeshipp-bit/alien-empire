extends SceneTree
## Runs the balance tools' cases in the game's own rules, so tools/empire_balance_model.py can be
## checked against them (tools/tests/test_empire_balance.py).
##
##   godot --headless --path client -s "$PWD/tools/empire_balance_cases.gd" -- <cases.json> <out.json>
##
## cases.json: {"fights": [{"attackers": [[unit, count, attack_bp, hp_bp]], "defenders": [the same],
## "level": the base's level or 0 for open ground, "towers": [order], "stand_bp"}], "levels": N}.

const Empire := preload("res://empire/empire.gd")
const Fight := preload("res://empire/fight.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var cases: Dictionary = Empire._whole(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var e: RefCounted = Empire.new()
	e.new_game({}, 1, 1800000000)
	var out: Dictionary = {"fights": [], "economy": []}
	for case: Dictionary in cases["fights"]:
		var attackers: Array = []
		for row: Array in case["attackers"]:
			attackers.append(e._unit_stack(row[0], row[1], row[2], row[3], row[4]))
		var defenders: Array = []
		for row: Array in case["defenders"]:
			defenders.append(e._unit_stack(row[0], row[1], row[2], row[3], row[4]))
		if int(case["level"]) > 0:
			e._tower_stacks(case["level"], e._towers_of(case["level"], case["towers"]), case["stand_bp"], defenders)
		var strengths: Array = [Fight.strength(attackers), Fight.strength(defenders)]
		var result: Dictionary = Fight.resolve(e._c["fight"], attackers, defenders)
		var left: Array = []
		for stack: Dictionary in attackers + defenders:
			left.append([stack["id"], stack["left"], stack["hp"], stack["dealt"]])
		out["fights"].append({"breach": result["breach"], "base_damage_bp": result["base_damage_bp"], "rounds": result["rounds"], "strength": strengths, "stacks": left})
	var kinds: Array = e._buildings.keys()
	for level: int in range(1, int(cases["levels"]) + 1):
		var row: Dictionary = {"level": level, "cost": {}, "seconds": {}, "supply_limit": e.supply_limit(level), "alloy": e._yield("alloy", level), "energy": e._yield("energy", level),
			"storage": e._cap("alloy", level, level), "secured": e._secured("alloy", level), "carry": e._carry_of({"trooper_squad": 7, "bulwark_mech": 3}, level, Empire.HOME),
			"towers": e._towers_of(level, e._c["base_defense"]["order"]), "pool": e._pool(level * 900), "units_cost": 0}
		for unit: String in e._units:
			var one: Dictionary = e._unit_cost(unit, level)
			for resource: String in one:
				row["units_cost"] += int(one[resource])
		for kind: String in kinds:
			row["cost"][kind] = e._cost_of(kind, level)
			row["seconds"][kind] = e._seconds_of(kind, level)
		out["economy"].append(row)
	var file: FileAccess = FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()
