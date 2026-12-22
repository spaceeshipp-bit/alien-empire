extends RefCounted
## Fills the map and keeps it filled: colonies, nests, monsters, deposits and
## rifts. The build prompt's rings: the outer ring has tiers 1 to 3, the middle
## 4 to 7, the center 8 to 10. The player starts in the outer ring with one of
## everything close by. e is the empire (empire.gd).

const FULL := 10000
const HOME := "home"
const CLEAR_TILES := 2  # between any two sites


static func fill(e: RefCounted) -> void:
	var map: Dictionary = e._c["map"]
	var w: int = map["width"]
	var h: int = map["height"]
	var corners: Array = [[w / 5, h / 5], [w * 4 / 5, h / 5], [w / 5, h * 4 / 5], [w * 4 / 5, h * 4 / 5]]
	var home: Array = corners[e._roll(4)]
	e._s["sites"][HOME] = {"kind": "home", "x": home[0], "y": home[1], "level": 1, "owner": HOME, "name": "", "known": {}}
	var near: int = map["near_tiles"]
	for what: Array in [["monster", 1], ["deposit", 1, "alloy"], ["guild", 3], ["rival", 2], ["nest", 1], ["deposit", 1, "energy"], ["rift", 1], ["monster", 1], ["monster", 1], ["monster", 2], ["nest", 2], ["rival", 3]]:
		_add(e, what[0], _near(e, home, 3, near), what[1], what[2] if what.size() > 2 else "")
	for kind: String in ["rival", "guild", "nest", "monster", "deposit", "rift"]:
		var wanted: int = map[{"rival": "rivals", "guild": "guildmates", "nest": "nests", "monster": "monsters", "deposit": "deposits", "rift": "rifts"}[kind]]
		var tries: int = wanted
		while _count(e, kind) < wanted and tries > 0:
			tries -= 1
			var spot: Array = free_spot(e, home, near + 1 if kind == "rival" else 0)
			_add(e, kind, spot, _tier_at(e, spot, kind))
	e._s["sites"].sort()
	# A few marches are out already, so the map moves from the first minute.
	for id: String in e._s["sites"].keys():
		var site: Dictionary = e._s["sites"][id]
		if e._s["marches"].size() < 4 and site.has("mix"):
			e.Rivals._gather(e, site, id)


static func _count(e: RefCounted, kind: String) -> int:
	var n: int = 0
	for id: String in e._s["sites"]:
		n += 1 if e._s["sites"][id]["kind"] == kind else 0
	return n


static func _add(e: RefCounted, kind: String, spot: Array, level: int, resource: String = "") -> String:
	var id: String = e._new_id(kind)
	var site: Dictionary = {"kind": kind, "x": spot[0], "y": spot[1], "level": level, "owner": "", "name": "", "known": {}}
	e._s["sites"][id] = site
	match kind:
		"rival", "guild":
			site["owner"] = id
			var names: Array = e._c["rivals"]["names"][kind]
			site["name"] = names[(_count(e, kind) - 1) % names.size()]
			e.Rivals.settle_in(e, site)
		"nest", "monster":
			stock_aliens(e, site)
		"deposit":
			site["resource"] = resource if resource != "" else ["alloy", "energy"][e._roll(2)]
			site["amount"] = _amount(e, level)
			site["respawns"] = 0
	return id


## How strong each alien of a tier is, against tier 1.
static func power_bp(e: RefCounted, level: int) -> int:
	return e._grow(FULL, e._c["map"]["alien_growth_bp"], level - 1)


static func _amount(e: RefCounted, level: int) -> int:
	return e._grow(e._c["map"]["deposit_amount"], e._c["map"]["reward_growth_bp"], level - 1)


## The aliens at a nest (two kinds) or in a pack (one kind). A tier adds numbers and a little strength.
static func stock_aliens(e: RefCounted, site: Dictionary) -> void:
	var map: Dictionary = e._c["map"]
	var kind: String = site["kind"]
	var kinds: Array = e._aliens.keys().filter(func(id: String) -> bool: return int(e._units[e._aliens[id]]["max_per_army"]) == 0)
	var supply: int = int(map[kind + "_supply"]) + int(map[kind + "_supply_per_tier"]) * (int(site["level"]) - 1)
	var first: String = kinds[e._roll(kinds.size())]
	site["units"] = {}
	site["power_bp"] = power_bp(e, site["level"])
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
static func _near(e: RefCounted, center: Array, from_tiles: int, to_tiles: int) -> Array:
	for i in 60:
		var spot: Array = [int(center[0]) + e._roll(to_tiles * 2 + 1) - to_tiles, int(center[1]) + e._roll(to_tiles * 2 + 1) - to_tiles]
		var away: int = e._distance(spot, center)
		if away >= from_tiles * 100 and away <= to_tiles * 100 and _is_free(e, spot):
			return spot
	return free_spot(e, center, 0)


static func _is_free(e: RefCounted, spot: Array) -> bool:
	var map: Dictionary = e._c["map"]
	if int(spot[0]) < 1 or int(spot[1]) < 1 or int(spot[0]) > int(map["width"]) - 2 or int(spot[1]) > int(map["height"]) - 2:
		return false
	for id: String in e._s["sites"]:
		var site: Dictionary = e._s["sites"][id]
		if maxi(absi(int(site["x"]) - int(spot[0])), absi(int(site["y"]) - int(spot[1]))) < CLEAR_TILES:
			return false
	return true


## A free tile at least `away` tiles from a point, in the same ring when away is above 0 and the point is a colony that flees.
static func free_spot(e: RefCounted, from: Array, away: int) -> Array:
	var map: Dictionary = e._c["map"]
	var last: Array = from.duplicate()
	for i in 200:
		var spot: Array = [1 + e._roll(int(map["width"]) - 2), 1 + e._roll(int(map["height"]) - 2)]
		if not _is_free(e, spot):
			continue
		last = spot
		if e._distance(spot, from) >= away * 100:
			return spot
	return last


## 0 the center, 1 the middle ring, 2 the outer ring.
static func ring(e: RefCounted, spot: Array) -> int:
	var map: Dictionary = e._c["map"]
	var out: int = e._distance(spot, [int(map["width"]) / 2, int(map["height"]) / 2])
	var half: int = int(map["width"]) * 50
	return 0 if out * 3 < half else (1 if out * 3 < half * 2 else 2)


static func _tier_at(e: RefCounted, spot: Array, kind: String) -> int:
	var tier: int = [8, 4, 1][ring(e, spot)] + e._roll([3, 4, 3][ring(e, spot)])
	return mini(tier, 6) if kind == "deposit" else tier


## Something cleared or emptied comes back: a nest where it was, a pack or a deposit somewhere new.
static func respawn(e: RefCounted, site: Dictionary) -> void:
	var map: Dictionary = e._c["map"]
	site["known"] = {}
	if site["kind"] != "nest":
		var home: Array = e._spot(HOME)
		var spot: Array = _near(e, home, 3, int(map["near_tiles"]) * 2) if e._roll(3) > 0 else free_spot(e, home, 0)
		site["x"] = spot[0]
		site["y"] = spot[1]
		# near the player, as strong as the player can use
		var tier: int = _tier_at(e, spot, site["kind"])
		if e._distance(spot, home) < 1300:
			tier = maxi(tier, e.nexus() - 1 + e._roll(2))
			if site["kind"] == "monster":  # the more you hunt today, the bigger what comes
				tier = maxi(tier, mini(e.nexus() + int(e._today()["hunts"]) / int(map["hunts_per_tier"]) - 1, e.nexus() + int(map["tier_above_nexus"])))
		site["level"] = clampi(tier, 1, 6 if site["kind"] == "deposit" else 10)
	if site["kind"] == "deposit":
		site["amount"] = _amount(e, site["level"])
		site["respawns"] = 0
	else:
		stock_aliens(e, site)


## Packs roam: every hour one that nobody marches on moves on, so the map changes.
static func hourly(e: RefCounted) -> void:
	var idle: Array = []
	for id: String in e._s["sites"]:
		var site: Dictionary = e._s["sites"][id]
		if site["kind"] == "monster" and int(site["respawns"]) == 0:
			idle.append(id)
	for march: Dictionary in e._s["marches"]:
		idle.erase(march["to_site"])
	if not idle.is_empty():
		respawn(e, e._s["sites"][idle[e._roll(idle.size())]])
