extends RefCounted
## The empire game's rules (docs/milestones/EMPIRE.md, "The contract"). Pure
## logic: integers only, no nodes, no clock. Whoever owns it passes the time in,
## in whole seconds, so catching up after the app was closed is the same code as
## playing, and the same state, commands and times always give the same result.
##
## Everything that must survive a restart is in `_s`, plain JSON. JSON writes a
## Dictionary's keys sorted, so armies and mixes are kept sorted here too, and
## sites and marches are found through index.gd: a restart must not change the
## order in which things happen. Things that
## happen at a set time (an upgrade ends, a march arrives, a rival decides) are
## found and handled one at a time, in order, by advance().
## fight.gd resolves fights, world_map.gd fills the map, rivals.gd decides for
## the computer's colonies, roads.gd finds the ways, and rift.gd has the Rift and
## the commanders.

const Fight := preload("res://empire/fight.gd")
const WorldMap := preload("res://empire/world_map.gd")
const Rivals := preload("res://empire/rivals.gd")
const Rift := preload("res://empire/rift.gd")
const Field := preload("res://empire/field.gd")
const Wrecks := preload("res://empire/wrecks.gd")
const Goals := preload("res://empire/goals.gd")
const Guilds := preload("res://empire/guilds.gd")
const Wars := preload("res://empire/wars.gd")
const Lab := preload("res://empire/lab.gd")
const Veterans := preload("res://empire/veterans.gd")
const Invasion := preload("res://empire/invasion.gd")
const Roads := preload("res://empire/roads.gd")
const Index := preload("res://empire/index.gd")

const SAVE_VERSION := 5
const BUNDLE := "res://data/config_bundle.json"
const FULL := 10000
const HOUR := 3600
const HOME := "home"
const RESOURCES: Array[String] = ["alloy", "energy", "glass"]
const RAIDED: Array[String] = ["alloy", "energy"]  # what raids can take
const ORDERS: Array[String] = ["attack", "scout", "gather", "camp", "reinforce", "ambush", "siege"]
const WORKS: Array[String] = ["build", "train", "heal", "research"]  # what speed-ups work on
const REPORTS_KEPT := 50
## Every reason a command or a "blocked" field can give, besides "" for fine.
const REASONS: Array[String] = ["already_back", "already_called", "already_off", "already_on", "army_full", "attack_coming", "bad_slot", "bad_target", "batch_too_big", "builders_busy",
	"cannot_carry", "commander_busy", "deposit_taken", "empty_army", "entrenched", "gone", "guildmate", "just_overrun", "locked", "max_count", "max_level",
	"need_tile", "nexus_level", "no_ground", "no_way", "sealed", "too_many_gates", "no_march_slots", "no_room", "no_scouts", "no_troops", "no_wounded", "not_open", "no_attack", "nobody_free", "nobody_there", "no_speedups", "nothing_running", "not_enough_alloy", "not_enough_energy",
	"not_enough_glass", "nothing_waiting", "one_per_army", "others_first", "protected", "queue_busy", "rift", "save_damaged", "save_version", "shelter_full", "slot_taken", "storage_full",
	"tier_too_high", "tier_too_low", "tile_taken", "too_deep", "too_late", "lab_level", "no_gate", "rules_one", "works_full", "too_many_troops", "too_soon", "unknown", "upgrading"]
## Every key a battle report's "why" can have, and its args. Percentages compare you with them: 150 is half as much again.
const WHYS: Array[String] = ["more_strength", "less_strength",  # {0} percent
	"good_matchups", "bad_matchups",  # {0} percent
	"better_boosts", "worse_boosts",  # {0} percent
	"your_towers", "their_towers",  # {0} percent of the attacker's losses
	"your_walls", "their_walls",  # {0} percent of the attack that walls soaked
	"unit_beaten",  # your {0} fell to their {1}
	"unit_beat"]  # your {0} beat their {1}
## State fields that hold a moment, for a phone whose clock went back.
const TIMES: Array[String] = ["clock", "started", "at", "ends", "starts", "departs", "arrives", "res_at", "integrity_at", "next_act",
	"next_level", "next_mood", "respawns", "respawns_at", "next_glass", "protected_until", "rested_until", "ready_at", "plays_until", "yield_at", "day_start", "stale_at", "next_spawn", "next_at", "called_at", "calls_from", "acted_at", "to_arrives", "opens_at", "closes_at", "leaves_at", "since", "first_at", "fell_at"]

var _members: Dictionary = {}  # guild -> its colonies (guilds.gd), never saved
var _c: Dictionary = {}  # data.empire
var _units: Dictionary = {}  # unit id -> its raids.json and empire.json entries together
var _aliens: Dictionary = {}  # alien id -> the unit whose fighting it shares
var _buildings: Dictionary = {}  # type -> its config
var _tower_rows: Dictionary = {}  # tower id -> {class: rating}
var _unit_rows: Dictionary = {}  # class -> {class: rating}
var _flat_row: Dictionary = {}
var _supply: Dictionary = {}
var _s: Dictionary = {}
var _roads: Dictionary = {}  # roads.gd keeps its network here
var _index := Index.new()
var _events: Array = []
var _scooped: Dictionary = {}  # of the last raid's loot, what was waiting uncollected


# --- Setup, save and time ---------------------------------------------------

## A new empire. config is the config bundle or its "data"; {} reads the shipped one.
func new_game(config: Dictionary, seed: int, now: int) -> void:
	_configure(config)
	_events = []
	var start: Dictionary = _c["start"]
	_s = {
		"version": SAVE_VERSION, "seed": seed, "rng": (seed ^ 0x5DEECE66) & 0xFFFFFFFF, "next_id": 1, "clock": now, "started": now,
		"res": {}, "buildings": [], "units": {}, "training": [], "healing": {"units": {}, "ends": 0}, "marches": {}, "sites": {}, "reports": [],
		"boost": {"id": "", "ready_at": 0, "plays_until": 0}, "protected_until": now + int(_c["fairness"]["protected_s"]), "rested_until": 0, "rested_from": "",
		"integrity": 100, "integrity_at": now, "hits": [], "grudges": {}, "raids": [], "raids_won": 0, "called": "", "speedup_s": 0, "day": {"starts": now, "raids": 0, "hunts": 0}, "next_spawn": now + HOUR,
		"commanders": {}, "lab": Lab.fresh(), "rift": {"best": 0, "yield_at": now, "waiting": {}, "day_start": now, "repeats": 0},
		"totals": {},
	}
	if int(_s["rng"]) == 0:
		_s["rng"] = 1
	for id: String in RESOURCES:
		_s["res"][id] = int(start["resources"][id]) * HOUR
	for i in (start["buildings"] as Array).size():
		_s["buildings"].append({"id": _new_id("b"), "type": start["buildings"][i], "level": 1, "slot": i, "starts": 0, "ends": 0, "held": 0})
	for building: Dictionary in _s["buildings"]:  # a little to collect on the first visit
		building["held"] = _yield(_made_by(building["type"]), 1) * int(start["waiting_s"])
	for id: String in _units:
		_s["units"][id] = {"home": int(start["units"].get(id, 0)), "wounded": 0, "sheltered": 0}
	Rift.start(self)
	Invasion.start(self, now)
	Wrecks.start(self, now)
	Goals.start(self, now)
	Wars.start(self)
	Veterans.start(self, now)
	_index.rebuild(_s)
	_members = {}
	WorldMap.fill(self)
	Guilds.found(self)
	_members = {}


## Loads a save() (straight from JSON is fine). Returns "" or why it can't be used, and then nothing changed.
## Call advance(now) next for what happened meanwhile.
func restore(saved: Dictionary, now: int) -> String:
	if _c.is_empty():
		_configure({})
	var state: Variant = _whole(saved)
	if typeof(state) != TYPE_DICTIONARY or int(state.get("version", 0)) != SAVE_VERSION:
		return "save_version"
	for key: String in ["rng", "next_id", "clock", "res", "buildings", "units", "training", "healing", "marches", "sites", "reports", "boost", "hits", "commanders", "rift", "invasion"]:
		if not state.has(key):
			return "save_damaged"
	for id: String in RESOURCES:
		if typeof(state["res"].get(id)) != TYPE_INT:
			return "save_damaged"
	if typeof(state["sites"]) != TYPE_DICTIONARY or not state["sites"].has(HOME):
		return "save_damaged"
	_s = state
	_events = []
	if not _s.has("wrecks"):  # added since the save
		Wrecks.start(self, _s["clock"])
		Goals.start(self, _s["clock"])
	if not _s.has("lab"):
		_s["lab"] = Lab.fresh()
	if not _s.has("wars"):
		Wars.start(self)
	if not _s.has("veteran"):
		Veterans.start(self, _s["clock"])
	_index.rebuild(_s)
	_members = {}
	Guilds.found(self)
	_members = {}
	for id: String in _units:  # units added since the save
		if not _s["units"].has(id):
			_s["units"][id] = {"home": 0, "wounded": 0, "sheltered": 0}
	if now < int(_s["clock"]):  # the phone's clock went back: keep every wait as long as it was
		_shift(_s, now - int(_s["clock"]))
		_s["war_s"] = posmod(int(_s["wars"]["war_voice"]["opens_at"]), 24 * HOUR)  # the windows moved with everything else
		_index.rebuild(_s)
	return ""


func save() -> Dictionary:
	return _s.duplicate(true)


## Moves time to now and returns what happened, oldest first. A now in the past changes nothing.
func advance(now: int) -> Array:
	while true:
		var next: int = _next_moment()
		if next > now:
			break
		next = maxi(next, int(_s["clock"]))
		_accrue(next)
		_step(next)
	if now > int(_s["clock"]):
		_accrue(now)
	var out: Array = _events
	_events = []
	return out


func clock() -> int:
	return _s["clock"]


func _configure(config: Dictionary) -> void:
	if config.is_empty():
		config = JSON.parse_string(FileAccess.get_file_as_string(BUNDLE))
	var data: Dictionary = _whole(config.get("data", config))
	_c = data["empire"]
	_supply = data["raids"]["supply"]
	var ratings: Dictionary = data["raids"]["ratings_bp"]
	_roads = {}
	_units = {}
	_aliens = {}
	_buildings = {}
	_tower_rows = {}
	_unit_rows = {}
	var raid_units: Dictionary = {}
	for unit: Dictionary in data["raids"]["units"]:
		raid_units[unit["id"]] = unit
	var classes: Dictionary = {}
	for enemy: Dictionary in data["enemies"]["enemies"]:
		classes[enemy["id"]] = enemy["class"]
	for unit: Dictionary in _c["units"]:
		var raid: Dictionary = raid_units[unit["id"]]
		var merged: Dictionary = unit.duplicate(true)
		merged["class"] = classes[raid["alien"]]
		merged["supply"] = unit.get("supply", raid["supply"])
		merged["retired"] = unit.get("retired", false)
		merged["siege_bp"] = raid["structure_bp"]
		merged["max_per_army"] = raid["max_per_army"]
		_units[unit["id"]] = merged
		_aliens[raid["alien"]] = unit["id"]
	for building: Dictionary in _c["buildings"]:
		_buildings[building["id"]] = building
	for a: String in _c["versus"]:
		_unit_rows[a] = {}
		_flat_row[a] = FULL
		for b: String in _c["versus"][a]:
			_unit_rows[a][b] = int(ratings[_c["versus"][a][b]])
	for tower: String in data["counters"]["counters"]:
		_tower_rows[tower] = {}
		for b: String in data["counters"]["counters"][tower]:
			var rating: String = data["counters"]["counters"][tower][b]["rating"]
			_tower_rows[tower][b] = 0 if rating == "cant_hit" else int(ratings[rating])


## JSON has no integers, so whole numbers come back as floats: this turns them into integers again.
static func _whole(value: Variant) -> Variant:
	match typeof(value):
		TYPE_FLOAT:
			return int(value)
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for key: Variant in value:
				out[key] = _whole(value[key])
			return out
		TYPE_ARRAY:
			return (value as Array).map(func(item: Variant) -> Variant: return _whole(item))
	return value


static func _shift(value: Variant, by: int) -> void:
	if typeof(value) == TYPE_DICTIONARY:
		for key: Variant in value:
			if typeof(value[key]) == TYPE_INT:
				if TIMES.has(key) and int(value[key]) != 0:
					value[key] = int(value[key]) + by
			else:
				_shift(value[key], by)
	elif typeof(value) == TYPE_ARRAY:
		for item: Variant in value:
			_shift(item, by)


## How long a garrison stays at a gate: a day, or until the war for its throne is over. When that war ends it stays for the
## warning, so that nobody loses a gate without a word.
func _hold_gate(march: Dictionary, over: bool = false) -> void:
	var ends: int = maxi(int(march["starts"]) + int(_c["gates"]["hold_s"]), Wars.gate_until(self, march["to_site"]))
	if over:
		ends = maxi(ends, int(_s["clock"]) + int(_c["gates"]["warn_s"]))
	if ends != int(march["ends"]) and (over or ends > int(march["ends"])):
		march["ends"] = ends
		march["warned"] = 0
		_index.march(march["id"])


## The player's garrisons at gates whose last hour has not been announced yet.
func _unwarned() -> Array:
	return _index.marches_by(HOME).filter(func(march: Dictionary) -> bool: return march["phase"] == "busy" and march["order"] == "hold" and _kind(march["to_site"]) == "gate" and int(march.get("warned", 0)) == 0)


func _next_moment() -> int:
	var next: int = _s["next_spawn"]
	for march: Dictionary in _unwarned():
		next = mini(next, maxi(int(march["ends"]) - int(_c["gates"]["warn_s"]), _s["clock"]))
	for building: Dictionary in _s["buildings"]:
		if int(building["ends"]) > 0:
			next = mini(next, building["ends"])
	for batch: Dictionary in _s["training"]:
		next = mini(next, batch["ends"])
	if int(_s["healing"]["ends"]) > 0:
		next = mini(next, _s["healing"]["ends"])
	if int(_s["lab"]["ends"]) > 0:
		next = mini(next, _s["lab"]["ends"])
	if String(_s["boost"]["id"]) != "":
		next = mini(next, _s["boost"]["ready_at"] if int(_s["boost"]["ready_at"]) > 0 else _s["boost"]["plays_until"])
	next = mini(next, Invasion.next_moment(self))
	next = mini(next, Wrecks.next_moment(self))
	next = mini(next, Wars.next_moment(self))
	next = mini(next, Veterans.next_moment(self))
	next = mini(next, _index.next_due())
	return next


## Everything due by `now`, which is the clock. The order is fixed.
func _step(now: int) -> void:
	for building: Dictionary in _s["buildings"]:
		if int(building["ends"]) > 0 and int(building["ends"]) <= now:
			_finish_building(building)
	for batch: Dictionary in _s["training"].duplicate():
		if int(batch["ends"]) <= now:
			_s["training"].erase(batch)
			_s["units"][batch["unit"]]["home"] += int(batch["count"])
			_emit("trained", {"unit": batch["unit"], "count": batch["count"]})
	var healing: Dictionary = _s["healing"]
	if int(healing["ends"]) > 0 and int(healing["ends"]) <= now:
		var healed: Dictionary = healing["units"]
		_s["healing"] = {"units": {}, "ends": 0}
		for id: String in healed:
			_s["units"][id]["home"] += int(healed[id])
		_emit("healed", {"army": healed})
	Lab.step(self, now)
	_step_boost(now)
	while true:
		var due: Array = _index.take(now)
		if due.is_empty():
			break
		var id: String = due[1]
		if not due[0]:
			_step_march(_s["marches"][id], now)
			_index.march(id)
			continue
		var site: Dictionary = _s["sites"][id]
		if site.has("next_act"):
			Rivals.act(self, site, now)
		elif site["kind"] == "wreck":
			Wrecks.tick(self, id, site, now)
		elif int(site.get("respawns", 0)) > 0:
			WorldMap.respawn(self, site)
		else:
			site["respawns_at"] = 0  # the Chorus comes back to a gate nobody holds
			if _holder(id).is_empty():
				WorldMap.stock_aliens(self, site)
		_index.site(id)
	Invasion.step(self, now)
	Wrecks.step(self, now)
	Wars.step(self, now)
	Veterans.step(self, now)
	for march: Dictionary in _unwarned():
		if int(march["ends"]) - int(_c["gates"]["warn_s"]) <= now:
			march["warned"] = 1
			_emit("gate_ending", {"site": march["to_site"], "name": _site(march["to_site"])["name"], "march": march["id"], "ends": march["ends"]})
	if int(_s["next_spawn"]) <= now:
		_s["next_spawn"] = int(_s["next_spawn"]) + HOUR
		WorldMap.hourly(self)


func _emit(kind: String, fields: Dictionary = {}) -> void:
	var event: Dictionary = {"at": int(_s["clock"]), "kind": kind}
	event.merge(fields)
	_events.append(event)


func _new_id(prefix: String) -> String:
	var n: int = _s["next_id"]
	_s["next_id"] = n + 1
	return "%s%d" % [prefix, n]


## Uniform enough for a map: xorshift32, kept in the save.
func _roll(below: int) -> int:
	var x: int = _s["rng"]
	x = (x ^ (x << 13)) & 0xFFFFFFFF
	x = x ^ (x >> 17)
	x = (x ^ (x << 5)) & 0xFFFFFFFF
	_s["rng"] = x
	return x % below if below > 0 else 0


# --- Numbers ----------------------------------------------------------------

## base * (growth ^ steps), each step rounded down on a value kept x1000.
static func _grow(base: int, growth_bp: int, steps: int) -> int:
	var value: int = base * 1000
	for i in steps:
		value = value * growth_bp / FULL
	return value / 1000


func _level_of(type: String) -> int:
	var best: int = 0
	for building: Dictionary in _s["buildings"]:
		if building["type"] == type:
			best = maxi(best, building["level"])
	return best


func nexus() -> int:
	return _level_of("command_nexus")


func _cost_of(type: String, level: int) -> Dictionary:
	var out: Dictionary = {}
	var base: Dictionary = _buildings[type]["cost"]
	var early: Array = _c["growth"]["early_cost_bp"]
	for id: String in base:
		var cost: int = _grow(base[id], _c["growth"]["cost_bp"], level - 1)
		if type == "command_nexus":
			cost = cost * int(_c["growth"]["nexus_multiplier_bp"]) / FULL
		if level <= early.size():
			cost = cost * int(early[level - 1]) / FULL
		if cost > 0:
			out[id] = cost
	return out


func _seconds_of(type: String, level: int) -> int:
	var growth: Dictionary = _c["growth"]
	var s: int = _grow(_buildings[type]["build_s"], growth["build_time_bp"], level - 1)
	if type == "command_nexus":
		s = s * int(growth["nexus_multiplier_bp"]) / FULL
	var early: Array = growth["early_time_bp"]
	if level <= early.size():
		s = s * int(early[level - 1]) / FULL
	return maxi(s * FULL / (FULL + Lab.bonus(self, HOME, "build_speed")) * (FULL - Rift.at_home(self, HOME, "build")) / FULL, 5)


## What a colony's buildings give at these levels. The player's come from their own; a rival has every building at its level.
func _yield(id: String, level: int) -> int:
	return _grow(_c["economy"][id + "_per_hour"], _c["growth"]["production_bp"], level - 1) if level > 0 and id != "" else 0


## What one of the player's producers makes in an hour.
func _makes(building: Dictionary) -> int:
	return _yield(_made_by(building["type"]), building["level"]) * (FULL + Lab.bonus(self, HOME, "production")) / FULL


static func _made_by(type: String) -> String:
	return "alloy" if type == "alloy_extractor" else ("energy" if type == "fusion_reactor" else "")


func _per_hour(id: String) -> int:
	var sum: int = 0
	for building: Dictionary in _s["buildings"]:
		if _made_by(building["type"]) == id:
			sum += _makes(building)
	return sum


## The most a producer holds before it stops, x3600.
func _held_cap(building: Dictionary) -> int:
	return _makes(building) * int(_c["economy"]["held_s"])


## Waiting in the producers, uncollected.
func _held(id: String) -> int:
	var sum: int = 0
	for building: Dictionary in _s["buildings"]:
		if _made_by(building["type"]) == id:
			sum += int(building["held"]) / HOUR
	return sum


func _cap(id: String, warehouse: int, nexus_level: int) -> int:
	if id == "glass":
		return _c["economy"]["glass_cap"]
	var cap: int = _grow(_c["economy"]["storage"], _c["growth"]["storage_bp"], maxi(warehouse, 1) - 1)
	return maxi(cap, int(_cost_of("command_nexus", mini(nexus_level + 1, int(_c["max_level"]))).get(id, 0)))


## What the player's Warehouse holds of a resource.
func _store(id: String) -> int:
	return _cap(id, _level_of("warehouse"), nexus()) * (FULL + (Lab.bonus(self, HOME, "storage") if id != "glass" else 0)) / FULL


func _secured(id: String, warehouse: int) -> int:
	if id == "glass":
		return _c["economy"]["glass_cap"]
	return _grow(_c["economy"]["secured"], _c["growth"]["secured_bp"], warehouse - 1) if warehouse > 0 else 0


func _accrue(now: int) -> void:
	var passed: int = now - int(_s["clock"])
	_s["clock"] = now
	if passed <= 0:
		return
	for building: Dictionary in _s["buildings"]:
		var id: String = _made_by(building["type"])
		if id != "" and int(building["level"]) > 0:
			building["held"] = maxi(int(building["held"]), mini(int(building["held"]) + _makes(building) * passed, _held_cap(building)))
	_s["res"]["alloy"] = maxi(int(_s["res"]["alloy"]) - _upkeep() * passed, 0)


## Alloy an hour that the player's camps, gathering teams and gates cost: a share of what the base makes for each.
func _upkeep() -> int:
	var share: int = 0
	for march: Dictionary in _index.marches_by(HOME):
		if march["phase"] == "busy" and march["order"] in ["camp", "gather", "hold"]:
			share += int(_c["economy"]["gate_upkeep_bp" if march["order"] == "hold" else "site_upkeep_bp"])
		elif march["phase"] == "busy" and march["order"] == "reinforce" and _kind(march["to_site"]) == "citadel":
			share += Wars.upkeep_bp(self, march["to_site"])
	return _per_hour("alloy") * share / FULL if share > 0 else 0


## Adds to the stores, up to the cap. Returns what fitted.
func _gain(what: Dictionary, source: String) -> Dictionary:
	var out: Dictionary = {}
	for id: String in what:
		var cap: int = _store(id) * HOUR
		var fits: int = clampi(cap - int(_s["res"][id]), 0, int(what[id]) * HOUR)
		_s["res"][id] = int(_s["res"][id]) + fits
		if fits > 0:
			out[id] = fits / HOUR
			_count(source + "_" + id, fits / HOUR)
	return out


## Running totals of where resources came from, for the pacing tool and later the stats screen.
func _count(key: String, by: int) -> void:
	if by > 0:
		_s["totals"][key] = int(_s["totals"].get(key, 0)) + by


func _lacks(cost: Dictionary) -> String:
	for id: String in cost:
		if int(_s["res"][id]) < int(cost[id]) * HOUR:
			return "not_enough_" + id
	return ""


func _pay(cost: Dictionary) -> void:
	Invasion.acted(self)
	for id: String in cost:
		_s["res"][id] = int(_s["res"][id]) - int(cost[id]) * HOUR


func supply_limit(level: int) -> int:
	return int(_supply["base"]) + int(_supply["per_nexus_level"]) * level


func _supply_of(army: Dictionary) -> int:
	var sum: int = 0
	for id: String in army:
		sum += int(army[id]) * int(_units[id]["supply"])
	return sum


func _carry_of(army: Dictionary, level: int, owner: String) -> int:
	var sum: int = 0
	for id: String in army:
		sum += int(army[id]) * int(_units[id]["load"])
	return _grow(sum, _c["growth"]["load_bp"], level - 1) * (FULL + _pool(Lab.bonus(self, owner, "carry"))) / FULL


func _army_limit() -> int:
	var army: Dictionary = _c["army"]
	return int(army["limit_supply"]) + int(army["limit_supply_per_barracks_level"]) * (_level_of("barracks") + _level_of("vehicle_factory") + _level_of("airfield")) \
		+ int(army["limit_supply_per_nexus_level"]) * nexus()


## Every soldier the player has, anywhere, in supply.
func _army_supply() -> int:
	var sum: int = _supply_of(_s["healing"]["units"])
	for id: String in _s["units"]:
		var row: Dictionary = _s["units"][id]
		sum += (int(row["home"]) + int(row["wounded"]) + int(row["sheltered"])) * int(_units[id]["supply"])
	for batch: Dictionary in _s["training"]:
		sum += int(batch["count"]) * int(_units[batch["unit"]]["supply"])
	for march: Dictionary in _index.marches_by(HOME):
		sum += _supply_of(march["army"]) + _supply_of(march["wounded"])
	return sum


func _beds() -> int:
	var level: int = _level_of("hospital")
	return _grow(_c["economy"]["hospital_beds"], _c["growth"]["beds_bp"], level - 1) if level > 0 else int(_c["economy"]["beds_without_hospital"])


func _beds_used() -> int:
	var sum: int = 0
	for id: String in _s["units"]:
		sum += int(_s["units"][id]["wounded"]) + int(_s["healing"]["units"].get(id, 0))
	return sum


func _integrity(holder: Dictionary, now: int) -> int:
	return mini(100, int(holder["integrity"]) + (now - int(holder["integrity_at"])) * int(_c["fairness"]["integrity_per_hour"]) / HOUR)


# --- What the screens read --------------------------------------------------

func resources() -> Dictionary:
	var out: Dictionary = {}
	for id: String in RESOURCES:
		var amount: int = int(_s["res"][id]) / HOUR
		out[id] = {"amount": amount, "cap": _store(id), "per_hour": _per_hour(id),
			"safe": mini(amount, _secured(id, _level_of("warehouse"))), "upkeep": _upkeep() if id == "alloy" else 0}
	return out


func buildings() -> Array:
	var out: Array = []
	for building: Dictionary in _s["buildings"]:
		var next: int = int(building["level"]) + 1
		var top: bool = next > int(_c["max_level"])
		out.append({"id": building["id"], "type": building["type"], "level": building["level"], "slot": building["slot"],
			"upgrade_starts": building["starts"], "upgrade_ends": building["ends"], "upgrade_cost": {} if top else _cost_of(building["type"], next),
			"upgrade_s": 0 if top else _seconds_of(building["type"], next), "blocked": _upgrade_blocked(building),
			"waiting": int(building["held"]) / HOUR, "waiting_cap": _held_cap(building) / HOUR})
	return out


## The buildings that can be put up: one entry per type, with how many stand already.
func buildable() -> Array:
	var out: Array = []
	for type: String in _buildings:
		var count: int = 0
		for building: Dictionary in _s["buildings"]:
			count += 1 if building["type"] == type else 0
		out.append({"type": type, "count": count, "max": _buildings[type]["max_count"], "unlock_nexus": _buildings[type]["unlock_nexus"],
			"cost": _cost_of(type, 1), "build_s": _seconds_of(type, 1), "blocked": _build_blocked(type)})
	return out


func troops() -> Dictionary:
	var out: Dictionary = {}
	for id: String in _units:
		var row: Dictionary = _s["units"][id]
		out[id] = {"home": row["home"], "away": 0, "wounded": int(row["wounded"]) + int(_s["healing"]["units"].get(id, 0)), "sheltered": row["sheltered"],
			"healing": int(_s["healing"]["units"].get(id, 0)), "training": 0, "training_ends": 0}
	for march: Dictionary in _index.marches_by(HOME):
		for id: String in march["army"]:
			out[id]["away"] += int(march["army"][id])
	for batch: Dictionary in _s["training"]:
		out[batch["unit"]]["training"] = batch["count"]
		out[batch["unit"]]["training_ends"] = batch["ends"]
	for id: String in _units:  # a retired kind shows for as long as somebody has one
		var row: Dictionary = out[id]
		if _units[id]["retired"] and int(row["home"]) + int(row["away"]) + int(row["wounded"]) + int(row["sheltered"]) + int(row["training"]) == 0:
			out.erase(id)
	return out


## What can be trained: cost and train_s for one, max for the most train() would take now.
func trainable() -> Array:
	var out: Array = []
	for id: String in _units:
		var unit: Dictionary = _units[id]
		if unit["retired"]:
			continue
		out.append({"unit": id, "building": unit["building"], "building_level": unit["building_level"], "cost": _unit_cost(id, nexus()), "train_s": _train_seconds(id, 1),
			"supply": unit["supply"], "class": unit["class"], "load": _carry_of({id: 1}, nexus(), HOME), "max": _train_max(id), "blocked": _train_blocked(id, 1)})
	return out


## Which kinds of troops an army does well against on the map, and which it should fear: {"strong": [classes], "weak": [classes]}.
func matchups(army: Dictionary) -> Dictionary:
	var out: Dictionary = {"strong": [], "weak": []}
	for theirs: String in _unit_rows:
		var deals: int = 0
		var takes: int = 0
		for id: String in army:
			var weight: int = int(army[id]) * int(_units[id]["supply"])
			deals += weight * int(_unit_rows[_units[id]["class"]][theirs])
			takes += weight * int(_unit_rows[theirs][_units[id]["class"]])
		if deals * 5 >= takes * 6 and deals > 0:
			out["strong"].append(theirs)
		elif takes * 5 >= deals * 6 and takes > 0:
			out["weak"].append(theirs)
	return out


func hospital() -> Dictionary:
	var hurt: Dictionary = _wounded()
	return {"beds": _beds(), "wounded": _beds_used(), "heal_cost": _heal_cost(hurt), "heal_s": _heal_seconds(hurt), "heal_ends": _s["healing"]["ends"], "blocked": _heal_blocked()}


## The colony's own numbers, for the base screen's header.
func status() -> Dictionary:
	var now: int = _s["clock"]
	var busy: int = 0
	for building: Dictionary in _s["buildings"]:
		busy += 1 if int(building["ends"]) > 0 else 0
	return {"nexus": nexus(), "integrity": _integrity(_s, now), "protected_until": _s["protected_until"] if int(_s["protected_until"]) > now else 0,
		"builders": _c["builders"], "builders_busy": busy, "slots": _c["slots"], "army_supply": _army_supply(), "army_limit": _army_limit(), "war_truce": Wars.truce(self), "repairs_until": _repairs_until(), "raiders_bp": _raiders_bp(), "raiders_grow_until": int(_s["started"]) + int(_c["fairness"]["raiders_grow_s"]), "towers": _towers_of(nexus(), _c["base_defense"]["order"])}


## The map, or only the sites in area = [x, y, width, height] in tiles, for a screen that shows a part of it. "canyons" (circles) divide
## the land, "bridges" are the ways across and who holds them. Those and
## the size are always there. The land is round: past land_radius from the middle there is none.
func world(area: Array = []) -> Dictionary:
	var out: Array = []
	var usual: int = Veterans.usual(self)
	for id: String in _s["sites"] if area.is_empty() else _index.within(int(area[0]), int(area[1]), int(area[0]) + int(area[2]) - 1, int(area[1]) + int(area[3]) - 1):
		var site: Dictionary = _s["sites"][id]
		var row: Dictionary = {"id": id, "kind": site["kind"], "x": site["x"], "y": site["y"], "level": nexus() if id == HOME else int(site["level"]),
			"owner": site["owner"], "name": site["name"], "region": _region(site["x"], site["y"]), "known": (site["known"] as Dictionary).duplicate(true), "respawns": int(site.get("respawns", 0)), "guild": Guilds.of(self, id)}
		if site["kind"] == "rival":
			row["rank"] = Veterans.of_rival(self, site, usual)
			row["enemy_until"] = _enemy_until(id)
			row["sworn"] = Rivals._sworn(self, id)
		if site["kind"] in ["camp", "gate"]:
			row["walls"] = int(site.get("walls", 0))
		if site["kind"] == "deposit":
			row["resource"] = site["resource"]
			row["amount"] = site["amount"]
			var holder: Dictionary = _holder(id)
			row["owner"] = holder.get("owner", "")
		elif site["kind"] == "monster":
			row["alien"] = site["alien"]
		elif site["kind"] == "camp":
			var holder: Dictionary = _holder(id)
			row["march"] = holder.get("id", "")
		elif site["kind"] == "gate":
			row["owner"] = _holder(id).get("owner", "")
			row["held_since"] = _holder(id).get("starts", 0)
			row["leaves_at"] = _holder(id).get("ends", 0) if _friends(HOME, row["owner"]) else 0
		elif site["kind"] == "wreck":
			row.merge(Wrecks.row(self, id, site), true)
		elif site["kind"] == "citadel":
			row["sealed"] = Wars.of(self, id)["state"] == "sealed"
			row["ruler"] = Wars.of(self, id)["ruler"]
			for voice: Dictionary in _c["map"]["citadels"]:
				if voice["id"] == id:
					row["bonus"] = voice["bonus"].duplicate()
		out.append(row)
	var held: Array = Roads.holders(self)
	var ways: Array = []
	for bridge: Dictionary in Roads.net(self)["bridges"]:
		ways.append({"id": bridge["id"], "x": bridge["x"], "y": bridge["y"], "between": bridge["between"].duplicate(), "owner": held[ways.size()]})
	return {"width": _c["map"]["width"], "height": _c["map"]["height"], "land_radius": _c["map"]["land_radius"], "canyons": _c["map"]["canyons"].map(func(canyon: Dictionary) -> Dictionary: return {"x": canyon["x"], "y": canyon["y"], "radius": canyon["radius"]}), "bridges": ways, "sites": out}


## The region a tile is in: the one whose middle is nearest. Only a name so far.
func _region(x: int, y: int) -> String:
	var best: String = ""
	var least: int = 1 << 40
	for region: Dictionary in _c["map"]["regions"]:
		var dx: int = int(region["x"]) - x
		var dy: int = int(region["y"]) - y
		if dx * dx + dy * dy < least:
			least = dx * dx + dy * dy
			best = region["id"]
	return best


func marches() -> Array:
	var out: Array = []
	for march: Dictionary in _index._marches(_s["marches"]):
		var at: Array = _position(march, _s["clock"])
		var row: Dictionary = {"id": march["id"], "owner": march["owner"], "order": march["order"], "from": march["from"].duplicate(), "to": march["to"].duplicate(), "path": march["path"].duplicate(true),
			"from_site": march["from_site"], "to_site": march["to_site"], "x": at[0], "y": at[1], "departs": march["departs"], "arrives": march["arrives"],
			"ends": march["ends"], "army": march["army"].duplicate(), "wounded": march["wounded"].duplicate(), "load": march["load"].duplicate(),
			"commander": march["commander"], "phase": march["phase"], "army_known": _army_known(march), "hostile": _hostile(march),
			"to_march": march.get("to_march", ""), "with": march.get("with", ""), "at_stake": {}}
		if row["hostile"]:
			row["at_stake"] = Field.at_stake(self, march)
		if not row["army_known"]:
			row["army"] = {}
			row["wounded"] = {}
			row["load"] = {}
			row["commander"] = ""
		out.append(row)
	return out


## Yours, a guildmate's, one that a Watchtower good enough sees coming, or one whose resting place you scouted while it was there.
func _army_known(march: Dictionary) -> bool:
	if march["owner"] == HOME or _kind(march["owner"]) == "guild":
		return true
	if _hostile(march) and _level_of("watchtower") >= int(_c["march"]["notice_army_level"]):
		return true
	return march["phase"] != "out" and int(march.get("seen", 0)) == 1


## On its way to attack your base, or troops of yours at a camp, a deposit, a gate or on a march.
func _hostile(march: Dictionary) -> bool:
	if march["order"] == "ambush":
		return march["owner"] != HOME and march["phase"] == "out" and _march(march["to_march"]).get("owner", "") == HOME
	return march["owner"] != HOME and march["order"] == "attack" and march["phase"] == "out" and (march["to_site"] == HOME or _holder(march["to_site"]).get("owner", "") == HOME)


func march_slots() -> Dictionary:
	var used: int = 0
	var scouts: int = 0
	for march: Dictionary in _index.marches_by(HOME):
		if march["order"] == "scout":
			scouts += 1
		else:
			used += 1
	var rules: Dictionary = _c["march"]
	var tower: int = _level_of("watchtower")
	return {"used": used, "max": int(rules["slots"]) + (1 if nexus() >= int(rules["extra_slot_nexus"]) else 0),
		"scouts_used": scouts, "scouts_max": int(rules["scout_slots"]) + tower / int(rules["watchtower_levels_per_scout"]) if tower > 0 else 0}


func reports() -> Array:
	return _s["reports"].duplicate(true)


func boosts() -> Array:
	var out: Array = []
	var now: int = _s["clock"]
	for boost: Dictionary in _c["boosts"]:
		var mine: bool = _s["boost"]["id"] == boost["id"]
		out.append({"id": boost["id"], "active": mine and int(_s["boost"]["ready_at"]) == 0, "ends": _s["boost"]["plays_until"] if mine else 0,
			"ready_at": _s["boost"]["ready_at"] if mine and int(_s["boost"]["ready_at"]) > now else 0,
			"attack_bp": _note_bp(boost, "attack_bp"), "defense_bp": _note_bp(boost, "defense_bp"), "cost": {"glass": boost["glass"]}, "blocked": _boost_blocked(boost["id"])})
	return out


## Your guildmates: {"id", "name", "level", "x", "y", "supply" at home, "room" for your troops, "helping" (a march of theirs at or on its way to
## your base, or ""), "helped" (yours at theirs), "attacked_at" (when an attack on them lands, or 0)}.
func guild() -> Array:
	var out: Array = []
	for id: String in _index.of_kind("guild"):
		var site: Dictionary = _s["sites"][id]
		var row: Dictionary = {"id": id, "name": site["name"], "level": site["level"], "x": site["x"], "y": site["y"], "supply": _supply_of(site["units"]),
			"room": _room_at(id), "helping": "", "helped": "", "attacked_at": 0}
		for march: Dictionary in _index.marches_by(id):
			if march["order"] == "reinforce" and march["phase"] != "back" and march["to_site"] == HOME:
				row["helping"] = march["id"]
		for march: Dictionary in _index.marches_to(id):
			if march["order"] == "reinforce" and march["phase"] != "back":
				if march["owner"] == HOME:
					row["helped"] = march["id"]
			elif march["order"] == "attack" and march["phase"] == "out":
				row["attacked_at"] = march["arrives"] if int(row["attacked_at"]) == 0 else mini(row["attacked_at"], march["arrives"])
		out.append(row)
	return out


## Every guild, ours first: {"id", "name" ("" for ours), "members", "supply", "level", "throne"}.
func guilds() -> Array:
	return Guilds.list(self)


## The two thrones and the wars for them (wars.gd, docs/milestones/EMPIRE.md).
func thrones() -> Array:
	return Wars.status(self)


## The throne our guildmates fight for, or "" for none.
func pick_war(id: String) -> String:
	Invasion.acted(self)
	return Wars.pick(self, id)


## The hour of the day (UTC) the war's windows open, from the next war on.
func set_war_hour(hour: int) -> String:
	Invasion.acted(self)
	return Wars.set_hour(self, hour)


## A step of rams against a throne, or of wall for ours.
func war_work(id: String) -> String:
	Invasion.acted(self)
	return Wars.work(self, id)


## The Research Lab: its queue and every node (lab.gd).
func lab() -> Dictionary:
	return Lab.status(self)


func research(node: String) -> String:
	Invasion.acted(self)
	return Lab.begin(self, node)


## Veteran rank: honors, the next rank, the season (veterans.gd).
func veteran() -> Dictionary:
	return Veterans.status(self)


## The guild's goal: {"blocked", "id" ("" when none is picked), "done", "yours", "need", "finished" (today), "options": [{"id", "need", "reward", "speedup_s"}]}.
func guild_goal() -> Dictionary:
	return Goals.status(self)


func pick_goal(id: String) -> String:
	Invasion.acted(self)
	return Goals.pick(self, id)


## The guild's answer to an attack on the base: whether calling makes sense, and the marches of theirs on the way.
func help() -> Dictionary:
	var coming: Array = []
	for march: Dictionary in _index.marches_to(HOME):
		if march["order"] == "reinforce" and march["phase"] == "out":
			coming.append(march["id"])
	return {"blocked": _help_blocked(), "coming": coming}


## The next attack on the base: a rival's march, or the Chorus's swarm.
## The next attack on the base that will come to a fight, or {}: an army that arrives while the base rests after a fall turns back.
func _attack_on_home() -> Dictionary:
	var next: Dictionary = Invasion.as_march(self)
	var rest: int = _repairs_until()
	for march: Dictionary in _index.marches_to(HOME):
		if _hostile(march) and int(march["arrives"]) >= rest and (next.is_empty() or int(march["arrives"]) < int(next["arrives"])):
			next = march
	return next


func _help_blocked() -> String:
	if _level_of("relay_hall") < 1:
		return "locked"
	var attack: Dictionary = _attack_on_home()
	if attack.is_empty():
		return "no_attack"
	if _s["called"] == attack["id"]:
		return "already_called"
	return "nobody_free" if Rivals.helpers(self, attack).is_empty() else ""


## Asks the guild for help against the next attack on the base. Everyone who can be there in time sends troops.
func call_help() -> String:
	var why: String = _help_blocked()
	if why == "":
		var attack: Dictionary = _attack_on_home()
		_s["called"] = attack["id"]
		Rivals.answer(self, attack)
	return why


## Who leads: {"boards": [{"id": power | raids | rift, "rows": [{"rank", "site", "name", "kind", "level", "score"}]}]}, best first. Rankings are
## public, as in the build prompt's leaderboards, so a rival's power is no secret, but its army is.
func ranking() -> Dictionary:
	var rows: Array = []
	for id: String in [HOME] + _index.of_kind("rival") + _index.of_kind("guild"):
		var site: Dictionary = _s["sites"][id]
		var who: Dictionary = _s if id == HOME else site
		rows.append({"site": id, "name": site["name"], "kind": site["kind"], "level": _owner_level(id), "power": _power(id), "raids": int(who["raids_won"]),
			"rift": int(_s["rift"]["best"]) if id == HOME else int(site["rift_best"])})
	var boards: Array = []
	for board: String in ["power", "raids", "rift"]:
		var sorted: Array = rows.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a[board]) > int(b[board]) or (a[board] == b[board] and String(a["site"]) < String(b["site"])))
		var out: Array = []
		for row: Dictionary in sorted:
			out.append({"rank": out.size() + 1, "site": row["site"], "name": row["name"], "kind": row["kind"], "level": row["level"], "score": row[board]})
		boards.append({"id": board, "rows": out})
	return {"boards": boards}


## The build prompt's power: the square root of HP times damage, for every unit wherever it is, and the towers.
func _power(id: String) -> int:
	var units: Dictionary = {}
	if id == HOME:
		for unit: String in _units:
			var row: Dictionary = _s["units"][unit]
			units[unit] = int(row["home"]) + int(row["wounded"]) + int(row["sheltered"]) + int(_s["healing"]["units"].get(unit, 0))
	else:
		units = _plus(_site(id)["units"], _site(id)["wounded"])
	for march: Dictionary in _index.marches_by(id):
		units = _plus(_plus(units, march["army"]), march["wounded"])
	var stacks: Array = []
	_tower_stacks(_owner_level(id), _towers_of(_owner_level(id), _c["base_defense"]["order"] if id == HOME else _site(id)["towers"]), FULL, stacks)
	for unit: String in units:
		stacks.append(_unit_stack(unit, units[unit], FULL, FULL, _owner_level(id), Veterans.strength(self, id)))
	var sum: int = 0
	for stack: Dictionary in stacks:
		sum += int(stack["count"]) * Fight.isqrt(int(stack["hp_x100"]) * int(stack["attack_x100"]))
	return sum / 100


func commanders() -> Array:
	return Rift.commanders(self)


## Everyone there is, the ones the player doesn't have with "locked" true.
func heroes() -> Array:
	return Rift.everyone(self)


## The Chorus's swarm (invasion.gd): the one on its way, or when the next may set out.
func invasion() -> Dictionary:
	return Invasion.status(self)


## Has the next swarm set out now.
func call_invasion() -> String:
	var why: String = Invasion.call_now(self)
	if why == "":
		Invasion.acted(self)
	return why


func rift() -> Dictionary:
	return Rift.status(self)


## What playing a level with this commander ("" for none) needs: {"stage", "rift"}. "rift" goes into the lane battle's spec.
func rift_battle(level: int, commander: String) -> Dictionary:
	return Rift.battle(self, level, commander)


func finish_rift(level: int, commander: String, result: Dictionary) -> Dictionary:
	return Rift.finish(self, level, commander, result)


func collect_rift() -> String:
	return Rift.collect(self)


# --- Buildings --------------------------------------------------------------

func _building(id: String) -> Dictionary:
	for building: Dictionary in _s["buildings"]:
		if building["id"] == id:
			return building
	return {}


func _builders_free() -> bool:
	var busy: int = 0
	for building: Dictionary in _s["buildings"]:
		busy += 1 if int(building["ends"]) > 0 else 0
	return busy < int(_c["builders"])


func _upgrade_blocked(building: Dictionary) -> String:
	if int(building["ends"]) > 0:
		return "upgrading"
	if int(building["level"]) >= int(_c["max_level"]):
		return "max_level"
	if building["type"] != "command_nexus" and int(building["level"]) >= nexus():
		return "nexus_level"
	if building["type"] == "command_nexus" and nexus() + 1 >= int(_c["growth"]["nexus_needs_others_from"]):
		for other: Dictionary in _s["buildings"]:
			if int(other["level"]) < nexus() and int(_buildings[other["type"]]["cost"].get("glass", 0)) == 0:  # glass is too rare to wait for
				return "others_first"
	if not _builders_free():
		return "builders_busy"
	return _lacks(_cost_of(building["type"], int(building["level"]) + 1))


func upgrade(id: String) -> String:
	var building: Dictionary = _building(id)
	if building.is_empty():
		return "unknown"
	var why: String = _upgrade_blocked(building)
	if why == "":
		_start_work(building)
	return why


func _start_work(building: Dictionary) -> void:
	var next: int = int(building["level"]) + 1
	_pay(_cost_of(building["type"], next))
	building["starts"] = _s["clock"]
	building["ends"] = int(_s["clock"]) + _seconds_of(building["type"], next)


## Moves what waits in a producer to the stores, as far as they have room.
func collect(building_id: String) -> String:
	var building: Dictionary = _building(building_id)
	if building.is_empty() or _made_by(building["type"]) == "":
		return "unknown"
	var id: String = _made_by(building["type"])
	if int(building["held"]) < HOUR:
		return "nothing_waiting"
	var got: Dictionary = _gain({id: int(building["held"]) / HOUR}, "made")
	if got.is_empty():
		return "storage_full"
	Invasion.acted(self)
	building["held"] = int(building["held"]) - int(got[id]) * HOUR
	return ""


func _build_blocked(type: String) -> String:
	if not _buildings.has(type):
		return "unknown"
	var count: int = 0
	for building: Dictionary in _s["buildings"]:
		count += 1 if building["type"] == type else 0
	if count >= int(_buildings[type]["max_count"]):
		return "max_count"
	if nexus() < int(_buildings[type]["unlock_nexus"]):
		return "nexus_level"
	if not _builders_free():
		return "builders_busy"
	return _lacks(_cost_of(type, 1))


func build(type: String, slot: int) -> String:
	var why: String = _build_blocked(type)
	if why != "":
		return why
	if slot < 0 or slot >= int(_c["slots"]):
		return "bad_slot"
	for building: Dictionary in _s["buildings"]:
		if int(building["slot"]) == slot:
			return "slot_taken"
	var fresh: Dictionary = {"id": _new_id("b"), "type": type, "level": 0, "slot": slot, "starts": 0, "ends": 0, "held": 0}
	_s["buildings"].append(fresh)
	_start_work(fresh)
	return ""


func _win_speedup(seconds: int) -> void:
	_s["speedup_s"] = int(_s["speedup_s"]) + seconds
	_count("speedup_won_s", seconds)


## Earned speed-ups, in seconds of any work: won in fights (config "speedups"), kept until used.
func speedups() -> Dictionary:
	return {"seconds": _s["speedup_s"]}


## Shortens work that is running by up to `seconds`: "build" with a building's id, "train" with a unit's, or "heal" with "". Takes no more than it needs.
func speed_up(what: String, id: String, seconds: int) -> String:
	if not WORKS.has(what) or seconds <= 0:
		return "unknown"
	var work: Dictionary = {}
	match what:
		"research":
			work = _s["lab"]
		"build":
			work = _building(id)
			if work.is_empty():
				return "unknown"
		"train":
			for batch: Dictionary in _s["training"]:
				if batch["unit"] == id:
					work = batch
		"heal":
			work = _s["healing"]
	var left: int = int(work.get("ends", 0)) - int(_s["clock"])
	if left <= 0:
		return "nothing_running"
	if int(_s["speedup_s"]) <= 0:
		return "no_speedups"
	var used: int = mini(mini(seconds, left), _s["speedup_s"])
	_s["speedup_s"] = int(_s["speedup_s"]) - used
	work["ends"] = int(work["ends"]) - used
	_count("speedup_%s_s" % what, used)
	return ""


func _finish_building(building: Dictionary) -> void:
	building["level"] = int(building["level"]) + 1
	_count("built_s", int(building["ends"]) - int(building["starts"]))
	building["starts"] = 0
	building["ends"] = 0
	if building["type"] == "command_nexus" and int(building["level"]) >= int(_c["fairness"]["protected_until_nexus"]):
		_end_protection()
	_emit("built", {"building": building["id"], "type": building["type"], "level": building["level"]})


# --- Troops -----------------------------------------------------------------

func _train_seconds(id: String, count: int) -> int:
	var level: int = _level_of(_units[id]["building"])
	var speed: int = FULL + int(_c["army"]["train_speed_per_level_bp"]) * maxi(level - 1, 0)
	return maxi(int(_units[id]["train_s"]) * count * FULL / speed, 1)


## What one unit costs a colony of a level. Units grow stronger with the Nexus, as towers do, and dearer with it, so losing an army always hurts.
func _unit_cost(id: String, level: int) -> Dictionary:
	var out: Dictionary = {}
	var early: Array = _c["army"]["early_cost_bp"]
	for resource: String in _units[id]["cost"]:
		out[resource] = _grow(_units[id]["cost"][resource], _c["army"]["cost_growth_bp"], level - 1)
		if level <= early.size():
			out[resource] = maxi(int(out[resource]) * int(early[level - 1]) / FULL, 1)
	return out


func _train_max(id: String) -> int:
	var army: Dictionary = _c["army"]
	var level: int = _level_of(_units[id]["building"])
	if level < int(_units[id]["building_level"]):
		return 0
	var supply: int = mini(int(army["max_batch_supply"]) + int(army["max_batch_supply_per_level"]) * (level - 1), _army_limit() - _army_supply())
	var most: int = maxi(supply, 0) / int(_units[id]["supply"])
	var cost: Dictionary = _unit_cost(id, nexus())
	for resource: String in cost:
		most = mini(most, int(_s["res"][resource]) / HOUR / int(cost[resource]))
	return most


func _train_blocked(id: String, count: int) -> String:
	if not _units.has(id) or _units[id]["retired"]:
		return "unknown"
	if count <= 0:
		return "empty_army"
	var building: String = _units[id]["building"]
	if _level_of(building) < maxi(int(_units[id]["building_level"]), 1):
		return "locked"
	for batch: Dictionary in _s["training"]:
		if batch["building"] == building:
			return "queue_busy"
	var cost: Dictionary = {}
	var one: Dictionary = _unit_cost(id, nexus())
	for resource: String in one:
		cost[resource] = int(one[resource]) * count
	var why: String = _lacks(cost)
	if why != "":
		return why
	var supply: int = count * int(_units[id]["supply"])
	if _army_supply() + supply > _army_limit():
		return "army_full"
	if supply > int(_c["army"]["max_batch_supply"]) + int(_c["army"]["max_batch_supply_per_level"]) * (_level_of(building) - 1):
		return "batch_too_big"
	return ""


## Starts a batch. Each training building trains one batch at a time; the whole batch arrives together.
func train(unit: String, count: int) -> String:
	var why: String = _train_blocked(unit, count)
	if why != "":
		return why
	var cost: Dictionary = {}
	var one: Dictionary = _unit_cost(unit, nexus())
	for resource: String in one:
		cost[resource] = int(one[resource]) * count
	_pay(cost)
	_s["training"].append({"unit": unit, "count": count, "building": _units[unit]["building"], "starts": _s["clock"], "ends": int(_s["clock"]) + _train_seconds(unit, count)})
	return ""


func _wounded() -> Dictionary:
	var out: Dictionary = {}
	for id: String in _s["units"]:
		if int(_s["units"][id]["wounded"]) > 0:
			out[id] = int(_s["units"][id]["wounded"])
	return out


func _heal_cost(army: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in army:
		var one: Dictionary = _unit_cost(id, nexus())
		for resource: String in one:
			out[resource] = int(out.get(resource, 0)) + int(army[id]) * int(one[resource])
	var free: bool = nexus() < int(_c["fight"]["heal_free_below_nexus"])  # a beginner can always start again
	for resource: String in out:
		out[resource] = 0 if free else maxi(int(out[resource]) * int(_c["fight"]["heal_cost_bp"]) / FULL, 1)
	return out


func _heal_seconds(army: Dictionary) -> int:
	var s: int = 0
	for id: String in army:
		s += int(army[id]) * int(_units[id]["train_s"])
	return maxi(s * int(_c["fight"]["heal_time_bp"]) / FULL * (FULL - Wars.voice(self, HOME, "heal_time_bp")) / FULL, 1) if s > 0 else 0


func _heal_blocked() -> String:
	if int(_s["healing"]["ends"]) > 0:
		return "queue_busy"
	var army: Dictionary = _wounded()
	return "no_wounded" if army.is_empty() else _lacks(_heal_cost(army))


## Heals everyone in the beds at once.
func heal() -> String:
	Invasion.acted(self)
	var why: String = _heal_blocked()
	if why != "":
		return why
	var army: Dictionary = _wounded()
	_pay(_heal_cost(army))
	for id: String in army:
		_s["units"][id]["wounded"] = 0
	_s["healing"] = {"units": army, "ends": int(_s["clock"]) + _heal_seconds(army)}
	return ""


## The supply of the player's armies that won't be home by a moment.
func _supply_out(by: int) -> int:
	var sum: int = 0
	for march: Dictionary in _index.marches_by(HOME):
		var home_at: int = int(march["arrives"]) + (int(march["arrives"]) - int(march["departs"]) if march["phase"] == "out" else 0)
		if march["phase"] == "busy" or home_at > by:
			sum += _supply_of(march["army"])
	return sum


## Supply hidden in the shelter, and how much fits.
func shelter_room() -> Dictionary:
	var hidden: Dictionary = {}
	for id: String in _units:
		hidden[id] = _s["units"][id]["sheltered"]
	return {"supply": _supply_of(hidden), "limit": _shelter_limit()}


func _shelter_limit() -> int:
	return int(_c["army"]["shelter_supply"]) + int(_c["army"]["shelter_supply_per_nexus_level"]) * nexus()


## Hides troops from attackers and scouts. They neither fight nor march until unshelter().
func shelter(army: Dictionary) -> String:
	army = _clean(army)
	var why: String = _army_problem(army)
	if why != "":
		return why
	if int(shelter_room()["supply"]) + _supply_of(army) > _shelter_limit():
		return "shelter_full"
	for id: String in army:
		_s["units"][id]["home"] -= int(army[id])
		_s["units"][id]["sheltered"] += int(army[id])
	return ""


func unshelter() -> String:
	var any: bool = false
	for id: String in _s["units"]:
		var row: Dictionary = _s["units"][id]
		any = any or int(row["sheltered"]) > 0
		row["home"] = int(row["home"]) + int(row["sheltered"])
		row["sheltered"] = 0
	return "" if any else "no_troops"


static func _clean(army: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in army:
		if int(army[id]) != 0:
			out[id] = int(army[id])
	out.sort()
	return out


func _army_problem(army: Dictionary) -> String:
	if army.is_empty():
		return "empty_army"
	for id: String in army:
		if not _units.has(id):
			return "unknown"
		if int(army[id]) < 0 or int(army[id]) > int(_s["units"][id]["home"]):
			return "no_troops"
	return ""


# --- Boosts -----------------------------------------------------------------

func _note_bp(boost: Dictionary, key: String) -> int:
	return int(boost[key]) + (int(_c["boost_rules"]["per_level_bp"]) * maxi(_level_of("resonance_chamber") - 1, 0) if int(boost[key]) > 0 else 0)


func _boost_blocked(id: String) -> String:
	if _level_of("resonance_chamber") < 1:
		return "locked"
	if _s["boost"]["id"] == id:
		return "already_on"
	for boost: Dictionary in _c["boosts"]:
		if boost["id"] == id:
			return _lacks({"glass": boost["glass"]})
	return "unknown"


## Tunes the Resonance Chamber to a note, or "" to stop. The note that plays stops at once; the new one starts after the switch time.
func set_boost(id: String) -> String:
	if id == "":
		if _s["boost"]["id"] == "":
			return "already_off"
		_s["boost"] = {"id": "", "ready_at": 0, "plays_until": 0}
		return ""
	var why: String = _boost_blocked(id)
	if why != "":
		return why
	for boost: Dictionary in _c["boosts"]:
		if boost["id"] == id:
			_pay({"glass": boost["glass"]})
	var ready: int = int(_s["clock"]) + int(_c["boost_rules"]["switch_s"])
	_s["boost"] = {"id": id, "ready_at": ready, "plays_until": ready + int(_c["boost_rules"]["plays_s"])}
	return ""


func _step_boost(now: int) -> void:
	var boost: Dictionary = _s["boost"]
	if boost["id"] == "":
		return
	if int(boost["ready_at"]) > 0 and int(boost["ready_at"]) <= now:
		boost["ready_at"] = 0
		_emit("boost_started", {"boost": boost["id"]})
	if int(boost["ready_at"]) == 0 and int(boost["plays_until"]) <= now:
		var id: String = boost["id"]
		_s["boost"] = {"id": "", "ready_at": 0, "plays_until": 0}
		_emit("boost_ended", {"boost": id})


## What a colony's playing note adds to "attack_bp" or "defense_bp".
func _note(owner: String, key: String) -> int:
	if owner == HOME:
		if _s["boost"]["id"] != "" and int(_s["boost"]["ready_at"]) == 0:
			for boost: Dictionary in _c["boosts"]:
				if boost["id"] == _s["boost"]["id"]:
					return _note_bp(boost, key)
		return 0
	var site: Dictionary = _s["sites"].get(owner, {})
	if String(site.get("note", "")) != "" and int(site["plays_until"]) > int(_s["clock"]):
		for boost: Dictionary in _c["boosts"]:
			if boost["id"] == site["note"]:
				return int(boost[key])
	return 0


# --- Marches ----------------------------------------------------------------

func _site(id: String) -> Dictionary:
	return _s["sites"].get(id, {})


func _kind(id: String) -> String:
	return _s["sites"].get(id, {}).get("kind", "")


func _march(id: String) -> Dictionary:
	return _s["marches"].get(id, {})


## The march resting at a site: a gatherer on a deposit, a camp's troops, or whoever took a relic gate.
func _holder(site_id: String) -> Dictionary:
	for march: Dictionary in _index.marches_to(site_id):
		if march["phase"] == "busy" and march["order"] in ["gather", "camp", "hold"]:
			return march
	return {}


## Tiles x100 between two points.
static func _distance(a: Array, b: Array) -> int:
	var dx: int = int(a[0]) - int(b[0])
	var dy: int = int(a[1]) - int(b[1])
	return Fight.isqrt((dx * dx + dy * dy) * 10000)


## Travel time: the slowest unit sets the pace, and a camp near the target shortens the way.
## length is the way's, in tiles x100; -1 takes the shortest with every bridge open.
func _travel_s(owner: String, order: String, from: Array, to: Array, army: Dictionary, length: int = -1, commander: String = "") -> int:
	var rules: Dictionary = _c["march"]
	var speed: int = int(rules["scout_speed_bp"]) if order == "scout" else 0
	for id: String in army:
		if order != "scout" and int(army[id]) > 0:
			speed = int(_units[id]["speed_bp"]) if speed == 0 else mini(speed, _units[id]["speed_bp"])
	speed = FULL if speed == 0 else speed
	for id: String in _index.around(to, rules["camp_reach_tiles"]):
		if _s["sites"][id]["kind"] == "camp" and _friends(owner, _s["sites"][id]["owner"]) and _distance(_spot(id), to) <= int(rules["camp_reach_tiles"]) * 100:
			speed = speed * int(rules["camp_speed_bp"]) / FULL
			break
	speed = speed * (FULL + Wars.voice(self, owner, "march_speed_bp") + _pool(Lab.bonus(self, owner, "march_speed")) + Rift.skill(self, owner, commander, "speed")) / FULL
	if length < 0:
		length = int(Roads.way(self, from, to, []).get("length", 0))
	var near: int = mini(length, int(rules["far_from_tiles"]) * 100)  # past that they're on the road, and faster
	var s: int = int(rules["base_s"]) + (near * int(rules["per_tile_s"]) + (length - near) * int(rules["per_far_tile_s"])) / 100 * FULL / speed
	var early: Array = rules["early_travel_bp"]
	if _owner_level(owner) <= early.size():  # a beginner's marches are short
		s = s * int(early[_owner_level(owner) - 1]) / FULL
	return clampi(s, rules["scout_min_s"] if order == "scout" else rules["min_s"], rules["max_s"])


func _position(march: Dictionary, now: int) -> Array:
	if march["phase"] == "busy":
		return [int(march["to"][0]) * 1000, int(march["to"][1]) * 1000]
	var whole: int = maxi(int(march["arrives"]) - int(march["departs"]), 1)
	return Roads.along(march["path"], clampi(now - int(march["departs"]), 0, whole), whole)


## The way an order would take now: around bridges others hold, except for scouts.
func _way(owner: String, order: String, from: Array, to: Array) -> Dictionary:
	return Roads.way(self, from, to, [] if order == "scout" else Roads.closed_to(self, owner))


func _spot(id: String) -> Array:
	return [int(_s["sites"][id]["x"]), int(_s["sites"][id]["y"])]


## Room for more reinforcements at a colony, in supply.
## A wall at our camp or gate: more defense for everyone who stands there, until it changes hands.
func fortify(march_id: String) -> String:
	Invasion.acted(self)
	var why: String = fortify_cost(march_id)["blocked"]
	if why == "":
		var cost: Dictionary = fortify_cost(march_id)["cost"]
		_pay(cost)
		_count("war_alloy", cost["alloy"])
		var site: Dictionary = _site(_march(march_id)["to_site"])
		site["walls"] = int(site.get("walls", 0)) + 1
	return why


## {"cost", "steps", "most", "blocked"} of the next step of that wall.
func fortify_cost(march_id: String) -> Dictionary:
	var march: Dictionary = _march(march_id)
	var rules: Dictionary = _c["walls"]
	if march.is_empty() or march["owner"] != HOME or march["phase"] != "busy" or not (_kind(march["to_site"]) in ["camp", "gate"]):
		return {"cost": {}, "steps": 0, "most": rules["steps"], "blocked": "bad_target"}
	var steps: int = int(_site(march["to_site"]).get("walls", 0))
	var cost: Dictionary = {"alloy": _per_hour("alloy") * int(rules["cost_h"]) * (steps + 1)}
	return {"cost": cost, "steps": steps, "most": rules["steps"], "blocked": "max_level" if steps >= int(rules["steps"]) else _lacks(cost)}


func _room_at(id: String) -> int:
	var level: int = _level_of("relay_hall") if id == HOME else int(_site(id)["level"])
	if level < 1:
		return 0
	var room: int = int(_c["relay"]["supply"]) + int(_c["relay"]["supply_per_level"]) * (level - 1)
	for march: Dictionary in _index.marches_to(id):
		if march["order"] == "reinforce" and march["phase"] != "back":
			room -= _supply_of(march["army"])
	return maxi(room, 0)


## Why this order can't be given, or "". Send and preview both use it, so they never disagree.
func _order_blocked(order: String, target: Variant, army: Dictionary, commander: String) -> String:
	if not ORDERS.has(order):
		return "unknown"
	if order == "ambush":
		return _ambush_blocked(target, army, commander)
	var place: Array = _place(target)
	if place.is_empty():
		return "unknown"
	var slots: Dictionary = march_slots()
	if order == "scout":
		if int(slots["scouts_max"]) == 0:
			return "locked"
		if int(slots["scouts_used"]) >= int(slots["scouts_max"]):
			return "no_scouts"
	var id: String = "" if typeof(target) == TYPE_ARRAY else String(target)
	var kind: String = _kind(id)
	if order == "camp":
		if id != "":
			return "need_tile"
		if _site_at(place) != "":
			return "tile_taken"
		if Roads.bridge_at(self, place) < 0 and not Roads.is_ground(self, place):
			return "no_ground"
	elif id == "" or id == HOME:
		return "bad_target"
	elif kind == "rift":
		return "rift"  # the screens open the lane battle instead
	elif kind == "citadel":
		if not (order in ["siege", "reinforce"]):
			return "sealed" if Wars.of(self, id)["state"] == "sealed" else "bad_target"
	elif order == "siege":
		return "bad_target"
	var site: Dictionary = _site(id)
	if int(site.get("respawns", 0)) > 0:
		return "gone"
	var why: String = ""
	match order:
		"attack":
			why = _attack_blocked(HOME, nexus(), id)
		"gather":
			if kind != "deposit":
				return "bad_target"
			why = _band_blocked(site)
			if why == "" and not _holder(id).is_empty():
				why = "deposit_taken"
		"siege":
			why = Wars.siege_blocked(self, HOME, id)
		"reinforce" when kind == "citadel":
			why = "bad_target" if Wars.of(self, id)["ruler"] != Guilds.OURS else ("no_room" if _supply_of(army) > Wars.room(self, id) else "")
		"reinforce":
			if kind != "guild" and not (kind in ["gate", "camp", "deposit", "wreck"] and _friends(HOME, _holder(id).get("owner", ""))):
				return "bad_target"
			if _supply_of(army) > _room_at(id):
				why = "no_room"
		"scout":
			if kind == "guild" or site["owner"] == HOME or (kind in ["gate", "wreck"] and _friends(HOME, _holder(id).get("owner", ""))):
				return "bad_target"
			why = _lacks({"energy": _c["march"]["scout_energy"]})
	if why != "" or order == "scout":
		return why
	if _way(HOME, order, _spot(HOME), place).is_empty():
		return "no_way"
	why = _march_blocked(army, commander)
	if why != "":
		return why
	return "cannot_carry" if order == "gather" and _carry_of(army, nexus(), HOME) == 0 else ""


## What any march needs: a free slot, and an army and a commander who can go.
func _march_blocked(army: Dictionary, commander: String) -> String:
	var slots: Dictionary = march_slots()
	if int(slots["used"]) >= int(slots["max"]):
		return "no_march_slots"
	var why: String = _army_problem(army)
	if why != "":
		return why
	for unit: String in army:
		if int(_units[unit]["max_per_army"]) > 0 and int(army[unit]) > int(_units[unit]["max_per_army"]):
			return "one_per_army"
	if _supply_of(army) > supply_limit(nexus()):
		return "too_many_troops"
	return Rift.commander_blocked(self, commander) if commander != "" else ""


func _ambush_blocked(target: Variant, army: Dictionary, commander: String) -> String:
	var prey: Dictionary = _march(String(target)) if typeof(target) == TYPE_STRING else {}
	if prey.is_empty() or not (_hostile(prey) or Field.is_convoy(self, prey)):
		return "bad_target"
	if not _hostile(prey) and nexus() - _owner_level(prey["owner"]) >= int(_c["fairness"]["stronger_by_levels"]):
		return "tier_too_low"
	var why: String = _march_blocked(army, commander)
	if why != "":
		return why
	return "too_late" if Field.meeting(self, HOME, prey, army, 0, commander).is_empty() else ""


func _place(target: Variant) -> Array:
	if typeof(target) == TYPE_ARRAY and (target as Array).size() == 2:
		var x: int = int(target[0])
		var y: int = int(target[1])
		return [x, y] if x >= 0 and y >= 0 and x < int(_c["map"]["width"]) and y < int(_c["map"]["height"]) else []
	if typeof(target) == TYPE_STRING and _s["sites"].has(target):
		return _spot(target)
	return []


func _site_at(place: Array) -> String:
	return _index.site_at(place)


## Nests, monsters and deposits only for a Nexus level near theirs.
func _band_blocked(site: Dictionary) -> String:
	if int(site["level"]) > nexus() + int(_c["map"]["tier_above_nexus"]):
		return "tier_too_high"
	if int(site["level"]) < nexus() - int(_c["map"]["tier_below_nexus"]):
		return "tier_too_low"
	return ""


## Whether an owner may attack a site: the fairness rules, the same for the player and the computer's colonies.
func _attack_blocked(owner: String, level: int, id: String) -> String:
	var site: Dictionary = _site(id)
	var now: int = _s["clock"]
	if id == owner:
		return "bad_target"
	match String(site.get("kind", "")):
		"nest", "monster":
			return _band_blocked(site) if owner == HOME else ""
		"wreck":
			if now < int(site["opens_at"]):
				return "not_open"
			return "guildmate" if _friends(owner, _holder(id).get("owner", "")) else ""
		"deposit", "camp":
			var holder: Dictionary = _holder(id)
			if holder.is_empty():
				return "nobody_there"
			return "guildmate" if _friends(owner, holder["owner"]) else ""
		"gate":
			var holder: Dictionary = _holder(id)
			if not holder.is_empty() and _friends(owner, holder["owner"]):
				return "guildmate"
			return "too_many_gates" if _gates_of(owner) >= int(_c["gates"]["most_per_side"]) else ""
		"home", "guild", "rival":
			if _friends(owner, id):
				return "guildmate"
			var them: Dictionary = _s if id == HOME else site
			var their_level: int = nexus() if id == HOME else int(site["level"])
			if id == HOME and int(_s["protected_until"]) > now:
				return "protected"
			if int(them["rested_until"]) > now and them["rested_from"] == owner:
				return "just_overrun"
			var fair: Dictionary = _c["fairness"]
			if level - their_level >= int(fair["stronger_by_levels"]):
				var mine: int = 0
				var all: int = 0
				for hit: Dictionary in them["hits"]:
					var ago: int = now - int(hit["at"])
					if int(hit["level"]) - their_level >= int(fair["stronger_by_levels"]) and int(hit["revenge"]) == 0:
						all += 1 if ago < int(fair["hits_total_s"]) else 0
						mine += 1 if ago < int(fair["hits_per_attacker_s"]) and hit["by"] == owner else 0
				if mine >= int(fair["hits_per_attacker"]) or all >= int(fair["hits_total"]):
					return "entrenched"
			return ""
	return "bad_target"


## Relic gates held by an owner's side.
func _gates_of(owner: String) -> int:
	var n: int = 0
	for id: String in _index.of_kind("gate"):
		n += 1 if _friends(owner, _holder(id).get("owner", "")) else 0
	return n


## The player and their guildmates are on one side; every rival is on its own.
func _friends(a: String, b: String) -> bool:
	return a == b or (a != "" and b != "" and Guilds.of(self, a) == Guilds.of(self, b))


## The biggest army an order can take there: a march's limit, or the room that's left where it would stay.
func _most_to(order: String, target: Variant) -> int:
	var most: int = supply_limit(nexus())
	if order != "reinforce" or typeof(target) != TYPE_STRING or _site(target).is_empty():
		return most
	return mini(most, Wars.room(self, target) if _kind(target) == "citadel" else _room_at(target))


func preview(order: String, target: Variant, army: Dictionary, commander: String = "") -> Dictionary:
	army = _clean(army)
	var known: Dictionary = {}
	for id: String in army:
		if _units.has(id) and int(army[id]) > 0:
			known[id] = army[id]
	if order == "ambush":
		var why: String = _ambush_blocked(target, army, commander)
		var met: Dictionary = Field.meeting(self, HOME, _march(String(target)), known, 0, commander) if typeof(target) == TYPE_STRING and not known.is_empty() else {}
		return {"seconds": int(met["at"]) - int(_s["clock"]) if not met.is_empty() else 0, "path": met["way"]["path"] if not met.is_empty() else [], "supply": _supply_of(known),
			"supply_limit": supply_limit(nexus()), "carry": _carry_of(known, nexus(), HOME), "blocked": why, "odds_bp": Field.odds(self, _march(target), known, commander) if not met.is_empty() else -1,
			"honors": Veterans.stake(self, Field.sides(self, _march(target), known, commander), _supply_of(known), String(_march(target)["owner"])) if not met.is_empty() else {},
			"makes_enemy": _makes_enemy(String(_march(target).get("owner", "")))}
	var place: Array = _place(target)
	var way: Dictionary = _way(HOME, order, _spot(HOME), place) if not place.is_empty() else {}
	var sides: Array = _known_sides(target, known, commander) if order == "attack" and typeof(target) == TYPE_STRING and not place.is_empty() else []
	var stake: Dictionary = Veterans.stake(self, sides, _supply_of(known), _rival_at(target)) if not sides.is_empty() else {}  # before the odds: they play the fight
	return {"seconds": _travel_s(HOME, order, _spot(HOME), place, known, way["length"], commander) if not way.is_empty() else 0, "path": way.get("path", []), "supply": _supply_of(known), "supply_limit": _most_to(order, target),
		"carry": _led_carry(known, HOME, commander, "gather" if order == "gather" else "loot" if order == "attack" and typeof(target) == TYPE_STRING and _kind(target) == "rival" else ""), "blocked": _order_blocked(order, target, army, commander),
		"odds_bp": _odds(sides[0], sides[1]) if not sides.is_empty() else -1, "honors": stake,
		"makes_enemy": _makes_enemy(String(target) if _kind(String(target)) == "rival" else String(_holder(String(target)).get("owner", ""))) if order == "attack" and typeof(target) == TYPE_STRING and not place.is_empty() else {}}


## What can still be taken from the player before they do something again: loot, and what the troops they lose cost.
func _night_left() -> int:
	return maxi(_night_most() - int(_s.get("lost_away", 0)), 0)


func _night_most() -> int:
	return (_per_hour("alloy") + _per_hour("energy")) * int(_c["fairness"]["away_loss_max_h"])


## The player lost these for good, and maybe cargo with them, in a fight they didn't start.
func _bleed(dead: Dictionary, loot: int = 0) -> void:
	for unit: String in dead:
		loot += int(dead[unit]) * _sum(_unit_cost(unit, nexus()))
	_s["lost_away"] = int(_s.get("lost_away", 0)) + loot


## The base has fallen since the player last did something, or they have been away for an hour and that cost nearly all it may:
## rivals leave them alone until they're back.
func _spared() -> bool:
	return int(_s.get("fell_away", 0)) >= int(_c["fairness"]["falls_away_most"]) or (_away() and _night_left() * 10 <= _night_most())


## What share of its army a rival brings against the player's base: less in the first weeks, growing day by day.
func _raiders_bp() -> int:
	var fair: Dictionary = _c["fairness"]
	var age: int = clampi(int(_s["clock"]) - int(_s["started"]), 0, fair["raiders_grow_s"])
	return int(fair["raiders_from_bp"]) + (FULL - int(fair["raiders_from_bp"])) * (age / HOUR) / (int(fair["raiders_grow_s"]) / HOUR)


## Until when nobody comes for the base because it has just fallen, or 0.
func _repairs_until() -> int:
	var until: int = int(_s.get("fell_at", 0)) + int(_c["fairness"]["fell_rest_s"])
	return until if int(_s.get("fell_at", 0)) > 0 and until > int(_s["clock"]) else 0


func _away() -> bool:
	return int(_s["clock"]) - int(_s["invasion"]["acted_at"]) > HOUR


## The two sides of the fight this army would have against what the last scout report shows, and nothing newer, or [] without a report or an army.
func _known_sides(target: String, army: Dictionary, commander: String) -> Array:
	var site: Dictionary = _site(target)
	var known: Dictionary = site["known"]
	if known.is_empty() or army.is_empty():
		return []
	var is_base: bool = site["kind"] == "rival"
	var who: String = commander if _s["commanders"].has(commander) else ""
	var ward: int = Wars.voice(self, target, "defense_bp") + Lab.bonus(self, target, "garrison") if is_base else 0
	for boost: Dictionary in _c["boosts"]:
		if known["boosts"].has(boost["id"]):
			ward += int(boost["defense_bp"])
	ward = _pool(ward)
	var chorus: bool = not is_base and site["kind"] != "camp" and not known.has("holder")
	return [_attack_stacks(HOME, army, who, int(site["level"]) if is_base else 0, is_base and _grudge(HOME, target), true, "chorus" if chorus else ""),
		_seen_stacks(known, site["level"], is_base, FULL + ward, FULL if is_base or not (site["kind"] in ["nest", "monster", "gate"] or (site["kind"] == "wreck" and not known.has("holder"))) else WorldMap.power_bp(self, site["level"]), not (site["kind"] in ["nest", "monster", "gate"] or (site["kind"] == "wreck" and not known.has("holder"))))]


## The rival whose defeat here can pay honors, or "".
func _rival_at(id: String) -> String:
	match _kind(id):
		"rival":
			return id
		"camp", "gate", "wreck":
			var holder: String = _holder(id).get("owner", "")
			return holder if holder != "" and _kind(holder) == "rival" else ""
	return ""


## The defenders in a scout report, as stacks for the resolver.
func _seen_stacks(seen: Dictionary, level: int, is_base: bool, stand_bp: int, growth_bp: int = FULL, site_has_owner: bool = true) -> Array:
	var out: Array = []
	for unit: String in seen["army"]:
		out.append(_unit_stack(unit, seen["army"][unit], stand_bp * growth_bp / FULL, growth_bp, level if site_has_owner else 1, Veterans.bp(self, int(seen.get("rank", 0)))))
	if is_base:
		_tower_stacks(level, seen["towers"], stand_bp, out)
	return out


## How a fight goes, as one number: 10000 is even. Above it the attacker wins, by the share of its HP left; below it loses, by how far it got.
func _odds(attackers: Array, defenders: Array) -> int:
	if defenders.is_empty():
		return 2 * FULL
	var result: Dictionary = Fight.resolve(_c["fight"], attackers, defenders)
	if result["won"]:
		return FULL + _hp_left(attackers)
	var has_base: bool = defenders.any(func(stack: Dictionary) -> bool: return stack["kind"] == "core")
	# An army that dies at the walls has lost, however much of the base went with it.
	return mini(int(result["base_damage_bp"]) * FULL / int(_c["fight"]["breach"]["partial"]["damage_bp"]), FULL - 1) if has_base else FULL - _hp_left(defenders)


static func _hp_left(stacks: Array) -> int:
	var hp: int = 0
	var all: int = 0
	for stack: Dictionary in stacks:
		if stack["kind"] == "unit":
			hp += int(stack["hp"])
			all += int(stack["count"]) * int(stack["hp_x100"])
	return hp * FULL / maxi(all, 1)


## An army with every bonus its owner has: the note and the commander through the pool, then underdog and revenge. their_level is 0 away from bases.
## where: the kind of fight, for the commanders who are at their best in only one (Rift.passive).
func _attack_stacks(owner: String, army: Dictionary, commander: String, their_level: int, revenge: bool, voice: bool = true, where: String = "") -> Array:
	var mods: Dictionary = _c["modifiers"]
	var underdog: int = clampi((their_level - _owner_level(owner)) * int(mods["underdog_per_level_bp"]), 0, mods["underdog_max_bp"]) if their_level > 0 else 0
	var attack_mod: int = mini(underdog + (int(mods["revenge_damage_bp"]) if revenge else 0), mods["attacker_max_bp"])
	var out: Array = []
	var rank: int = Veterans.strength(self, owner)
	for unit: String in army:
		var bonus: int = _pool(_note(owner, "attack_bp") + _gates_of(owner) * int(_c["gates"]["attack_bp_each"]) + Rift.passive(self, owner, commander, _units[unit]["class"], where) + Lab.weapon(self, owner, unit) + (Wars.voice(self, owner, "attack_bp") if voice else 0))
		var stack: Dictionary = _unit_stack(unit, army[unit], (FULL + bonus) * (FULL + attack_mod) / FULL, FULL + underdog, _owner_level(owner), rank)
		if Rift.passive(self, owner, commander, _units[unit]["class"]) == 0:  # those of the commander's own class hit everything harder already
			stack["siege_bp"] = int(stack["siege_bp"]) * (FULL + Rift.skill(self, owner, commander, "siege")) / FULL
		out.append(stack)
	return out


## Sends a march. The target is a site id, or a tile [x, y] for "camp".
func send(order: String, target: Variant, army: Dictionary, commander: String = "") -> String:
	army = _clean(army)
	var why: String = _order_blocked(order, target, army, commander)
	if why != "":
		return why
	var to_site: String = "" if typeof(target) == TYPE_ARRAY else String(target)
	if order == "scout":
		_pay({"energy": _c["march"]["scout_energy"]})
		army = {}
		commander = ""
	Invasion.acted(self)
	for id: String in army:
		_s["units"][id]["home"] -= int(army[id])
	if order == "ambush":
		if not _hostile(_march(to_site)):
			_end_protection()
		_ambush(HOME, _march(to_site), army, commander, Field.meeting(self, HOME, _march(to_site), army, 0, commander))
		return ""
	if order == "attack" and _kind(to_site) == "rival":
		_end_protection()  # attacking anyone ends it early
	_depart(HOME, order, _place(target), to_site, army, commander)
	return ""


func _end_protection() -> void:
	_s["protected_until"] = mini(int(_s["protected_until"]), int(_s["clock"]))


## An army sets out to meet a march where Field.meeting() says.
func _ambush(owner: String, prey: Dictionary, army: Dictionary, commander: String, met: Dictionary) -> void:
	_depart(owner, "ambush", met["place"], "", army, commander, {"to_march": prey["id"], "to_arrives": prey["arrives"], "arrives": met["at"]})


## more: fields that differ from what they'd be, such as when it arrives.
func _depart(owner: String, order: String, to: Array, to_site: String, army: Dictionary, commander: String = "", more: Dictionary = {}) -> Dictionary:
	var now: int = _s["clock"]
	var from: Array = _spot(owner)
	var way: Dictionary = _way(owner, order, from, to)
	if way.is_empty():
		way = Roads.way(self, from, to, [])
	var march: Dictionary = {"id": _new_id("m"), "owner": owner, "order": order, "from": from, "to": to, "path": way["path"], "from_site": owner, "to_site": to_site,
		"departs": now, "arrives": now + _travel_s(owner, order, from, to, army, way["length"], commander), "ends": 0, "starts": 0, "army": army, "wounded": {}, "load": {}, "commander": commander, "phase": "out", "sent": _supply_of(army)}
	march.merge(more, true)
	if owner == HOME and order == "attack":
		var known: Dictionary = _site(to_site)["known"]
		march["scouted"] = 1 if not known.is_empty() and now <= int(known["stale_at"]) else 0
	_s["marches"][march["id"]] = march
	_index.march(march["id"])
	if owner == HOME and order != "scout":
		Rivals.noticed(self)
	if _hostile(march):
		_emit("attack_incoming", {"march": march["id"], "from_site": owner, "from_name": _site(owner)["name"], "arrives": march["arrives"], "target": to_site, "to_march": march.get("to_march", ""), "with": march.get("with", ""),
			"army": army.duplicate() if _army_known(march) else {}})
	elif order == "attack" and _kind(owner) == "rival" and _kind(to_site) == "guild":
		_emit("guild_attacked", {"march": march["id"], "from_site": owner, "from_name": _site(owner)["name"], "arrives": march["arrives"], "target": to_site, "name": _site(to_site)["name"]})
	return march


## Brings a march of yours home: one on its way turns round, one that gathers, camps or reinforces packs up.
func recall(march_id: String) -> String:
	Invasion.acted(self)
	var march: Dictionary = _march(march_id)
	if march.is_empty() or march["owner"] != HOME:
		return "unknown"
	if march["phase"] == "back":
		return "already_back"
	if march["phase"] == "busy":
		_leave(march)
		return ""
	var gone: int = int(_s["clock"]) - int(march["departs"])
	var whole: int = int(march["arrives"]) - int(march["departs"])
	var path: Array = march["path"].duplicate()
	path.reverse()
	_turn(march, whole)
	march["path"] = path  # back the way it came
	march["departs"] = int(_s["clock"]) - (whole - gone)
	march["arrives"] = int(march["departs"]) + whole
	_index.march(march_id)
	return ""


## Heads home from the target, `seconds` away.
func _turn(march: Dictionary, seconds: int) -> void:
	march["phase"] = "back"
	march["from"] = march["to"]
	march["from_site"] = march["to_site"] if _s["sites"].has(march["to_site"]) else ""
	march["to"] = _spot(march["owner"])
	march["path"] = Roads.way(self, march["from"], march["to"], [])["path"]  # home is always open
	march["to_site"] = march["owner"]
	march["departs"] = _s["clock"]
	march["arrives"] = int(_s["clock"]) + seconds
	_index.march(march["id"])


func _go_home(march: Dictionary) -> void:
	var army: Dictionary = march["army"] if not march["army"].is_empty() else march["wounded"]
	_turn(march, _travel_s(march["owner"], march["order"], march["to"], _spot(march["owner"]), army, -1, march["commander"]))
	Field.tempt(self, march)


## A gatherer, camp or reinforcement packs up: takes what it gathered, clears its camp, goes home.
func _leave(march: Dictionary) -> void:
	var id: String = march["to_site"]
	if march["order"] == "gather":
		var got: Dictionary = _gathered(march, _s["clock"])
		var site: Dictionary = _site(id)
		site["amount"] = int(site["amount"]) - _sum(got)
		march["load"] = _plus(march["load"], got)
	elif march["order"] == "hold":
		if _kind(id) == "wreck":
			march["load"] = _plus(march["load"], Wrecks.stripped(self, march, _s["clock"]))
		if march["owner"] == HOME:
			Goals.count(self, "hold", (int(_s["clock"]) - int(march["starts"])) / 60, HOME)
	_go_home(march)
	if march["order"] == "hold" and _kind(id) == "gate":
		_site(id)["walls"] = 0
		_site(id)["respawns_at"] = int(_s["clock"]) + int(_c["gates"]["regrow_s"])
	if march["order"] == "camp":
		_s["sites"].erase(id)
		march["from_site"] = ""
	elif march["order"] == "gather" and int(_site(id)["amount"]) <= 0:
		_site(id)["respawns"] = int(_s["clock"]) + int(_c["map"]["deposit_respawn_s"])
	if id != "":
		_index.site(id)
	if march["order"] in ["camp", "gather", "hold"]:  # nothing left there to help with
		for helper: Dictionary in _index.marches_to(id):
			if helper["order"] == "reinforce" and helper["phase"] == "busy":
				_go_home(helper)


func _start_gathering(march: Dictionary, now: int) -> void:
	var site: Dictionary = _site(march["to_site"])
	var gather: Dictionary = _c["gather"]
	march["phase"] = "busy"
	march["starts"] = now
	var tier_load: int = _grow(gather["per_hour"], _c["growth"]["load_bp"], int(site["level"]) - 1)
	tier_load = tier_load * (FULL + Wars.voice(self, march["owner"], "gather_bp") + Rift.skill(self, march["owner"], march["commander"], "gather")) / FULL
	march["ends"] = now + clampi(_most_gathered(march, site) * HOUR / maxi(tier_load, 1), gather["min_s"], gather["max_s"])
	_index.march(march["id"])
	Field.tempt(self, march)


## What the deposit has and the team can still carry.
func _most_gathered(march: Dictionary, site: Dictionary) -> int:
	return clampi(_led_carry(march["army"], march["owner"], march["commander"], "gather") - _sum(march["load"]), 0, site["amount"])


## What an army can carry with this commander: more for one whose skill is this kind of trip, "gather" or "loot".
func _led_carry(army: Dictionary, owner: String, commander: String, kind: String) -> int:
	return _carry_of(army, _owner_level(owner), owner) * (FULL + Rift.skill(self, owner, commander, kind)) / FULL


static func _sum(what: Dictionary) -> int:
	var sum: int = 0
	for id: String in what:
		sum += int(what[id])
	return sum


func _gathered(march: Dictionary, now: int) -> Dictionary:
	var site: Dictionary = _site(march["to_site"])
	var whole: int = maxi(int(march["ends"]) - int(march["starts"]), 1)
	var most: int = _most_gathered(march, site)
	return {site["resource"]: most * clampi(now - int(march["starts"]), 0, whole) / whole}


func _owner_level(owner: String) -> int:
	return nexus() if owner == HOME else int(_site(owner)["level"])


func _step_march(march: Dictionary, now: int) -> void:
	if march["phase"] == "busy":
		_leave(march)
		return
	if march["phase"] == "back":
		_s["marches"].erase(march["id"])
		_index.march(march["id"])
		_come_home(march)
		return
	var mine: bool = march["owner"] == HOME
	var id: String = march["to_site"]
	var site: Dictionary = _site(id)
	var gone: bool = Field.missed(self, march) if march["order"] == "ambush" else id != "" and (site.is_empty() or int(site.get("respawns", 0)) > 0 or _spot(id) != march["to"])
	if mine:
		_emit("march_arrived", {"march": march["id"], "order": march["order"], "site": id, "gone": gone})
	if gone:
		_go_home(march)
		return
	match String(march["order"]):
		"scout":
			_scout(march, site, now)
			_go_home(march)
		"ambush":
			Field.fight(self, march, now)
			_go_home(march)
		"attack":
			if _hostile(march) and (_spared() or int(march.get("spent", 0)) == 1 or (id == HOME and _repairs_until() > 0)):
				_go_home(march)
			elif _attack_blocked(march["owner"], _owner_level(march["owner"]), id) == "":
				_battle(march, site, now)
			if march["phase"] == "out":
				_go_home(march)
		"gather":
			if not _holder(id).is_empty():
				_go_home(march)
				return
			_start_gathering(march, now)
		"camp":
			if _site_at(march["to"]) != "":
				_go_home(march)
				return
			_set_camp(march, now, int(_c["march"]["camp_s"]) / (1 if mine else 6))  # theirs move on sooner, or they'd do nothing else
			if mine:
				_emit("camp_set", {"march": march["id"], "site": march["to_site"]})
		"siege":
			if Wars.siege_blocked(self, march["owner"], id) == "":
				march["phase"] = "busy"
				march["starts"] = now
				march["ends"] = Wars.of(self, id)["closes_at"]
			else:
				_go_home(march)
		"reinforce" when site.get("kind", "") == "citadel":
			if Wars.of(self, id)["ruler"] == Guilds.of(self, march["owner"]):
				march["phase"] = "busy"
				march["starts"] = now
				march["ends"] = now + int(_c["wars"]["garrison_s"])
			else:
				_go_home(march)
		"reinforce":
			march["phase"] = "busy"
			march["starts"] = now
			march["ends"] = now + int(_c["march"]["reinforce_s"])
			if id == HOME or mine:
				_emit("reinforced", {"march": march["id"], "site": id, "by": march["owner"], "army": march["army"].duplicate()})


func _set_camp(march: Dictionary, now: int, seconds: int) -> void:
	var camp: String = _new_id("camp")
	_s["sites"][camp] = {"kind": "camp", "x": march["to"][0], "y": march["to"][1], "level": _owner_level(march["owner"]), "owner": march["owner"], "name": "", "known": {}}
	_index.site(camp)
	march["order"] = "camp"
	march["phase"] = "busy"
	march["to_site"] = camp
	march["starts"] = now
	march["ends"] = now + seconds
	_index.march(march["id"])
	Field.tempt(self, march)


func _come_home(march: Dictionary) -> void:
	if march["owner"] != HOME:
		Rivals.welcome(self, march)
		return
	for id: String in march["army"]:
		_s["units"][id]["home"] += int(march["army"][id])
	var died: Dictionary = _admit(march["wounded"])
	if not died.is_empty():
		for report: Dictionary in _s["reports"]:
			if report["id"] == march.get("report", ""):
				report["no_bed"] = _plus(report["no_bed"], died)
				report["read"] = false
	var source: String = "gathered" if march["order"] == "gather" else "won"
	var got: Dictionary = _gain(march["load"], source)
	if march["order"] == "gather" and not march["load"].is_empty():
		_file({"kind": "gather", "site": march["from_site"], "site_kind": "deposit", "place": "", "loot": march["load"].duplicate(), "stored": got})
	_emit("march_home", {"march": march["id"], "order": march["order"], "army": march["army"], "wounded": march["wounded"], "died": died, "load": march["load"], "stored": got})


## Puts wounded in the free beds; the rest die. Returns who died.
func _admit(wounded: Dictionary) -> Dictionary:
	var free: int = maxi(_beds() - _beds_used(), 0)
	var died: Dictionary = {}
	for id: String in wounded:
		var kept: int = mini(free, wounded[id])
		free -= kept
		_s["units"][id]["wounded"] += kept
		if kept < int(wounded[id]):
			died[id] = int(wounded[id]) - kept
	return died


# --- Scouting and reports ---------------------------------------------------

func _towers_of(level: int, order: Array) -> Dictionary:
	var rules: Dictionary = _c["base_defense"]
	var count: int = mini(int(rules["towers_at_level_1"]) + (level - 1) / int(rules["levels_per_tower"]), int(rules["slots"]) + level / int(rules["nexus_levels_per_slot"]))
	var out: Dictionary = {}
	for i in count:
		var id: String = order[i % order.size()]
		out[id] = int(out.get(id, 0)) + 1
	return out


## Everyone who would defend a site, in groups: {"owner", "march" (or null for those at home), "units"}. Aliens have the owner "".
func _defenders(id: String) -> Array:
	var site: Dictionary = _site(id)
	var out: Array = []
	match String(site["kind"]):
		"home":
			var units: Dictionary = {}
			for unit: String in _units:
				units[unit] = _s["units"][unit]["home"]
			out.append({"owner": HOME, "march": null, "units": _clean(units)})
		"rival", "guild":
			out.append({"owner": id, "march": null, "units": _clean(site["units"])})
		"nest", "monster":
			out.append({"owner": "", "march": null, "units": site["units"].duplicate()})
		"gate", "wreck":
			if _holder(id).is_empty():
				out.append({"owner": "", "march": null, "units": site["units"].duplicate()})
	for march: Dictionary in _index.marches_to(id):
		if march["phase"] == "busy":
			out.append({"owner": march["owner"], "march": march, "units": march["army"].duplicate()})
	return out


## What a scout sees now: {"at", "stale_at", "army", "towers", "resources" (what could be looted), "boosts", ...}. Sheltered troops aren't in it.
func _sight(id: String) -> Dictionary:
	var site: Dictionary = _site(id)
	var now: int = _s["clock"]
	var army: Dictionary = {}
	for group: Dictionary in _defenders(id):
		for unit: String in group["units"]:
			army[unit] = int(army.get(unit, 0)) + int(group["units"][unit])
	var out: Dictionary = {"at": now, "stale_at": now + int(_c["march"]["report_stale_s"]), "army": army, "towers": {}, "resources": {}, "boosts": []}
	match String(site["kind"]):
		"rival":
			out["towers"] = _towers_of(site["level"], site["towers"])
			var stock: Dictionary = Rivals.stock(self, site, now)
			for resource: String in RAIDED:
				out["resources"][resource] = maxi(int(stock[resource]) / HOUR - _secured(resource, site["level"]), 0)
			if String(site["note"]) != "" and int(site["plays_until"]) > now:
				out["boosts"].append(site["note"])
			out["integrity"] = _integrity(site, now)
			var level: int = site["level"]
			var left: int = int(_c["fairness"]["hits_total"])
			for hit: Dictionary in site["hits"]:
				if now - int(hit["at"]) < int(_c["fairness"]["hits_total_s"]) and int(hit["level"]) - level >= int(_c["fairness"]["stronger_by_levels"]):
					left -= 1
			out["hits_left"] = maxi(left, 0)
		"home":
			out["towers"] = _towers_of(nexus(), _c["base_defense"]["order"])
			for resource: String in RAIDED:
				out["resources"][resource] = maxi(int(_s["res"][resource]) / HOUR - _secured(resource, _level_of("warehouse")), 0) + _held(resource)
			for boost: Dictionary in boosts():
				if boost["active"]:
					out["boosts"].append(boost["id"])
		"nest", "monster":
			out["resources"] = _reward(site)
		"deposit":
			out["resources"] = {site["resource"]: site["amount"]}
	if site["kind"] in ["deposit", "wreck"] and not _holder(id).is_empty():  # who works it, what they have so far and when they leave
		var holder: Dictionary = _holder(id)
		out["holder"] = holder["owner"]
		out["leaves_at"] = holder["ends"]
		out["load"] = Field.carried(self, holder, now)
	out["rank"] = Veterans.rank(self, id if site["kind"] in ["home", "rival", "guild"] else _holder(id).get("owner", ""))
	return out


func _scout(march: Dictionary, site: Dictionary, now: int) -> void:
	var id: String = march["to_site"]
	if march["owner"] == HOME:
		var also: Array = []
		for near: String in [id] + _index.around([site["x"], site["y"]], _c["march"]["scout_sight_tiles"]):
			var other: Dictionary = _s["sites"][near]
			if (near == id and not also.is_empty()) or (near != id and not other["kind"] in ["rival", "deposit", "camp", "gate", "wreck"]):
				continue
			other["known"] = _sight(near)
			var holder: Dictionary = _holder(near)
			if not holder.is_empty():
				holder["seen"] = 1
			if near != id:
				also.append(near)
		var report: Dictionary = {"kind": "scout", "site": id, "site_kind": site["kind"], "place": site["name"], "level": site["level"], "known": site["known"].duplicate(true), "also": also}
		_emit("scouted", {"site": id, "report": _file(report)})
		if site["kind"] == "rival":
			Rivals.warned(self, site, now)
	elif id == HOME:
		var by: Dictionary = _site(march["owner"])
		by["saw"] = _sight(HOME)  # all a rival ever knows of the player
		by["saw"]["out"] = _supply_out(_s["clock"])
		_emit("scouted_by", {"site": march["owner"], "from_name": by["name"], "report": _file({"kind": "scouted_by", "site": march["owner"], "site_kind": by["kind"], "place": by["name"], "level": by["level"]})})


func _file(report: Dictionary) -> String:
	report["id"] = _new_id("r")
	report["at"] = int(_s["clock"])
	report["read"] = false
	_s["reports"].push_front(report)
	if _s["reports"].size() > REPORTS_KEPT:
		_s["reports"].resize(REPORTS_KEPT)
	return report["id"]


## Marks a report as read.
func read_report(id: String) -> void:
	for report: Dictionary in _s["reports"]:
		if report["id"] == id:
			report["read"] = true


## Counts a win today, and what it pays: in full for the first ones, then half, then a fifth, never nothing (build prompt, "Daily taper").
func _taper(kind: String) -> int:
	var today: Dictionary = _today()
	today[kind] = int(today[kind]) + 1
	return _taper_now(kind)


func _taper_now(kind: String, more: int = 0) -> int:
	var today: Dictionary = _today()
	var steps: Array = _c["taper"][kind + "_steps"]
	for i in steps.size():
		if int(today[kind]) + more <= int(steps[i]):
			return _c["taper"]["pays_bp"][i]
	return _c["taper"]["pays_bp"][steps.size()]


## The player's wins since the day began. A day is 24 hours from the first one counted.
func _today() -> Dictionary:
	if int(_s["clock"]) - int(_s["day"]["starts"]) >= 24 * HOUR:
		_s["day"] = {"starts": _s["clock"], "raids": 0, "hunts": 0}
	return _s["day"]


# --- Fights -----------------------------------------------------------------

func _reward(site: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var base: Dictionary = _c["map"][String(site["kind"]) + "_reward"]
	for id: String in base:
		out[id] = WorldMap.far_pay(self, _grow(base[id], _c["map"]["reward_growth_bp"], int(site["level"]) - 1), site) if id != "glass" else int(base[id])
	return out


## The build prompt's bonus pool: full to +30%, half to +90%, nothing beyond.
func _pool(bonus_bp: int) -> int:
	var rules: Dictionary = _c["modifiers"]
	var full: int = mini(bonus_bp, rules["pool_full_bp"])
	return full + (clampi(bonus_bp, rules["pool_full_bp"], rules["pool_half_until_bp"]) - int(rules["pool_full_bp"])) / 2


## One stack for the resolver, with its owner's bonuses, level and veteran rank. Units grow by level as walls and towers do.
func _unit_stack(id: String, count: int, attack_bp: int, hp_bp: int, level: int = 1, rank_bp: int = FULL) -> Dictionary:
	attack_bp = attack_bp * rank_bp / FULL
	hp_bp = hp_bp * rank_bp / FULL
	var unit: Dictionary = _units[_aliens.get(id, id)]
	var growth: int = _c["base_defense"]["level_growth_bp"]
	return {"id": id, "kind": "unit", "class": unit["class"], "count": count, "hp_x100": _grow(unit["hp_x100"], growth, level - 1) * hp_bp / FULL, "attack_x100": _grow(unit["attack_x100"], growth, level - 1) * attack_bp / FULL,
		"threat_bp": unit["threat_bp"], "siege_bp": unit["siege_bp"], "row": _unit_rows[unit["class"]], "boost_bp": (attack_bp + hp_bp) / 2}


func _tower_stacks(level: int, towers: Dictionary, bonus_bp: int, out: Array, walls_bp: int = FULL) -> void:
	var rules: Dictionary = _c["base_defense"]
	var fight: Dictionary = _c["fight"]
	for id: String in towers:
		out.append({"id": id, "kind": "tower", "class": "tower", "count": int(towers[id]), "hp_x100": _grow(rules["tower_hp_x100"], rules["level_growth_bp"], level - 1) * bonus_bp / FULL,
			"attack_x100": _grow(rules["tower_attack_x100"][id], rules["level_growth_bp"], level - 1) * bonus_bp / FULL, "threat_bp": fight["tower_threat_bp"], "siege_bp": FULL,
			"row": _tower_rows[id], "boost_bp": bonus_bp})
	for part: String in ["wall", "core"]:
		out.append({"id": part, "kind": part, "class": part, "count": 1, "hp_x100": _grow(rules[part + "_hp_x100"], rules["level_growth_bp"], level - 1) * walls_bp / FULL, "attack_x100": 0,
			"threat_bp": fight[part + "_threat_bp"], "siege_bp": FULL, "row": _flat_row})


## The defense bonus of a base's garrison or towers: notes, gates, the guild's voice and research, through the pool.
## led: what whoever leads the troops there adds.
func _stand(id: String, node: String, led: int = 0) -> int:
	return FULL + _pool(led + (Rift.at_home(self, id, "home_defense") if node == "towers" else 0) + _note(id, "defense_bp") + _gates_of(id) * int(_c["gates"]["defense_bp_each"]) + Wars.voice(self, id, "defense_bp") + Lab.bonus(self, id, node))


## The walls of a base, with what its owner has learned and whoever defends it.
func _walls_bp(id: String) -> int:
	return FULL + _pool(Lab.bonus(self, id, "walls") + Rift.at_home(self, id, "home_defense"))


## What the commander of a march that stands somewhere adds to its defense: one who holds ground, or one who stands by the guild.
func _led_stand(march: Variant) -> int:
	if march == null or march["phase"] != "busy":
		return 0
	return Rift.skill(self, march["owner"], march["commander"], "guild" if march["order"] == "reinforce" else "hold")


## Of an owner's fallen, the share that lives.
func _lives_bp(owner: String, share_bp: int, commander: String = "") -> int:
	return mini(share_bp + _pool(Lab.bonus(self, owner, "field_care")) + Rift.skill(self, owner, commander, "healing"), FULL)


func _battle(march: Dictionary, site: Dictionary, now: int) -> void:
	var id: String = march["to_site"]
	var kind: String = site["kind"]
	var owner: String = march["owner"]
	var is_base: bool = kind == "home" or kind == "rival" or kind == "guild"
	var level: int = _owner_level(owner)
	var them: Dictionary = _s if id == HOME else site
	var their_level: int = _owner_level(id) if is_base else int(site["level"])
	var mods: Dictionary = _c["modifiers"]
	var groups: Array = _defenders(id)
	var other: String = String(groups[0]["owner"]) if not groups.is_empty() else ""
	var revenge: bool = other != "" and _grudge(owner, other)

	var attackers: Array = _attack_stacks(owner, march["army"], march["commander"], their_level if is_base else 0, revenge, true, "chorus" if not is_base and other == "" else "")

	var dig_in: int = 0
	if is_base:
		for hit: Dictionary in them["hits"]:
			if now - int(hit["at"]) < int(mods["dig_in_s"]):
				dig_in += int(mods["dig_in_per_hit_bp"])
		dig_in = mini(dig_in, mods["dig_in_max_bp"])
	var defenders: Array = []
	var works: int = int(site.get("walls", 0)) * int(_c["walls"]["defense_bp"]) if not is_base and other != "" else 0
	for group: Dictionary in groups:
		var led: int = _led_stand(group["march"])
		var stand: int = _stand(id, "garrison", led) * (FULL + dig_in) / FULL if is_base else FULL + dig_in + _pool(works + led)
		group["stacks"] = []
		for unit: String in group["units"]:
			var growth: int = FULL if other != "" else int(site.get("power_bp", FULL))
			var stack: Dictionary = _unit_stack(unit, group["units"][unit], stand * growth / FULL, growth, _owner_level(group["owner"]) if group["owner"] != "" else 1, Veterans.strength(self, group["owner"]))
			group["stacks"].append(stack)
			defenders.append(stack)
	if is_base:
		_tower_stacks(their_level, _towers_of(their_level, _c["base_defense"]["order"] if id == HOME else site["towers"]), _stand(id, "towers") * (FULL + dig_in) / FULL, defenders, _walls_bp(id))

	# What a team here has gathered, before any of those who carry it fall
	var cargo: Dictionary = Field.carried(self, _holder(id), now) if kind in ["deposit", "wreck"] and not _holder(id).is_empty() else {}

	var strength_a: int = Fight.strength(attackers)
	var strength_d: int = maxi(Fight.strength(defenders), 1)
	var foe: String = _rival_at(id) if owner == HOME else ""
	var worthy: bool = foe != "" and Veterans.worthy(self, strength_a, strength_d, _supply_of(march["army"]), _owner_level(foe))
	var ranks: Dictionary = {"you": Veterans.rank(self, HOME), "them": Veterans.rank(self, other if owner == HOME and not is_base else id if owner == HOME else owner)}
	var result: Dictionary = Fight.resolve(_c["fight"], attackers, defenders)

	# Casualties
	var fight: Dictionary = _c["fight"]
	var sent: Dictionary = march["army"].duplicate()
	var fallen: Dictionary = {}
	for stack: Dictionary in attackers:
		if int(stack["left"]) < int(stack["count"]):
			fallen[stack["id"]] = int(stack["count"]) - int(stack["left"])
	var hurt: Dictionary = _wounded_of(fallen, _lives_bp(owner, fight["attacker_wounded_bp"], march["commander"]))
	march["army"] = _minus(march["army"], fallen)
	march["wounded"] = _plus(march["wounded"], hurt)
	var share: Dictionary = fight["defender_wounded_bp"]
	var wounded_bp: int = clampi(int(share["even"]) + int(share["slope"]) * (mini(strength_a * FULL / strength_d, 100000) - FULL) / FULL, share["min"], share["max"])
	var their_fallen: Dictionary = {}
	var no_bed: Dictionary = {}  # wounded of yours who died for want of a bed: here at home, and later as armies come back
	for group: Dictionary in groups:
		var lost: Dictionary = {}
		for stack: Dictionary in group["stacks"]:
			if int(stack["left"]) < int(stack["count"]):
				lost[stack["id"]] = int(stack["count"]) - int(stack["left"])
		their_fallen = _plus(their_fallen, lost)
		if group["owner"] == "":
			continue
		var saved: Dictionary = _wounded_of(lost, _lives_bp(group["owner"], wounded_bp, group["march"]["commander"] if group["march"] != null else ""))
		group["saved"] = saved
		if group["march"] != null:
			group["march"]["army"] = _minus(group["march"]["army"], lost)
			group["march"]["wounded"] = _plus(group["march"]["wounded"], saved)
			if group["owner"] == HOME:
				_bleed(_minus(lost, saved))
		elif id == HOME:
			for unit: String in lost:
				_s["units"][unit]["home"] -= int(lost[unit])
			no_bed = _admit(saved)
			group["saved"] = _minus(saved, no_bed)
			_bleed(_minus(lost, group["saved"]))
		else:
			site["units"] = _minus(site["units"], lost)
			site["wounded"] = _plus(site["wounded"], saved)

	# Loot, Integrity and what's left behind
	var loot: Dictionary = {}
	_scooped = {}
	var overrun: bool = false
	var taken_over: bool = false
	# A lost attack counts as a hit only if it did real harm, or friends could close a colony to its enemies with cheap ones.
	var hit: bool = bool(result["won"]) or int(result["base_damage_bp"]) >= int(fight["breach"]["partial"]["damage_bp"]) or FULL - _hp_left(defenders) >= int(_c["fairness"]["hit_garrison_bp"])
	if is_base:
		if result["won"]:
			loot = _loot(march, id, result["breach"], revenge, now)
			them["integrity"] = _integrity(them, now) - int(fight["breach"][result["breach"]]["integrity"])
			them["integrity_at"] = now
			overrun = int(them["integrity"]) <= 0
			if id == HOME:
				_s["fell_away"] = int(_s.get("fell_away", 0)) + 1
				_s["fell_at"] = now
				if not _march(march.get("with", "")).is_empty():  # its partner turns back: there is nothing left to take
					_march(march["with"])["spent"] = 1
		if hit:
			them["hits"].append({"at": now, "by": owner, "level": level, "revenge": 1 if revenge else 0})
		them["hits"] = them["hits"].filter(func(old: Dictionary) -> bool: return now - int(old["at"]) < int(_c["fairness"]["hits_total_s"]))
		them["grudges"][owner] = {"at": now, "hits": int(them["grudges"].get(owner, {}).get("hits", 0)) + 1 if _grudge(id, owner) else 1}
		if result["won"]:
			var winner: Dictionary = _s if owner == HOME else _site(owner)
			winner["raids_won"] = int(winner["raids_won"]) + 1
	elif owner == HOME:
		_resent(other, HOME, now)
	if not is_base and result["won"]:
		match kind:
			"nest", "monster":
				var reward: Dictionary = _reward(site)
				if owner == HOME:
					reward = _scale(reward, _taper("hunts"))
				loot = _fit(reward, _carry_of(march["army"], level, owner))
				site["respawns"] = now + int(_c["map"][kind + "_respawn_s"])
				site["known"] = {}
			"deposit":
				var victim: Dictionary = _holder(id)
				_leave(victim)
				site["amount"] = maxi(int(site["amount"]) - (_sum(cargo) - _sum(victim["load"])), 0)
				if int(site["amount"]) == 0 and int(site.get("respawns", 0)) == 0:
					site["respawns"] = now + int(_c["map"]["deposit_respawn_s"])
				loot = _fit(_scale(cargo, _c["fairness"]["gatherer_loss_max_bp"]), _carry_of(march["army"], level, owner))
				victim["load"] = _minus(cargo, loot)
				if victim["owner"] == HOME:
					_bleed({}, _sum(loot))
				taken_over = int(site.get("respawns", 0)) == 0 and _carry_of(march["army"], level, owner) > _sum(loot)
			"camp":
				_leave(_holder(id))
				if owner != HOME and other == HOME:  # they keep it, until it's retaken
					_set_camp(march, now, _c["march"]["camp_s"])
			"gate":
				site["walls"] = 0
				for group: Dictionary in groups:
					if group["march"] != null:
						_leave(group["march"])
				site["units"] = {}
				march["order"] = "hold"
				march["phase"] = "busy"
				march["starts"] = now
				_hold_gate(march)
				Field.tempt(self, march)
				_emit("gate_taken", {"site": id, "by": owner, "name": site["name"]})
			"wreck":
				var victim: Dictionary = _holder(id)
				if not victim.is_empty():
					_leave(victim)
					loot = _fit(_scale(cargo, _c["fairness"]["gatherer_loss_max_bp"]), _carry_of(march["army"], level, owner))
					victim["load"] = _minus(cargo, loot)
					if victim["owner"] == HOME:
						_bleed({}, _sum(loot))
				site["units"] = {}
				march["order"] = "hold"
				march["phase"] = "busy"
				march["starts"] = now
				march["ends"] = site["closes_at"]
				_emit("wreck_taken", {"site": id, "piece": site["piece"], "by": owner, "name": _site(owner).get("name", "")})
	elif kind in ["gate", "wreck"] and other == "":  # the Chorus's dead stay dead, so a gate can be worn down
		site["units"] = _minus(site["units"], their_fallen)
		if kind == "gate":
			site["respawns_at"] = now + int(_c["gates"]["regrow_s"])
	for group: Dictionary in groups:  # helpers with nobody left go home to heal
		if group["march"] != null and group["march"]["phase"] == "busy" and group["march"]["army"].is_empty():
			_leave(group["march"])
	march["load"] = _plus(march["load"], loot)
	var speedup: int = 0
	if owner == HOME and result["won"] and _c["speedups"]["per_level_s"].has(kind):
		speedup = int(_c["speedups"]["per_level_s"][kind]) * their_level * _taper_now("raids" if kind == "rival" else "hunts") / FULL
		_win_speedup(speedup)
	if owner == HOME and result["won"] and (kind == "rival" or (kind in ["nest", "monster"] and their_level >= nexus() - 3)):
		Goals.count(self, "raid" if kind == "rival" else "hunt", 1, HOME)
	if owner == HOME and march["commander"] != "":
		Rift.learn(self, march["commander"], _alien_supply(their_fallen) * int(_c["commanders"]["xp_per_enemy_supply"]))
	_index.site(id)
	if overrun:
		_overrun(id, owner, now)
	if taken_over:  # the winner of a deposit works it
		march["order"] = "gather"
		_start_gathering(march, now)

	# Who hears of it: the attacker, whoever's place it was, and anyone who had troops there
	var involved: bool = owner == HOME
	for group: Dictionary in groups:
		involved = involved or group["owner"] == HOME
	if not involved and id != HOME:
		return
	var attacking: bool = owner == HOME
	var ours: Array = attackers if attacking else defenders
	var theirs: Array = defenders if attacking else attackers
	var them_id: String = other if attacking else owner
	var them_name: String = _site(them_id).get("name", "")
	var towers_home: Dictionary = _towers_of(their_level, _c["base_defense"]["order"] if id == HOME else site["towers"]) if is_base else {}
	var their_wounded: Dictionary = {}
	for group: Dictionary in groups:
		their_wounded = _plus(their_wounded, group.get("saved", {}))
	var report: Dictionary = {
		"kind": "battle", "site": id, "site_kind": kind, "place": site["name"], "level": their_level, "x": site["x"], "y": site["y"],
		"attacking": attacking, "won": bool(result["won"]) == attacking, "them": {"site": them_id, "name": them_name, "level": their_level if attacking else level},
		"commander": march["commander"], "sides": {"you": _side(ours, hurt if attacking else their_wounded), "them": _side(theirs, their_wounded if attacking else hurt)},
		"strength": {"you": strength_a if attacking else strength_d, "them": strength_d if attacking else strength_a}, "towers": towers_home,
		"breach": result["breach"], "base_damage_bp": result["base_damage_bp"], "loot": loot, "loot_waiting": _scooped, "speedup_s": speedup, "no_bed": no_bed, "scouted": int(march.get("scouted", 0)) == 1, "overrun": overrun, "revenge": revenge,
		"why": _why(result["reasons"], attacking), "honors": Veterans.settle(self, result["won"]) if worthy else 0, "ranks": ranks,
	}
	if id == HOME:
		report["integrity"] = 0 if overrun else _integrity(_s, now)
	if attacking and not hit:  # a handful of soldiers sent to die is no scout: it tells of those it killed, no more
		var fought: Dictionary = {}
		for unit: String in report["sides"]["them"]:
			var row: Dictionary = report["sides"]["them"][unit]
			if int(row["lost"]) > 0:
				row["sent"] = row["lost"]
				fought[unit] = row
		report["sides"]["them"] = fought
		report["towers"] = {}
	var filed: String = _file(report)
	for gone: Dictionary in [march] + groups.map(func(group: Dictionary) -> Dictionary: return group["march"] if group["march"] != null else {}):
		if gone.get("owner", "") == HOME:
			gone["report"] = filed
	_emit("battle", {"site": id, "won": report["won"], "attacking": attacking, "report": filed})


## {id: {"sent", "lost", "wounded", "damage"}} for units and towers.
static func _side(stacks: Array, wounded: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for stack: Dictionary in stacks:
		if stack["kind"] == "wall" or stack["kind"] == "core":
			continue
		var row: Dictionary = out.get(stack["id"], {"sent": 0, "lost": 0, "wounded": int(wounded.get(stack["id"], 0)), "damage": 0})
		row["sent"] += int(stack["count"])
		row["lost"] += int(stack["count"]) - int(stack["left"])
		row["damage"] += int(stack["dealt"]) / 100
		out[stack["id"]] = row
	return out


## The one to three things that decided it, from the player's side (WHYS).
static func _why(reasons: Array, attacking: bool) -> Array:
	var out: Array = []
	for reason: Dictionary in reasons.slice(0, 3):
		var good: bool = (reason["helped"] == "attacker") == attacking
		var percent: int = int(reason["value_bp"]) / 100
		if reason["key"] in ["numbers", "matchups", "boosts"] and not attacking:
			percent = 10000 / maxi(percent, 1)
		match String(reason["key"]):
			"numbers":  # ten times as strong says enough, but how little the weaker side had is told as it was
				out.append({"key": "more_strength", "args": [mini(percent, 1000)]} if good else {"key": "less_strength", "args": [percent]})
			"matchups":
				out.append({"key": "good_matchups" if good else "bad_matchups", "args": [percent]})
			"boosts":
				out.append({"key": "better_boosts" if good else "worse_boosts", "args": [percent]})
			"towers":
				out.append({"key": "your_towers" if good else "their_towers", "args": [percent]})
			"walls":
				out.append({"key": "your_walls" if good else "their_walls", "args": [percent]})
			"unit":
				out.append({"key": "unit_beat" if good else "unit_beaten", "args": [reason["against"], reason["unit"]] if good else [reason["unit"], reason["against"]]})
	return out


func _alien_supply(army: Dictionary) -> int:
	var sum: int = 0
	for id: String in army:
		sum += int(army[id]) * int(_units[_aliens.get(id, id)]["supply"])
	return sum


static func _wounded_of(fallen: Dictionary, share_bp: int) -> Dictionary:
	var out: Dictionary = {}
	for id: String in fallen:
		var n: int = (int(fallen[id]) * share_bp + FULL / 2) / FULL
		if n > 0:
			out[id] = n
	return out


static func _plus(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate()
	for id: String in b:
		out[id] = int(out.get(id, 0)) + int(b[id])
	return _clean(out)


static func _minus(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate()
	for id: String in b:
		out[id] = maxi(int(out.get(id, 0)) - int(b[id]), 0)
	return _clean(out)


static func _scale(what: Dictionary, share_bp: int) -> Dictionary:
	var out: Dictionary = {}
	for id: String in what:
		out[id] = int(what[id]) * share_bp / FULL
	return out


## What of this a march can carry, each resource in proportion. Glass weighs nothing.
static func _fit(what: Dictionary, carry: int) -> Dictionary:
	var sum: int = 0
	for id: String in what:
		sum += int(what[id]) if id != "glass" else 0
	var out: Dictionary = {}
	for id: String in what:
		out[id] = int(what[id]) if id == "glass" or sum <= carry else int(what[id]) * carry / sum
	return _clean(out)


## A rival remembers who came for its base, camp, gatherers, wreck or convoy, not whom it went for itself.
func _resent(who: String, by: String, now: int) -> void:
	if who != "" and who != HOME and _site(who).has("grudges"):
		_site(who)["grudges"][by] = {"at": now, "hits": int(_site(who)["grudges"][by]["hits"]) + 1 if _grudge(who, by) else 1}


## Until when a rival counts the player as an enemy, or 0.
func _enemy_until(id: String) -> int:
	return int(_site(id)["grudges"][HOME]["at"]) + int(_c["modifiers"]["revenge_s"]) if _kind(id) == "rival" and _grudge(id, HOME) else 0


## Which rival an attack on this one's troops or ground would make an enemy, for the screen that sends it: {} for nobody.
func _makes_enemy(owner: String) -> Dictionary:
	if _kind(owner) != "rival":
		return {}
	return {"id": owner, "name": _site(owner)["name"], "level": int(_site(owner)["level"]), "already": _enemy_until(owner) > 0, "sworn_after": maxi(int(_c["rivals"]["sworn_hits"]) - (int(_site(owner)["grudges"][HOME]["hits"]) if _grudge(owner, HOME) else 0), 0), "brings_supply": Rivals.sworn_supply(self, owner, 1), "until": int(_s["clock"]) + int(_c["modifiers"]["revenge_s"])}


## Whether `who` was hit by `by` in the last 72 hours.
func _grudge(who: String, by: String) -> bool:
	var grudges: Dictionary = _s["grudges"] if who == HOME else _site(who).get("grudges", {})
	return grudges.has(by) and int(_s["clock"]) - int(grudges[by]["at"]) < int(_c["modifiers"]["revenge_s"])


## The smaller of what survivors can carry and the unsecured resources times the breach share, after the loot modifiers. Takes it from the loser.
func _loot(march: Dictionary, id: String, breach: String, revenge: bool, now: int) -> Dictionary:
	var mods: Dictionary = _c["modifiers"]
	var owner: String = march["owner"]
	var gap: int = _owner_level(id) - _owner_level(owner)
	var share: int = FULL + clampi(gap * int(mods["loot_up_per_level_bp"]), 0, mods["loot_up_max_bp"])
	if -gap > int(mods["loot_down_free_levels"]):
		share = maxi(FULL - (-gap - int(mods["loot_down_free_levels"])) * int(mods["loot_down_per_level_bp"]), mods["loot_min_bp"])
	var cut: int = mini(share, FULL)  # hitting down and hitting again shrink the carry too: carry is what limits most raids
	if revenge:
		share = share * (FULL + int(mods["loot_revenge_bp"])) / FULL
	if -gap >= int(_c["fairness"]["stronger_by_levels"]):
		var before: int = 0
		for hit: Dictionary in (_s if id == HOME else _site(id))["hits"]:
			before += 1 if hit["by"] == owner and now - int(hit["at"]) < int(_c["fairness"]["hits_per_attacker_s"]) else 0
		var repeat: Array = mods["repeat_loot_bp"]
		share = share * int(repeat[mini(before, repeat.size() - 1)]) / FULL
		cut = cut * int(repeat[mini(before, repeat.size() - 1)]) / FULL
	if int(march.get("second", 0)) == 1:  # the first of the two had its pick
		share = share * int(mods["repeat_loot_bp"][1]) / FULL
		cut = cut * int(mods["repeat_loot_bp"][1]) / FULL
	share = mini(share, FULL + int(mods["loot_bonus_max_bp"]))
	if owner == HOME:
		share = share * _taper("raids") / FULL
	share = share * int(_c["fight"]["breach"][breach]["loot_bp"]) / FULL
	if id != HOME:
		Rivals.settle(self, _site(id), now)
	var stock: Dictionary = _s["res"] if id == HOME else _site(id)["res"]
	var warehouse: int = _level_of("warehouse") if id == HOME else int(_site(id)["level"])
	var open: Dictionary = {}
	for resource: String in RAIDED:
		var free: int = maxi(int(stock[resource]) / HOUR - _secured(resource, warehouse), 0)
		free += _held(resource) if id == HOME else 0  # nothing waiting in a producer is secured
		open[resource] = mini(free * share / FULL, free)
	var room: int = _led_carry(march["army"], owner, march.get("commander", ""), "loot") * cut / FULL
	if id == HOME:  # however full the stores, all the raids of one absence together take no more than some hours of production
		room = mini(room, _night_left())
	var taken: Dictionary = _fit(open, room)
	if id == HOME:
		_s["lost_away"] = int(_s.get("lost_away", 0)) + _sum(taken)
	for resource: String in taken:
		var left: int = int(taken[resource]) * HOUR
		if id == HOME:
			for building: Dictionary in _s["buildings"]:
				if _made_by(building["type"]) == resource:
					var part: int = mini(left, int(building["held"]))
					building["held"] = int(building["held"]) - part
					left -= part
			_scooped[resource] = int(taken[resource]) - left / HOUR
		stock[resource] = int(stock[resource]) - left
	return taken


## At 0 Integrity a colony flees to a free spot, whole again; whoever finished it can't hit it for 6 hours.
func _overrun(id: String, by: String, now: int) -> void:
	var them: Dictionary = _s if id == HOME else _site(id)
	them["integrity"] = 100
	them["integrity_at"] = now
	them["rested_until"] = now + int(_c["fairness"]["overrun_rest_s"])
	them["rested_from"] = by
	var spot: Array = WorldMap.free_spot(self, _spot(id), 8)
	_site(id)["x"] = spot[0]
	_site(id)["y"] = spot[1]
	_index.site(id)
	for march: Dictionary in _index.marches_to(id):  # the colony moved: everyone going home goes there, and helpers move with it
		if march["phase"] == "back" or march["phase"] == "busy":
			march["to"] = spot.duplicate()
			if march["phase"] == "back":
				march["path"] = Roads.way(self, march["from"], spot, [])["path"]
	if id == HOME:
		_emit("overrun", {"by": by, "x": spot[0], "y": spot[1]})
