extends "res://sim/tests/test_case.gd"
## Raids (D-044): the spec builder, the loaders' refusals, and the rules seen
## through the wrapper a client uses. The reference model checks the numbers
## (tools/tests/test_raids.py) and the core (tools/check_sim_native.py).

const SimConfig := preload("res://sim/core/sim_config.gd")
const BattleSpec := preload("res://sim/core/battle_spec.gd")
const Battle := preload("res://sim/core/battle.gd")
const Raid := preload("res://sim/core/raid.gd")
const BUNDLE := "res://sim/tests/golden/config_bundle.json"
const SPECS := "res://sim/tests/generated/raid_specs.json"
const VIEW := Battle.UNIT_VIEW_STRIDE


func _config(change: Callable = Callable()) -> SimConfig:
	var bundle: Dictionary = load_json(BUNDLE)
	if change.is_valid():
		change.call(bundle["data"]["raids"])
	var config := SimConfig.new()
	expect_true(config.load_bundle(bundle), "config loads: %s" % str(config.errors))
	return config


## A base with one straight lane, 20 tiles down to the Core, and nothing on it.
func _spec(army: Dictionary, base: Dictionary = {}) -> Dictionary:
	var layout := {
		"core": [1, 20], "core_hp_x100": 1000000,
		"lanes": [{"id": "a", "ground": [[1500, 0], [1500, 20500]], "air": [[1500, 0], [1500, 20500]]}],
		"towers": [], "walls": [], "garrison": [],
	}
	layout.merge(base, true)
	var units: Array = []
	for id: String in army:
		units.append({"unit": id, "count": army[id]})
	return {
		"battle_id": "raid", "mode": "raid", "seed": 1, "max_ms": 180000, "base": layout,
		"army": {"nexus_level": 5, "units": units}, "commands": [],
	}


func _battle(spec_data: Dictionary, config: SimConfig = null) -> Battle:
	var spec := BattleSpec.new()
	expect_true(spec.parse(spec_data), "spec parses: %s" % str(spec.errors))
	var battle := Battle.new()
	expect_true(battle.setup(config if config != null else _config(), spec), "raid sets up: %s" % str(battle.errors))
	return battle


## The last tick's events of one kind, as [a, b] pairs.
func _events_of(battle: Battle, kind: int) -> Array:
	var out: Array = []
	var ev: PackedInt64Array = battle.events()
	for i in range(0, ev.size(), 5):
		if ev[i] == kind:
			out.append([ev[i + 1], ev[i + 2]])
	return out


static func _tower(id: String, tile: Array) -> Dictionary:
	return {"tower": id, "tile": tile, "level": 1, "targeting": "first"}


func test_raid_specs_match_the_python_builder_and_their_plans_win() -> bool:
	var doc: Dictionary = load_json(SPECS)
	var bundle := {"data": {"raids": doc["raids"]}}
	var entries: Array = doc["plans"]
	expect_true(entries.size() > 0, "at least one plan")
	for entry: Dictionary in entries:
		var plan: Dictionary = Raid.find(bundle, "attack_plans", entry["plan"])
		var base: Dictionary = Raid.find(bundle, "bases", plan["base"])
		var built: Dictionary = Raid.build_spec(bundle, base, Raid.plan_army(plan), int(entry["seed"]), Raid.plan_commands(plan))
		var want: Dictionary = Raid.Stage.whole(entry["spec"])
		expect_eq(built, want, "plan %s" % entry["plan"])
		var spec := BattleSpec.new()
		expect_true(spec.parse(built), "%s parses: %s" % [entry["plan"], str(spec.errors)])
	return true


func test_a_unit_starts_from_its_alien() -> bool:
	var bundle: Dictionary = load_json(BUNDLE)
	var config: SimConfig = _config()
	expect_true(config.has_raids, "the bundle has raids")
	expect_eq(config.unit_ids().size(), 6, "six units")
	for entry: Dictionary in bundle["data"]["raids"]["units"]:
		var u: SimConfig.UnitType = config.unit(entry["id"])
		var alien: SimConfig.EnemyType = config.enemy(entry["alien"])
		expect_eq(u.hp_x100, alien.hp_x100 * int(entry["pvp"]["hp_bp"]) / 10000, "%s HP" % u.id)
		expect_eq([u.armor, u.air, u.class_index], [alien.armor, alien.air, alien.class_index], "%s armor, movement and class" % u.id)
	expect_eq(config.supply_limit(5), 50, "40 supply and 2 per Nexus level")
	expect_eq(config.unit("breacher_titan").structure_bp, 30000, "triple damage to towers and walls")
	return true


func test_a_config_without_raids_still_plays_stages() -> bool:
	var bundle: Dictionary = load_json(BUNDLE)
	bundle["data"].erase("raids")
	var config := SimConfig.new()
	expect_true(config.load_bundle(bundle), "it loads: %s" % str(config.errors))
	var spec := BattleSpec.new()
	expect_true(spec.parse(_spec({"trooper_squad": 1})), "the spec itself is fine")
	expect_true(not Battle.new().setup(config, spec), "but it can't run a raid")
	return true


func test_refuses_bad_raid_specs() -> bool:
	var changes := {
		"an empty army": func(s: Dictionary) -> void: s["army"]["units"] = [],
		"a unit twice": func(s: Dictionary) -> void: s["army"]["units"].append({"unit": "trooper_squad", "count": 1}),
		"a lane without air": func(s: Dictionary) -> void: s["base"]["lanes"][0].erase("air"),
		"two towers on a tile": func(s: Dictionary) -> void: s["base"]["towers"] = [_tower("railgun", [3, 3]), _tower("railgun", [3, 3])],
		"a wall on no lane": func(s: Dictionary) -> void: s["base"]["walls"] = [{"lane": "b", "at_mt": 100}],
		"a PvE command": func(s: Dictionary) -> void: s["commands"] = [{"tick": 0, "type": "call_wave", "args": {}}],
		"a unit the army lacks": func(s: Dictionary) -> void: s["commands"] = [{"tick": 0, "type": "deploy", "args": {"unit": "bulwark_mech", "lane": "a"}}],
	}
	for what: String in changes:
		var data: Dictionary = _spec({"trooper_squad": 2})
		changes[what].call(data)
		expect_true(not BattleSpec.new().parse(data), "refuses %s" % what)
	for army: Dictionary in [{"trooper_squad": 26}, {"breacher_titan": 2}, {"no_such_unit": 1}]:
		var spec := BattleSpec.new()
		expect_true(spec.parse(_spec(army)), "the spec itself is fine")
		expect_true(not Battle.new().setup(_config(), spec), "setup refuses the army %s" % str(army))
	return true


func test_deploying_live() -> bool:
	var battle: Battle = _battle(_spec({"trooper_squad": 1, "hornet_gunship": 1}))
	expect_eq(battle.army_left(), {"trooper_squad": 1, "hornet_gunship": 1}, "the army")
	expect_true(battle.deploy("no_such_unit", "a") != "", "an unknown unit")
	expect_true(battle.deploy("bulwark_mech", "a") != "", "a unit the army lacks")
	expect_true(battle.deploy("trooper_squad", "b") != "", "an unknown lane")
	expect_true(battle.queue_command("place", Vector2i(3, 3), "railgun") != "", "a raid builds nothing")
	expect_eq(battle.deploy("trooper_squad", "a"), "", "a good one")
	expect_eq(battle.deploy("trooper_squad", "a"), "", "one too many still queues")
	battle.advance()
	expect_eq(_events_of(battle, Battle.Event.DEPLOYED), [[1, 0]], "unit 1 joined on lane 0")
	expect_eq(battle.refused_commands, 1, "the state refuses the second")
	expect_eq(battle.army_left(), {"trooper_squad": 0, "hornet_gunship": 1}, "what's left")
	var view: PackedInt64Array = battle.unit_view()
	expect_eq(view.size(), VIEW, "one unit on the field")
	expect_eq([view[0], view[1], view[2]], [1, 0, _config().unit("trooper_squad").index], "id, side and type")
	expect_eq(battle.command_log()[0], {"tick": 0, "type": "deploy", "args": {"unit": "trooper_squad", "lane": "a"}}, "the log a replay needs")
	return true


func test_an_undefended_core_falls() -> bool:
	var battle: Battle = _battle(_spec({"trooper_squad": 4}, {"core_hp_x100": 5000}))
	for i in 4:
		battle.deploy("trooper_squad", "a")
	var result: Dictionary = battle.run()
	expect_eq(result["outcome"], "breached", "outcome")
	expect_true(result["attacker_won"], "the attacker won")
	expect_eq([result["core_hp_x100"], result["attackers_left"]], [0, 4], "the Core's HP and the units left")
	return true


func test_a_raid_nobody_attacks_ends_at_three_minutes() -> bool:
	var result: Dictionary = _battle(_spec({"trooper_squad": 1})).run()
	expect_eq([result["outcome"], result["ticks"], result["attacker_won"]], ["timed_out", 3600, false], "the defender holds")
	return true


func test_a_wall_holds_a_unit_and_lets_it_pass() -> bool:
	# A trooper that can't shoot the wall waits out the whole hold.
	var config: SimConfig = _config(func(raids: Dictionary) -> void: raids["units"][0]["range_mt"] = 0)
	expect_eq(config.unit("trooper_squad").range_mt, 0, "the trooper can't shoot")
	var battle: Battle = _battle(_spec({"trooper_squad": 1}, {"walls": [{"lane": "a", "at_mt": 5000}]}), config)
	battle.deploy("trooper_squad", "a")
	var held: int = 0
	for i in 200:
		battle.advance()
		held += battle.unit_view()[12]
	expect_eq(battle.walls.size(), 1, "one wall")
	expect_eq([battle.walls[0].x, battle.walls[0].y], [1500, 5000], "where it stands")
	expect_eq(held, int(config.raid_rules.wall_hold_ticks), "held this many ticks")
	expect_true(battle.unit_view()[6] > 5000, "and then it walks on")
	return true


func test_the_garrison_meets_the_attackers() -> bool:
	var battle: Battle = _battle(_spec({"trooper_squad": 1}, {"garrison": [{"unit": "bulwark_mech", "count": 2}]}))
	expect_eq(battle.garrison_waiting, 2, "both inside")
	battle.advance()
	expect_eq(battle.garrison_waiting, 2, "and there they stay until someone attacks")
	battle.deploy("trooper_squad", "a")
	battle.advance()
	expect_eq(battle.garrison_waiting, 1, "one comes out")
	expect_eq(_events_of(battle, Battle.Event.EMERGED), [[2, 0]], "unit 2, on lane 0")
	expect_eq(battle.unit_view()[VIEW + 1], 1, "on the garrison's side")
	var result: Dictionary = battle.run()
	expect_eq([result["outcome"], result["kills"], result["garrison_lost"]], ["repelled", 1, 0], "two Bulwarks stop a Trooper squad")
	return true


func test_a_ghost_turns_a_tower_off() -> bool:
	# A Pulse Turret can't see the Ghost without a beacon, so nothing stops it.
	var battle: Battle = _battle(_spec({"ghost_infiltrator": 1}, {"towers": [_tower("pulse_turret", [2, 6])]}))
	battle.deploy("ghost_infiltrator", "a")
	var off: int = 0
	for i in 250:
		battle.advance()
		var tower: Dictionary = battle.towers[0]
		if tower.down:
			break
		off += 1 if tower.disabled else 0
	expect_eq(off, _config().unit("ghost_infiltrator").disable_ticks, "off for 5 seconds")
	return true


func test_a_fallen_tower_stays_in_the_list() -> bool:
	var battle: Battle = _battle(_spec({"breacher_titan": 1}, {"towers": [_tower("sensor_beacon", [2, 6])]}))
	battle.deploy("breacher_titan", "a")
	var fell: Array = []
	while battle.outcome == Battle.Outcome.RUNNING and fell.is_empty():
		battle.advance()
		fell = _events_of(battle, Battle.Event.TOWER_DOWN)
	expect_eq(fell, [[1, 1]], "tower 1, brought down by unit 1")
	expect_true(battle.towers[0].down, "down")
	expect_eq(battle.towers[0].hp_x100, 0, "at 0 HP")
	return true


func test_live_deploys_match_the_log() -> bool:
	var data: Dictionary = load_json("res://sim/tests/golden/scenarios/g07_raid.json")
	var logged: Dictionary = _battle(data).run()
	var commands: Array = data["commands"]
	var opening: Dictionary = data.duplicate(true)
	opening["commands"] = []
	var live: Battle = _battle(opening)
	var next: int = 0
	while live.outcome == Battle.Outcome.RUNNING:
		while next < commands.size() and int(commands[next]["tick"]) == live.tick:
			expect_eq(live.deploy(commands[next]["args"]["unit"], commands[next]["args"]["lane"]), "", "queued live")
			next += 1
		live.advance()
	expect_eq(live.result()["final_hash"], logged["final_hash"], "the same raid either way")
	return true
