extends RefCounted
## Contested sites that open and close: a Chorus ship comes down in two pieces, the
## hull (alloy and energy) and the core (glass), too far apart to hold both easily.
## Whoever beats the guard holds a piece, and what they strip from it grows faster
## the longer they stay, up to what the army can carry. It's theirs once it's home:
## a rival who takes the piece takes most of it. So the choice is how long to stay.
## None comes down while the player is away. e is the empire.

const FULL := 10000
const HOUR := 3600
const HOME := "home"


static func start(e: RefCounted, now: int) -> void:
	e._s["wrecks"] = {"next_at": now + int(e._c["wrecks"]["every_s"]), "waits": 0}


## The player is back: one that waited for them comes down soon.
static func acted(e: RefCounted) -> void:
	var mine: Dictionary = e._s["wrecks"]
	if int(mine["waits"]) == 1:
		mine["waits"] = 0
		mine["next_at"] = int(e._s["clock"]) + int(e._c["wrecks"]["back_s"])


static func next_moment(e: RefCounted) -> int:
	return 1 << 40 if int(e._s["wrecks"]["waits"]) == 1 else int(e._s["wrecks"]["next_at"])


static func step(e: RefCounted, now: int) -> void:
	if next_moment(e) > now:
		return
	var rules: Dictionary = e._c["wrecks"]
	var mine: Dictionary = e._s["wrecks"]
	if now - int(e._s["invasion"]["acted_at"]) > int(e._c["invasions"]["away_s"]):
		mine["waits"] = 1
		return
	mine["next_at"] = now + int(rules["every_s"])
	if e.nexus() < int(rules["from_nexus"]) or e._index.count("wreck") > 0:
		return
	for piece: Dictionary in rules["pieces"]:
		var spot: Array = e.WorldMap._near(e, e._spot(HOME), piece["from_tiles"], piece["to_tiles"])
		var id: String = e.WorldMap._add(e, "wreck", spot, clampi(e.nexus() + int(piece["tier"]), 1, e._c["max_level"]))
		var site: Dictionary = e._s["sites"][id]
		site.merge({"piece": piece["id"], "opens_at": now + int(rules["notice_s"]), "closes_at": now + int(rules["notice_s"]) + int(rules["open_s"]), "respawns_at": now + int(rules["notice_s"])}, true)
		e._index.site(id)
		e._emit("wreck_down", {"site": id, "piece": piece["id"], "opens_at": site["opens_at"], "closes_at": site["closes_at"]})


## A wreck opens, may be contested every few minutes, and is gone when it closes. Whoever holds it has left by then.
static func tick(e: RefCounted, id: String, site: Dictionary, now: int) -> void:
	if now >= int(site["closes_at"]):
		var holder: Dictionary = e._holder(id)
		if not holder.is_empty():
			e._leave(holder)
		e._s["sites"].erase(id)
		e._emit("wreck_closed", {"site": id, "piece": site["piece"]})
		return
	if now == int(site["opens_at"]):
		e._emit("wreck_open", {"site": id, "piece": site["piece"], "closes_at": site["closes_at"]})
	site["respawns_at"] = mini(now + int(e._c["wrecks"]["contest_every_s"]), site["closes_at"])
	_contest(e, id, site, now)


## One rival nearby may come for it, whoever holds it. The player's own is fought for under the rules for the map: never while
## they're protected, and counted among the day's.
static func _contest(e: RefCounted, id: String, site: Dictionary, now: int) -> void:
	var rules: Dictionary = e._c["wrecks"]
	var ours: bool = e._holder(id).get("owner", "") == HOME
	if e._roll(FULL) >= int(rules["contest_bp"]) or (ours and e.Rivals._raids_today(e, now, false) >= int(e._c["fairness"]["ai_field_raids_per_day"])):
		return
	for march: Dictionary in e._index.marches_to(id):
		if march["order"] == "attack" and march["phase"] == "out" and march["owner"] != HOME:
			return
	var able: Array = e._index.around(e._spot(id), rules["contest_tiles"]).filter(func(from: String) -> bool:
		var rival: Dictionary = e._s["sites"][from]
		return rival["kind"] == "rival" and absi(int(rival["level"]) - e.nexus()) <= 3 and rival["plan"] == "" and e.Rivals._march_of(e, from).is_empty() \
			and e._attack_blocked(from, rival["level"], id) == "" and (not ours or e.Rivals._may_touch_player(e, rival, now)))
	if able.is_empty():
		return
	var by: String = e.Rivals._pick(e, able)
	if ours:
		e.Rivals._count_raid(e, by, id, now)
	e.Rivals._send(e, e._s["sites"][by], "attack", id, e.Rivals._army(e, e._s["sites"][by], 80))


static func _piece(e: RefCounted, site: Dictionary) -> Dictionary:
	for piece: Dictionary in e._c["wrecks"]["pieces"]:
		if piece["id"] == site["piece"]:
			return piece
	return {}


## What `seconds` at a piece strip from it: the second half of the time pays three times the first.
static func pay(e: RefCounted, site: Dictionary, seconds: int) -> Dictionary:
	var open: int = maxi(int(e._c["wrecks"]["open_s"]), 1)
	var out: Dictionary = {}
	var piece: Dictionary = _piece(e, site)
	for resource: String in piece["pays"]:
		var most: int = int(piece["pays"][resource])
		if resource != "glass":
			most = e._grow(most, e._c["map"]["reward_growth_bp"], int(site["level"]) - 1)
		out[resource] = most * seconds / open * seconds / open
	return out


static func stripped(e: RefCounted, march: Dictionary, now: int) -> Dictionary:
	var room: int = maxi(e._carry_of(march["army"], e._owner_level(march["owner"]), march["owner"]) - e._sum(march["load"]), 0)
	var got: Dictionary = pay(e, e._site(march["to_site"]), clampi(now - int(march["starts"]), 0, int(e._c["wrecks"]["open_s"])))
	return e._fit(got, room)


## The fields world() adds for one.
static func row(e: RefCounted, id: String, site: Dictionary) -> Dictionary:
	var holder: Dictionary = e._holder(id)
	return {"piece": site["piece"], "opens_at": site["opens_at"], "closes_at": site["closes_at"], "pays": pay(e, site, e._c["wrecks"]["open_s"]), "owner": holder.get("owner", ""),
		"held_since": holder.get("starts", 0), "stripped": stripped(e, holder, e._s["clock"]) if holder.get("owner", "") == HOME else {}}
