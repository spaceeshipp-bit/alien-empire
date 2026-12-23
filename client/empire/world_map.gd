extends RefCounted
## Fills the map and keeps it filled: colonies, nests, monsters, deposits, rifts,
## the relic gates and the two citadels (D-050, D-051). The build prompt's rings:
## the outer land has tiers 1 to 3, the middle 4 to 7, the inner land around the
## citadels 8 to 10. Places sit in clusters with wilderness between, mirrored west
## and east, so neither citadel is easier to reach. The player starts in the north
## or the south, as far from one as from the other, with one of everything close by.
## e is the empire (empire.gd).

const FULL := 10000
const HOME := "home"
const Roads := preload("res://empire/roads.gd")
const BASES: Array = ["home", "rival", "guild"]


static func fill(e: RefCounted) -> void:
	var map: Dictionary = e._c["map"]
	var w: int = map["width"]
	var h: int = map["height"]
	for citadel: Dictionary in map["citadels"]:
		e._s["sites"][citadel["id"]] = {"kind": "citadel", "x": citadel["x"], "y": citadel["y"], "level": 10, "owner": "", "name": "", "known": {}}
		e._index.site(citadel["id"])
	for gate: Dictionary in e._c["gates"]["places"]:
		_add(e, "gate", [gate["x"], gate["y"]], e._c["gates"]["tier"])
	var home: Array = [w / 2, int(map["home_from_edge"]) if e._roll(2) == 0 else h - int(map["home_from_edge"])]
	e._s["sites"][HOME] = {"kind": "home", "x": home[0], "y": home[1], "level": 1, "owner": HOME, "name": "", "known": {}}
	e._index.site(HOME)
	var near: int = map["near_tiles"]
	for what: Array in [["monster", 1], ["deposit", 1, "alloy"], ["guild", 3], ["rival", 2], ["nest", 1], ["deposit", 1, "energy"], ["rift", 1], ["monster", 1], ["monster", 1], ["monster", 2], ["nest", 2], ["rival", 3]]:
		_add(e, what[0], _near(e, home, 3, near + (4 if what == ["rival", 3] else 0), BASES.has(what[0])), what[1], what[2] if what.size() > 2 else "")
	var clusters: Array = _clusters(e, home)
	for kind: String in ["rival", "guild", "nest", "monster", "deposit", "rift"]:
		var wanted: int = map[{"rival": "rivals", "guild": "guildmates", "nest": "nests", "monster": "monsters", "deposit": "deposits", "rift": "rifts"}[kind]]
		var tries: int = wanted
		var at: int = e._roll(clusters.size())
		while _count(e, kind) < wanted and tries > 0:
			tries -= 1
			at += 1
			var center: Array = clusters[at % clusters.size()] if kind != "guild" else home  # the guild settles together
			var spot: Array = _near(e, center, 0 if kind != "guild" else 4, int(map["cluster_tiles"]) if kind != "guild" else int(map["guild_tiles"]), BASES.has(kind))
			var tier: int = _tier_at(e, spot, kind)
			if e._distance(spot, home) <= near * 200:  # nothing at the door that crushes a beginner
				tier = mini(tier, 2)
			_add(e, kind, spot, tier)
	# A few marches are out already, so the map moves from the first minute.
	for id: String in e._index.around(home, 30):
		var site: Dictionary = e._s["sites"][id]
		if e._s["marches"].size() < 4 and site.has("mix"):
			e.Rivals._gather(e, site, id)


## Where people settle: one cluster around the player, and pairs mirrored west and east, spread over every ring.
static func _clusters(e: RefCounted, home: Array) -> Array:
	var map: Dictionary = e._c["map"]
	var out: Array = [home]
	var tries: int = int(map["clusters"]) * 20
	while out.size() < int(map["clusters"]) and tries > 0:
		tries -= 1
		var spot: Array = [2 + e._roll(int(map["width"]) / 2 - 4), 3 + e._roll(int(map["height"]) - 6)]
		if not Roads.is_ground(e, spot, 3):
			continue
		var mirror: Array = [int(map["width"]) - int(spot[0]), spot[1]]
		var roomy: bool = e._distance(spot, mirror) >= int(map["cluster_apart"]) * 100
		for other: Array in out:
			roomy = roomy and e._distance(spot, other) >= int(map["cluster_apart"]) * 100
		if roomy:
			out.append(spot)
			out.append(mirror)
	return out


static func _count(e: RefCounted, kind: String) -> int:
	return e._index.count(kind)


static func _add(e: RefCounted, kind: String, spot: Array, level: int, resource: String = "") -> String:
	var id: String = e._new_id(kind)
	var site: Dictionary = {"kind": kind, "x": spot[0], "y": spot[1], "level": level, "owner": "", "name": "", "known": {}}
	e._s["sites"][id] = site
	e._index.site(id)
	match kind:
		"rival", "guild":
			site["owner"] = id
			var names: Array = e._c["rivals"]["names"][kind]
			var n: int = _count(e, kind) - 1
			site["name"] = names[n % names.size()] + (" %d" % (n / names.size() + 1) if n >= names.size() else "")
			e.Rivals.settle_in(e, site)
		"nest", "monster", "gate", "wreck":
			stock_aliens(e, site)
			if kind == "gate":
				site["respawns_at"] = 0
		"deposit":
			site["resource"] = resource if resource != "" else ["alloy", "energy"][e._roll(2)]
			site["amount"] = _amount(e, site)
			site["respawns"] = 0
	e._index.site(id)
	return id


## How strong each alien of a tier is, against tier 1.
static func power_bp(e: RefCounted, level: int) -> int:
	return e._grow(FULL, e._c["map"]["alien_growth_bp"], level - 1)


static func _amount(e: RefCounted, site: Dictionary) -> int:
	return far_pay(e, e._grow(e._c["map"]["deposit_amount"], e._c["map"]["reward_growth_bp"], int(site["level"]) - 1), site)


## The middle and inner land pay more than the outer for the same tier: a long march keeps an army away for up to an hour.
static func far_pay(e: RefCounted, amount: int, site: Dictionary) -> int:
	return amount * int(e._c["map"]["pay_by_ring_bp"][Roads.ring(e, [site["x"], site["y"]])]) / FULL


## The aliens at a nest (two kinds) or in a pack (one kind). A tier adds numbers and a little strength.
static func stock_aliens(e: RefCounted, site: Dictionary) -> void:
	var map: Dictionary = e._c["map"]
	var kind: String = site["kind"]
	var kinds: Array = e._aliens.keys().filter(func(id: String) -> bool: return int(e._units[e._aliens[id]]["max_per_army"]) == 0)
	var supply: int = int(e._c["gates"]["supply"]) if kind == "gate" else int(e._c["wrecks"]["guard_supply"]) + int(e._c["wrecks"]["guard_supply_per_tier"]) * (int(site["level"]) - 1) if kind == "wreck" else int(map[kind + "_supply"]) + int(map[kind + "_supply_per_tier"]) * (int(site["level"]) - 1)
	var first: String = kinds[e._roll(kinds.size())]
	site["units"] = {}
	site["power_bp"] = power_bp(e, site["level"])
	if kind != "gate":
		site["respawns"] = 0
	if kind == "monster":
		site["alien"] = first
		site["units"][first] = maxi(supply / int(e._units[e._aliens[first]]["supply"]), 1)
		return
	kinds.erase(first)
	var second: String = kinds[e._roll(kinds.size())]
	site["units"][first] = maxi(supply * 6 / 10 / int(e._units[e._aliens[first]]["supply"]), 1)
	site["units"][second] = maxi(supply * 4 / 10 / int(e._units[e._aliens[second]]["supply"]), 1)


## A free tile near a point, between two distances if there is one.
static func _near(e: RefCounted, center: Array, from_tiles: int, to_tiles: int, is_base: bool = false) -> Array:
	for i in 80:
		var spot: Array = [int(center[0]) + e._roll(to_tiles * 2 + 1) - to_tiles, int(center[1]) + e._roll(to_tiles * 2 + 1) - to_tiles]
		var away: int = e._distance(spot, center)
		if away >= from_tiles * 100 and away <= to_tiles * 100 and _is_free(e, spot, is_base) and Roads.land(e, spot) == Roads.land(e, center):
			return spot
	return free_spot(e, center, 0, is_base)


static func _is_free(e: RefCounted, spot: Array, is_base: bool) -> bool:
	var map: Dictionary = e._c["map"]
	if int(spot[0]) < 1 or int(spot[1]) < 1 or int(spot[0]) > int(map["width"]) - 2 or int(spot[1]) > int(map["height"]) - 2:
		return false
	var apart: int = map["base_apart_tiles"]
	for id: String in e._index.around(spot, apart - 1):
		var site: Dictionary = e._s["sites"][id]
		var other: bool = BASES.has(site["kind"])
		if maxi(absi(int(site["x"]) - int(spot[0])), absi(int(site["y"]) - int(spot[1]))) < (apart if is_base and other else int(map["base_clear_tiles" if is_base or other else "clear_tiles"])):
			return false
	for citadel: Dictionary in map["citadels"]:  # its wall and the siege lines stand there
		if e._distance(spot, [citadel["x"], citadel["y"]]) < int(map["citadel_clear_tiles"]) * 100:
			return false
	if not Roads.is_ground(e, spot):
		return false
	for bridge: Dictionary in Roads.net(e)["bridges"]:  # bridges stay clear, for marches and camps
		if maxi(absi(int(bridge["x"]) - int(spot[0])), absi(int(bridge["y"]) - int(spot[1]))) < 3:
			return false
	return true


## A free tile on the same land (no canyon between), at least `away` tiles from a point and as near as that allows.
static func free_spot(e: RefCounted, from: Array, away: int, is_base: bool = false) -> Array:
	var reach: int = maxi(away, 4) * 2
	while true:
		for i in 60:
			var spot: Array = [int(from[0]) + e._roll(reach * 2 + 1) - reach, int(from[1]) + e._roll(reach * 2 + 1) - reach]
			if e._distance(spot, from) >= away * 100 and _is_free(e, spot, is_base) and Roads.land(e, spot) == Roads.land(e, from):
				return spot
		reach *= 2
		if reach > int(e._c["map"]["width"]) * 4:
			break
	return from.duplicate()


static func _tier_at(e: RefCounted, spot: Array, kind: String) -> int:
	var tier: int = [8, 4, 1][Roads.ring(e, spot)] + e._roll([3, 4, 3][Roads.ring(e, spot)])
	return mini(tier, 6) if kind == "deposit" else tier


## Something cleared or emptied comes back: a nest where it was, a pack or a deposit somewhere new.
static func respawn(e: RefCounted, site: Dictionary) -> void:
	var map: Dictionary = e._c["map"]
	site["known"] = {}
	if site["kind"] != "nest":
		var home: Array = e._spot(HOME)
		var here: Array = [int(site["x"]), int(site["y"])]
		var spot: Array = _near(e, home, 3, int(map["near_tiles"]) * 2) if e._distance(here, home) < int(map["near_tiles"]) * 300 and e._roll(3) > 0 else _near(e, here, 2, int(map["cluster_tiles"]))
		site["x"] = spot[0]
		site["y"] = spot[1]
		# near the player, as strong as the player can use
		var tier: int = _tier_at(e, spot, site["kind"])
		if e._distance(spot, home) < int(map["near_tiles"]) * 170:
			tier = maxi(tier, e.nexus() - 1 + e._roll(2))
			if site["kind"] == "monster":  # the more you hunt today, the bigger what comes
				tier = maxi(tier, mini(e.nexus() + int(e._today()["hunts"]) / int(map["hunts_per_tier"]) - 1, e.nexus() + int(map["tier_above_nexus"])))
		site["level"] = clampi(tier, 1, 6 if site["kind"] == "deposit" else 10)
	if site["kind"] == "deposit":
		site["amount"] = _amount(e, site)
		site["respawns"] = 0
	else:
		stock_aliens(e, site)


## Packs roam: every hour one that nobody marches on moves on, so the map changes.
static func hourly(e: RefCounted) -> void:
	var idle: Array = []
	for id: String in e._index.of_kind("monster"):
		if int(e._s["sites"][id]["respawns"]) == 0 and e._index.marches_to(id).is_empty():
			idle.append(id)
	if not idle.is_empty():
		var id: String = idle[e._roll(idle.size())]
		respawn(e, e._s["sites"][id])
		e._index.site(id)
