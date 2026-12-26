extends RefCounted
## The Chorus marches on the base (docs/BUILD_PROMPT.md, "Base invasions"): the
## first swarm in a new player's first quarter of an hour, then one every few
## hours or when the player calls one. It's seen coming, and it's lost only by a
## base that isn't ready. Losing costs the reward and wounds, never resources, and
## nobody dies. None arrives once the player has been away for an hour, so a
## swarm is never why a sleeper loses the night. e is the empire.

const FULL := 10000
const HOME := "home"
const DAY := 86400


static func start(e: RefCounted, now: int) -> void:
	e._s["invasion"] = {"first": 1, "acted_at": 0, "level": 0, "army": {}, "from": [], "departs": 0, "arrives": 0, "called_at": 0, "calls": 0, "calls_from": 0,
		"next_at": now + int(e._c["invasions"]["first_s"]) + e._roll(e._c["invasions"]["first_spread_s"])}


## The player did something. A swarm that waited for them to come back gives them a moment first.
static func acted(e: RefCounted) -> void:
	var mine: Dictionary = e._s["invasion"]
	if _waits(e):
		mine["next_at"] = maxi(int(mine["next_at"]), int(e._s["clock"]) + int(e._c["invasions"]["back_s"]))
	mine["acted_at"] = e._s["clock"]
	e._s["lost_away"] = 0
	e._s["fell_away"] = 0
	e.Wrecks.acted(e)


static func _march_s(e: RefCounted) -> int:
	return e._c["invasions"]["first_march_s" if int(e._s["invasion"]["first"]) == 1 else "march_s"]


## Whether the next swarm would arrive with the player gone too long, so that it waits for them.
static func _waits(e: RefCounted) -> bool:
	var mine: Dictionary = e._s["invasion"]
	return int(mine["next_at"]) + _march_s(e) > int(mine["acted_at"]) + int(e._c["invasions"]["away_s"])


static func next_moment(e: RefCounted) -> int:
	var mine: Dictionary = e._s["invasion"]
	if int(mine["arrives"]) > 0:
		return mine["arrives"]
	return 1 << 40 if _waits(e) else int(mine["next_at"])


static func step(e: RefCounted, now: int) -> void:
	if next_moment(e) > now:
		return
	if int(e._s["invasion"]["arrives"]) > 0:
		_land(e, now)
	elif e._attack_on_home().is_empty():
		_set_out(e, now)
	else:
		e._s["invasion"]["next_at"] = now + int(e._c["invasions"]["back_s"])  # one fight at a time


static func _blocked(e: RefCounted) -> String:
	var mine: Dictionary = e._s["invasion"]
	if not e._attack_on_home().is_empty():
		return "attack_coming"
	return "too_soon" if int(mine["called_at"]) > 0 and int(e._s["clock"]) < int(mine["called_at"]) + int(e._c["invasions"]["call_every_s"]) else ""


static func call_now(e: RefCounted) -> String:
	var why: String = _blocked(e)
	if why == "":
		var mine: Dictionary = e._s["invasion"]
		var before: int = _calls(e)
		if before == 0:
			mine["calls_from"] = e._s["clock"]
		mine["calls"] = before + 1
		mine["called_at"] = e._s["clock"]
		_set_out(e, e._s["clock"], before)
	return why


## The swarms the player called in the 24 hours from the first of them. Each makes the next one they call bigger.
static func _calls(e: RefCounted) -> int:
	var mine: Dictionary = e._s["invasion"]
	return int(mine["calls"]) if int(e._s["clock"]) - int(mine["calls_from"]) < DAY else 0


static func _set_out(e: RefCounted, now: int, called_before: int = 0) -> void:
	var rules: Dictionary = e._c["invasions"]
	var mine: Dictionary = e._s["invasion"]
	var first: bool = int(mine["first"]) == 1
	var level: int = e.nexus()
	var home: Array = e._spot(HOME)
	mine["from"] = home
	var nearest: int = 1 << 30
	for id: String in e._index.around(home, 40):
		if e._kind(id) == "nest" and e._distance(e._spot(id), home) < nearest:
			nearest = e._distance(e._spot(id), home)
			mine["from"] = e._spot(id)
	var supply: int = _supply(e, level, called_before)
	var kinds: Array = e._aliens.keys().filter(func(id: String) -> bool: return int(e._units[e._aliens[id]]["max_per_army"]) == 0)
	mine["army"] = {}
	for share: int in rules["mix_percent"]:
		var kind: String = kinds[e._roll(kinds.size())]
		kinds.erase(kind)
		mine["army"][kind] = maxi(supply * share / 100 / int(e._units[e._aliens[kind]]["supply"]), 1)
	mine["level"] = level
	mine["departs"] = now
	mine["arrives"] = now + _march_s(e)
	e._emit("invasion_incoming", {"arrives": mine["arrives"], "first": first, "army": mine["army"].duplicate()})


## How big a swarm is.
static func _supply(e: RefCounted, level: int, called_before: int) -> int:
	var rules: Dictionary = e._c["invasions"]
	var share: int = rules["first_share_bp" if int(e._s["invasion"]["first"]) == 1 else "share_bp"]
	return e.supply_limit(level) * share / FULL * (FULL + int(rules["called_growth_bp"]) * called_before) / FULL


## What winning pays. pays_bp is the taper's share: a win counts as a hunt.
static func _reward(e: RefCounted, level: int, pays_bp: int) -> Dictionary:
	var out: Dictionary = {}
	var rules: Dictionary = e._c["invasions"]
	for id: String in rules["reward"]:
		var whole: int = int(rules["reward"][id]) if id == "glass" else e._grow(rules["reward"][id], e._c["map"]["reward_growth_bp"], level - 1)
		out[id] = whole * pays_bp / FULL
	return out


static func _speedup(e: RefCounted, level: int, pays_bp: int) -> int:
	return int(e._c["invasions"]["speedup_per_level_s"]) * level * pays_bp / FULL


static func _swarm(e: RefCounted) -> Array:
	var power: int = e.WorldMap.power_bp(e, e._s["invasion"]["level"])
	var out: Array = []
	for id: String in e._s["invasion"]["army"]:
		out.append(e._unit_stack(id, e._s["invasion"]["army"][id], power, power))
	return out


## Everyone at home now, helpers included, and the towers. Fills each group's "stacks".
static func _guard(e: RefCounted, groups: Array) -> Array:
	var out: Array = []
	for group: Dictionary in groups:
		var stand: int = e._stand(HOME, "garrison", e.Rift.at_home(e, group["owner"], "chorus"))
		group["stacks"] = []
		for unit: String in group["units"]:
			group["stacks"].append(e._unit_stack(unit, group["units"][unit], stand, FULL, e._owner_level(group["owner"]), e.Veterans.strength(e, group["owner"])))
		out.append_array(group["stacks"])
	e._tower_stacks(e.nexus(), e._towers_of(e.nexus(), e._c["base_defense"]["order"]), e._stand(HOME, "towers"), out, e._walls_bp(HOME))
	return out


static func _land(e: RefCounted, now: int) -> void:
	var rules: Dictionary = e._c["invasions"]
	var mine: Dictionary = e._s["invasion"]
	var first: bool = int(mine["first"]) == 1
	var level: int = mine["level"]
	var groups: Array = e._defenders(HOME)
	var swarm: Array = _swarm(e)
	var guard: Array = _guard(e, groups)
	var strength: Dictionary = {"you": e.Fight.strength(guard), "them": e.Fight.strength(swarm)}
	var result: Dictionary = e.Fight.resolve(e._c["fight"], swarm, guard)
	var won: bool = not result["won"]
	var hurt: Dictionary = {}
	for group: Dictionary in groups:
		var lost: Dictionary = {}
		for stack: Dictionary in group["stacks"]:
			if int(stack["left"]) < int(stack["count"]):
				lost[stack["id"]] = int(stack["count"]) - int(stack["left"])
		if group["march"] != null:
			group["march"]["army"] = e._minus(group["march"]["army"], lost)
			group["march"]["wounded"] = e._plus(group["march"]["wounded"], lost)
			hurt = e._plus(hurt, lost)
			if group["march"]["army"].is_empty():
				e._leave(group["march"])
			continue
		var unhurt: Dictionary = e._admit(lost)  # no bed: they fight on instead of dying
		lost = e._minus(lost, unhurt)
		for unit: String in lost:
			e._s["units"][unit]["home"] -= int(lost[unit])
		hurt = e._plus(hurt, lost)
	var loot: Dictionary = {}
	var speedup: int = 0
	if won:
		var pays: int = e._taper("hunts")  # like any other fight with the Chorus
		loot = e._gain(_reward(e, level, pays), "won")
		speedup = _speedup(e, level, pays)
		e._win_speedup(speedup)
	var yours: Dictionary = e._side(guard, hurt)
	for unit: String in yours:
		if e._units.has(unit):
			yours[unit]["lost"] = int(hurt.get(unit, 0))
	var spot: Array = e._spot(HOME)
	var report: String = e._file({
		"kind": "battle", "invasion": true, "first": first, "site": HOME, "site_kind": "home", "place": e._site(HOME)["name"], "level": e.nexus(), "x": spot[0], "y": spot[1],
		"attacking": false, "won": won, "them": {"site": "", "name": "", "level": level}, "commander": "", "sides": {"you": yours, "them": e._side(swarm, {})},
		"strength": strength, "towers": e._towers_of(e.nexus(), e._c["base_defense"]["order"]), "breach": result["breach"], "base_damage_bp": result["base_damage_bp"],
		"loot": loot, "loot_waiting": {}, "speedup_s": speedup, "no_bed": {}, "scouted": false, "overrun": false, "revenge": false, "why": e._why(result["reasons"], false), "honors": 0, "ranks": {"you": e.Veterans.rank(e, HOME), "them": 0},
	})
	mine["first"] = 0
	mine["army"] = {}
	mine["departs"] = 0
	mine["arrives"] = 0
	mine["next_at"] = now + int(rules["every_s"])
	e._emit("invasion", {"won": won, "report": report, "first": first})


static func status(e: RefCounted) -> Dictionary:
	var mine: Dictionary = e._s["invasion"]
	var coming: bool = int(mine["arrives"]) > 0
	var level: int = int(mine["level"]) if coming else e.nexus()
	var pays: int = e._taper_now("hunts", 1)
	var out: Dictionary = {"coming": coming, "first": int(mine["first"]) == 1, "level": level, "departs": mine["departs"], "arrives": mine["arrives"],
		"army": mine["army"].duplicate(), "strength": {}, "reward": _reward(e, level, pays), "speedup_s": _speedup(e, level, pays), "called_supply": _supply(e, e.nexus(), _calls(e)), "next_at": 0 if coming else maxi(int(mine["next_at"]), int(e._s["clock"])), "blocked": _blocked(e),
		"next_called_bp": FULL + int(e._c["invasions"]["called_growth_bp"]) * _calls(e)}
	if coming:
		out["x"] = mine["from"][0]
		out["y"] = mine["from"][1]
		out["strength"] = {"you": e.Fight.strength(_guard(e, e._defenders(HOME))), "them": e.Fight.strength(_swarm(e))}
	return out


## The swarm as call_help() and the guild see it: something that arrives at the base.
static func as_march(e: RefCounted) -> Dictionary:
	var mine: Dictionary = e._s["invasion"]
	return {"id": "invasion%d" % int(mine["arrives"]), "owner": "", "to_site": HOME, "arrives": mine["arrives"]} if int(mine["arrives"]) > 0 else {}
