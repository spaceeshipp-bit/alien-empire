extends SceneTree
## Plays the empire game with a simple, sensible player and prints how fast it goes:
## the first hour without a break, then a 5-minute visit every 3 hours in 16 waking hours.
##
##   godot --headless --path client -s "$PWD/tools/empire_pace.gd" -- [days=3] [seeds=3]
##
## The player collects, upgrades the cheapest useful thing, trains toward a mixed army, clears a Rift
## level now and then, hunts, scouts and raids when its estimate says it wins. It judges fights with the
## game's own resolver, as a player would from a report.

const Empire := preload("res://empire/empire.gd")
const Fight := preload("res://empire/fight.gd")
const START := 1800000000
const STEP := 15
const HOUR := 3600
const DAY := 86400
const VISIT := 300
const RIFT_BATTLE := 180  # seconds a Rift level takes to play
const MIX := {"trooper_squad": 30, "aegis_walker": 20, "ghost_infiltrator": 20, "bulwark_mech": 20, "hornet_gunship": 10}

var _e: RefCounted
var _done: Array = []  # [second, what] of everything the player did
var _built: Array = []
var _rift_free_at: int = 0
var _raids: Dictionary = {}


func _init() -> void:
	var args: Dictionary = {"days": 3, "seeds": 3}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=")
		if parts.size() == 2 and args.has(parts[0]):
			args[parts[0]] = int(parts[1])
	for seed: int in range(1, int(args["seeds"]) + 1):
		_play(seed, args["days"])
	quit()


func _play(seed: int, days: int) -> void:
	_e = Empire.new()
	_e.new_game({}, seed, START)
	_done = []
	_built = []
	_raids = {"won": 0, "lost": 0, "held": 0, "fell": 0, "guild": 0}
	_rift_free_at = 300
	print("\n== seed %d ==" % seed)
	var t: int = 0
	while t <= HOUR:
		_visit(t)
		t += STEP
	_first_hour()
	var next: int = HOUR
	while t < days * DAY:
		if t % DAY < 16 * HOUR and t >= next:
			var end: int = t + VISIT
			while t < end:
				_visit(t)
				t += STEP
			next = t + 3 * HOUR - VISIT
		else:
			t += STEP
		if t % DAY < STEP:
			_print_line("day %d" % (t / DAY), t)
	_print_split()


func _visit(t: int) -> void:
	for event: Dictionary in _e.advance(START + t):
		if event["kind"] == "built":
			_built.append([int(event["at"]) - START, event["type"], event["level"]])
		elif event["kind"] == "battle":
			var kind: String = _e.reports()[0]["site_kind"]
			if event["attacking"]:
				_raids["won" if event["won"] else "lost"] += 1
			elif kind == "home":
				_raids["held" if event["won"] else "fell"] += 1
		elif event["kind"] == "reinforced" and event["site"] == "home":
			_raids["guild"] += 1
	for building: Dictionary in _e.buildings():
		if int(building["waiting"]) >= maxi(int(building["waiting_cap"]) / 20, 5) and _e.collect(building["id"]) == "":
			_did(t, "collect")
	if _e.rift()["waiting"]["alloy"] >= 20 and _e.collect_rift() == "":
		_did(t, "collect")
	_upgrade(t)
	if _e.heal() == "":
		_did(t, "heal")
	_train(t)
	_rift(t)
	_march(t)


func _did(t: int, what: String) -> void:
	_done.append([t, what])


func _upgrade(t: int) -> void:
	var taken: Dictionary = {}
	for building: Dictionary in _e.buildings():
		taken[building["slot"]] = true
	for option: Dictionary in _e.buildable():
		if option["blocked"] == "":
			for slot in int(_e.status()["slots"]):
				if not taken.has(slot):
					if _e.build(option["type"], slot) == "":
						_did(t, "build")
					return
	var best: Dictionary = {}
	for building: Dictionary in _e.buildings():
		if building["blocked"] == "" and (best.is_empty() or _price(building) < _price(best)):
			best = building
	if not best.is_empty() and _e.upgrade(best["id"]) == "":
		_did(t, "upgrade")


## What matters more reads as cheaper.
func _price(building: Dictionary) -> int:
	var cost: int = int(building["upgrade_cost"].get("alloy", 0)) + int(building["upgrade_cost"].get("energy", 0))
	match String(building["type"]):
		"command_nexus":
			return cost / 4
		"alloy_extractor", "fusion_reactor":
			return cost / 2
	return cost


func _train(t: int) -> void:
	if _e.resources()["alloy"]["amount"] < 250:
		return
	for option: Dictionary in _e.trainable():
		if option["blocked"] != "" or not MIX.has(option["unit"]):
			continue
		var troops: Dictionary = _e.troops()[option["unit"]]
		var have: int = int(troops["home"]) + int(troops["away"]) + int(troops["wounded"])
		var want: int = int(_e.status()["army_limit"]) * int(MIX[option["unit"]]) / 100 / int(option["supply"]) - have
		var count: int = mini(want, option["max"])
		if count > 0 and _e.train(option["unit"], count) == "":
			_did(t, "train")


## Clears one level whenever there's time; how deep depends on the Nexus, as a player's towers would.
func _rift(t: int) -> void:
	if t < _rift_free_at:
		return
	_rift_free_at = t + (600 if t < HOUR else 3 * HOUR)
	var rift: Dictionary = _e.rift()
	if rift["blocked"] == "":
		var level: int = rift["level"] if int(rift["level"]) <= int(_e.nexus()) * 3 else rift["best"]
		_e.finish_rift(level, "bastion", {"cleared": true, "stars": 3})
		_did(t, "rift")


func _march(t: int) -> void:
	var slots: Dictionary = _e.march_slots()
	var sites: Array = _e.world()["sites"]
	var home: Dictionary = sites.filter(func(site: Dictionary) -> bool: return site["id"] == "home")[0]
	sites = sites.filter(func(site: Dictionary) -> bool: return site["id"] != "home")
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _far(a, home) < _far(b, home))
	var now: int = _e.clock()
	var gathering: bool = false
	for march: Dictionary in _e.marches():
		gathering = gathering or (march["owner"] == "home" and march["order"] == "gather")
	if int(slots["used"]) < int(slots["max"]) and not gathering and t > 600:
		for site: Dictionary in sites.slice(0, 30):
			if site["kind"] == "deposit" and _e.send("gather", site["id"], _army(35)) == "":
				_did(t, "gather")
				return
	if int(slots["used"]) < int(slots["max"]):
		var army: Dictionary = _army(90)
		for site: Dictionary in sites.slice(0, 25):
			if not (site["kind"] in ["monster", "nest", "rival"]) or (site["kind"] == "rival" and (site["known"].is_empty() or now > int(site["known"]["stale_at"]))):
				continue
			if t < HOUR and site["kind"] == "rival":
				continue  # stays under protection at first
			if _e.preview("attack", site["id"], army)["blocked"] == "" and _wins(army, site):
				if _e.send("attack", site["id"], army) == "":
					_did(t, "attack " + String(site["kind"]))
					return
	if t > 300 and int(slots["scouts_used"]) < int(slots["scouts_max"]):
		for site: Dictionary in sites.slice(0, 20):
			if site["kind"] == "rival" and (site["known"].is_empty() or now - int(site["known"]["at"]) > 4 * HOUR) and int(site["level"]) <= int(_e.nexus()) + 1:
				if _e.send("scout", site["id"], {}) == "":
					_did(t, "scout")
				return


func _far(a: Dictionary, b: Dictionary) -> int:
	return (int(a["x"]) - int(b["x"])) ** 2 + (int(a["y"]) - int(b["y"])) ** 2


func _army(share: int) -> Dictionary:
	var left: int = _e.supply_limit(_e.nexus())
	var out: Dictionary = {}
	var troops: Dictionary = _e.troops()
	for option: Dictionary in _e.trainable():
		if option["unit"] == "breacher_titan":
			continue
		var n: int = mini(int(troops[option["unit"]]["home"]) * share / 100, left / int(option["supply"]))
		if n > 0:
			out[option["unit"]] = n
			left -= n * int(option["supply"])
	return out


func _wins(army: Dictionary, site: Dictionary) -> bool:
	var ours: Array = []
	var theirs: Array = []
	for id: String in army:
		ours.append(_e._unit_stack(id, army[id], 10000, 10000))
	var real: Dictionary = _e._site(site["id"])
	var units: Dictionary = site["known"]["army"] if site["kind"] == "rival" else real["units"]
	for id: String in units:
		theirs.append(_e._unit_stack(id, units[id], real.get("power_bp", 10000), real.get("power_bp", 10000)))
	if site["kind"] == "rival":
		_e._tower_stacks(site["level"], site["known"]["towers"], 10000, theirs)
	if not Fight.resolve(_e._c["fight"], ours, theirs)["won"]:
		return false
	var hp: int = 0
	var all: int = 0
	for stack: Dictionary in ours:
		hp += int(stack["hp"])
		all += int(stack["count"]) * int(stack["hp_x100"])
	return hp * 100 >= all * 35


func _first_hour() -> void:
	var line: PackedStringArray = []
	for i in mini(8, _built.size()):
		line.append("%s %d at %d:%02d" % [_built[i][1], _built[i][2], _built[i][0] / 60, _built[i][0] % 60])
	print("first upgrades: ", ", ".join(line))
	var windows: PackedStringArray = []
	for start: int in range(0, HOUR, VISIT):
		var n: int = 0
		for did: Array in _done:
			n += 1 if int(did[0]) >= start and int(did[0]) < start + VISIT and did[1] != "collect" else 0
		windows.append(str(n))
	print("choices made in each 5 minutes, besides collecting: ", " ".join(windows))
	_print_line("hour 1", HOUR)


func _print_line(label: String, t: int) -> void:
	var res: Dictionary = _e.resources()
	var levels: PackedStringArray = []
	for building: Dictionary in _e.buildings():
		levels.append("%s %d" % [String(building["type"]).left(6), building["level"]])
	print("%s: Nexus %d, army %d of %d supply, alloy %d energy %d (cap %d), %d upgrades, Rift %d, battles won %d lost %d, raids on us held %d fell %d, help came %d" % [label, _e.nexus(),
		_e.status()["army_supply"], _e.status()["army_limit"], res["alloy"]["amount"], res["energy"]["amount"], res["alloy"]["cap"], _built.size(), _e.rift()["best"],
		_raids["won"], _raids["lost"], _raids["held"], _raids["fell"], _raids["guild"]])
	print("   ", ", ".join(levels))


func _print_split() -> void:
	var totals: Dictionary = _e.save()["totals"]
	var sum: int = 0
	var by: Dictionary = {}
	for source: String in ["made", "won", "gathered", "rift"]:
		by[source] = int(totals.get(source + "_alloy", 0)) + int(totals.get(source + "_energy", 0))
		sum += int(by[source])
	var line: PackedStringArray = []
	for source: String in by:
		line.append("%s %d%%" % [source, int(by[source]) * 100 / maxi(sum, 1)])
	print("where %d alloy and energy came from: %s" % [sum, ", ".join(line)])
