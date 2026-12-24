extends SceneTree
## Plays the empire game with a simple, sensible player and prints how fast it goes and
## where it drags: hours=4 a day (D-049: 3 to 5 hours is usual, 8 to 12 dedicated), half in
## the morning and half in the evening. The first day is one sitting.
##
##   godot --headless --path client -s "$PWD/tools/empire_pace.gd" -- [days=3] [seeds=3] [hours=4]
##
## A choice is anything the player decides besides collecting. A gap is the longest wait between two.
##
## The player collects, upgrades the cheapest useful thing, trains toward a mixed army, clears a Rift
## level every 15 minutes (more in the first hour), hunts, scouts and raids when its estimate says it wins. It judges fights with the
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
var _playing_until: int = 0
var _raids: Dictionary = {}
var _threats: Dictionary = {}  # hostile marches seen, by id
var _absence: int = 0  # the most one absence cost, loot and dead, in tenths of an hour of production
var _ambushes: Array = [0, 0]  # won, lost
var _hits: Array = []  # fights at the base: [second, fell, looted, production in an hour, strength of theirs in % of ours]
var _met: Array = [0, 0]  # threats to the base, and to what the player has out there, while playing


func _init() -> void:
	var args: Dictionary = {"days": 3, "seeds": 3, "hours": 4}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=")
		if parts.size() == 2 and args.has(parts[0]):
			args[parts[0]] = int(parts[1])
	for seed: int in range(1, int(args["seeds"]) + 1):
		_play(seed, args["days"], int(args["hours"]) * HOUR)
	quit()


func _play(seed: int, days: int, active: int) -> void:
	_e = Empire.new()
	_e.new_game({}, seed, START)
	_done = []
	_built = []
	_raids = {"won": 0, "lost": 0, "held": 0, "fell": 0, "ground": 0, "guild": 0, "beaten": 0, "lost to": 0}
	_threats = {}
	_met = [0, 0]
	_hits = []
	_absence = 0
	_ambushes = [0, 0]
	_rift_free_at = 300
	_playing_until = 0
	print("\n== seed %d ==" % seed)
	for day in days:
		var sittings: Array = [[0, active]] if day == 0 else [[day * DAY, active / 2], [day * DAY + 11 * HOUR, active - active / 2]]
		var from: int = _done.size()
		var before: Dictionary = _income()
		for sitting: Array in sittings:
			_sit(sitting[0], int(sitting[0]) + int(sitting[1]))
			if day == 0:
				_first_hour()
		_day(day, sittings, from, before)
	_base_raids(days, active)


func _sit(t: int, end: int) -> void:
	while t < end:
		_visit(t)
		t += STEP
		if t < _playing_until:  # a Rift battle takes the player's whole attention
			t = _playing_until


## A day in a few lines: how full it was, of what, and what it earned while playing and away.
func _day(day: int, sittings: Array, from: int, before: Dictionary) -> void:
	var counts: Dictionary = {}
	var gap: int = 0
	var full: int = 0
	var windows: int = 0
	for sitting: Array in sittings:
		var last: int = sitting[0]
		var seen: Dictionary = {}
		for did: Array in _done.slice(from):
			if did[1] == "collect" or int(did[0]) < int(sitting[0]) or int(did[0]) >= int(sitting[0]) + int(sitting[1]):
				continue
			counts[did[1]] = int(counts.get(did[1], 0)) + 1
			gap = maxi(gap, int(did[0]) - last)
			last = int(did[0]) + (RIFT_BATTLE if did[1] == "rift" else 0)
			seen[(int(did[0]) - int(sitting[0])) / VISIT] = true
		full += seen.size()
		windows += int(sitting[1]) / VISIT
	var end: int = int(sittings[-1][0]) + int(sittings[-1][1])
	_print_line("day %d" % (day + 1), end)
	var line: PackedStringArray = []
	var all: int = 0
	var most: int = 0
	for what: String in counts:
		line.append("%s %d" % [what, counts[what]])
		all += int(counts[what])
		most = maxi(most, counts[what])
	print("    %d choices (%s); most common %d%%; %d of %d five-minute windows had one; longest gap %d:%02d" % [all, ", ".join(line), most * 100 / maxi(all, 1), full, windows, gap / 60, gap % 60])
	var now: Dictionary = _income()
	var sum: int = 0
	for source: String in now:
		sum += int(now[source]) - int(before[source])
	var split: PackedStringArray = []
	for source: String in now:
		split.append("%s %d%%" % [source, (int(now[source]) - int(before[source])) * 100 / maxi(sum, 1)])
	print("    marches against the base seen %d, against what is out there %d" % _met)
	print("    earned %d alloy and energy: %s" % [sum, ", ".join(split)])


func _visit(t: int) -> void:
	var events: Array = _e.advance(START + t)
	if _e.clock() - int(_e._s["invasion"]["acted_at"]) > HOUR:
		_absence = maxi(_absence, int(_e._s.get("lost_away", 0)) * 10 / maxi(_e._per_hour("alloy") + _e._per_hour("energy"), 1))
	for event: Dictionary in events:
		if event["kind"] == "built":
			_built.append([int(event["at"]) - START, event["type"], event["level"]])
		elif event["kind"] == "battle":
			var kind: String = ""
			for report: Dictionary in _e.reports():
				if report["id"] == event["report"]:
					kind = report["site_kind"]
					if kind == "home":
						var hour: int = 0
						for resource: String in _e.RAIDED:
							hour += int(_e.resources()[resource]["per_hour"])
						_hits.append([int(event["at"]) - START, not event["won"], int(report["loot"].get("alloy", 0)) + int(report["loot"].get("energy", 0)), hour, int(report["strength"]["them"]) * 100 / maxi(int(report["strength"]["you"]), 1), int(report["them"]["level"]) - int(_e.nexus()), int(_e._site(String(report["them"]["site"]))["grudges"].get("home", {}).get("hits", 0)) if _e._enemy_until(String(report["them"]["site"])) > 0 else 0, _home_share(report)])
			if event["attacking"] and kind == "march":
				_ambushes[0 if event["won"] else 1] += 1
			if event["attacking"]:
				_raids["won" if event["won"] else "lost"] += 1
			elif kind != "home":
				_raids["ground"] += 1
			else:
				_raids["held" if event["won"] else "fell"] += 1
		elif event["kind"] == "throne_taken":
			print("    day %.1f: %s taken by %s from %s" % [float(int(event["at"]) - START) / DAY, event["throne"], event["by"], event["from"] if event["from"] != "" else "the Chorus"])
		elif event["kind"] == "war_over":
			var sides: Array = []
			for report: Dictionary in _e.reports():
				if report["id"] == event["report"]:
					sides = report["sides"].map(func(side: Dictionary) -> String: return "%s %d" % [side["guild"], side["damage"]])
			print("    day %.1f: war for %s over, wall left %d, ruler %s, damage %s, our points %d; so far: troops dead there %d h of production, works and walls %d h of alloy" % [float(int(event["at"]) - START) / DAY, event["throne"], _e.Wars.of(_e, event["throne"])["wall"], event["ruler"], ", ".join(sides), event["points"],
				int(_e._s["totals"].get("war_dead", 0)) / maxi(_e._per_hour("alloy") + _e._per_hour("energy"), 1), int(_e._s["totals"].get("war_alloy", 0)) / maxi(_e._per_hour("alloy"), 1)])
		elif event["kind"] == "invasion":
			_raids["beaten" if event["won"] else "lost to"] += 1
		elif event["kind"] == "reinforced" and event["site"] == "home":
			_raids["guild"] += 1
	for building: Dictionary in _e.buildings():
		if int(building["waiting"]) >= maxi(int(building["waiting_cap"]) / 20, 5) and _e.collect(building["id"]) == "":
			_did(t, "collect")
	if _e.rift()["waiting"]["alloy"] >= 20 and _e.collect_rift() == "":
		_did(t, "collect")
	if _e.help()["blocked"] == "" and _e.call_help() == "":
		_did(t, "call help")
	_answer(t)
	var weak: bool = int(_e.status()["army_supply"]) * 10 < int(_e.status()["army_limit"]) * 7
	if weak and t > 180:  # an army first: without one there's nothing to win
		_train(t)
	_upgrade(t)
	for building: Dictionary in _e.buildings():
		var left: int = int(building["upgrade_ends"]) - _e.clock()
		if left > 0 and (left <= int(_e.speedups()["seconds"]) or left > 4 * HOUR) and _e.speed_up("build", building["id"], left) == "":
			_did(t, "speed up")
			break
	if _e.heal() == "":
		_did(t, "heal")
	if not weak and _e.resources()["alloy"]["amount"] >= 250:
		_train(t)
	_research(t)
	_rift(t)
	_march(t)


## Our troops and our helpers' in a fight at the base, in % of the supply limit.
func _home_share(report: Dictionary) -> int:
	var sum: int = 0
	for id: String in report["sides"]["you"]:
		sum += int(report["sides"]["you"][id]["sent"]) * int(_e._units[id]["supply"]) if _e._units.has(id) else 0
	return sum * 100 / _e.supply_limit(_e.nexus())


## Raids on the base: two marches that land together are one, which falls if either breaks in.
func _base_raids(days: int, active: int) -> void:
	var count: Array = [0, 0, 0, 0]  # alone, fell; together, fell
	var awake: Array = [0, 0, 0, 0]  # awake, fell; asleep, fell
	var worst: int = 0
	var i: int = 0
	while i < _hits.size():
		var pair: bool = i + 1 < _hits.size() and int(_hits[i + 1][0]) - int(_hits[i][0]) <= 60
		var fell: bool = _hits[i][1] or (pair and _hits[i + 1][1])
		var at: int = int(_hits[i][0])
		var on: bool = at < active if at < DAY else at % DAY < active / 2 or (at % DAY >= 11 * HOUR and at % DAY < 11 * HOUR + active / 2)
		for place: Array in [[count, 2 if pair else 0], [awake, 0 if on else 2]]:
			place[0][place[1]] += 1
			place[0][int(place[1]) + 1] += 1 if fell else 0
		i += 2 if pair else 1
	for day in days:  # from one evening to the next morning
		var night: int = 0
		for hit: Array in _hits:
			if int(hit[0]) >= day * DAY + 11 * HOUR + active / 2 and int(hit[0]) < (day + 1) * DAY:
				night += int(hit[2]) * 10 / maxi(int(hit[3]), 1)
		worst = maxi(worst, night)
	for part: Array in [[0, 3], [3, 7], [7, 14], [14, 21], [3, 21], [21, 60]]:
		var line: String = ""
		for who: Array in [["all", -9, 9, -1], ["hit once or twice", -9, 9, 1], ["sworn", -9, 9, 3], ["others", -9, 9, 0], ["2 above", 2, 9, -1], ["1 above", 1, 1, -1], ["level", 0, 0, -1], ["below", -9, -1, -1]]:
			var some: Array = _hits.filter(func(hit: Array) -> bool: return int(hit[0]) >= int(part[0]) * DAY and int(hit[0]) < int(part[1]) * DAY and int(hit[5]) >= int(who[1]) and int(hit[5]) <= int(who[2]) and int(who[3]) in [-1, 0 if int(hit[6]) == 0 else (1 if int(hit[6]) < 3 else 3)])
			line += "  %s %d/%d" % [who[0], some.filter(func(hit: Array) -> bool: return hit[1]).size(), some.size()]
		print("    raiding armies that broke in, days %d-%d:%s" % [int(part[0]) + 1, part[1], line])
		var weak: String = ""
		for band: Array in [[0, 40], [40, 80], [80, 120], [120, 999]]:
			var some: Array = _hits.filter(func(hit: Array) -> bool: return int(hit[0]) >= int(part[0]) * DAY and int(hit[0]) < int(part[1]) * DAY and int(hit[7]) >= int(band[0]) and int(hit[7]) < int(band[1]))
			weak += "  %d-%d%% %d/%d" % [band[0], band[1], some.filter(func(hit: Array) -> bool: return hit[1]).size(), some.size()]
		print("      by our troops there, in %% of the supply limit:%s" % weak)
	print("raids on the base: alone %d, fell %d; two marches %d, fell %d; awake %d, fell %d; away %d, fell %d; the worst night took %d.%d hours of production" % (count + awake + [worst / 10, worst % 10]))
	print("the costliest absence, troops and all: %d.%d hours; ambushes won %d, lost %d" % [_absence / 10, _absence % 10, _ambushes[0], _ambushes[1]])
	print("    their strength in %% of ours: %s" % str(_hits.map(func(hit: Array) -> int: return hit[4])))


## The thrones: goes for one the guild doesn't rule, with rams, a wall at its gates and an army in every window it's there for; garrisons its own.
func _war(t: int, army: Dictionary) -> bool:
	var thrones: Array = _e.thrones()
	var ours: Array = thrones.filter(func(row: Dictionary) -> bool: return row["ruler"] == "ours")
	var on: Array = thrones.filter(func(row: Dictionary) -> bool: return row["state"] in ["announced", "between", "open"] and (ours.is_empty() or row["ruler"] == "ours"))
	on.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["picked"] and not b["picked"])  # one war at a time, to its end
	for row: Dictionary in on.slice(0, 1):
		if row["ruler"] != "ours" and not row["picked"] and _e.pick_war(row["id"]) == "":
			_did(t, "pick a war")
			return true
		if row["work"]["blocked"] == "" and _e.war_work(row["id"]) == "":
			_did(t, "war works")
			return true
		var there: bool = _e.marches().any(func(march: Dictionary) -> bool: return march["owner"] == "home" and march["to_site"] == row["id"] and march["phase"] != "back")
		if there or int(row["opens_at"]) - _e.clock() > 3 * HOUR:
			continue
		if _e.send("reinforce" if row["ruler"] == "ours" else "siege", row["id"], army) == "":
			_did(t, "garrison" if row["ruler"] == "ours" else "siege")
			return true
	if ours.is_empty() and mini(int(_e.resources()["alloy"]["amount"]), int(_e.resources()["energy"]["amount"])) * 4 > int(_e.resources()["alloy"]["cap"]) * 3:  # full stores make ready for the next war
		var next: Array = thrones.filter(func(row: Dictionary) -> bool: return row["state"] in ["sealed", "quiet"] and row["work"]["blocked"] == "")
		next.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["opens_at"]) < int(b["opens_at"]))
		if not next.is_empty() and _e.war_work(next[0]["id"]) == "":
			_did(t, "war works")
			return true
	for march: Dictionary in _e.marches():
		if march["owner"] == "home" and march["phase"] == "busy" and int(_e.resources()["alloy"]["amount"]) * 2 > int(_e.resources()["alloy"]["cap"]) and _e.fortify_cost(march["id"])["blocked"] == "" and _e.fortify(march["id"]) == "":
			_did(t, "fortify")
			return true
	return false


## A threat to troops of ours: meet it on its way if we can, bring them home if they carry much, or let it come.
func _answer(t: int) -> void:
	for march: Dictionary in _e.marches():
		if not march["hostile"] or _threats.has(march["id"]):
			continue
		_threats[march["id"]] = true
		var at_base: bool = march["to_site"] == "home"
		_met[0 if at_base else 1] += 1
		var army: Dictionary = {}
		var best: int = 12000  # win with a fifth of the army left, or don't go
		for other: Dictionary in [_army(80)] + _single(80):
			var odds: int = _e.preview("ambush", march["id"], other)["odds_bp"]
			if odds >= best:
				best = odds + 1
				army = other
		if not army.is_empty() and _e.send("ambush", march["id"], army) == "":
			_did(t, "ambush")
		elif not at_base and int(march["at_stake"]["alloy"]) + int(march["at_stake"]["energy"]) > 200:
			for mine: Dictionary in _e.marches():
				if mine["owner"] == "home" and (mine["id"] == march["to_march"] or mine["to_site"] == march["to_site"]) and _e.recall(mine["id"]) == "":
					_did(t, "recall")
					break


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
	var idle: int = t - (int(_done[-1][0]) if not _done.is_empty() else 0)
	if t < _rift_free_at and (t > HOUR or idle < 60 or t < _rift_free_at - 600):  # and in the first hour whenever there's nothing else, 5 minutes apart
		return
	_rift_free_at = t + 900
	_playing_until = t + RIFT_BATTLE
	var rift: Dictionary = _e.rift()
	if rift["blocked"] == "":
		var level: int = rift["level"] if int(rift["level"]) <= 5 + int(_e.nexus()) * 2 else rift["best"]
		_e.finish_rift(level, "bastion", {"cleared": true, "stars": 3})
		_did(t, "rift")


func _march(t: int) -> void:
	var swarm: Dictionary = _e.invasion()
	if swarm["coming"]:  # stays home for the Chorus unless the base holds easily
		if int(swarm["strength"]["you"]) * 10 < int(swarm["strength"]["them"]) * 16:
			return
	elif t > 1800 and swarm["blocked"] == "" and int(_e.march_slots()["used"]) == 0 and int(_e.status()["army_supply"]) * 10 > int(_e.status()["army_limit"]) * 9 and _e.call_invasion() == "":
		_did(t, "call the Chorus")
	var slots: Dictionary = _e.march_slots()
	var sites: Array = _e.world()["sites"]
	var home: Dictionary = sites.filter(func(site: Dictionary) -> bool: return site["id"] == "home")[0]
	sites = sites.filter(func(site: Dictionary) -> bool: return site["id"] != "home")
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _far(a, home) < _far(b, home))
	var now: int = _e.clock()
	var gathering: bool = false
	for march: Dictionary in _e.marches():
		gathering = gathering or (march["owner"] == "home" and march["order"] == "gather" and march["phase"] != "back")
	var free: int = int(slots["max"]) - int(slots["used"])
	var army: Dictionary = _army(90)
	if _war(t, army):
		return
	if _e.guild_goal()["blocked"] == "" and _e.guild_goal()["id"] == "":
		var goals: Array = ["hunt", "hold", "raid"]
		if _e.pick_goal(goals[int(_e.guild_goal()["finished"]) % 3]) == "":
			_did(t, "pick a goal")
	for march: Dictionary in _e.marches():
		if march["owner"] != "home" and march["phase"] == "back" and march["army_known"] and _e.preview("ambush", march["id"], army)["blocked"] == "" and int(_e.preview("ambush", march["id"], army)["odds_bp"]) >= 12000 and _e.send("ambush", march["id"], army) == "":
			_did(t, "ambush a convoy")
			return
	for site: Dictionary in sites:
		if site["kind"] != "wreck" or site["owner"] == "home" or now < int(site["opens_at"]) or int(site["closes_at"]) - now < 1500:
			continue
		if not _fresh(site):
			if _e.send("scout", site["id"], {}) == "":
				_did(t, "scout")
				return
		elif free > 0 and _wins(army, site) and _e.send("attack", site["id"], army) == "":
			_did(t, "attack wreck")
			return
	if free > 0 and not gathering and t > 600:  # the best deposit, taken from a rival if that looks good
		var deposits: Array = sites.filter(func(site: Dictionary) -> bool: return site["kind"] == "deposit" and _far(site, home) < 250)
		deposits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["level"]) > int(b["level"]))
		for site: Dictionary in deposits:
			if site["owner"] == "" and _e.send("gather", site["id"], _army(40)) == "":
				_did(t, "gather")
				return
			if site["owner"] != "" and _fresh(site) and _wins(army, site) and _e.send("attack", site["id"], army) == "":
				_did(t, "take a deposit")
				return
	if free > (0 if gathering else 1) and t > HOUR and _e.veteran()["blocked"] == "":  # a worthy fight first: only those pay honors
		for site: Dictionary in sites.slice(0, 60):
			if site["kind"] in ["rival", "camp", "gate"] and _fresh(site):
				for share: int in [90, 60]:
					var some: Dictionary = _army(share)
					var look: Dictionary = _e.preview("attack", site["id"], some)
					if look["blocked"] == "" and int(look["honors"].get("win", 0)) > 0 and int(look["odds_bp"]) >= 12000 and _e.send("attack", site["id"], some) == "":
						_did(t, "attack " + String(site["kind"]))
						return
	if free > (0 if gathering else 1) or (free > 0 and t < HOUR):
		for site: Dictionary in sites.slice(0, 30):
			if site["kind"] in ["monster", "nest", "rival"] and (t > HOUR or site["kind"] != "rival") and _fresh(site) and _wins(army, site) and _e.send("attack", site["id"], army) == "":
				_did(t, "attack " + String(site["kind"]))
				return
		for row: Dictionary in _e.guild():
			if int(row["attacked_at"]) > 0 and row["helped"] == "" and _e.send("reinforce", row["id"], _army(30)) == "":
				_did(t, "help a guildmate")
				return
	for march: Dictionary in _e.marches():  # help isn't needed for ever
		if march["owner"] == "home" and march["order"] == "reinforce" and march["phase"] == "busy" and _e.clock() - int(march["arrives"]) > 600 and _e.recall(march["id"]) == "":
			_did(t, "recall")
			return
	if t > 300 and int(slots["scouts_used"]) < int(slots["scouts_max"]):
		var sight: int = int(_e._c["march"]["scout_sight_tiles"]) ** 2
		var looks: Array = _e.marches().filter(func(march: Dictionary) -> bool: return march["owner"] == "home" and march["order"] == "scout" and march["phase"] == "out").map(func(march: Dictionary) -> Dictionary: return {"x": march["to"][0], "y": march["to"][1]})
		for site: Dictionary in sites.slice(0, 60 if _e.veteran()["blocked"] == "" else 25):
			if looks.any(func(look: Dictionary) -> bool: return _far(site, look) <= sight):  # a scout on its way there will see this place too
				continue
			var wanted: bool = site["kind"] == "rival" and int(site["level"]) <= int(_e.nexus()) + 1 and int(site["level"]) >= int(_e.nexus()) - 3 and (site["known"].is_empty() or _e.clock() - int(site["known"]["at"]) > HOUR)
			wanted = wanted or (site["kind"] == "deposit" and String(site["owner"]).begins_with("rival") and int(site["level"]) >= int(_e.nexus()) - 1 and not _fresh(site))
			if wanted and _e.send("scout", site["id"], {}) == "":
				_did(t, "scout")
				return


## Nests and monsters show what they are; anything else needs a report less than an hour old.
func _fresh(site: Dictionary) -> bool:
	return site["kind"] in ["monster", "nest"] or (not site["known"].is_empty() and _e.clock() <= int(site["known"]["stale_at"]))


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


## The same share of each kind of troops alone: one may be the answer to what's coming.
func _single(share: int) -> Array:
	var out: Array = []
	var all: Dictionary = _army(share)
	for unit: String in all:
		out.append({unit: all[unit]})
	return out


## The lowest node it can afford, so all four branches grow together.
func _research(t: int) -> void:
	var best: Dictionary = {}
	for node: Dictionary in _e.lab()["nodes"]:
		if node["blocked"] == "" and (best.is_empty() or int(node["level"]) < int(best["level"])):
			best = node
	if not best.is_empty() and _e.research(best["id"]) == "":
		_did(t, "research")


func _wins(army: Dictionary, site: Dictionary) -> bool:
	var ours: Array = []
	var theirs: Array = []
	for id: String in army:
		ours.append(_e._unit_stack(id, army[id], 10000, 10000, _e.nexus(), _e.Veterans.strength(_e, "home")))
	var real: Dictionary = _e._site(site["id"])
	var units: Dictionary = real["units"] if site["kind"] in ["monster", "nest"] else site["known"]["army"]
	for id: String in units:
		theirs.append(_e._unit_stack(id, units[id], real.get("power_bp", 10000) if site["owner"] == "" else 10000, real.get("power_bp", 10000) if site["owner"] == "" else 10000, int(site["level"]) if site["kind"] == "rival" or site["owner"] != "" else 1, _e.Veterans.bp(_e, int(site["known"].get("rank", 0))) if site["owner"] != "" or site["kind"] == "rival" else 10000))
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
	print("choices made in each 5 minutes: ", " ".join(windows))
	var waits: PackedStringArray = []
	var last: int = 0
	for did: Array in _done:
		if did[1] == "collect" or last > 1800:
			continue
		if int(did[0]) - last >= 90:
			waits.append("%d:%02d-%d:%02d" % [last / 60, last % 60, int(did[0]) / 60, int(did[0]) % 60])
		last = int(did[0]) + (RIFT_BATTLE if did[1] == "rift" else 0)
	print("waits of 90 s and more in the first 30 minutes: ", ", ".join(waits))


func _print_line(label: String, t: int) -> void:
	var res: Dictionary = _e.resources()
	var levels: PackedStringArray = []
	for building: Dictionary in _e.buildings():
		levels.append("%s %d" % [String(building["type"]).left(6), building["level"]])
	print("%s: Nexus %d, army %d of %d supply, alloy %d energy %d (cap %d), %d upgrades, Rift %d, battles won %d lost %d, raids on us held %d fell %d, fights for our camps and teams %d, help came %d, the Chorus beaten %d lost to %d" % [label, _e.nexus(),
		_e.status()["army_supply"], _e.status()["army_limit"], res["alloy"]["amount"], res["energy"]["amount"], res["alloy"]["cap"], _built.size(), _e.rift()["best"],
		_raids["won"], _raids["lost"], _raids["held"], _raids["fell"], _raids["ground"], _raids["guild"], _raids["beaten"], _raids["lost to"]])
	var sum: Dictionary = _e._s["totals"]
	var rank: Dictionary = _e.veteran()
	print("    veteran rank %d (rivals %d), %d honors earned in %d worthy wins, %d wins today" % [rank["rank"], _e.Veterans.usual(_e), rank["earned"], rank["wins"], rank["wins_today"]])
	print("    speed-ups: %d h won, %d%% of all building time skipped" % [int(sum.get("speedup_won_s", 0)) / HOUR,
		int(sum.get("speedup_build_s", 0)) * 100 / maxi(int(sum.get("speedup_build_s", 0)) + int(sum.get("built_s", 0)), 1)])
	print("   ", ", ".join(levels))


func _income() -> Dictionary:
	var totals: Dictionary = _e.save()["totals"]
	var out: Dictionary = {}
	for source: String in ["made", "won", "gathered", "rift"]:
		out[source] = int(totals.get(source + "_alloy", 0)) + int(totals.get(source + "_energy", 0))
	return out
