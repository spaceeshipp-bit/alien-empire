extends RefCounted
## Veteran rank (docs/milestones/EMPIRE.md, D-062): honors for beating worthy rivals in
## fights the player starts, and ranks that make the player's own troops better on top
## of the soft-capped pool. A season ends every 30 days and half the rank stays. Rivals
## have a rank a little below a 4-hour player's. e is the empire.

const FULL := 10000
const DAY := 86400
const HOME := "home"


static func start(e: RefCounted, now: int) -> void:
	e._s["veteran"] = {"rank": 0, "honors": 0, "floor": 0, "since": now, "season": 0, "wins": 0, "earned": 0}


## What a rank costs, from the one below it.
static func cost(e: RefCounted, rank: int) -> int:
	return int(e._c["veterans"]["cost_first"]) + int(e._c["veterans"]["cost_step"]) * (rank - 1)


static func rank(e: RefCounted, owner: String) -> int:
	if owner == HOME:
		return int(e._s["veteran"]["rank"])
	var site: Dictionary = e._site(owner)
	return of_rival(e, site, usual(e)) if site.get("kind", "") in ["rival", "guild"] else 0


## The rank rivals have by now, before their temperament.
static func usual(e: RefCounted) -> int:
	var rules: Dictionary = e._c["veterans"]
	var age: int = int(e._s["clock"]) - int(e._s["veteran"]["since"])
	var out: int = 0
	var from: int = rules["rival_from_s"]
	while true:
		var last: bool = age < int(rules["season_s"])
		var honors: int = maxi(mini(age, rules["season_s"]) - from, 0) / 3600 * int(rules["rival_per_day"]) / 24
		while out < int(rules["ranks"]) and honors >= cost(e, out + 1):
			out += 1
			honors -= cost(e, out)
		if last:
			return out
		out = out * int(rules["season_keeps_bp"]) / FULL
		age -= int(rules["season_s"])
		from = 0
	return out


## The daring ones fight more: a rival's temperament moves its rank a little.
static func of_rival(e: RefCounted, site: Dictionary, usually: int) -> int:
	if int(site["level"]) < int(e._c["honors"]["from_nexus"]):
		return 0
	var spread: int = e._c["veterans"]["rival_spread"]
	var daring: int = int(e.Rivals._temper_row(e, site)["attack_player"]) if site.has("temper") else 10 * spread
	return clampi(usually + mini(daring / 10, 2 * spread) - spread, 0, e._c["veterans"]["ranks"])


static func bp(e: RefCounted, rank_now: int) -> int:
	return FULL + rank_now * int(e._c["veterans"]["bp_per_rank"])


## What an owner's troops fight at because of their rank: 10000 is without one.
static func strength(e: RefCounted, owner: String) -> int:
	return bp(e, rank(e, owner)) if owner != "" else FULL


## Whether beating this foe is worth honors: strengths of the two sides, the player's own supply in it and the foe's level.
static func worthy(e: RefCounted, ours: int, theirs: int, supply: int, level: int) -> bool:
	var rules: Dictionary = e._c["honors"]
	return e.nexus() >= int(rules["from_nexus"]) and level >= e.nexus() - int(rules["levels_below"]) and theirs * FULL >= ours * int(rules["worthy_bp"]) \
		and supply * FULL >= e.supply_limit(e.nexus()) * int(rules["army_min_bp"])


static func _pays(e: RefCounted, win: int) -> int:
	var rules: Dictionary = e._c["honors"]
	for i in (rules["day_steps"] as Array).size():
		if win <= int(rules["day_steps"][i]):
			return int(rules["per_win"]) * int(rules["day_pays_bp"][i]) / FULL
	return int(rules["per_win"]) * int(rules["day_pays_bp"][-1]) / FULL


static func _wins_today(e: RefCounted) -> int:
	return int(e._today().get("worthy", 0))


## A worthy fight is over. Returns the honors it paid, below 0 for a loss.
static func settle(e: RefCounted, won: bool, may_cost: bool = true) -> int:
	var mine: Dictionary = e._s["veteran"]
	if won:
		var today: Dictionary = e._today()
		today["worthy"] = _wins_today(e) + 1
		var pays: int = _pays(e, today["worthy"])
		mine["wins"] = int(mine["wins"]) + 1
		mine["earned"] = int(mine["earned"]) + pays
		if int(mine["rank"]) >= int(e._c["veterans"]["ranks"]):
			return 0  # nothing left to earn this season
		mine["honors"] = int(mine["honors"]) + pays
		while int(mine["rank"]) < int(e._c["veterans"]["ranks"]) and int(mine["honors"]) >= cost(e, int(mine["rank"]) + 1):
			mine["rank"] = int(mine["rank"]) + 1
			mine["honors"] = int(mine["honors"]) - cost(e, mine["rank"])
			e._emit("rank_up", {"rank": mine["rank"], "bonus_bp": bp(e, mine["rank"]) - FULL})
		if int(mine["rank"]) >= int(e._c["veterans"]["ranks"]):
			mine["honors"] = 0
		return pays
	if not may_cost:
		return 0
	var had: int = mine["honors"]
	var left: int = had - int(e._c["honors"]["lost_costs"])
	if left < 0 and int(mine["rank"]) > int(mine["floor"]):
		left += cost(e, mine["rank"])
		mine["rank"] = int(mine["rank"]) - 1
		mine["honors"] = left
		e._emit("rank_lost", {"rank": mine["rank"]})
		return -int(e._c["honors"]["lost_costs"])
	mine["honors"] = maxi(left, 0)
	return int(mine["honors"]) - had


## What a fight would pay or cost, or {} when the two sides aren't known.
static func stake(e: RefCounted, sides: Array, supply: int, foe: String) -> Dictionary:
	if sides.is_empty():
		return {}
	if foe == "" or not worthy(e, maxi(e.Fight.strength(sides[0]), 1), e.Fight.strength(sides[1]), supply, e._owner_level(foe)):
		return {"win": 0, "lose": 0}
	return {"win": _pays(e, _wins_today(e) + 1), "lose": int(e._c["honors"]["lost_costs"])}


static func next_moment(e: RefCounted) -> int:
	return int(e._s["veteran"]["since"]) + (int(e._s["veteran"]["season"]) + 1) * int(e._c["veterans"]["season_s"])


static func step(e: RefCounted, now: int) -> void:
	if next_moment(e) > now:
		return
	var mine: Dictionary = e._s["veteran"]
	var from: int = mine["rank"]
	mine["season"] = int(mine["season"]) + 1
	mine["rank"] = from * int(e._c["veterans"]["season_keeps_bp"]) / FULL
	mine["floor"] = mine["rank"]
	mine["honors"] = 0
	if from > 0:
		e._emit("season_over", {"from": from, "rank": mine["rank"]})


static func status(e: RefCounted) -> Dictionary:
	var rules: Dictionary = e._c["veterans"]
	var mine: Dictionary = e._s["veteran"]
	var now: int = mine["rank"]
	var top: bool = now >= int(rules["ranks"])
	var wins: int = _wins_today(e)
	var until: int = 0
	for step_at: Variant in e._c["honors"]["day_steps"]:
		if until == 0 and wins < int(step_at):
			until = int(step_at) - wins
	return {"blocked": "" if e.nexus() >= int(e._c["honors"]["from_nexus"]) else "nexus_level", "from_nexus": e._c["honors"]["from_nexus"], "rank": now, "ranks": rules["ranks"], "bonus_bp": bp(e, now) - FULL,
		"next_bonus_bp": 0 if top else bp(e, now + 1) - FULL, "honors": mine["honors"], "next_cost": 0 if top else cost(e, now + 1), "season_floor": mine["floor"], "season_ends": next_moment(e),
		"season_keeps": now * int(rules["season_keeps_bp"]) / FULL, "wins_today": wins, "win_pays": _pays(e, wins + 1), "pays_less_after": until, "day_ends": int(e._today()["starts"]) + DAY,
		"loss_costs": e._c["honors"]["lost_costs"], "wins": mine["wins"], "earned": mine["earned"]}
