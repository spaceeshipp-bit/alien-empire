extends RefCounted
## Desktop CI only: the empire game's rules, run by client_tests.gd.
## expect is its check: expect.call(got, wanted, what).

const Empire := preload("res://empire/empire.gd")
const Fight := preload("res://empire/fight.gd")
const NOW := 1800000000
const HOUR := 3600
const DAY := 86400
const MINUTE := 60


static func run(expect: Callable) -> void:
	_new_games(expect)
	_time_is_exact(expect)
	_saves(expect)
	_economy(expect)
	_builders(expect)
	_affordable(expect)
	_troops(expect)
	_orders(expect)
	_scouting(expect)
	_shelter_and_notes(expect)
	_guild(expect)
	_fights(expect)
	_army_choice(expect)
	_retired(expect)
	_raids(expect)
	_fairness(expect)
	_rift(expect)
	_heroes(expect)
	_hero_skills(expect)
	_rivals(expect)
	_field(expect)
	_joint_raids(expect)
	_wrecks(expect)
	_convoys(expect)
	_goals(expect)
	_guilds(expect)
	_lab(expect)
	_veterans(expect)
	_wars(expect)
	_siege_report(expect)
	_ambush_odds(expect)
	_random_player(expect)
	_world_roads(expect)
	_gates(expect)
	_gate_garrisons(expect)
	_enemies(expect)
	_speedups(expect)
	_losses_told(expect)
	_invasions(expect)
	_index(expect)


static func _game(seed: int = 7) -> RefCounted:
	var e := Empire.new()
	e.new_game({}, seed, NOW)
	return e


## A rich, developed base, for tests of what comes later.
static func _grown(level: int, seed: int = 7) -> RefCounted:
	var e: RefCounted = _game(seed)
	var slot: int = 10
	for type: String in ["hospital", "vehicle_factory", "airfield", "relay_hall", "resonance_chamber"]:
		e._s["buildings"].append({"id": e._new_id("b"), "type": type, "level": level, "slot": slot, "starts": 0, "ends": 0, "held": 0})
		slot += 1
	for building: Dictionary in e._s["buildings"]:
		building["level"] = level
	for id: String in e.RESOURCES:
		e._s["res"][id] = e._cap(id, level, level) * HOUR
	for id: String in e._units:
		e._s["units"][id]["home"] = 2
	return e


static func _site(e: RefCounted, kind: String) -> Dictionary:
	var home: Array = e._spot("home")
	var best: Dictionary = {}
	for site: Dictionary in e.world()["sites"]:
		if site["kind"] == kind and (best.is_empty() or e._distance(home, [site["x"], site["y"]]) < e._distance(home, [best["x"], best["y"]])):
			best = site
	return best


static func _kinds(events: Array) -> Array:
	return events.map(func(event: Dictionary) -> String: return event["kind"])


## Stops the computer's colonies, so a test sees only what it does itself.
static func _quiet(e: RefCounted) -> void:
	for id: String in e._s["sites"]:
		if e._s["sites"][id].has("next_act"):
			e._s["sites"][id]["next_act"] = NOW + 1000 * DAY
	e._s["marches"] = {}
	e._s["next_spawn"] = NOW + 1000 * DAY
	e._c["fairness"]["away_loss_max_h"] = 1000000  # a night is tested by itself
	e._c["fairness"]["falls_away_most"] = 1000000
	e._c["fairness"]["fell_rest_s"] = 0
	e._index.rebuild(e._s)


static func _new_games(expect: Callable) -> void:
	for seed in 12:
		var e: RefCounted = _game(seed)
		var world: Dictionary = e.world()
		var kinds: Dictionary = {}
		var spots: Dictionary = {}
		for site: Dictionary in world["sites"]:
			kinds[site["kind"]] = true
			spots[[site["x"], site["y"]]] = true
		expect.call([kinds.size(), spots.size()], [9, world["sites"].size()], "map %d: every kind of site but camps, one to a tile" % seed)
		for kind: String in ["monster", "nest", "deposit", "rival", "guild"]:
			var s: int = e.preview("camp", [_site(e, kind)["x"], _site(e, kind)["y"]], {"aegis_walker": 5})["seconds"]
			expect.call(s >= MINUTE and s <= 3 * MINUTE, true, "map %d: a %s 1 to 3 minutes away, not %d s" % [seed, kind, s])
		expect.call(e.marches().size() >= 2, true, "map %d: some marches are out already" % seed)
	expect.call(_game(3).save() == _game(3).save(), true, "the same seed gives the same game")
	expect.call(_game(3).save() == _game(4).save(), false, "another seed another game")


## One long advance, many short ones and a restart on the way all end the same.
static func _time_is_exact(expect: Callable) -> void:
	var once: RefCounted = _game(5)
	once._s["protected_until"] = NOW
	var steps: RefCounted = _game(5)
	steps._s["protected_until"] = NOW
	var began: int = Time.get_ticks_msec()
	var events: Array = once.advance(NOW + 12 * HOUR)
	var took: int = Time.get_ticks_msec() - began
	print("Empire: 12 hours caught up in %d ms" % took)
	expect.call(took < 3000, true, "12 hours catch up quickly, not in %d ms" % took)
	var pieces: Array = []
	var at: int = NOW
	while at < NOW + 12 * HOUR:
		at = mini(at + 997, NOW + 12 * HOUR)
		pieces.append_array(steps.advance(at))
		if at % 7 == 0:
			var again := Empire.new()
			expect.call(again.restore(JSON.parse_string(JSON.stringify(steps.save())), at), "", "restoring on the way")
			steps = again
	expect.call(steps.save() == once.save(), true, "many short advances and restarts equal one long one")
	expect.call(_kinds(pieces), _kinds(events), "with the same events")
	var last: int = 0
	for event: Dictionary in events:
		expect.call(int(event["at"]) >= last, true, "events are in order")
		last = event["at"]
	expect.call(once.advance(NOW), [], "going back does nothing")


static func _saves(expect: Callable) -> void:
	var e: RefCounted = _game()
	var saved: Dictionary = e.save()
	var other := Empire.new()
	var old: Dictionary = saved.duplicate(true)
	old["version"] = 0
	expect.call(other.restore(old, NOW), "save_version", "a save from another version")
	expect.call(other.restore({}, NOW), "save_version", "an empty save")
	old = saved.duplicate(true)
	old.erase("marches")
	expect.call(other.restore(old, NOW), "save_damaged", "a save with a part missing")
	expect.call(e.upgrade(e.buildings()[0]["id"]), "", "upgrading the Nexus")
	var left: int = int(e.buildings()[0]["upgrade_ends"]) - NOW
	expect.call(other.restore(e.save(), NOW - DAY), "", "a phone whose clock went back a day")
	expect.call(int(other.buildings()[0]["upgrade_ends"]) - (NOW - DAY), left, "still waits as long as before")
	expect.call(_kinds(other.advance(NOW - DAY + left)).has("built"), true, "and gets its building")


static func _economy(expect: Callable) -> void:
	var e: RefCounted = _game()
	_quiet(e)
	var producer: Dictionary = e.buildings()[1]
	expect.call(int(producer["waiting"]) > 0, true, "a new game has something to collect")
	var before: int = e.resources()["alloy"]["amount"]
	expect.call(e.collect(producer["id"]), "", "collecting")
	expect.call(int(e.resources()["alloy"]["amount"]), before + int(producer["waiting"]), "moves it to the stores")
	expect.call(e.collect(producer["id"]), "nothing_waiting", "once")
	expect.call(e.collect(e.buildings()[0]["id"]), "unknown", "the Nexus makes nothing")
	e.advance(NOW + HOUR)
	expect.call(int(e.buildings()[1]["waiting"]), int(e.resources()["alloy"]["per_hour"]), "an hour's production")
	e.advance(NOW + 3 * DAY)
	producer = e.buildings()[1]
	expect.call(int(producer["waiting"]), int(producer["waiting_cap"]), "stops when full")
	e._s["res"]["alloy"] = (int(e.resources()["alloy"]["cap"]) - 10) * HOUR
	expect.call(e.collect(producer["id"]), "", "collecting into nearly full stores")
	expect.call([e.resources()["alloy"]["amount"], int(e.buildings()[1]["waiting"])], [e.resources()["alloy"]["cap"], int(producer["waiting"]) - 10], "leaves what doesn't fit")
	expect.call(e.collect(producer["id"]), "storage_full", "full stores")
	for level in range(1, 15):
		expect.call(e._cap("alloy", 1, level) >= int(e._cost_of("command_nexus", level + 1)["alloy"]), true, "the stores hold the price of Nexus %d" % (level + 1))


static func _affordable(expect: Callable) -> void:
	var e: RefCounted = _game()
	for level in range(1, 15):
		for building: Dictionary in e._s["buildings"]:
			building["level"] = level
		var stores: Dictionary = e.resources()
		for type: String in e._buildings:
			var price: Dictionary = e._cost_of(type, level + 1)
			for id: String in price:
				expect.call(int(price[id]) <= int(stores[id]["cap"]), true, "at level %d the stores hold the %s for %s" % [level, id, type])


static func _builders(expect: Callable) -> void:
	var e: RefCounted = _game()
	_quiet(e)
	var ids: Array = e.buildings().map(func(building: Dictionary) -> String: return building["id"])
	expect.call(e.upgrade(ids[1]), "nexus_level", "the Nexus caps the rest")
	expect.call(e.upgrade("b999"), "unknown", "no such building")
	var grown: RefCounted = _grown(6)
	for building: Dictionary in grown._s["buildings"]:
		building["level"] = 6
	grown._s["res"] = {"alloy": 1 << 50, "energy": 1 << 50, "glass": 1 << 50}
	expect.call(grown.buildings()[0]["blocked"], "", "everything is as high as the Nexus")
	for building: Dictionary in grown._s["buildings"]:
		if building["type"] == "resonance_chamber":
			building["level"] = 1
	expect.call(grown.buildings()[0]["blocked"], "", "a building that costs glass doesn't hold it up")
	grown._s["buildings"][1]["level"] = 5
	expect.call(grown.buildings()[0]["blocked"], "others_first", "the Nexus waits for the rest of the base")
	expect.call(e.build("vehicle_factory", 9), "nexus_level", "a building of a later level")
	expect.call(e.build("warehouse", 9), "max_count", "a second Warehouse")
	expect.call(e.build("alloy_extractor", 0), "slot_taken", "on another building")
	expect.call(e.build("alloy_extractor", 99), "bad_slot", "outside the base")
	expect.call(e.build("alloy_extractor", 8), "", "a second extractor")
	expect.call(e.upgrade(ids[0]), "", "the Nexus")
	expect.call([e.upgrade(ids[0]), e.build("fusion_reactor", 9)], ["upgrading", "builders_busy"], "two builders")
	var events: Array = e.advance(NOW + MINUTE)
	expect.call(_kinds(events), ["built", "built"], "both done within a minute")
	# The first five upgrades take under a minute each, whichever they are.
	for type: String in e._buildings:
		expect.call(e._seconds_of(type, 1) < MINUTE and e._seconds_of(type, 2) < MINUTE, true, "%s starts fast" % type)
	e._s["res"]["alloy"] = 0
	expect.call(e.upgrade(ids[1]), "not_enough_alloy", "without alloy")
	for building: Dictionary in e.buildings():
		expect.call(building["blocked"], e.upgrade(building["id"]), "blocked says what upgrade does")


static func _troops(expect: Callable) -> void:
	var e: RefCounted = _game()
	_quiet(e)
	expect.call(e.train("hornet_gunship", 1), "locked", "Hornets need an Airfield")
	expect.call(e.train("aegis_walker", 0), "empty_army", "training nobody")
	var most: int = e.trainable()[0]["max"]
	expect.call(e.train("aegis_walker", most + 1) != "", true, "more than max is refused")
	var before: int = e.resources()["alloy"]["amount"]
	expect.call(e.train("aegis_walker", most), "", "max is accepted")
	expect.call(before - int(e.resources()["alloy"]["amount"]), most * int(e._unit_cost("aegis_walker", 1)["alloy"]), "and paid for")
	expect.call(e.train("aegis_walker", 1), "queue_busy", "one batch at a time")
	var had: int = e.troops()["aegis_walker"]["home"]
	expect.call(_kinds(e.advance(int(e.troops()["aegis_walker"]["training_ends"]))), ["trained"], "trained")
	expect.call(int(e.troops()["aegis_walker"]["home"]), had + most, "they join the army")

	expect.call(e.heal(), "no_wounded", "nobody to heal")
	var died: Dictionary = e._admit({"aegis_walker": 6})  # no Hospital yet: 3 beds
	expect.call([died, e.hospital()["wounded"]], [{"aegis_walker": 3}, 3], "beds full, the rest die")
	expect.call(e.hospital()["blocked"], "", "healing is possible")
	var bill: Dictionary = e.hospital()["heal_cost"]
	expect.call(bill, {"alloy": 0, "energy": 0}, "free for a beginner")
	e._s["buildings"][0]["level"] = 3
	bill = e.hospital()["heal_cost"]
	expect.call(int(bill["alloy"]), 3 * int(e._unit_cost("aegis_walker", 3)["alloy"]) / 10, "later for a tenth of training")
	e._s["buildings"][0]["level"] = 1
	expect.call(e.heal(), "", "healing")
	expect.call(e.heal(), "queue_busy", "one group at a time")
	expect.call(_kinds(e.advance(int(e.hospital()["heal_ends"]))), ["healed"], "healed")
	expect.call(e.hospital()["wounded"], 0, "the beds are free")


static func _orders(expect: Callable) -> void:
	var e: RefCounted = _game()
	_quiet(e)
	var army: Dictionary = {"aegis_walker": 6}
	var monster: String = _site(e, "monster")["id"]
	var deposit: String = _site(e, "deposit")["id"]
	expect.call(e.send("attack", _site(e, "rift")["id"], army), "rift", "the rift is a lane battle")
	expect.call(e.send("attack", _site(e, "guild")["id"], army), "guildmate", "not a guildmate")
	expect.call(e.send("attack", deposit, army), "nobody_there", "an empty deposit")
	expect.call(e.send("gather", monster, army), "bad_target", "gathering monsters")
	expect.call(e.send("camp", monster, army), "need_tile", "a camp needs a tile")
	expect.call(e.send("attack", monster, {"aegis_walker": 12}), "no_troops", "more than there are")
	expect.call(e.send("attack", monster, {}), "empty_army", "nobody")
	expect.call(e.send("dance", monster, army), "unknown", "no such order")

	expect.call(e.send("attack", monster, army), "", "marching")
	expect.call(e.troops()["aegis_walker"], {"home": 5, "away": 6, "wounded": 0, "sheltered": 0, "healing": 0, "training": 0, "training_ends": 0}, "six are away")
	var march: Dictionary = e.marches()[0]
	e.advance(NOW + 30)
	var at: Dictionary = e.marches()[0]
	expect.call(e.recall(march["id"]), "", "recalled after 30 s")
	var back: Dictionary = e.marches()[0]
	expect.call([back["phase"], int(back["arrives"]) - e.clock(), absi(int(back["x"]) - int(at["x"])) + absi(int(back["y"]) - int(at["y"])) <= 4], ["back", 30, true], "turns round where it is, 30 s from home")
	expect.call(e.recall(march["id"]), "already_back", "twice")
	expect.call(_kinds(e.advance(e.clock() + 30)), ["march_home"], "home")
	expect.call(int(e.troops()["aegis_walker"]["home"]), 11, "with everyone")

	# Gathering, and leaving early with less
	var preview: Dictionary = e.preview("gather", deposit, army)
	expect.call([preview["blocked"], preview["supply"], preview["carry"]], ["", 18, 300], "a team of six")
	expect.call(e.send("gather", deposit, army), "", "gathering")
	e.advance(e.clock() + int(preview["seconds"]))
	march = e.marches()[0]
	expect.call(march["phase"], "busy", "at work")
	expect.call(e.send("gather", deposit, army), "deposit_taken", "one team per deposit")
	e.advance((int(march["ends"]) + e.clock()) / 2)
	expect.call(e.recall(march["id"]), "", "called home halfway")
	var load: Dictionary = e.marches()[0]["load"]
	expect.call(load.values()[0] >= 148 and load.values()[0] <= 150, true, "with half a load")
	e.advance(int(e.marches()[0]["arrives"]))
	expect.call(e.reports()[0]["kind"], "gather", "a report of it")

	# A camp, and the shorter way from it
	var there: Array = [_site(e, "rival")["x"], _site(e, "rival")["y"]]
	var tile: Array = [[2, 2], [-2, 2], [2, -2], [-2, -2]].map(func(by: Array) -> Array: return [int(there[0]) + by[0], int(there[1]) + by[1]]).filter(func(at: Array) -> bool:
		return e.Roads.is_ground(e, at) and e._site_at(at) == "")[0]
	var slow: int = e.preview("attack", _site(e, "rival")["id"], army)["seconds"]
	expect.call(e.send("camp", tile, army), "", "making camp")
	expect.call(_kinds(e.advance(int(e.marches()[0]["arrives"]))), ["march_arrived", "camp_set"], "camp set")
	expect.call([_site(e, "camp")["owner"], [_site(e, "camp")["x"], _site(e, "camp")["y"]]], ["home", tile], "on the map")
	expect.call(e.preview("attack", _site(e, "rival")["id"], army)["seconds"] < slow, true, "marches near it are faster")
	expect.call(e.recall(e.marches()[0]["id"]), "", "breaking camp")
	expect.call(_site(e, "camp"), {}, "leaves nothing")

	expect.call(e.send("attack", monster, {"aegis_walker": 2}), "", "a second march")
	expect.call(e.send("attack", monster, {"aegis_walker": 2}), "no_march_slots", "but not a third")
	expect.call(e.march_slots(), {"used": 2, "max": 2, "scouts_used": 0, "scouts_max": 1}, "two slots")

	# A target that's gone when they get there
	var far: RefCounted = _game()
	_quiet(far)
	far.send("attack", monster, army)
	far._s["sites"][monster]["respawns"] = NOW + 100 * DAY
	var events: Array = far.advance(int(far.marches()[0]["arrives"]))
	expect.call([events[0]["gone"], far.marches()[0]["phase"]], [true, "back"], "turns back from nothing")


static func _scouting(expect: Callable) -> void:
	var e: RefCounted = _game()
	_quiet(e)
	var rival: String = _site(e, "rival")["id"]
	expect.call(_site(e, "rival")["known"], {}, "nothing known at first")
	var energy: int = e.resources()["energy"]["amount"]
	expect.call(e.send("scout", rival, {}), "", "a scout")
	expect.call(int(e.resources()["energy"]["amount"]) < energy, true, "costs energy")
	expect.call([e.send("scout", rival, {}), e.march_slots()["used"]], ["no_scouts", 0], "one scout, and no army's slot")
	var fastest: int = e._units.values().map(func(unit: Dictionary) -> int: return int(unit["speed_bp"])).max()
	expect.call(int(e._c["march"]["scout_speed_bp"]) > fastest, true, "a scout outruns every troop")
	expect.call(_kinds(e.advance(int(e.marches()[0]["arrives"]))), ["march_arrived", "scouted"], "seen")
	var known: Dictionary = _site(e, "rival")["known"]
	expect.call([known["army"], known["towers"].is_empty(), known["at"]], [e._clean(e._site(rival)["units"]), false, e.clock()], "troops, towers and when")
	expect.call(int(known["stale_at"]) - int(known["at"]), HOUR, "good for an hour")
	expect.call([e.reports()[0]["kind"], e.reports()[0]["known"], e.reports()[0]["read"]], ["scout", known, false], "and a report")
	var also: Array = e.reports()[0]["also"]
	expect.call([also.has(rival), also.all(func(id: String) -> bool: return int(e._site(id)["known"]["at"]) == e.clock() and e._distance(e._spot(id), e._spot(rival)) <= 3600)], [false, true], "and what lies around it, once each")
	e.read_report(e.reports()[0]["id"])
	expect.call(e.reports()[0]["read"], true, "read")
	expect.call(int(e.status()["protected_until"]) > 0, true, "scouting keeps protection")


static func _shelter_and_notes(expect: Callable) -> void:
	var e: RefCounted = _grown(4)
	_quiet(e)
	expect.call(e.shelter({"aegis_walker": 2, "hornet_gunship": 1}), "", "hiding")
	expect.call(e.shelter_room()["supply"], 10, "in the shelter")
	expect.call(e._sight("home")["army"].get("aegis_walker", 0), 0, "scouts don't see them")
	expect.call(e.send("camp", e.WorldMap._near(e, e._spot("home"), 2, 5), {"aegis_walker": 1}), "no_troops", "they can't march")
	expect.call(e.unshelter(), "", "coming out")
	expect.call([int(e.troops()["aegis_walker"]["home"]), e.unshelter()], [2, "no_troops"], "everyone's out")
	e._s["units"]["aegis_walker"]["home"] = 333
	expect.call(e.shelter({"aegis_walker": 333}), "shelter_full", "it has a limit")

	expect.call(e.set_boost("war_note"), "", "tuning to the War Note")
	expect.call([e.boosts()[0]["active"], e._note("home", "attack_bp")], [false, 0], "takes time")
	expect.call(e.set_boost("war_note"), "already_on", "once")
	expect.call(_kinds(e.advance(int(e.boosts()[0]["ready_at"]))), ["boost_started"], "plays")
	expect.call([e.boosts()[0]["active"], e._note("home", "attack_bp") > 0, e._sight("home")["boosts"]], [true, true, ["war_note"]], "helps attacks, and scouts hear it")
	expect.call(e.set_boost("ward_note"), "", "switching")
	expect.call([e._note("home", "attack_bp"), e._note("home", "defense_bp"), e.boosts()[0]["active"]], [0, 0, false], "one at a time, silent while it tunes")
	e.advance(int(e.boosts()[1]["ready_at"]))
	expect.call(e._note("home", "defense_bp") > 0, true, "then the Ward Note")
	expect.call(_kinds(e.advance(int(e.boosts()[1]["ends"]))).has("boost_ended"), true, "until it ends")
	expect.call(e.set_boost(""), "already_off", "nothing to stop")
	expect.call(_game().set_boost("war_note"), "locked", "no Resonance Chamber yet")


static func _guild(expect: Callable) -> void:
	var e: RefCounted = _grown(4)
	_quiet(e)
	var mate: String = _site(e, "guild")["id"]
	expect.call(e.send("reinforce", _site(e, "rival")["id"], {"aegis_walker": 1}), "bad_target", "not a rival")
	expect.call(e.preview("reinforce", mate, {})["supply_limit"], e._room_at(mate), "Fill stops at the room a guildmate has")
	expect.call(e.send("reinforce", mate, {"aegis_walker": 2}), "", "helping a guildmate")
	expect.call(_kinds(e.advance(int(e.marches()[0]["arrives"]))), ["march_arrived", "reinforced"], "there")
	expect.call(e._defenders(mate).size(), 2, "they defend it")
	var row: Dictionary = e.guild().filter(func(one: Dictionary) -> bool: return one["id"] == mate)[0]
	expect.call(row["helped"], e.marches()[0]["id"], "the guild list shows it")
	# A rival attacks the guildmate: our troops fight and we hear of it.
	var rival: Dictionary = e._site(_site(e, "rival")["id"])
	rival["units"] = {"aegis_walker": 13}
	e._depart(rival["owner"], "attack", e._spot(mate), mate, {"aegis_walker": 13})
	expect.call(int(e.guild().filter(func(one: Dictionary) -> bool: return one["id"] == mate)[0]["attacked_at"]) > NOW, true, "a warning")
	var events: Array = e.advance(int(e.marches()[-1]["arrives"]))
	expect.call([_kinds(events), e.reports()[0]["attacking"]], [["guild_attacked", "battle"], false], "a battle we were in")
	if e.marches()[0]["phase"] == "busy":
		expect.call(e.recall(e.marches()[0]["id"]), "", "calling them home")
	e.advance(int(e.marches()[0]["arrives"]))
	# And the other way: a guildmate's troops at home.
	e._site(mate)["units"] = {"aegis_walker": 4}
	e._depart(mate, "reinforce", e._spot("home"), "home", {"aegis_walker": 4})
	events = e.advance(int(e.marches()[-1]["arrives"]))
	expect.call(_kinds(events).has("reinforced"), true, "help arrives")
	expect.call(int(e._sight("home")["army"]["aegis_walker"]) >= 4, true, "and stands with the garrison")


# --- Fights -----------------------------------------------------------------

## A fight away from any map: attacker against a garrison, with a base behind it when level is above 0.
static func _trial(e: RefCounted, army: Dictionary, garrison: Dictionary, level: int = 0, towers: Dictionary = {}) -> Dictionary:
	var ours: Array = []
	var theirs: Array = []
	for id: String in army:
		ours.append(e._unit_stack(id, army[id], 10000, 10000))
	for id: String in garrison:
		theirs.append(e._unit_stack(id, garrison[id], 10000, 10000))
	if level > 0:
		e._tower_stacks(level, towers, 10000, theirs)
	var out: Dictionary = Fight.resolve(e._c["fight"], ours, theirs)
	out["left"] = _share_left(ours) - _share_left(theirs)
	return out


static func _share_left(stacks: Array) -> int:
	var hp: int = 0
	var all: int = 0
	for stack: Dictionary in stacks:
		if stack["kind"] == "unit":
			hp += int(stack["hp"])
			all += int(stack["count"]) * int(stack["hp_x100"])
	return hp * 100 / maxi(all, 1)


## An army of about this supply from shares in percent. Units cost the same per supply, within a few percent.
static func _army(e: RefCounted, shares: Dictionary, supply: int) -> Dictionary:
	var out: Dictionary = {}
	for id: String in shares:
		out[id] = supply * int(shares[id]) / 100 / int(e._units[id]["supply"])
	return e._clean(out)


static func _cost(e: RefCounted, army: Dictionary) -> int:
	var sum: int = 0
	for id: String in army:
		sum += int(army[id]) * (int(e._units[id]["cost"]["alloy"]) + int(e._units[id]["cost"]["energy"]))
	return sum


static func _fights(expect: Callable) -> void:
	var e: RefCounted = _game()
	var cycle: Array = [["aegis_walker", "hornet_gunship"], ["hornet_gunship", "bulwark_mech"], ["bulwark_mech", "aegis_walker"]]  # D-123
	for pair: Array in cycle:
		var strong: Dictionary = {pair[0]: 60 / int(e._units[pair[0]]["supply"])}
		var weak: Dictionary = {pair[1]: 60 / int(e._units[pair[1]]["supply"])}
		expect.call([_trial(e, strong, weak)["won"], _trial(e, weak, strong)["won"]], [true, false], "%s beats %s" % pair)
	var a: Dictionary = {"aegis_walker": 10, "hornet_gunship": 4}
	var b: Dictionary = {"hornet_gunship": 4, "bulwark_mech": 3}
	expect.call(_trial(e, a, b, 3, {"railgun": 1, "flak_battery": 1}) == _trial(e, a, b, 3, {"railgun": 1, "flak_battery": 1}), true, "the same fight ends the same")
	expect.call(_trial(e, {"aegis_walker": 13}, b)["left"] > _trial(e, {"aegis_walker": 10}, b)["left"], true, "numbers help")
	expect.call(_trial(e, a, {}, 5, {"railgun": 3})["left"] < _trial(e, a, {}, 5, {"railgun": 1})["left"], true, "towers hurt")
	var hornets: Dictionary = _trial(e, {"hornet_gunship": 10}, {}, 5, {"flak_battery": 3})
	expect.call(hornets["left"] < _trial(e, {"hornet_gunship": 10}, {}, 5, {"railgun": 3})["left"], true, "flak is for aircraft, railguns can't hit them")
	# A Breacher opens a base faster than its supply in Bulwarks.
	expect.call(_trial(e, {"aegis_walker": 10, "breacher_titan": 1}, {}, 9, {"pulse_turret": 2})["rounds"] < _trial(e, {"aegis_walker": 10, "bulwark_mech": 2}, {}, 9, {"pulse_turret": 2})["rounds"], true, "a Breacher breaks walls")
	# Ends even where nobody can hurt the last thing standing.
	expect.call(_trial(e, {"hornet_gunship": 1}, {}, 15, {"railgun": 1})["rounds"] <= int(e._c["fight"]["max_rounds"]), true, "every fight ends")

	# The report says why.
	var why: Array = _trial(e, {"bulwark_mech": 9}, {"aegis_walker": 18})["reasons"]
	expect.call([why[0]["key"], why[0]["helped"]], ["matchups", "attacker"], "won by the matchup")
	why = _trial(e, {"aegis_walker": 20}, {"aegis_walker": 8})["reasons"]
	expect.call([why[0]["key"], why[0]["helped"]], ["numbers", "attacker"], "won by numbers")
	why = _trial(e, {"aegis_walker": 8}, {"aegis_walker": 4}, 12, {"plasma_torch": 5})["reasons"]
	expect.call(why.any(func(reason: Dictionary) -> bool: return reason["key"] == "towers" and reason["helped"] == "defender"), true, "lost to towers")
	expect.call(e._why([{"key": "numbers", "helped": "attacker", "value_bp": 20000, "unit": "", "against": ""}], false), [{"key": "less_strength", "args": [50]}], "told from the defender's side")
	why = _trial(e, {"aegis_walker": 600}, {"aegis_walker": 9})["reasons"].filter(func(reason: Dictionary) -> bool: return reason["key"] == "numbers")
	expect.call([e._why(why, true), e._why(why, false)[0]["args"][0] < 10], [[{"key": "more_strength", "args": [1000]}], true], "a hopeless fight isn't told as one in ten")


## Scouting pays: the right mix beats an equal-cost wrong one, and no one-type army is the best choice.
## Four kinds are trained (D-123). A save from before keeps its Troopers and Ghosts, and they fight on; rivals trade theirs in.
static func _retired(expect: Callable) -> void:
	var e: RefCounted = _game()
	expect.call(e.trainable().map(func(row: Dictionary) -> String: return row["unit"]), ["aegis_walker", "bulwark_mech", "hornet_gunship", "breacher_titan"], "what can be trained")
	expect.call([e.troops().has("trooper_squad"), e.train("trooper_squad", 1)], [false, "unknown"], "no Troopers any more")
	expect.call(e.matchups({"aegis_walker": 5}), {"strong": ["air", "cloaked", "titan"], "weak": ["armored"]}, "what Walkers beat")
	e._s["units"]["trooper_squad"]["home"] = 5
	expect.call(int(e.troops()["trooper_squad"]["home"]), 5, "old ones are still there")
	expect.call(e.preview("attack", _site(e, "monster")["id"], {"trooper_squad": 5})["blocked"], "", "and march")
	var rival: Dictionary = e._site(_site(e, "rival")["id"])
	expect.call(rival["mix"].keys().any(func(id: String) -> bool: return e._units[id]["retired"]), false, "rivals train the new ones")
	rival["units"] = {"trooper_squad": 9, "ghost_infiltrator": 3}
	e.Rivals.act(e, rival, e.clock())
	expect.call([rival["units"].has("trooper_squad"), rival["units"].has("ghost_infiltrator"), rival["units"].is_empty()], [false, false, false], "and trade in the old")


static func _army_choice(expect: Callable) -> void:
	var e: RefCounted = _game()
	var counters: Dictionary = {"aegis_walker": "bulwark_mech", "hornet_gunship": "aegis_walker", "bulwark_mech": "hornet_gunship"}
	var units: Array = counters.keys()
	var order: Array = e._c["base_defense"]["order"]
	var mixes: Array = []
	for i in units.size():
		for j in range(i + 1, units.size()):
			for share: int in [40, 60]:
				mixes.append({units[i]: share, units[j]: 100 - share})
	var best_single: int = -1000000
	var best_mix: int = -1000000
	var single: Dictionary = {}
	var mixed: Dictionary = {}
	var margin: int = 0
	for i in units.size():
		var main: String = units[i]
		var second: String = units[(i + 2) % units.size()]
		var garrison: Dictionary = _army(e, {main: 60, second: 40}, 30)
		var towers: Dictionary = {order[i]: 1, order[(i + 1) % order.size()]: 1}
		var right: Dictionary = _army(e, {counters[main]: 60, counters[second]: 40}, 50)
		var wrong: Dictionary = _army(e, {_prey(counters, main): 60, _prey(counters, second): 40}, 50)
		expect.call(absi(_cost(e, right) - _cost(e, wrong)) * 100 / _cost(e, wrong) <= 15, true, "against %s: equal cost, %d and %d" % [main, _cost(e, right), _cost(e, wrong)])
		var good: Dictionary = _trial(e, right, garrison, 4, towers)
		var bad: Dictionary = _trial(e, wrong, garrison, 4, towers)
		expect.call(good["breach"] == "total" and int(good["left"]) > int(bad["left"]), true, "against %s the counter mix pays: %s %d against %s %d" % [main, good["breach"], good["left"], bad["breach"], bad["left"]])
		margin += int(good["left"]) - int(bad["left"])
		for unit: String in units:
			single[unit] = int(single.get(unit, 0)) + _worth(_trial(e, _army(e, {unit: 100}, 50), garrison, 4, towers))
		for k in mixes.size():
			mixed[k] = int(mixed.get(k, 0)) + _worth(_trial(e, _army(e, mixes[k], 50), garrison, 4, towers))
	expect.call(margin >= 20 * units.size(), true, "and by a fifth of the army on average: %d" % margin)
	for unit: String in single:
		best_single = maxi(best_single, single[unit])
	for k: int in mixed:
		best_mix = maxi(best_mix, mixed[k])
	expect.call(best_mix > best_single, true, "over all bases, some mix (%d) beats every one-type army (%d)" % [best_mix, best_single])


## The unit this one is weak to is its counter; the one it beats is the worst answer to it.
static func _prey(counters: Dictionary, unit: String) -> String:
	for other: String in counters:
		if counters[other] == unit:
			return other
	return ""


static func _worth(trial: Dictionary) -> int:
	return int(trial["left"]) + int(trial["base_damage_bp"]) / 100


static func _raids(expect: Callable) -> void:
	# We attack a rival.
	var e: RefCounted = _grown(4)
	_quiet(e)
	var id: String = _site(e, "rival")["id"]
	var rival: Dictionary = e._site(id)
	rival["level"] = 4
	rival["units"] = {"aegis_walker": 6}
	rival["res"] = {"alloy": 9000 * HOUR, "energy": 9000 * HOUR}
	rival["res_at"] = NOW
	e._s["units"]["bulwark_mech"]["home"] = 7
	expect.call(e.send("attack", id, {"bulwark_mech": 7}, "bastion"), "", "attacking a rival")
	expect.call([e.status()["protected_until"], e.commanders()[0]["busy"] != ""], [0, true], "ends our own protection, and takes the commander along")
	expect.call(e.send("camp", e.WorldMap._near(e, e._spot("home"), 2, 5), {"aegis_walker": 1}, "bastion"), "commander_busy", "who can't be in two places")
	var events: Array = e.advance(int(e.marches()[0]["arrives"]))
	var report: Dictionary = e.reports()[0]
	expect.call([_kinds(events).slice(0, 2), report["won"], report["attacking"], report["breach"]], [["march_arrived", "battle"], true, true, "total"], "a victory")
	expect.call(report["why"].size() >= 1 and report["why"].size() <= 3, true, "with one to three reasons")
	for reason: Dictionary in report["why"]:
		expect.call(Empire.WHYS.has(reason["key"]), true, "a known reason: %s" % reason["key"])
	var lost: Dictionary = report["sides"]["you"]["bulwark_mech"]
	expect.call(int(lost["wounded"]), (int(lost["lost"]) * 8 + 5) / 10, "80% of our fallen are wounded")
	var carry: int = e._carry_of({"bulwark_mech": 7 - int(lost["lost"])}, 4, "home")
	var loot: int = int(report["loot"].get("alloy", 0)) + int(report["loot"].get("energy", 0))
	expect.call(loot > 0 and loot <= carry, true, "loot fits what survivors carry")
	expect.call(e._integrity(rival, e.clock()), 60, "a Total breach costs 40 Integrity")
	var before: int = e.resources()["alloy"]["amount"]
	e._s["res"]["alloy"] = 0
	e.advance(int(e.marches()[0]["arrives"]))
	expect.call([int(e.resources()["alloy"]["amount"]), before > 0], [int(report["loot"]["alloy"]), true], "and comes home")
	expect.call(int(e.commanders()[0]["xp"]) > 0 or int(e.commanders()[0]["level"]) > 1, true, "the commander learned")

	# The secured part stays, however often it's hit.
	rival["units"] = {}
	for i in 4:
		rival["integrity"] = 100
		e._s["units"]["aegis_walker"]["home"] = 16
		e.send("attack", id, {"aegis_walker": 16})
		e.advance(int(e.marches()[-1]["arrives"]))
		e.advance(int(e.marches()[-1]["arrives"]))
	expect.call(int(rival["res"]["alloy"]) / HOUR >= e._secured("alloy", 4), true, "raids never take what's secured")

	# A rival attacks us: warned, robbed of what waits first, and we want revenge.
	e = _grown(4)
	_quiet(e)
	id = _site(e, "rival")["id"]
	rival = e._site(id)
	rival["level"] = 4
	e._s["protected_until"] = NOW
	for unit: String in e._units:
		e._s["units"][unit]["home"] = 0
	var waiting: int = e.buildings()[1]["waiting"]
	e._depart(id, "attack", e._spot("home"), "home", {"aegis_walker": 16})
	expect.call([e.marches()[0]["hostile"], e.marches()[0]["army"]], [true, {"aegis_walker": 16}], "a level 4 Watchtower knows who's coming")
	events = e.advance(int(e.marches()[0]["arrives"]))
	expect.call([_kinds(events), events[0]["target"], events[0]["from_name"] != ""], [["attack_incoming", "battle"], "home", true], "warned, then hit")
	report = e.reports()[0]
	expect.call([report["won"], report["attacking"], report["loot"].has("alloy")], [false, false, true], "an empty base falls")
	expect.call(int(e.buildings()[1]["waiting"]) < waiting or waiting == 0, true, "what waited is taken first")
	for resource: String in e.RAIDED:
		expect.call(int(e.resources()[resource]["amount"]) >= int(e.resources()[resource]["safe"]), true, "never the secured part")
	expect.call([e._grudge("home", id), int(e.status()["integrity"])], [true, 60], "revenge is open")
	# Two more and we're overrun.
	var home: Array = e._spot("home")
	for i in 2:
		e._depart(id, "attack", e._spot("home"), "home", {"aegis_walker": 16})
		events = e.advance(int(e.marches()[-1]["arrives"]))
	expect.call([_kinds(events).has("overrun"), e._spot("home") != home, e.status()["integrity"]], [true, true, 100], "overrun: somewhere else, whole again")
	expect.call(e._attack_blocked(id, 4, "home"), "just_overrun", "and left alone by who did it")

	# All the raids of one absence take a few hours of production at most; the count starts again when the player does something.
	e = _grown(12)
	_quiet(e)
	e._c["fairness"]["away_loss_max_h"] = 8
	e._s["protected_until"] = NOW
	for unit: String in e._units:
		e._s["units"][unit]["home"] = 0
	var most: int = (int(e.resources()["alloy"]["per_hour"]) + int(e.resources()["energy"]["per_hour"])) * int(e._c["fairness"]["away_loss_max_h"])
	var march: Dictionary = {"owner": _site(e, "rival")["id"], "army": {"aegis_walker": 6000}}
	e._site(march["owner"])["level"] = 12
	for resource: String in e.RAIDED:
		e._s["res"][resource] = 400000 * HOUR
	var taken: int = e._sum(e._loot(march, "home", "total", false, NOW))
	taken += e._sum(e._loot(march, "home", "total", false, NOW))
	expect.call(taken <= most and taken >= most - 2, true, "a night's raids together take no more than that")
	e.recall("")
	expect.call(e._sum(e._loot(march, "home", "total", false, NOW)) >= most - 2, true, "a player who is back can lose again")

	expect.call([e._spared(), e.Rivals._may_touch_player(e, e._site(march["owner"]), NOW)], [false, true], "nobody is spared while they play")
	e._s["invasion"]["acted_at"] = NOW - 2 * HOUR
	expect.call([e._spared(), e.Rivals._may_touch_player(e, e._site(march["owner"]), NOW)], [true, false], "but nobody new comes for one who is away and has lost that much")

	e._s["invasion"]["acted_at"] = NOW
	e.recall("")
	e._c["fairness"]["falls_away_most"] = 1
	e._s["fell_away"] = 1
	expect.call(e._spared(), true, "nor for one whose base just fell")
	e.recall("")
	expect.call(e._spared(), false, "until they do something")
	var young: int = e.status()["raiders_bp"]
	e._s["clock"] = NOW + 30 * DAY
	expect.call([young, e.status()["raiders_bp"]], [8400, 10000], "raiders bring more as the weeks pass")
	e._s["clock"] = NOW

	# The same army fights better for a warned defender.
	var plain: int = _defense(false)
	expect.call(_defense(true) < plain, true, "the Ward Note saves troops or the base")


## How well 20 Troopers do against our base, with the Ward Note or without.
static func _defense(ward: bool) -> int:
	var e: RefCounted = _grown(4)
	_quiet(e)
	e._s["protected_until"] = NOW
	e._s["boost"] = {"id": "ward_note" if ward else "", "ready_at": 0, "plays_until": NOW + DAY if ward else 0}
	var id: String = _site(e, "rival")["id"]
	e._depart(id, "attack", e._spot("home"), "home", {"aegis_walker": 14})
	e.advance(int(e.marches()[0]["arrives"]))
	var report: Dictionary = e.reports()[0]
	return int(report["base_damage_bp"]) + 100 * (int(report["sides"]["them"]["aegis_walker"]["sent"]) - int(report["sides"]["them"]["aegis_walker"]["lost"]))


static func _fairness(expect: Callable) -> void:
	var e: RefCounted = _game()
	var id: String = _site(e, "rival")["id"]
	expect.call(e._attack_blocked(id, 1, "home"), "protected", "new bases are protected")
	# Nobody attacks a player who only builds and gathers, for three days.
	var events: Array = e.advance(NOW + 3 * DAY - 1)
	expect.call(events.any(func(event: Dictionary) -> bool: return event["kind"] == "attack_incoming"), false, "for three days")
	e.advance(NOW + 3 * DAY)
	expect.call(e._attack_blocked(id, 1, "home"), "", "then it ends")
	# After that, never more than two raids a day.
	for seed in 4:
		e = _grown(4, 20 + seed)
		e._s["protected_until"] = NOW
		for unit: String in e._units:  # a base that looks weak: nobody sane attacks a full army behind its towers
			e._s["units"][unit]["home"] = int(e._s["units"][unit]["home"]) / 4
		var times: Array = []
		for event: Dictionary in e.advance(NOW + 6 * DAY):
			if event["kind"] == "attack_incoming" and event["target"] == "home" and event["with"] == "":  # two marches together are one raid
				times.append(int(event["at"]))
		var crowded: bool = false
		for i in range(2, times.size()):
			crowded = crowded or int(times[i]) - int(times[i - 2]) < DAY
		expect.call(crowded, false, "game %d: at most two raids in any day" % seed)
		expect.call(times.size() >= 1, true, "game %d: but some, %d in 6 days" % [seed, times.size()])
	# Much stronger attackers get three hits, and less each time.
	e = _grown(4)
	_quiet(e)
	id = _site(e, "rival")["id"]
	var rival: Dictionary = e._site(id)
	rival["level"] = 1
	rival["units"] = {}
	var hauls: Array = []
	for i in 3:
		rival["res"] = {"alloy": 2400 * HOUR, "energy": 0}
		rival["res_at"] = e.clock()
		rival["integrity"] = 100
		e._s["units"]["bulwark_mech"]["home"] = 8
		expect.call(e.send("attack", id, {"bulwark_mech": 8}), "", "hit %d on a base three levels down" % (i + 1))
		e.advance(int(e.marches()[-1]["arrives"]))
		hauls.append(int(e.reports()[0]["loot"].get("alloy", 0)))
		e.advance(int(e.marches()[-1]["arrives"]))
	expect.call(hauls[0] > hauls[1] and hauls[1] > hauls[2] and hauls[2] > 0, true, "each worth less: %s" % [hauls])
	e._s["units"]["bulwark_mech"]["home"] = 8
	expect.call(e.send("attack", id, {"bulwark_mech": 8}), "entrenched", "then no more")
	rival["level"] = 4
	expect.call(e.preview("attack", id, {"bulwark_mech": 8})["blocked"], "", "an equal may go on")


static func _rift(expect: Callable) -> void:
	var e: RefCounted = _game()
	_quiet(e)
	var rift: Dictionary = e.rift()
	expect.call([rift["level"], rift["best"], rift["difficulty_bp"], rift["yield_per_hour"]["alloy"]], [1, 0, 10000, 0], "the first level")
	expect.call(e.finish_rift(3, "bastion", {"cleared": true})["blocked"], "too_deep", "no skipping")
	e._s["commanders"]["bastion"]["level"] = 11
	var lane: Dictionary = e.rift_battle(6, "bastion")
	expect.call([lane["stage"], lane["rift"]["difficulty_bp"], lane["rift"]["all_towers_bp"], lane["rift"]["tower_bonus_bp"]], ["landfall_03", 11000, 3000, {"railgun": 700}],
		"level 6 with a level 11 commander")
	expect.call([lane["rift"]["ability"]["type"], lane["rift"]["ability"]["damage_x100"]], ["orbital_strike", 45500], "whose strike grows too")
	expect.call(e.rift_battle(1, "")["rift"], {"difficulty_bp": 10000, "all_towers_bp": 0, "tower_bonus_bp": {}}, "nobody commands")
	e._s["commanders"]["bastion"]["level"] = 1
	expect.call(e.finish_rift(1, "bastion", {"cleared": false})["resources"], {}, "a loss pays nothing")
	var paid: Dictionary = e.finish_rift(1, "bastion", {"cleared": true, "stars": 2})
	expect.call([paid["first"], paid["resources"], paid["xp"]], [true, {"alloy": rift["first_clear"]["alloy"], "energy": rift["first_clear"]["energy"], "glass": rift["first_clear"]["glass"]}, rift["first_clear"]["xp"]], "a first clear pays what it said")
	expect.call([e.rift()["level"], e.rift()["difficulty_bp"] > 10000, e.commanders()[0]["xp"]], [2, true, paid["xp"]], "the next is harder")
	var again: Dictionary = e.finish_rift(1, "", {"cleared": true})
	expect.call(int(again["resources"]["alloy"]) * 3 < int(paid["resources"]["alloy"]), true, "a repeat pays little")
	for i in 5:
		again = e.finish_rift(1, "", {"cleared": true})
	expect.call(int(again["resources"]["alloy"]) > 0 and int(again["resources"]["alloy"]) * 8 < int(paid["resources"]["alloy"]), true, "then little until tomorrow, but never nothing")
	for level in range(2, 11):
		e.finish_rift(level, "tempest", {"cleared": true})
	var per_hour: int = e.rift()["yield_per_hour"]["alloy"]
	e.advance(NOW + 2 * HOUR)
	expect.call(e.rift()["waiting"]["alloy"], per_hour * 2, "an hourly yield")
	e.advance(NOW + 3 * DAY)
	expect.call(e.rift()["waiting"]["alloy"], per_hour * 8, "that waits for 8 hours of it")
	e._s["res"]["alloy"] = 0
	expect.call([e.collect_rift(), e.collect_rift()], ["", "nothing_waiting"], "collected once")
	expect.call(e.commanders()[1]["level"], e.commanders()[1]["max_level"], "commanders stop at the Nexus's limit")
	expect.call([e.Rift.stage(e, 5), e.Rift.stage(e, 10), e.Rift.stage(e, 6) != e.Rift.stage(e, 5)], [e._c["rift"]["boss_stage"], e._c["rift"]["boss_stage"], true], "a boss every fifth level")


## Fourteen commanders, eleven of them locked: in a new colony, in an old save, and whatever is asked of them.
static func _heroes(expect: Callable) -> void:
	var e: RefCounted = _game()
	var ids: Array = e.Rift.everyone(e).map(func(row: Dictionary) -> String: return row["id"])
	expect.call([ids.size(), ids.slice(0, 3)], [14, ["bastion", "tempest", "harrier"]], "fourteen in all, the first three in front")
	expect.call(e.commanders().map(func(row: Dictionary) -> String: return row["id"]), ["bastion", "tempest", "harrier"], "a new colony has three")
	expect.call([e.Rift.commander_blocked(e, "hark"), e.finish_rift(1, "hark", {"cleared": true})["blocked"], e.rift_battle(1, "hark")["rift"]], ["unknown", "unknown", {"difficulty_bp": 10000, "all_towers_bp": 0, "tower_bonus_bp": {}}], "a locked one leads nobody")
	var tile: Array = e.WorldMap._near(e, e._spot("home"), 2, 5)
	expect.call(e.send("camp", tile, {"aegis_walker": 1}, "hark"), "unknown", "and no march")
	e.Rift.learn(e, "bastion", 250)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(e.save()))
	var again := Empire.new()
	expect.call([again.restore(saved, e.clock()), again.commanders().size(), again.commanders()[0]["level"], again.commanders()[0]["xp"]], ["", 3, e.commanders()[0]["level"], e.commanders()[0]["xp"]], "a save keeps its three, and what they know")
	var kinds: Dictionary = {}
	for row: Dictionary in e._c["commanders"]["list"]:
		var id: String = row["id"]
		kinds[row["passive"]["kind"]] = true
		e.Rift.join(e, id)
		var ability: Dictionary = e.rift_battle(1, id)["rift"]["ability"]
		expect.call([["orbital_strike", "emp_pulse", "rally"].has(ability["type"]), ability.has("kind"), int(ability["radius_mt"]) > 0], [true, false, ability["type"] != "rally"], id + " brings an effect the lane battle has")
	expect.call([e.commanders().size(), kinds.size()], [14, 12], "all of them, once there is a way, each with a job of its own")
	e.Rift.join(e, "bastion")
	expect.call(e.commanders()[0]["level"] > 1, true, "one who is there already forgets nothing")


## What each of the eleven does, against the same without them.
static func _hero_skills(expect: Callable) -> void:
	var e: RefCounted = _grown(8)
	_quiet(e)
	var rival: String = _site(e, "rival")["id"]
	for row: Dictionary in e._c["commanders"]["list"]:
		if not row["from_start"]:
			e._s["commanders"][row["id"]] = {"level": 15, "xp": 0}
	for id: String in ["keystone", "knell", "loom"]:  # those who work at home are away for now
		e._s["commanders"].erase(id)
	var army: Dictionary = {"aegis_walker": 10, "breacher_titan": 1}
	var hits := func(commander: String, where: String, unit: int, what: String) -> int: return e._attack_stacks("home", army, commander, 0, false, true, where)[unit][what]
	var plain: int = hits.call("", "", 0, "attack_x100")
	expect.call([hits.call("undertow", "", 0, "attack_x100"), hits.call("undertow", "ambush", 0, "attack_x100"), hits.call("knell", "ambush", 0, "attack_x100")], [plain, plain * 10800 / 10000, plain], "Undertow hits harder on the road only")
	expect.call([hits.call("millstone", "", 1, "attack_x100"), hits.call("millstone", "", 1, "siege_bp"), hits.call("millstone", "", 0, "attack_x100"), hits.call("millstone", "", 0, "siege_bp")],
		[hits.call("", "", 1, "attack_x100") * 10800 / 10000, hits.call("", "", 1, "siege_bp"), plain, hits.call("", "", 0, "siege_bp") * 10800 / 10000], "Millstone: the Breacher in every fight, the others against walls and towers")

	var far: Array = [int(e._spot("home")[0]) + 12, int(e._spot("home")[1])]
	var slow: int = e._travel_s("home", "camp", e._spot("home"), far, army, 2400)
	var fast: int = e._travel_s("home", "camp", e._spot("home"), far, army, 2400, "hark")
	expect.call([fast < slow, fast * 116 >= slow * 98], [true, true], "Hark is there sooner, by no more than it says")

	var load: int = e._carry_of(army, 8, "home")
	expect.call([e._led_carry(army, "home", "tally", "gather"), e._led_carry(army, "home", "tally", "loot"), e._led_carry(army, "home", "latch", "loot"), e._led_carry(army, rival, "latch", "loot")],
		[load * 11600 / 10000, load, load * 11600 / 10000, e._carry_of(army, e._owner_level(rival), rival)], "Tally carries more from a deposit, Latch from a base")
	expect.call(e.preview("gather", _site(e, "deposit")["id"], army, "tally")["carry"], load * 11600 / 10000, "and the screen that sends them says so")
	expect.call([e._lives_bp("home", 5000, "suture"), e._lives_bp("home", 5000), e._lives_bp("home", 9900, "suture"), e._lives_bp(rival, 5000, "suture") < 5800], [5800, 5000, 10000, true], "Suture saves 8 more of 100")

	var stands := func(commander: String, order: String) -> int: return e._led_stand({"owner": "home", "phase": "busy", "order": order, "commander": commander})
	expect.call([stands.call("cairn", "camp"), stands.call("cairn", "gather"), stands.call("cairn", "reinforce"), stands.call("quorum", "reinforce"), stands.call("quorum", "camp"), stands.call("bastion", "camp"), e._led_stand(null)],
		[800, 800, 0, 800, 0, 0, 0], "Cairn holds ground, Quorum stands by the guild")

	var before: Dictionary = {"towers": e._stand("home", "towers"), "walls": e._walls_bp("home"), "build": e._seconds_of("barracks", 9), "study": e.Lab._seconds(e, 3), "guard": e._stand("home", "garrison")}
	for id: String in ["keystone", "knell", "loom"]:
		e._s["commanders"][id] = {"level": 15, "xp": 0}
	expect.call([e._stand("home", "towers"), e._walls_bp("home"), e._stand("home", "garrison"), e._stand(rival, "towers")], [int(before["towers"]) + 800, int(before["walls"]) + 800, before["guard"], e._stand(rival, "towers", 0)], "Keystone: towers and walls, not the troops")
	expect.call([e._seconds_of("barracks", 9), e.Lab._seconds(e, 3)], [int(before["build"]) * 9200 / 10000, int(before["study"]) * 9200 / 10000], "Loom: building and research")
	expect.call([e.Rift.at_home(e, "home", "chorus"), e.Rift.at_home(e, rival, "chorus")], [800, 0], "Knell helps against an invasion")
	expect.call(e.send("camp", e.WorldMap._near(e, e._spot("home"), 2, 5), {"aegis_walker": 1}, "keystone"), "", "she can lead a march")
	expect.call([e._stand("home", "towers"), e._seconds_of("barracks", 9)], [before["towers"], int(before["build"]) * 9200 / 10000], "and then the base is on its own")


## A rival nearby, developed enough to touch the player, who does nothing by itself.
static func _raider(e: RefCounted, army: Dictionary) -> String:
	_quiet(e)
	e._s["protected_until"] = NOW
	var id: String = _site(e, "rival")["id"]
	e._site(id)["level"] = e.nexus()
	e._site(id)["units"] = army
	return id


## Marches are met on their way: the player's by rivals, and theirs by the player.
static func _field(expect: Callable) -> void:
	var e: RefCounted = _grown(6)
	var id: String = _raider(e, {})
	e._s["units"]["aegis_walker"]["home"] = 26
	e._depart(id, "attack", e._spot("home"), "home", {"aegis_walker": 10})
	var raid: Dictionary = e.marches()[0]
	expect.call([raid["to_march"], raid["with"], raid["at_stake"]], ["", "", {}], "a raid on the base has no other target")
	var look: Dictionary = e.preview("ambush", raid["id"], {"aegis_walker": 16})
	expect.call([look["blocked"], look["seconds"] > 0, look["path"].size() > 1], ["", true, true], "it can be met on the way")
	expect.call([e.preview("ambush", "m_none", {"aegis_walker": 16})["blocked"], e.preview("ambush", raid["id"], {})["blocked"]], ["bad_target", "empty_army"], "not without a march or an army")
	expect.call(e.send("ambush", raid["id"], {"aegis_walker": 16}), "", "and the player goes")
	expect.call(e.marches()[1]["to_march"], raid["id"], "the march says whom it's after")
	e.advance(e.clock() + int(look["seconds"]))
	var report: Dictionary = e.reports()[0]
	expect.call([report["site_kind"], report["won"], report["attacking"], e.marches().filter(func(march: Dictionary) -> bool: return march["hostile"]).size()], ["march", true, true, 0], "beaten on the way, the raid turns home")
	e.advance(int(raid["arrives"]) + 1)
	expect.call(e.reports().filter(func(row: Dictionary) -> bool: return row["kind"] == "battle").size(), 1, "and never lands")

	# Too late to meet one that's nearly here.
	e._depart(id, "attack", e._spot("home"), "home", {"aegis_walker": 10})
	raid = e.marches().filter(func(march: Dictionary) -> bool: return march["hostile"])[0]
	e.advance(int(raid["arrives"]) - 1)
	expect.call(e.preview("ambush", raid["id"], {"aegis_walker": 5})["blocked"], "too_late", "one second is too late")

	# A loaded march is met by a rival: most of its cargo goes, unless it's recalled or reinforced.
	for recalled: bool in [false, true]:
		e = _grown(6)
		id = _raider(e, {"aegis_walker": 20})
		var mine: Dictionary = e._depart("home", "attack", e._spot(id), id, {"aegis_walker": 2})
		mine["load"] = {"alloy": 1000}
		var met: Dictionary = e.Field.meeting(e, id, mine, {"aegis_walker": 20})
		e._ambush(id, mine, {"aegis_walker": 20}, "", met)
		var threat: Dictionary = e.marches().filter(func(march: Dictionary) -> bool: return march["hostile"])[0]
		expect.call([threat["to_march"], threat["at_stake"]], [mine["id"], {"alloy": 600, "energy": 0, "glass": 0, "troops": 6, "site": false}], "what's at stake")
		if recalled:
			e.recall(mine["id"])
		e.advance(int(met["at"]))
		if recalled:
			expect.call(e.reports(), [], "turned round, they never meet")
		else:
			expect.call([e.reports()[0]["won"], e.reports()[0]["attacking"], e.reports()[0]["loot"]], [false, false, {"alloy": 600}], "lost with most of the cargo")

	# Our own camp can be reinforced; when it's packed up, the helpers go home too.
	e = _grown(6)
	_quiet(e)
	e._s["units"]["aegis_walker"]["home"] = 10
	var home: Array = e._spot("home")
	var tile: Array = []
	for dx in range(2, 7):
		if tile.is_empty() and e.preview("camp", [home[0] + dx, home[1]], {"aegis_walker": 5})["blocked"] == "":
			tile = [home[0] + dx, home[1]]
	e.send("camp", tile, {"aegis_walker": 5})
	e.advance(int(e.marches()[0]["arrives"]))
	var camp: String = e.marches()[0]["to_site"]
	expect.call(e.send("reinforce", camp, {"aegis_walker": 5}), "", "our camp takes reinforcements")
	e.advance(int(e.marches()[1]["arrives"]))
	expect.call(e._defenders(camp).size(), 2, "both defend it")
	e.recall(e.marches()[0]["id"])
	expect.call(e.marches().map(func(march: Dictionary) -> String: return march["phase"]), ["back", "back"], "both come home")


## Two rivals of a guild raid together: one raid of the day, two marches that name each other and land one after the other.
static func _joint_raids(expect: Callable) -> void:
	var e: RefCounted = _grown(6)
	var id: String = _raider(e, {"aegis_walker": 16})
	var ally: String = ""
	for other: String in e._index.of_kind("rival"):
		if other != id and e._site(other)["guild"] == e._site(id)["guild"] and e._distance(e._spot(other), e._spot("home")) <= int(e._c["rivals"]["raid_tiles"]) * 100:
			ally = other
	expect.call(ally != "", true, "a rival of the same guild is near")
	if ally == "":
		return
	for unit: String in e._units:
		e._s["units"][unit]["home"] = 0
	e._site(ally)["units"] = {"aegis_walker": 16}
	e.Rivals._raid(e, [{"site": e._site(id), "army": {"aegis_walker": 13}}, {"site": e._site(ally), "army": {"aegis_walker": 13}}])
	var pair: Array = e.marches().filter(func(march: Dictionary) -> bool: return march["with"] != "")
	expect.call([pair.size(), pair[0]["with"], pair[1]["with"]], [2, pair[1]["id"], pair[0]["id"]], "they name each other")
	expect.call(int(pair[1]["arrives"]) - int(pair[0]["arrives"]), e._c["rivals"]["joint_gap_s"], "and land one after the other")
	e._c["fairness"]["fell_rest_s"] = 6 * HOUR
	e.advance(int(pair[1]["arrives"]))
	expect.call([e.reports().filter(func(row: Dictionary) -> bool: return row["kind"] == "battle").size(), e._march(pair[1]["id"])["phase"]], [1, "back"], "the first broke in, so its partner turns back")
	expect.call([e.status()["repairs_until"], e.Rivals._may_raid_player(e, e._site(id), id, e.clock())], [int(pair[0]["arrives"]) + 6 * HOUR, false], "and nobody new comes for six hours")
	e._s["fell_at"] = 0
	e._s["fell_away"] = 0
	e._s["integrity"] = 100
	e._s["units"]["bulwark_mech"]["home"] = 200
	var before: int = e._s["reports"].size()
	e.Rivals._raid(e, [{"site": e._site(id), "army": {"aegis_walker": 1}}, {"site": e._site(ally), "army": {"aegis_walker": 1}}])
	e.advance(int(e.marches().filter(func(march: Dictionary) -> bool: return march["with"] != "" and march["phase"] == "out")[-1]["arrives"]))
	expect.call(e._s["reports"].size() - before, 2, "after a first that failed, the second fights too")


## A wreck opens in two places after a notice, pays more the longer it's held, and closes.
static func _wrecks(expect: Callable) -> void:
	var e: RefCounted = _grown(6)
	_quiet(e)
	e._c["wrecks"]["contest_bp"] = 0
	e._c["prowl"]["site_bp"] = 0
	e._c["prowl"]["march_bp"] = 0
	e._s["units"]["aegis_walker"]["home"] = 40
	e._s["wrecks"] = {"next_at": NOW + 60, "waits": 0}
	e.Invasion.acted(e)
	expect.call(_kinds(e.advance(NOW + 60)).count("wreck_down"), 2, "two pieces come down")
	var hull: Dictionary = _site(e, "wreck")
	expect.call([hull["piece"], hull["owner"], int(hull["opens_at"]) - e.clock()], ["hull", "", e._c["wrecks"]["notice_s"]], "the hull, not open yet")
	expect.call(e.preview("attack", hull["id"], {"aegis_walker": 16})["blocked"], "not_open", "nobody gets in early")
	expect.call(_kinds(e.advance(int(hull["opens_at"]))).count("wreck_open"), 2, "both open")
	expect.call(e.restore(JSON.parse_string(JSON.stringify(e.save())), e.clock()), "", "saved while open")
	e._site(hull["id"])["units"] = {}
	e._s["units"]["aegis_walker"]["home"] = 20
	expect.call(e.send("attack", hull["id"], {"aegis_walker": 16}), "", "our army goes")
	e.advance(int(e.marches()[0]["arrives"]))
	expect.call(_site(e, "wreck")["owner"], "home", "and holds it")
	var from: int = e.clock()
	e.advance(from + 1200)
	var early: int = _site(e, "wreck")["stripped"]["alloy"]
	e.advance(from + 2400)
	var later: int = _site(e, "wreck")["stripped"]["alloy"]
	expect.call([early > 0, later >= early * 39 / 10 or later == e._carry_of({"aegis_walker": 16}, 6, "home")], [true, true], "twice the time pays four times as much, up to the carry")
	e.recall(e.marches()[0]["id"])
	expect.call([e.marches()[0]["load"].get("alloy", 0) > 0, _site(e, "wreck")["owner"]], [true, ""], "it leaves with what it has, and the piece is free")
	e.advance(int(hull["closes_at"]))
	expect.call(e.world()["sites"].filter(func(site: Dictionary) -> bool: return site["kind"] == "wreck"), [], "closed and gone")

	# A rival who takes it takes most of what was stripped.
	e = _grown(6)
	_quiet(e)
	e._c["wrecks"]["contest_bp"] = 0
	e._s["protected_until"] = NOW
	e._s["wrecks"] = {"next_at": NOW + 60, "waits": 0}
	e.Invasion.acted(e)
	e.advance(NOW + 60)
	hull = _site(e, "wreck")
	e.advance(int(hull["opens_at"]))
	e._site(hull["id"])["units"] = {}
	e._s["units"]["aegis_walker"]["home"] = 5
	e.send("attack", hull["id"], {"aegis_walker": 5})
	e.advance(int(e.marches()[0]["arrives"]) + 1800)
	var id: String = _site(e, "rival")["id"]
	e._site(id)["level"] = 6
	e._depart(id, "attack", e._spot(hull["id"]), hull["id"], {"aegis_walker": 20}, "", {"arrives": e.clock() + 60})
	var threat: Dictionary = e.marches().filter(func(march: Dictionary) -> bool: return march["hostile"])[0]
	expect.call([int(threat["at_stake"]["alloy"]) > 0, threat["at_stake"]["site"]], [true, true], "the threat says what it would take")
	e.advance(e.clock() + 60)
	expect.call([e.reports()[0]["loot"].get("alloy", 0), _site(e, "wreck")["owner"]], [threat["at_stake"]["alloy"], id], "and takes just that, and the piece")

	# None comes down while the player is away, and one does soon after they're back.
	e = _grown(6)
	_quiet(e)
	expect.call(_kinds(e.advance(NOW + 3 * DAY)).has("wreck_down"), false, "none for nobody")
	e.recall("")  # anything they do
	expect.call(_kinds(e.advance(e.clock() + int(e._c["wrecks"]["back_s"]))).has("wreck_down"), true, "one for who's back")


## A rival's gathering team that our scout saw can be met on its way home.
static func _convoys(expect: Callable) -> void:
	var e: RefCounted = _grown(6)
	var id: String = _raider(e, {})
	e._s["units"]["aegis_walker"]["home"] = 26
	var march: Dictionary = e._depart(id, "gather", e._spot(id), "", {"aegis_walker": 3})
	march["load"] = {"alloy": 500}
	march["phase"] = "back"
	march["to"] = e._spot(id)
	march["path"] = [e._spot("home").map(func(at: int) -> int: return at * 1000), e._spot(id).map(func(at: int) -> int: return at * 1000)]
	march["arrives"] = e.clock() + 3600
	e._index.march(march["id"])
	expect.call(e.preview("ambush", march["id"], {"aegis_walker": 16})["blocked"], "bad_target", "nobody knows what an unseen march has")
	march["seen"] = 1
	expect.call(e.marches()[0]["load"], {"alloy": 500}, "seen while it gathered, its load is known")
	expect.call(e.send("ambush", march["id"], {"aegis_walker": 16}), "", "so we go")
	e.advance(int(e.marches()[1]["arrives"]))
	expect.call([e.reports()[0]["won"], e.reports()[0]["loot"]], [true, {"alloy": 300}], "and take most of it")


## Four branches of three, one queue without a builder, and bonuses where they count.
static func _lab(expect: Callable) -> void:
	var e: RefCounted = _grown(6)
	_quiet(e)
	expect.call([e.lab()["nodes"].size(), e.research("walls"), e.research("tea")], [12, "locked", "unknown"], "no research without a lab")
	e._s["buildings"].append({"id": "b_lab", "type": "research_lab", "level": 2, "slot": 17, "held": 0, "starts": 0, "ends": 0})
	for resource: String in e.RAIDED:
		e._s["res"][resource] = 400000 * HOUR
	var before: Dictionary = {"attack": e._attack_stacks("home", {"aegis_walker": 1}, "", 0, false)[0]["attack_x100"], "make": e._per_hour("alloy"), "store": e._store("alloy"), "carry": e._carry_of({"aegis_walker": 66}, 6, "home"), "build": e._seconds_of("barracks", 6)}
	var alloy: int = e.resources()["alloy"]["amount"]
	expect.call([e.research("production"), e.research("walls"), alloy - int(e.resources()["alloy"]["amount"])], ["", "queue_busy", 1267], "one at a time, for a price")
	expect.call(e.restore(JSON.parse_string(JSON.stringify(e.save())), e.clock()), "", "saved with the queue running")
	var events: Array = e.advance(int(e.lab()["ends"]))
	expect.call([_kinds(events).has("researched"), e.lab()["ends"], e.research("production")], [true, 0, "lab_level"], "done, and the next level needs a better lab")
	for node: Dictionary in e.lab()["nodes"]:
		e._s["lab"]["levels"][node["id"]] = 5
	expect.call([(e._per_hour("alloy") * 100 + 99) / int(before["make"]), (e._store("alloy") * 100 + 99) / int(before["store"]), (e._carry_of({"aegis_walker": 66}, 6, "home") * 100 + 99) / int(before["carry"])], [107, 107, 107], "8% each at level 5")
	expect.call([int(e._attack_stacks("home", {"aegis_walker": 1}, "", 0, false)[0]["attack_x100"]) > int(before["attack"]), e._seconds_of("barracks", 6) < int(before["build"]), e._stand("home", "towers"), e._lives_bp("home", 5000)], [true, true, 10750, 5750], "attack, build time, defense and the hospital's share")
	expect.call(e.Lab.bonus(e, _site(e, "rival")["id"], "towers") > 0, true, "rivals have research too")


## Honors for worthy fights only, fewer as the day goes on; ranks outside the pool; half stays after a season.
static func _veterans(expect: Callable) -> void:
	var e: RefCounted = _grown(6)
	_quiet(e)
	expect.call([e.veteran()["rank"], e.veteran()["next_cost"], e.veteran()["win_pays"], e.veteran()["pays_less_after"]], [0, 60, 50, 2], "a new soldier")
	var id: String = _site(e, "rival")["id"]
	var rival: Dictionary = e._site(id)
	rival["level"] = 6
	rival["units"] = {"aegis_walker": 9}
	e._s["units"]["bulwark_mech"]["home"] = 60
	e._s["units"]["aegis_walker"]["home"] = 40
	var whole: Dictionary = {"bulwark_mech": 6}
	expect.call(e.preview("attack", id, whole)["honors"], {}, "nobody knows before a scout has been there")
	rival["known"] = e._sight(id)
	expect.call(e.preview("attack", id, whole)["honors"], {"win": 50, "lose": 15}, "a worthy rival")
	expect.call(e.preview("attack", id, {"aegis_walker": 1})["honors"], {"win": 0, "lose": 0}, "not with a handful of soldiers")
	rival["level"] = 2
	expect.call(e.preview("attack", id, whole)["honors"], {"win": 0, "lose": 0}, "nor against a much smaller colony")
	rival["level"] = 6

	# The fights themselves
	expect.call(e.send("attack", id, whole), "", "off to war")
	e.advance(int(e.marches()[0]["arrives"]))
	var won: bool = e.reports()[0]["won"]
	expect.call([e.reports()[0]["honors"], e.veteran()["honors"]], [50, 50] if won else [0, 0], "the report says what it paid")
	e._s["marches"] = {}
	e._index.rebuild(e._s)
	var nest: String = _site(e, "nest")["id"]
	e._battle({"id": "m", "owner": "home", "to_site": nest, "army": {"bulwark_mech": 30}, "wounded": {}, "load": {}, "commander": "", "order": "attack", "phase": "out", "from": e._spot("home")}, e._site(nest), e.clock())
	expect.call(e.reports()[0]["honors"], 0, "the Chorus pays none")
	Empire.Veterans.start(e, e.clock())
	e._s["day"] = {"starts": e.clock(), "raids": 0, "hunts": 0}
	var paid: Array = range(8).map(func(_i: int) -> int: return e.Veterans.settle(e, true))
	expect.call([paid[1], paid[2], paid[4], paid[5]], [50, 25, 25, 12], "less as the day goes on, never nothing")
	expect.call([e.veteran()["rank"], e.veteran()["honors"], e.veteran()["earned"], _kinds(e.advance(e.clock())).count("rank_up")], [2, 61, 211, 2], "60 and 90 honors for two ranks")
	var plain: Dictionary = e._unit_stack("aegis_walker", 1, 10000, 10000, 6)
	var ours: Dictionary = e._attack_stacks("home", {"aegis_walker": 1}, "", 0, false)[0]
	expect.call([ours["attack_x100"], ours["hp_x100"]], [int(plain["attack_x100"]) * 10400 / 10000, int(plain["hp_x100"]) * 10400 / 10000], "2% a rank on attack and health")

	var weak: Array = e._attack_stacks("home", {"bulwark_mech": 12}, "", 0, false)
	for count: int in range(1, 13):  # an army that dies at the walls never reads as a win
		var towers: Array = []
		e._tower_stacks(6, e._towers_of(6, e._c["base_defense"]["order"]), 10000, towers)
		weak[0]["count"] = count
		var odds: int = e._odds(weak, towers)
		expect.call(odds > 10000, Fight.resolve(e._c["fight"], weak, towers)["won"], "odds above even mean a win, with %d" % count)

	# Losses, and the season
	for i in 20:
		e.Veterans.settle(e, false)
	expect.call([e.veteran()["rank"], e.veteran()["honors"]], [0, 0], "losses take ranks back")
	e._s["veteran"].merge({"rank": 7, "honors": 50, "floor": 7}, true)
	expect.call([e.Veterans.settle(e, false), e.Veterans.settle(e, false, false)], [-15, 0], "a lost round of a siege costs nothing")
	for i in 5:
		e.Veterans.settle(e, false)
	expect.call([e.veteran()["rank"], e.veteran()["honors"]], [7, 0], "but never below the season's start")
	e._s["veteran"]["rank"] = 25
	expect.call([e.Veterans.settle(e, true), e.veteran()["next_cost"], e.Veterans.strength(e, "home")], [0, 0, 15000], "the top is half as strong again")
	expect.call(e.restore(JSON.parse_string(JSON.stringify(e.save())), e.clock()), "", "saved")
	var usual: Array = []
	for day: int in [7, 14, 30, 60]:
		e._s["clock"] = int(e._s["veteran"]["since"]) + day * DAY - 1
		usual.append(e.Veterans.usual(e))
	expect.call(usual, [1, 4, 7, 8], "a rival's rank stays a little below a 4-hour player's")
	e._s["clock"] = int(e._s["veteran"]["since"])
	e.Veterans.step(e, int(e.veteran()["season_ends"]) - 1)
	expect.call(e.veteran()["rank"], 25, "a season isn't over early")
	e.Veterans.step(e, int(e.veteran()["season_ends"]))
	expect.call([e.veteran()["rank"], e.veteran()["season_floor"], e.veteran()["season_keeps"]], [12, 12, 6], "half stays")
	rival["temper"] = "raider"
	var bold: int = e.Veterans.of_rival(e, rival, 6)
	rival["temper"] = "turtle"
	expect.call([bold, e.Veterans.of_rival(e, rival, 6)], [8, 4], "the daring have more")
	var old: Dictionary = e.save()
	old.erase("veteran")
	expect.call([e.restore(old, e.clock()), e.veteran()["rank"], e.Veterans.usual(e)], ["", 0, 0], "a save from before starts with everyone new")


## Rivals belong to guilds of equal size and leave each other alone.
static func _guilds(expect: Callable) -> void:
	var e: RefCounted = _game()
	var all: Dictionary = e.Guilds.members(e)
	var sizes: Array = all.keys().filter(func(guild: String) -> bool: return guild != "ours").map(func(guild: String) -> int: return all[guild].size())
	expect.call([sizes.size(), sizes.min() >= sizes.max() - 1, e.guilds()[0]["id"]], [5, true, "ours"], "five guilds, equal in size, and ours")
	var one: Array = all["g1"]
	expect.call([e._attack_blocked(one[0], 5, one[1]), e._attack_blocked(one[0], 5, all["g2"][0])], ["guildmate", ""], "members don't attack each other")
	var old: Dictionary = e.save()
	for id: String in old["sites"]:
		old["sites"][id].erase("guild")
	old.erase("wars")
	expect.call(e.restore(old, NOW), "", "a save from before there were guilds")
	expect.call([e.Guilds.members(e), e.thrones().size()], [all, 2], "gets the same ones, and the wars")

	# A wall at our camp costs hours of production and holds until the camp is gone.
	e = _grown(6)
	_quiet(e)
	var home: Array = e._spot("home")
	var camp: Dictionary = e._depart("home", "camp", e.WorldMap._near(e, home, 2, 5), "", {"aegis_walker": 2})
	expect.call(e.fortify(camp["id"]), "bad_target", "no wall on the way")
	e.advance(int(camp["arrives"]))
	var before: int = e.resources()["alloy"]["amount"]
	var cost: int = e.fortify_cost(camp["id"])["cost"]["alloy"]
	expect.call([e.fortify(camp["id"]), before - int(e.resources()["alloy"]["amount"]), e.fortify_cost(camp["id"])["steps"]], ["", cost, 1], "one step")
	e._s["res"]["alloy"] = 1000000 * HOUR
	expect.call([e.fortify(camp["id"]), e.fortify(camp["id"]), e.fortify(camp["id"])], ["", "", "max_level"], "three at most")


## What we know of a march says how an ambush would go.
static func _ambush_odds(expect: Callable) -> void:
	var e: RefCounted = _grown(6)
	_quiet(e)
	e._s["units"]["aegis_walker"]["home"] = 40
	var rival: String = _site(e, "rival")["id"]
	var theirs: Dictionary = e._depart(rival, "attack", e._spot("home"), "home", {"aegis_walker": 10}, "", {"arrives": NOW + 2 * HOUR})
	for building: Dictionary in e._s["buildings"]:
		if building["type"] == "watchtower":
			building["level"] = 1
	expect.call(e.preview("ambush", theirs["id"], {"aegis_walker": 20})["odds_bp"], -1, "nobody knows what's coming")
	for building: Dictionary in e._s["buildings"]:
		if building["type"] == "watchtower":
			building["level"] = 6
	expect.call([e.preview("ambush", theirs["id"], {"aegis_walker": 26})["odds_bp"] > 10000, e.preview("ambush", theirs["id"], {"aegis_walker": 4})["odds_bp"] < 10000], [true, true], "a good Watchtower tells")


## In a line with guildmates, the report has the line's losses in its rows and ours apart.
static func _siege_report(expect: Callable) -> void:
	var e: RefCounted = _grown(12)
	_quiet(e)
	var war: Dictionary = e.Wars.of(e, "war_voice")
	war["state"] = "open"
	war["closes_at"] = NOW + HOUR
	war["next_at"] = NOW + HOUR
	war["cap"] = 4000
	war["left"] = 4000
	war["units_max"] = {"skimmer": 40}
	war["units"] = {"skimmer": 40}
	e._s["units"]["aegis_walker"]["home"] = 66
	var mate: String = _site(e, "guild")["id"]
	e._site(mate)["units"] = {"aegis_walker": 40}
	for who: Array in [["home", 20], [mate, 60]]:
		var march: Dictionary = e._depart(who[0], "siege", e._spot("war_voice"), "war_voice", {"aegis_walker": who[1]})
		march["phase"] = "busy"
		e._index.march(march["id"])
	for i in 2:
		e.Wars._round(e, "war_voice", war, NOW)
	var report: Dictionary = e.reports()[0]
	var row: Dictionary = report["sides"]["you"]["aegis_walker"]
	var own: Array = [int(report["own"]["lost"].get("aegis_walker", 0)), int(report["own"]["wounded"].get("aegis_walker", 0))]
	expect.call([row["sent"], own[0] + own[1] > 0, int(row["wounded"]) > own[1], int(row["lost"]) - int(row["wounded"]) > own[0], own[0] + own[1] <= 20], [80, true, true, true, true], "whole line in the rows, ours apart")


## A throne falls after three windows at the soonest, to the guild that did the most, and is harder to keep each time.
static func _wars(expect: Callable) -> void:
	var e: RefCounted = _grown(12)
	_quiet(e)
	e._c["wars"]["eager_bp"] = 0
	e._c["wars"]["wall_per_supply_x10"] = 14
	e._c["wars"]["least_guilds"] = 0
	e._s["protected_until"] = NOW
	var war: Dictionary = e.Wars.of(e, "war_voice")
	expect.call([e.send("siege", "war_voice", {"aegis_walker": 1}), e.thrones()[0]["gates"].size()], ["sealed", 4], "sealed, with four gates")
	var gate: String = e.thrones()[0]["gates"][0]
	var opens: int = war["opens_at"]
	e._s["next_spawn"] = opens + 100 * DAY
	expect.call(_kinds(e.advance(opens - DAY)).has("war_announced"), true, "announced a day before")
	expect.call(e.war_work("war_voice"), "", "alloy for rams")
	expect.call(e.thrones()[0]["points"], 10, "counts for the war")
	e.advance(opens - 60)
	e._s["units"]["aegis_walker"]["home"] = 133
	expect.call(e.send("siege", "war_voice", {"aegis_walker": 10}), "no_gate", "not without a gate")
	var hold: Dictionary = e._depart("home", "attack", e._spot(gate), gate, {"aegis_walker": 1})
	hold["order"] = "hold"
	hold["phase"] = "busy"
	hold["ends"] = opens + 30 * DAY
	e._index.march(hold["id"])
	war["units"] = {}
	war["units_max"] = {"skimmer": 0}
	expect.call(e.send("siege", "war_voice", {"aegis_walker": 16}), "", "with one we go")
	var line: Dictionary = e.marches()[-1]
	var windows: int = 0
	var taken: Array = []
	for day in 3:
		e._s["marches"].erase(line["id"])
		e._index.march(line["id"])
		e._s["units"]["aegis_walker"]["home"] = 133
		var mine: Dictionary = e._depart("home", "siege", e._spot("war_voice"), "war_voice", {"aegis_walker": 266}, "", {"arrives": opens + day * DAY + 1})
		line = mine
		windows += 1
		var events: Array = e.advance(opens + day * DAY + 60)
		e._index.marches_to("war_voice").map(func(march: Dictionary) -> void: march["sent"] = 1)
		expect.call(e.status()["war_truce"], false, "one squad in the line is no truce")
		mine["sent"] = 400
		expect.call([e.status()["war_truce"], e.Rivals._may_raid_player(e, _site(e, "rival"), _site(e, "rival")["id"], e.clock())], [true, false], "nobody raids a base whose troops are in the line")
		events += e.advance(opens + day * DAY + 3 * HOUR)
		taken += events.filter(func(event: Dictionary) -> bool: return event["kind"] == "throne_taken")
		expect.call(taken.size(), 1 if day == 2 else 0, "window %d" % (day + 1))
		if day == 0:
			expect.call([e.thrones()[0]["wall"], e.thrones()[0]["window_left"], e.reports()[0]["site_kind"], e.reports()[0]["rounds"] > 0], [6000, 4000, "citadel", true], "no more than 40% in a window")
	expect.call([e.reports()[0]["kind"], e.reports()[0]["ruler"], int(e.reports()[0]["yours"]) >= 9999], ["war", "ours", true], "one report for the whole war")
	expect.call([taken[0]["by"], e.thrones()[0]["ruler"], e.thrones()[0]["state"], e.guilds()[0]["throne"]], ["ours", "ours", "quiet", "war_voice"], "ours")
	expect.call([e.Wars.voice(e, "home", "attack_bp"), e.Wars.voice(e, _site(e, "guild")["id"], "attack_bp"), e.Wars.voice(e, _site(e, "rival")["id"], "attack_bp")], [1000, 1000, 0], "the voice is the whole guild's")
	expect.call(e.Wars.siege_blocked(e, "home", "ward_voice") in ["sealed", "rules_one"], true, "one throne at most")
	e.recall(line["id"])
	e.advance(e.clock() + 2 * HOUR)
	expect.call(e.send("reinforce", "war_voice", {"aegis_walker": 10}), "", "we garrison it")
	expect.call(e.restore(JSON.parse_string(JSON.stringify(e.save())), e.clock()), "", "saved while we rule")

	# A war nobody comes to: the wall is lower next time, the garrison dearer, and the voice fades.
	war = e.Wars.of(e, "war_voice")
	e.advance(int(war["opens_at"]) + 2 * DAY + 3 * HOUR)
	var now: Dictionary = e.thrones()[0]
	expect.call([now["ruler"], now["reign"], now["wall_max"], now["voice_bp"], e.Wars.upkeep_bp(e, "war_voice")], ["ours", 1, 9000, 8000, 1250], "harder to keep, never easier")
	for i in 6:
		war["reign"] = i + 1
		expect.call(e.Wars._wall_max(e, war) >= 5000 and e.Wars.upkeep_bp(e, "war_voice") <= 2000, true, "but only down to a floor")

	# The computer's guilds go for a throne by themselves, after gates of their own.
	e = _game(4)
	for id: String in e._index.of_kind("rival"):
		e._s["sites"][id]["level"] = 12
	e._s["started"] = NOW - 40 * DAY
	e.Wars.start(e)
	e.advance(int(e.Wars.of(e, "war_voice")["opens_at"]) + 2 * HOUR)
	var sides: Array = e.thrones()[0]["sides"]
	expect.call([sides.size() >= 2, sides.any(func(side: Dictionary) -> bool: return int(side["damage"]) > 0)], [true, true], "guilds lay siege without the player")


## One goal at a time, picked by the player; the next is there at once and asks for more.
static func _goals(expect: Callable) -> void:
	var e: RefCounted = _grown(3)
	expect.call(e.pick_goal("hunt"), "locked", "not for beginners")
	e = _grown(6)
	_quiet(e)
	expect.call([e.pick_goal("dance"), e.pick_goal("hold"), e.pick_goal("hold")], ["unknown", "", "already_on"], "picking")
	var goal: Dictionary = e.guild_goal()
	e.Goals.count(e, "hunt", 5, "home")
	expect.call(e.guild_goal()["done"], 0, "only what the goal asks for counts")
	var before: int = e.speedups()["seconds"]
	e.Goals.count(e, "hold", 10, "guild1")
	e.Goals.count(e, "hold", 5, "home")
	expect.call([e.guild_goal()["done"], e.guild_goal()["yours"]], [15, 5], "our part of it")
	e.Goals.count(e, "hold", int(goal["need"]), "home")
	var events: Array = e.advance(e.clock())
	expect.call(events[0]["yours"], int(goal["need"]) - 10, "all but what a guildmate did")
	expect.call([_kinds(events), e.guild_goal()["id"], int(e.speedups()["seconds"]) > before], [["goal_done"], "", true], "done and paid")
	e.pick_goal("hold")
	expect.call(e.guild_goal()["need"], int(goal["need"]) * 3 / 2, "the next asks for half as much again")
	e.advance(e.clock() + DAY)
	expect.call(e.guild_goal()["options"][2]["need"], goal["need"], "until a day has passed")


## Rivals know only what their scouts saw, bring counters to it, and fight over ground. The guild answers a call.
static func _rivals(expect: Callable) -> void:
	var e: RefCounted = _grown(5)
	_quiet(e)
	e._s["protected_until"] = NOW
	var id: String = _site(e, "rival")["id"]
	var rival: Dictionary = e._site(id)
	rival["level"] = 5
	for id_or_unit: String in e._units:
		e._s["units"][id_or_unit]["home"] = 0
	e._s["units"]["aegis_walker"]["home"] = 20
	expect.call(e.Rivals._raid_plan(e, rival), [], "a rival that never scouted doesn't dare")
	rival["plan"] = "scout"
	rival["units"] = {"aegis_walker": 5}
	rival["res"] = {"alloy": 9000 * HOUR, "energy": 9000 * HOUR}
	e._depart(id, "scout", e._spot("home"), "home", {})
	e.advance(int(e.marches()[0]["arrives"]))
	expect.call([rival["saw"]["army"], e.reports()[0]["kind"]], [{"aegis_walker": 20}, "scouted_by"], "it saw our Walkers, and we know")
	e._s["units"]["aegis_walker"]["home"] = 0
	e._s["units"]["hornet_gunship"]["home"] = 15
	var stock: int = rival["res"]["alloy"]
	e.advance(int(e.marches()[0]["arrives"]))
	expect.call([rival["units"].has("bulwark_mech"), int(rival["res"]["alloy"]) >= stock, rival["plan"]], [true, true, "attack"], "it trains Bulwarks against Troopers, not knowing we changed")
	expect.call(int(rival["next_act"]) - e.clock() > 60, true, "and waits for their training")

	# Odds come from the last report alone.
	e = _grown(5)
	_quiet(e)
	e._s["units"]["bulwark_mech"]["home"] = 8
	id = _site(e, "rival")["id"]
	rival = e._site(id)
	rival["units"] = {"aegis_walker": 8}
	var army: Dictionary = {"bulwark_mech": 8}
	expect.call([e.preview("attack", id, army)["odds_bp"], e.preview("camp", [1, 1], army)["odds_bp"]], [-1, -1], "no odds without a report")
	e.send("scout", id, {})
	e.advance(int(e.marches()[0]["arrives"]))
	var odds: int = e.preview("attack", id, army)["odds_bp"]
	expect.call(odds > 10000, true, "good odds")
	rival["units"] = {"hornet_gunship": 30}
	expect.call(e.preview("attack", id, army)["odds_bp"], odds, "new defenders don't show until scouted")
	expect.call(e.preview("attack", id, {})["odds_bp"], -1, "nor odds for nobody")
	rival["known"]["army"] = {"hornet_gunship": 30}
	expect.call(e.preview("attack", id, army)["odds_bp"] < 10000, true, "then they're bad")
	e.send("attack", id, army)
	e.advance(int(e.marches()[-1]["arrives"]))
	expect.call(e.reports()[0]["won"], false, "and the fight agrees")

	# A deposit changes hands: the winner works it.
	e = _grown(5)
	_quiet(e)
	var deposit: String = _site(e, "deposit")["id"]
	id = _site(e, "rival")["id"]
	var gatherer: Dictionary = e._depart(id, "gather", e._spot(deposit), deposit, {"aegis_walker": 4})
	e.advance(int(gatherer["arrives"]) + 300)
	e._s["units"]["bulwark_mech"]["home"] = 8
	expect.call([_site(e, "deposit")["owner"], e.send("attack", deposit, {"bulwark_mech": 8})], [id, ""], "attacking a rival's team")
	e.advance(int(e.marches()[-1]["arrives"]))
	var ours: Dictionary = e.marches().filter(func(march: Dictionary) -> bool: return march["owner"] == "home")[0]
	expect.call([ours["phase"], ours["order"], _site(e, "deposit")["owner"]], ["busy", "gather", "home"], "we work it now")

	# Calling the guild
	e = _grown(5)
	_quiet(e)
	e._s["protected_until"] = NOW
	expect.call([e.call_help(), e.help()], ["no_attack", {"blocked": "no_attack", "coming": []}], "nothing to help against")
	id = _site(e, "rival")["id"]
	var attack: Dictionary = e._depart(id, "attack", e._spot("home"), "home", {"aegis_walker": 5})
	attack["arrives"] = NOW + 30
	expect.call(e.call_help(), "nobody_free", "too late for anyone")
	attack["arrives"] = NOW + 1000
	expect.call([e.call_help(), e.help()["coming"].size() > 0, e.call_help()], ["", true, "already_called"], "help is on its way")
	expect.call(_game().call_help(), "locked", "no Relay Hall yet")

	var boards: Array = e.ranking()["boards"]
	expect.call(boards.map(func(board: Dictionary) -> String: return board["id"]), ["power", "raids", "rift"], "three rankings")
	for board: Dictionary in boards:
		expect.call(board["rows"].size(), int(e._c["map"]["rivals"]) + int(e._c["map"]["guildmates"]) + 1, "everyone in them")
		for i in range(1, board["rows"].size()):
			expect.call(int(board["rows"][i]["score"]) <= int(board["rows"][i - 1]["score"]) and board["rows"][i]["rank"] == i + 1, true, "best first")

	# Wins pay less the more there are in a day, but never nothing.
	var pays: Array = []
	for i in 60:
		pays.append(e._taper("hunts"))
	expect.call([pays[0], pays[25], pays[59]], [10000, 5000, 2000], "hunting tapers")


## Random orders for two days: preview and send agree, reasons are known ones, nothing is ever negative, and nobody appears from nowhere.
static func _random_player(expect: Callable) -> void:
	for seed in 3:
		var e: RefCounted = _grown(3 + seed, 40 + seed)
		e._s["protected_until"] = NOW
		var rnd := RandomNumberGenerator.new()
		rnd.seed = 99 + seed
		var problems: Array = []
		var used: Dictionary = {}
		var now: int = NOW
		for i in 700:
			now += rnd.randi_range(0, 500)
			e.advance(now)
			var sites: Array = e.world()["sites"]
			var target: Variant = sites[rnd.randi_range(0, sites.size() - 1)]["id"] if rnd.randi_range(0, 3) > 0 else [rnd.randi_range(-1, 40), rnd.randi_range(-1, 40)]
			var army: Dictionary = {}
			for id: String in e._units:
				if rnd.randi_range(0, 2) == 0:
					army[id] = rnd.randi_range(0, 6)
			var said: String = ""
			match rnd.randi_range(0, 9):
				0, 1, 2, 3, 4:
					var order: String = Empire.ORDERS[rnd.randi_range(0, 4)]
					var commander: String = ["", "bastion", "tempest", "nobody"][rnd.randi_range(0, 3)]
					var expected: String = e.preview(order, target, army, commander)["blocked"]
					said = e.send(order, target, army, commander)
					if said != expected:
						problems.append("%s %s: preview %s, send %s" % [order, target, expected, said])
				5:
					var row: Dictionary = e.trainable()[rnd.randi_range(0, 3)]
					said = e.train(row["unit"], int(row["max"]))
					if (said == "") != (int(row["max"]) > 0 and row["blocked"] == ""):
						problems.append("train %s: %s but max %d, %s" % [row["unit"], said, row["max"], row["blocked"]])
				6:
					var building: Dictionary = e.buildings()[rnd.randi_range(0, e.buildings().size() - 1)]
					said = e.upgrade(building["id"]) if rnd.randi_range(0, 1) == 0 else e.collect(building["id"])
				7:
					said = e.recall(e.marches()[rnd.randi_range(0, e.marches().size() - 1)]["id"]) if not e.marches().is_empty() else ""
				8:
					said = e.shelter(army) if rnd.randi_range(0, 1) == 0 else e.unshelter()
				9:
					said = e.heal() if rnd.randi_range(0, 1) == 0 else e.set_boost(["war_note", "ward_note", ""][rnd.randi_range(0, 2)])
			used[said] = true
			if said != "" and not Empire.REASONS.has(said):
				problems.append("unlisted reason %s" % said)
			var problem: String = _wrong(e)
			if problem != "":
				problems.append("step %d: %s" % [i, problem])
				break
		expect.call(problems.slice(0, 3), [], "random player %d" % seed)
		expect.call(used.size() > 12, true, "random player %d met many reasons" % seed)


static func _wrong(e: RefCounted) -> String:
	for id: String in e.RESOURCES:
		var row: Dictionary = e.resources()[id]
		if int(e._s["res"][id]) < 0 or int(row["amount"]) > int(row["cap"]):
			return "%s %s" % [id, row]
	for id: String in e._s["units"]:
		for key: String in e._s["units"][id]:
			if int(e._s["units"][id][key]) < 0:
				return "%s %s below 0" % [id, key]
	if int(e.hospital()["wounded"]) > int(e.hospital()["beds"]):
		return "more wounded than beds"
	if int(e.march_slots()["used"]) > int(e.march_slots()["max"]):
		return "too many marches"
	if e._army_supply() > maxi(e._army_limit(), 200):
		return "army of %d" % e._army_supply()
	for march: Dictionary in e._s["marches"].values():
		if int(march["arrives"]) < int(march["departs"]) or (march["phase"] == "busy" and march["to_site"] != "" and not e._s["sites"].has(march["to_site"])):
			return "march %s" % march
		for id: String in march["army"]:
			if int(march["army"][id]) <= 0:
				return "march with %s" % march["army"]
	for id: String in e._s["sites"]:
		if e._s["sites"][id]["kind"] == "camp" and e._holder(id).is_empty():
			return "an empty camp"
		if e._s["sites"][id]["kind"] == "deposit" and int(e._s["sites"][id]["amount"]) < 0:
			return "a deposit below 0"
	return ""


static func _world_roads(expect: Callable) -> void:
	for seed in 4:
		var e: RefCounted = _game(seed)
		var world: Dictionary = e.world()
		var home: Array = e._spot("home")
		var problems: Array = []
		var bases: Array = []
		for site: Dictionary in world["sites"]:
			var at: Array = [site["x"], site["y"]]
			if site["kind"] != "citadel" and not e.Roads.is_ground(e, at):
				problems.append("%s isn't on ground" % site["id"])
			if e.Roads.way(e, home, at, []).is_empty():
				problems.append("no way to %s" % site["id"])
			if site["kind"] == "camp":
				continue
			var base: bool = e.WorldMap.BASES.has(site["kind"])
			for other: Array in bases:
				if maxi(absi(other[0] - at[0]), absi(other[1] - at[1])) < int(e._c["map"]["base_apart_tiles" if base and other[2] else ("base_clear_tiles" if base or other[2] else "clear_tiles")]):
					problems.append("%s crowds %s" % [site["id"], other])
			bases.append([at[0], at[1], base])
		expect.call(problems, [], "map %d: on ground, apart and within reach" % seed)
		var ways: Array = ["war_voice", "ward_voice"].map(func(id: String) -> int: return e.Roads.way(e, home, e._spot(id), [])["length"])
		expect.call(absi(ways[0] - ways[1]) <= 20, true, "map %d: both citadels equally far, %s" % [seed, ways])
	var e: RefCounted = _game()
	_quiet(e)
	expect.call(e.send("attack", "war_voice", {"aegis_walker": 1}), "sealed", "the citadels are sealed")
	expect.call(e.send("camp", [1, 1], {"aegis_walker": 1}), "no_ground", "no land out there")
	var all: Array = e.world()["sites"].map(func(site: Dictionary) -> String: return site["id"])
	var parts: Array = []
	for x in range(0, 240, 60):
		for y in range(0, 240, 60):
			parts.append_array(e.world([x, y, 60, 60])["sites"].map(func(site: Dictionary) -> String: return site["id"]))
	all.sort()
	parts.sort()
	expect.call(parts == all, true, "sixteen areas make the whole map")

	# Every step of a way stays on land or on a bridge, whichever way the march goes.
	var canyon: Dictionary = e._c["map"]["canyons"][0]
	var from: Array = e._spot("home")
	var across: Array = [60, 120]
	var way: Dictionary = e.Roads.way(e, from, across, [])
	var wet: int = 0
	for i in 201:
		var at: Array = e.Roads.along(way["path"], i, 200)
		var tile: Array = [int(at[0]) / 1000, int(at[1]) / 1000]
		var on_bridge: bool = e.world()["bridges"].any(func(bridge: Dictionary) -> bool: return e._distance([bridge["x"], bridge["y"]], tile) <= 400)
		wet += 1 if not e.Roads.is_ground(e, tile, 0) and not on_bridge else 0
	expect.call(wet, 0, "marches cross only at bridges")
	expect.call(int(way["length"]) > e._distance(from, across), true, "so the way is longer than a straight line")

	# A camp of someone else's on the bridge sends everyone another way.
	var bridge: Dictionary = {}
	for one: Dictionary in e.world()["bridges"]:
		if bridge.is_empty() or e._distance(from, [one["x"], one["y"]]) < e._distance(from, [bridge["x"], bridge["y"]]):
			bridge = one
	var place: Array = [bridge["x"], bridge["y"]]
	var beyond: Array = e.WorldMap._near(e, [int(canyon["x"]), place[1] + (6 if int(place[1]) < int(canyon["y"]) else -6)], 0, 2)
	var before: int = e.preview("camp", beyond, {"aegis_walker": 1})["seconds"]
	var rival: String = _site(e, "rival")["id"]
	e._depart(rival, "camp", place, "", {"aegis_walker": 1})
	e.advance(int(e.marches()[0]["arrives"]))
	expect.call(e.world()["bridges"].filter(func(one: Dictionary) -> bool: return one["owner"] == rival).size(), 1, "a rival holds the bridge")
	var after: Dictionary = e.preview("camp", beyond, {"aegis_walker": 1})
	expect.call([after["blocked"], int(after["seconds"]) > before], ["", true], "the long way round")
	expect.call(e.preview("camp", place, {"aegis_walker": 1})["blocked"], "tile_taken", "the camp is in the way")
	expect.call(e.preview("attack", e._site_at(place), {"aegis_walker": 1})["blocked"], "", "and can be attacked")


## Whoever holds a throne's gate when its war is announced holds it through all three windows; the end is said an hour before.
static func _gate_garrisons(expect: Callable) -> void:
	var e: RefCounted = _game(5)
	_quiet(e)
	e._c["wars"]["eager_bp"] = 0
	e._c["wars"]["least_guilds"] = 0
	var war: Dictionary = e.Wars.of(e, "war_voice")
	var opens: int = war["opens_at"]
	e._s["next_spawn"] = opens + 100 * DAY
	var held: Dictionary = {}
	for owner: String in ["home", _site(e, "rival")["id"]]:
		var gate: String = e.Wars.gates(e, "war_voice")[held.size()]
		e._site(gate)["units"] = {}
		var march: Dictionary = e._depart(owner, "attack", e._spot(gate), gate, {"aegis_walker": 1}, "", {"arrives": opens - DAY - 3 * HOUR})
		e._index.march(march["id"])
		held[owner] = gate
	e._site(held["home"])["owner"] = ""
	e.advance(opens - DAY - HOUR)
	var before: Dictionary = e._holder(held["home"])
	expect.call([before.get("owner", ""), before.get("ends", 0)], ["home", opens - 3 * HOUR], "a day at a gate, outside a war")
	var events: Array = []
	for day in 3:
		events += e.advance(opens + day * DAY + 2 * HOUR)
		expect.call(held.keys().map(func(owner: String) -> String: return e._holder(held[owner]).get("owner", "")), held.keys(), "both still hold in window %d" % (day + 1))
	expect.call(_kinds(events).has("gate_ending"), false, "and nobody is warned for nothing")
	expect.call(_world_row(e, held["home"])["leaves_at"], opens + 2 * DAY + 4 * HOUR, "the end is known")
	events = e.advance(opens + 2 * DAY + 3 * HOUR + 60)
	expect.call([_kinds(events).has("gate_ending"), e._holder(held["home"]).get("owner", "")], [true, "home"], "the war is over: an hour's warning")
	e.advance(opens + 2 * DAY + 4 * HOUR + 60)
	expect.call(held.keys().map(func(owner: String) -> String: return e._holder(held[owner]).get("owner", "")), ["", ""], "then they go home")


static func _world_row(e: RefCounted, id: String) -> Dictionary:
	return e.world()["sites"].filter(func(row: Dictionary) -> bool: return row["id"] == id)[0]


## Only who was attacked holds a grudge. After three hits it is sworn: said before the attack, and it brings more troops.
static func _enemies(expect: Callable) -> void:
	var e: RefCounted = _game(5)
	_quiet(e)
	e._s["protected_until"] = NOW
	e._c["fairness"]["raiders_from_bp"] = 10000
	e._s["invasion"]["acted_at"] = NOW
	var id: String = _site(e, "rival")["id"]
	expect.call([e._makes_enemy(id)["already"], e._makes_enemy(id)["sworn_after"], e._makes_enemy(_site(e, "guild")["id"])], [false, 3, {}], "attacking it makes an enemy")
	e._resent("home", id, NOW)
	expect.call(_world_row(e, id)["enemy_until"], 0, "its own attack doesn't")
	e._resent(id, "home", NOW)
	expect.call([_world_row(e, id)["enemy_until"], _world_row(e, id)["sworn"], e.Rivals._brings_bp(e, id)], [NOW + 3 * DAY, false, 10000], "an enemy for three days")
	e._resent(id, "home", NOW)
	e._resent(id, "home", NOW)
	expect.call([_world_row(e, id)["sworn"], e.Rivals._brings_bp(e, id) > 10000, e.preview("attack", id, {"aegis_walker": 1})["makes_enemy"]["sworn_after"]], [true, true, 0], "sworn after three")
	e._site(id)["level"] = e.nexus()
	expect.call([e._makes_enemy(id)["brings_supply"], e.Rivals.sworn_supply(e, id, 90)], [13, 17], "and more with every attack, up to a limit")
	for building: Dictionary in e._s["buildings"]:
		building["level"] += 1 if building["type"] == "command_nexus" else 0
	expect.call([e._makes_enemy(id)["brings_supply"], e.Rivals.sworn_supply(e, id, 90)], [13, 14], "a lower one for an enemy the player has outgrown")
	var brings: int = e.Rivals._brings_bp(e, id)
	e._s["clock"] = NOW + 2 * HOUR
	expect.call(e.Rivals._brings_bp(e, id) < brings, true, "but fewer against a base left alone")
	e._s["clock"] = NOW + 3 * DAY
	e._s["invasion"]["acted_at"] = NOW + 3 * DAY
	expect.call([_world_row(e, id)["sworn"], e.Rivals._brings_bp(e, id)], [false, 10000], "and it forgets")


static func _gates(expect: Callable) -> void:
	var e: RefCounted = _grown(10)
	_quiet(e)
	e._s["protected_until"] = 0
	var gate: String = _site(e, "gate")["id"]
	expect.call(e._index.count("gate"), 6, "six gates")
	e._site(gate)["units"] = {e._aliens.find_key("aegis_walker"): 60}
	var aliens: int = _sum_of(e._site(gate)["units"])
	e._s["units"]["bulwark_mech"]["home"] = 20
	expect.call(e.send("attack", gate, {"bulwark_mech": 8}), "", "a first attack")
	e.advance(int(e.marches()[0]["arrives"]))
	var left: int = _sum_of(e._site(gate)["units"])
	expect.call([e.reports()[0]["won"], left < aliens, left > 0], [false, true, true], "lost, but the dead stay dead")
	e._site(gate)["units"] = {e._site(gate)["units"].keys()[0]: 1}
	e.advance(e.clock() + 3 * HOUR)
	e._s["units"]["bulwark_mech"]["home"] = 20
	expect.call(e.send("attack", gate, {"bulwark_mech": 8}), "", "the last one")
	for i in 3:
		if e._holder(gate).is_empty():
			e.advance(e._next_moment())
	expect.call([e._holder(gate).get("owner", ""), e._gates_of("home")], ["home", 1], "ours")
	expect.call(e._gates_of(_site(e, "guild")["id"]), 1, "and the guild's")
	expect.call(e.preview("reinforce", gate, {"aegis_walker": 1})["blocked"], "", "it can be reinforced")
	var march: String = e._holder(gate)["id"]
	expect.call(e.recall(march), "", "giving it up")
	e.advance(e.clock() + 7 * HOUR)
	expect.call([e._gates_of("home"), _sum_of(e._site(gate)["units"]) > 1], [0, true], "the Chorus takes it back")


static func _speedups(expect: Callable) -> void:
	var e: RefCounted = _grown(3)
	_quiet(e)
	var id: String = e._s["buildings"][0]["id"]
	expect.call(e.speed_up("build", id, 60), "nothing_running", "no work to speed up")
	expect.call(e.upgrade(id), "", "work")
	expect.call(e.speed_up("build", id, 60), "no_speedups", "none earned")
	var monster: String = _site(e, "monster")["id"]
	e._site(monster)["units"] = {e._aliens.find_key("aegis_walker"): 1}
	e.send("attack", monster, {"bulwark_mech": 2})
	e.advance(int(e.marches()[0]["arrives"]))
	var won: int = e.speedups()["seconds"]
	expect.call([won, int(e.reports()[0]["speedup_s"])], [int(e._c["speedups"]["per_level_s"]["monster"]) * int(e._site(monster)["level"]), won], "a win earns some")
	var ends: int = e._building(id)["ends"]
	expect.call(e.speed_up("build", id, 30), "", "use half a minute")
	expect.call([int(e._building(id)["ends"]), int(e.speedups()["seconds"])], [ends - 30, won - 30], "taken off")
	e._s["speedup_s"] = 1000 * DAY
	expect.call(e.speed_up("build", id, 1000 * DAY), "", "all of it")
	expect.call([_kinds(e.advance(e.clock())), int(e.speedups()["seconds"]) > 0], [["built"], true], "done now, the rest is kept")


static func _invasions(expect: Callable) -> void:
	for ready: bool in [false, true]:
		var e: RefCounted = Empire.new()
		e.new_game({}, 5, NOW)
		e.advance(NOW + 1200)
		expect.call([e.invasion()["first"], e.invasion()["coming"]], [true, false], "none comes to someone who never played")
		e.collect(e.buildings()[1]["id"])
		expect.call(e.train("aegis_walker", 1), "", "something to do")
		var seen: Array = []
		while not e.invasion()["coming"]:
			seen = e.advance(e._next_moment())
		var coming: Dictionary = seen.filter(func(event: Dictionary) -> bool: return event["kind"] == "invasion_incoming")[0]
		expect.call([coming["first"], int(coming["arrives"]) - e.clock()], [true, int(e._c["invasions"]["first_march_s"])], "a countdown")
		expect.call([e.invasion()["blocked"], e.call_invasion(), e.marches().filter(func(march: Dictionary) -> bool: return march["hostile"])], ["attack_coming", "attack_coming", []], "one at a time, and no march")
		for unit: String in e._units:
			e._s["units"][unit]["home"] = 0
		e._s["units"]["aegis_walker"]["home"] = 20 if ready else 2
		var before: Dictionary = e.resources()["alloy"]
		var beds: int = e._beds()
		var events: Array = e.advance(e.invasion()["arrives"]).filter(func(event: Dictionary) -> bool: return event["kind"] == "invasion")
		var report: Dictionary = e.reports()[0]
		expect.call([events[0]["won"], events[0]["report"], report["won"], report["invasion"], report["site"]], [ready, report["id"], ready, true, "home"], "ready or not: %s" % ready)
		expect.call(report["loot"].is_empty(), not ready, "the reward is for winners")
		expect.call(int(e.resources()["alloy"]["amount"]) >= int(before["amount"]), true, "nothing is stolen")
		var squad: Dictionary = e._s["units"]["aegis_walker"]
		expect.call([int(squad["home"]) + int(squad["wounded"]), int(squad["wounded"]) <= beds, e.status()["integrity"]], [20 if ready else 2, true, 100], "nobody dies")
		expect.call(e.advance(e.clock() + 40 * 3600).filter(func(event: Dictionary) -> bool: return event["kind"] == "invasion"), [], "none while the player is away")
		expect.call([e.call_invasion(), e.invasion()["coming"], e.invasion()["first"]], ["", true, false], "the player can call one")
		for unit: String in e._units:
			e._s["units"][unit]["home"] = 0
		e._s["units"]["aegis_walker"]["home"] = 133
		e._s["res"] = {"alloy": 0, "energy": 0, "glass": 0}
		e._s["day"] = {"starts": e.clock(), "raids": 0, "hunts": int(e._c["taper"]["hunts_steps"][0])}
		var told: Dictionary = e.invasion()
		expect.call(int(told["reward"]["alloy"]) < int(e._c["invasions"]["reward"]["alloy"]), true, "the reward shows the taper")
		e.advance(told["arrives"])
		expect.call([e.reports()[0]["loot"], e.reports()[0]["speedup_s"]], [told["reward"], told["speedup_s"]], "and a win pays what it said")
		expect.call(e.call_invasion(), "too_soon", "not one after another")
		expect.call(e.invasion()["next_called_bp"], 11500, "the next one called today is bigger")


static func _losses_told(expect: Callable) -> void:
	var e: RefCounted = _grown(3)
	_quiet(e)
	e._s["units"]["aegis_walker"]["home"] = 16
	e._s["units"]["hornet_gunship"]["wounded"] = e._beds()  # every bed taken
	var monster: String = _site(e, "monster")["id"]
	e._site(monster)["units"] = {e._aliens.find_key("aegis_walker"): 14}
	expect.call(e.send("attack", monster, {"aegis_walker": 13}), "", "a costly fight")
	while e.reports().is_empty():
		e.advance(e._next_moment())
	var report: Dictionary = e.reports()[0]
	expect.call([report["no_bed"], report["scouted"], report.has("integrity")], [{}, false, false], "nobody home yet, nobody scouted")
	e.read_report(report["id"])
	var hurt: Dictionary = e.marches()[0]["wounded"]
	expect.call(hurt.is_empty(), false, "some are wounded")
	e.advance(int(e.marches()[0]["arrives"]))
	expect.call([e.reports()[0]["no_bed"], e.reports()[0]["read"]], [hurt, false], "they die at the door, and the report says so")


static func _sum_of(units: Dictionary) -> int:
	var sum: int = 0
	for id: String in units:
		sum += int(units[id])
	return sum


## What index.gd keeps up to date must be what it would find from nothing.
static func _index(expect: Callable) -> void:
	var e: RefCounted = _game(3)
	for hour in 24:
		e.advance(NOW + hour * HOUR)
	var fresh: RefCounted = e.Index.new()
	fresh.rebuild(e._s)
	expect.call([e._index._kinds, e._index._to, e._index._by].map(_full), [fresh._kinds, fresh._to, fresh._by].map(_full), "kinds and marches")
	expect.call(_full(e._index._cells), _full(fresh._cells), "places")
	expect.call(e._index.next_due(), fresh.next_due(), "and what's next")
	var due: Array = []
	for index: RefCounted in [e._index, fresh]:
		var list: Array = []
		while true:
			var one: Array = index.take(NOW + 100 * DAY)
			if one.is_empty():
				break
			if not list.has(one):
				list.append(one)
		due.append(list)
	expect.call(due[0] == due[1], true, "the same things in the same order")


static func _full(sets: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in sets:
		if not sets[key].is_empty():
			out[key] = sets[key]
	return out
