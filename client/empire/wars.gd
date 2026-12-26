extends RefCounted
## The war for the two thrones (D-051, docs/milestones/EMPIRE.md). Each citadel has
## a war every week: three windows of a few hours, a day apart. A guild with a relic
## gate brings its marches into one line, and every quarter of an hour the line
## fights the garrison as one army and breaks some of the wall. When the wall is
## gone, the guild that did the most of it rules: its voice helps every member, and
## each war it survives makes the throne harder to keep, down to a floor.
## Other guilds want the thrones with or without the player. e is the empire.

const FULL := 10000
const HOUR := 3600
const DAY := 86400
const HOME := "home"
const OURS := "ours"
const CITADELS: Array[String] = ["war_voice", "ward_voice"]


static func start(e: RefCounted) -> void:
	var rules: Dictionary = e._c["wars"]
	var from: int = maxi(int(e._s["started"]) + int(rules["first_s"]), int(e._s["clock"]) + 2 * DAY)
	e._s["wars"] = {}
	e._s["war_s"] = int(e._s["started"]) % DAY  # when in the day the windows open
	e._s["war_pick"] = ""
	for i in CITADELS.size():
		var opens: int = _at_hour(e, from + i * int(rules["apart_s"]))
		e._s["wars"][CITADELS[i]] = {"state": "sealed", "ruler": "", "reign": 0, "since": 0, "voice_bp": FULL, "wall": rules["wall"], "wall_max": rules["wall"], "window": 0, "opens_at": opens,
			"closes_at": opens + int(rules["open_s"]), "next_at": opens - int(rules["prepare_s"]), "damage": {}, "works": {}, "rounds": 0, "left": 0, "cap": 0, "fighting": [], "units": {}, "units_max": {},
			"points": 0, "yours": 0, "report": "", "last": {}, "first_at": opens}


static func of(e: RefCounted, id: String) -> Dictionary:
	return e._s["wars"][id]


## The first moment from `at` on that is the war's hour.
static func _at_hour(e: RefCounted, at: int) -> int:
	return at + posmod(int(e._s["war_s"]) - at, DAY)


static func set_hour(e: RefCounted, hour: int) -> String:
	if hour < 0 or hour > 23:
		return "unknown"
	e._s["war_s"] = hour * HOUR
	for id: String in CITADELS:
		var war: Dictionary = of(e, id)
		if war["state"] in ["sealed", "quiet"]:
			var opens: int = _at_hour(e, maxi(int(war["opens_at"]) - DAY / 2, int(e._s["clock"]) + int(e._c["wars"]["prepare_s"])))
			war["opens_at"] = opens
			war["closes_at"] = opens + int(e._c["wars"]["open_s"])
			war["next_at"] = maxi(opens - int(e._c["wars"]["prepare_s"]), e._s["clock"])
	return ""


static func pick(e: RefCounted, id: String) -> String:
	if id != "" and not CITADELS.has(id):
		return "unknown"
	e._s["war_pick"] = id
	return ""


# --- What ruling gives ------------------------------------------------------

static func throne_of(e: RefCounted, guild: String) -> String:
	for id: String in CITADELS:
		if guild != "" and of(e, id)["ruler"] == guild:
			return id
	return ""


static func _bonus(e: RefCounted, id: String) -> Dictionary:
	for citadel: Dictionary in e._c["map"]["citadels"]:
		if citadel["id"] == id:
			return citadel["bonus"]
	return {}


## What the voice of an owner's guild adds, or 0.
static func voice(e: RefCounted, owner: String, key: String) -> int:
	if of(e, CITADELS[0])["ruler"] == "" and of(e, CITADELS[1])["ruler"] == "":
		return 0
	var id: String = throne_of(e, e.Guilds.of(e, owner))
	return int(_bonus(e, id)[key]) * int(of(e, id)["voice_bp"]) / FULL if id != "" else 0


static func upkeep_bp(e: RefCounted, id: String) -> int:
	var rules: Dictionary = e._c["wars"]
	return int(rules["garrison_upkeep_bp"]) * mini(FULL + int(of(e, id)["reign"]) * int(rules["reign_upkeep_bp"]), rules["reign_upkeep_most_bp"]) / FULL


## Supply that still fits in the garrison, counting who is on the way.
static func room(e: RefCounted, id: String) -> int:
	var left: int = e._c["wars"]["garrison_supply"]
	for march: Dictionary in e._index.marches_to(id):
		if march["order"] == "reinforce" and march["phase"] != "back":
			left -= e._supply_of(march["army"])
	return maxi(left, 0)


# --- Who may come -----------------------------------------------------------

## The four relic gates that lead to a citadel: the nearest four.
static func gates(e: RefCounted, id: String) -> Array:
	var all: Array = e._index.of_kind("gate")
	var here: Array = e._spot(id)
	all.sort_custom(func(a: String, b: String) -> bool:
		var da: int = e._distance(here, e._spot(a))
		var db: int = e._distance(here, e._spot(b))
		return da < db or (da == db and a < b))
	return all.slice(0, 4)


## When the war that a gate leads to is over at the latest, and the warning after it, or 0 while no war is announced there.
static func gate_until(e: RefCounted, gate: String) -> int:
	var until: int = 0
	for id: String in CITADELS:
		var war: Dictionary = of(e, id)
		if not war["state"] in ["sealed", "quiet"] and gates(e, id).has(gate):
			var more: int = int(e._c["wars"]["windows"]) - int(war["window"]) - (0 if war["state"] == "open" else 1)
			until = maxi(until, int(war["closes_at"]) + more * DAY + int(e._c["gates"]["warn_s"]))
	return until


## Whoever holds a gate of a throne stays there for the whole war.
static func _keep_gates(e: RefCounted, id: String, over: bool = false) -> void:
	for gate: String in gates(e, id):
		var march: Dictionary = e._holder(gate)
		if not march.is_empty():
			e._hold_gate(march, over)


## The player sent at least half of an army to a throne whose window is open, and it stands there, in the line or the garrison.
## What it loses there doesn't count against it. Nobody sets out for their base meanwhile.
static func truce(e: RefCounted) -> bool:
	for id: String in CITADELS:
		if of(e, id)["state"] == "open":
			var there: int = 0
			for march: Dictionary in e._index.marches_to(id):
				if march["owner"] == HOME and march["phase"] == "busy":
					there += int(march.get("sent", e._supply_of(march["army"])))
			if there * FULL >= e._army_limit() * int(e._c["wars"]["truce_share_bp"]):
				return true
	return false


static func _gates_held(e: RefCounted, id: String, guild: String) -> int:
	var n: int = 0
	for gate: String in gates(e, id):
		n += 1 if e.Guilds.of(e, e._holder(gate).get("owner", "")) == guild else 0
	return n


static func siege_blocked(e: RefCounted, owner: String, id: String) -> String:
	var war: Dictionary = of(e, id)
	var guild: String = e.Guilds.of(e, owner)
	if war["state"] == "sealed":
		return "sealed"
	if war["ruler"] == guild:
		return "guildmate"
	if throne_of(e, guild) != "":
		return "rules_one"
	if not (war["state"] in ["announced", "between", "open"]) or int(e._s["clock"]) < int(war["opens_at"]) - int(e._c["wars"]["muster_s"]) or int(e._s["clock"]) >= int(war["closes_at"]):
		return "not_open"
	return "no_gate" if _gates_held(e, id, guild) == 0 else ""


# --- Time -------------------------------------------------------------------

static func next_moment(e: RefCounted) -> int:
	return mini(int(of(e, CITADELS[0])["next_at"]), int(of(e, CITADELS[1])["next_at"]))


static func step(e: RefCounted, now: int) -> void:
	for id: String in CITADELS:
		if int(of(e, id)["next_at"]) <= now:
			_tick(e, id, of(e, id), now)


static func _tick(e: RefCounted, id: String, war: Dictionary, now: int) -> void:
	match String(war["state"]):
		"sealed", "quiet":
			_announce(e, id, war)
		"announced", "between":
			if now >= int(war["opens_at"]):
				_open(e, id, war)
		"open":
			_round(e, id, war, now)
			if war["state"] == "open" and now >= int(war["closes_at"]):
				_close(e, id, war, now)
	if war["state"] == "quiet":
		return
	_keep_gates(e, id)
	_move(e, id, war, now)
	if war["state"] == "open":
		war["next_at"] = mini(now + int(e._c["wars"]["round_s"]), war["closes_at"])
		return
	war["next_at"] = mini(now + int(e._c["wars"]["tick_s"]), war["opens_at"])
	var muster: int = int(war["opens_at"]) - int(e._c["wars"]["muster_s"])
	if muster > now:  # those who live near set out when the lines form, so every guild's whole line is there for the first round
		war["next_at"] = mini(war["next_at"], muster)


## A day before the first window. The guilds decide who goes for it.
static func _announce(e: RefCounted, id: String, war: Dictionary) -> void:
	var rules: Dictionary = e._c["wars"]
	war["state"] = "announced"
	war["window"] = 0
	war["rounds"] = 0
	war["points"] = int(war["works"].get(OURS, 0)) * int(rules["points"]["work"])  # what the player made ready since the last war counts
	war["yours"] = 0
	war["last"] = {}
	war["cap"] = (int(war["wall"]) * int(rules["window_cap_bp"]) + FULL - 1) / FULL
	if war["ruler"] == "" and war["units_max"].is_empty():
		_chorus(e, war)
	war["units"] = war["units_max"].duplicate()
	var able: Array = e.Guilds.members(e).keys().filter(func(guild: String) -> bool: return guild != OURS and war["ruler"] != guild and throne_of(e, guild) == "")
	war["fighting"] = []
	var tired: int = int(war["reign"])  # the longer one guild rules, the more of the others come for it
	while not able.is_empty() and war["fighting"].size() < int(rules["most_guilds"]) + tired:
		var guild: String = able.pop_at(e._roll(able.size()))
		if e._roll(FULL) < int(rules["eager_bp"]) + tired * int(rules["eager_per_reign_bp"]) or able.size() + war["fighting"].size() < int(rules["least_guilds"]):
			war["fighting"].append(guild)
			war["works"][guild] = e._roll(int(rules["guilds_rams_most"]) + 1)
	e._emit("war_announced", {"throne": id, "opens_at": war["opens_at"], "closes_at": war["closes_at"], "ruler": war["ruler"], "name": e.Guilds.name_of(e, war["ruler"])})


## The Chorus's guard, before anyone rules: two kinds, as strong as the citadel's tier.
static func _chorus(e: RefCounted, war: Dictionary) -> void:
	var kinds: Array = e._aliens.keys().filter(func(alien: String) -> bool: return int(e._units[e._aliens[alien]]["max_per_army"]) == 0)
	for share: int in [6, 4]:
		var alien: String = kinds.pop_at(e._roll(kinds.size()))
		war["units_max"][alien] = maxi(int(e._c["wars"]["chorus_supply"]) * share / 10 / int(e._units[e._aliens[alien]]["supply"]), 1)


static func _open(e: RefCounted, id: String, war: Dictionary) -> void:
	war["state"] = "open"
	war["window"] = int(war["window"]) + 1
	war["left"] = _most(e, war, war["window"])
	war["report"] = ""
	for alien: String in war["units_max"] if int(war["window"]) > 1 else {}:
		war["units"][alien] = mini(int(war["units"].get(alien, 0)) + int(war["units_max"][alien]) * int(e._c["wars"]["chorus_mends_bp"]) / FULL, war["units_max"][alien])
	e._emit("war_open", {"throne": id, "window": war["window"], "closes_at": war["closes_at"]})


## The most of the wall that can break in a window: a limit in all but the last, so a throne takes three days, and none then,
## so works alone can't save it.
static func _most(e: RefCounted, war: Dictionary, window: int) -> int:
	return int(war["wall"]) if window >= int(e._c["wars"]["windows"]) else mini(war["cap"], war["wall"])


static func _close(e: RefCounted, id: String, war: Dictionary, now: int) -> void:
	e._emit("war_closed", {"throne": id, "window": war["window"], "wall": war["wall"], "report": war["report"]})
	_send_home(e, id, ["siege"])
	if int(war["window"]) >= int(e._c["wars"]["windows"]):
		_end(e, id, war, now, false)
		return
	war["state"] = "between"
	war["opens_at"] = int(war["opens_at"]) + DAY
	war["closes_at"] = int(war["closes_at"]) + DAY


static func _send_home(e: RefCounted, id: String, orders: Array, but: String = "") -> void:
	for march: Dictionary in e._index.marches_to(id):
		if march["phase"] == "busy" and orders.has(march["order"]) and (but == "" or e.Guilds.of(e, march["owner"]) != but):
			e._leave(march)


## The war is over: spoils, the wall half mends, and what each guild broke counts half next time.
static func _end(e: RefCounted, id: String, war: Dictionary, now: int, fell: bool, from: String = "", sides: Array = []) -> void:
	var rules: Dictionary = e._c["wars"]
	if not fell:
		from = war["ruler"]
		sides = _sides(e, id, war)
	if not fell:
		if war["ruler"] != "":
			war["reign"] = int(war["reign"]) + 1
			war["voice_bp"] = FULL if int(war["rounds"]) > 0 else maxi(int(war["voice_bp"]) - int(rules["fades_bp"]), 0)
		war["wall_max"] = _wall_max(e, war)
		war["wall"] = mini(int(war["wall"]) + maxi(int(war["wall_max"]) - int(war["wall"]), 0) * int(rules["mends_bp"]) / FULL, war["wall_max"])
		for guild: String in war["damage"].keys():
			war["damage"][guild] = int(war["damage"][guild]) * (FULL - int(rules["mends_bp"])) / FULL
	_spoils(e, id, war, from, sides)
	if e._s["war_pick"] == id:  # our guildmates go to the next war when the player says so
		e._s["war_pick"] = ""
	war["state"] = "quiet"
	war["works"] = {}
	war["fighting"] = []
	war["window"] = 0
	var last: int = int(war["opens_at"]) - (int(rules["windows"]) - 1) * DAY if not fell else int(war["first_at"])
	var next: int = _at_hour(e, maxi(last + int(rules["every_s"]) - DAY / 2, now + int(rules["prepare_s"])))
	war["opens_at"] = next
	war["closes_at"] = next + int(rules["open_s"])
	war["next_at"] = next - int(rules["prepare_s"])
	_keep_gates(e, id, true)


static func _wall_max(e: RefCounted, war: Dictionary) -> int:
	var rules: Dictionary = e._c["wars"]
	return int(rules["wall"]) * maxi(FULL - int(war["reign"]) * int(rules["reign_wall_bp"]), rules["reign_wall_least_bp"]) / FULL


static func _spoils(e: RefCounted, id: String, war: Dictionary, from: String, sides: Array) -> void:
	var reward: Dictionary = {}
	var speedup: int = 0
	if int(war["points"]) > 0:
		for tier: Dictionary in e._c["wars"]["spoils"]:
			if int(war["points"]) >= int(tier["points"]):
				var share: int = e._c["wars"]["ruler_spoils_bp"] if war["ruler"] == OURS else FULL
				reward = e._gain({"glass": int(tier["glass"]) * share / FULL}, "won")
				speedup = int(tier["speedup_per_level_s"]) * e.nexus() * share / FULL
				for commander: String in e._s["commanders"]:
					e.Rift.learn(e, commander, e.Rift._xp_next(e, e._s["commanders"][commander]["level"]) * int(tier["xp_bp"]) / FULL)
	if speedup > 0:
		e._win_speedup(speedup)
	var told: String = ""
	if int(war["points"]) > 0 or from == OURS or war["ruler"] == OURS or sides.any(func(side: Dictionary) -> bool: return side["guild"] == OURS):
		told = e._file({"kind": "war", "site": id, "site_kind": "citadel", "place": "", "ruler": war["ruler"], "ruler_name": e.Guilds.name_of(e, war["ruler"]), "from": from, "from_name": e.Guilds.name_of(e, from),
			"sides": sides, "points": war["points"], "yours": war["yours"], "reward": reward, "speedup_s": speedup})
	e._emit("war_over", {"throne": id, "ruler": war["ruler"], "name": e.Guilds.name_of(e, war["ruler"]), "report": told, "points": war["points"], "reward": reward, "speedup_s": speedup})


# --- The fight --------------------------------------------------------------

## Every guild's line fights once, the largest first. The dead stay dead, so what one leaves the next may finish.
static func _round(e: RefCounted, id: String, war: Dictionary, now: int) -> void:
	var lines: Dictionary = {}
	var supply: Dictionary = {}
	for march: Dictionary in e._index.marches_to(id):
		if march["phase"] == "busy" and march["order"] == "siege" and not march["army"].is_empty():
			var guild: String = e.Guilds.of(e, march["owner"])
			if not lines.has(guild):
				lines[guild] = []
				supply[guild] = 0
			lines[guild].append(march)
			supply[guild] += e._supply_of(march["army"])
	var order: Array = lines.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return supply[a] > supply[b] or (supply[a] == supply[b] and a < b))
	if order.is_empty() or int(war["left"]) <= 0:
		return
	_points(e, id, war)
	war["rounds"] = int(war["rounds"]) + 1
	for guild: String in order:
		_assault(e, id, war, guild, lines[guild], now)
		if int(war["wall"]) <= 0:
			_fall(e, id, war, now)
			return
		if int(war["left"]) <= 0:
			return


## Points for the player for every round that was fought while they were there, in the lines or the garrison: most of what a war pays is for coming, not for strength.
static func _points(e: RefCounted, id: String, war: Dictionary) -> void:
	for march: Dictionary in e._index.marches_to(id):
		if march["owner"] == HOME and march["phase"] == "busy" and not march["army"].is_empty():
			war["points"] = int(war["points"]) + int(e._c["wars"]["points"]["round"])
			return


static func _garrison(e: RefCounted, id: String) -> Array:
	return e._index.marches_to(id).filter(func(march: Dictionary) -> bool: return march["phase"] == "busy" and march["order"] == "reinforce" and not march["army"].is_empty())


static func _assault(e: RefCounted, id: String, war: Dictionary, guild: String, line: Array, now: int) -> void:
	var rules: Dictionary = e._c["wars"]
	var attackers: Array = []
	var by: Array = []  # [march, its stacks]
	for march: Dictionary in line:
		var stacks: Array = e._attack_stacks(march["owner"], march["army"], march["commander"], 0, false, false, "chorus" if war["ruler"] == "" else "")
		by.append([march, stacks])
		attackers.append_array(stacks)
	var defenders: Array = []
	var held: Array = []
	if war["ruler"] == "":
		var power: int = e.WorldMap.power_bp(e, e._site(id)["level"])
		for alien: String in war["units"]:
			if int(war["units"][alien]) > 0:
				defenders.append(e._unit_stack(alien, war["units"][alien], power, power))
	else:
		for march: Dictionary in _garrison(e, id):  # no voice here: ruling doesn't help to keep it
			var stand: int = FULL + e._pool(e._note(march["owner"], "defense_bp") + e._gates_of(march["owner"]) * int(e._c["gates"]["defense_bp_each"]) + e.Lab.bonus(e, march["owner"], "garrison") + e._led_stand(march))
			var stacks: Array = []
			for unit: String in march["army"]:
				stacks.append(e._unit_stack(unit, march["army"][unit], stand, FULL, e._owner_level(march["owner"]), e.Veterans.strength(e, march["owner"])))
			held.append([march, stacks])
			defenders.append_array(stacks)
	var strength: Array = [e.Fight.strength(attackers), e.Fight.strength(defenders)]
	var worthy: bool = _worthy(e, by, held, guild == OURS, strength)
	var won: bool = true
	var why: Array = []
	if not defenders.is_empty():
		var result: Dictionary = e.Fight.resolve(e._c["fight"], attackers, defenders)
		won = result["won"]
		why = result["reasons"]
	else:
		for stack: Dictionary in attackers:
			stack["left"] = stack["count"]
			stack["dealt"] = 0
	var done: int = FULL if won else (FULL - e._hp_left(defenders)) / 4  # a line that is thrown back still breaks a little
	var hurt: Dictionary = {}
	var mine: Array = []
	var alive: int = 0
	var ours: int = 0
	var lost: Dictionary = {}
	var line_hurt: Dictionary = {}  # the wounded of our whole side
	var standing: int = 0
	for side: Array in [by, held]:
		for pair: Array in side:
			var fallen: Dictionary = _fallen(pair[1])
			var saved: Dictionary = e._wounded_of(fallen, e._lives_bp(pair[0]["owner"], rules["wounded_bp"], pair[0]["commander"]))
			pair[0]["army"] = e._minus(pair[0]["army"], fallen)
			pair[0]["wounded"] = e._plus(pair[0]["wounded"], saved)
			if (guild if side == by else war["ruler"]) == OURS:
				line_hurt = e._plus(line_hurt, saved)
			if pair[0]["owner"] == HOME:
				mine = mine + pair[1]
				hurt = e._plus(hurt, saved)
				lost = e._plus(lost, e._minus(fallen, saved))
				standing += e._supply_of(pair[0]["army"])
				for unit: String in fallen:
					e._count("war_dead", (int(fallen[unit]) - int(saved.get(unit, 0))) * int(e._sum(e._unit_cost(unit, e.nexus()))))
			if side == by:
				var breaks: int = e._supply_of(pair[0]["army"]) * (FULL + e.Rift.skill(e, pair[0]["owner"], pair[0]["commander"], "siege")) / FULL
				alive += breaks
				ours += breaks if pair[0]["owner"] == HOME else 0
	if war["ruler"] == "":
		war["units"] = e._minus(war["units"], _fallen(defenders))
	var bonus: int = FULL + _works_bp(e, "rams", war["works"].get(guild, 0)) + (_gates_held(e, id, guild) - 1) * int(rules["gate_bp"])
	var broke: int = mini(alive * int(rules["wall_per_supply_x10"]) / 10 * done / FULL * maxi(bonus, FULL) / FULL, mini(war["left"], war["wall"]))
	war["wall"] = int(war["wall"]) - broke
	war["left"] = int(war["left"]) - broke
	war["damage"][guild] = int(war["damage"].get(guild, 0)) + broke
	if not mine.is_empty():
		var attacking: bool = guild == OURS
		var broke_ours: int = 0
		if attacking:
			var part: int = broke * ours / maxi(alive, 1)
			war["yours"] = int(war["yours"]) + part
			broke_ours = part
			war["points"] = int(war["points"]) + mini(part / 50, rules["points"]["damage_most"])
		war["last"] = {"at": now, "attacking": attacking, "won": won == attacking, "lost": lost, "wounded": hurt, "broke": broke_ours, "left": standing}
		_report(e, id, war, guild, attacking, won == attacking, attackers if attacking else defenders, defenders if attacking else attackers, line_hurt, {"lost": lost, "wounded": hurt}, strength, e._why(why, attacking), broke, e.Veterans.settle(e, won == attacking, false) if worthy else 0)
	for pair: Array in by + held:  # nobody is left to stand there, or a computer's army has had enough
		var march: Dictionary = pair[0]
		if march["phase"] == "busy" and (march["army"].is_empty() or (march["owner"] != HOME and e._supply_of(march["army"]) * FULL < e.supply_limit(e._owner_level(march["owner"])) * int(rules["leaves_supply_bp"]))):
			e._leave(march)


## Whether this round pays the player honors if their side wins it: the other line or garrison is a guild's, and strong enough.
static func _worthy(e: RefCounted, line: Array, held: Array, attacking: bool, strength: Array) -> bool:
	var supply: int = 0
	for pair: Array in line if attacking else held:
		supply += e._supply_of(pair[0]["army"]) if pair[0]["owner"] == HOME else 0
	var level: int = 0
	for pair: Array in held if attacking else line:
		level = maxi(level, e._owner_level(pair[0]["owner"]))
	return supply > 0 and level > 0 and e.Veterans.worthy(e, strength[0 if attacking else 1], strength[1 if attacking else 0], supply, level)


static func _fallen(stacks: Array) -> Dictionary:
	var out: Dictionary = {}
	for stack: Dictionary in stacks:
		if int(stack["left"]) < int(stack["count"]):
			out[stack["id"]] = int(out.get(stack["id"], 0)) + int(stack["count"]) - int(stack["left"])
	return out


## One report a window, which grows with every round the player's troops were in: the sides are whole lines, "own" is what the player lost.
static func _report(e: RefCounted, id: String, war: Dictionary, guild: String, attacking: bool, won: bool, us: Array, them: Array, hurt: Dictionary, own: Dictionary, strength: Array, why: Array, broke: int, honors: int) -> void:
	var sides: Dictionary = {"you": e._side(us, hurt), "them": e._side(them, {})}
	var foe: String = war["ruler"] if attacking else guild
	for report: Dictionary in e._s["reports"]:
		if report["id"] == war["report"]:
			for side: String in sides:
				for unit: String in sides[side]:
					var now: Dictionary = sides[side][unit]
					var row: Dictionary = report["sides"][side].get(unit, {"sent": 0, "lost": 0, "wounded": 0, "damage": 0})
					row["sent"] = maxi(int(row["sent"]), int(row["lost"]) + int(now["sent"]))
					for key: String in ["lost", "wounded", "damage"]:
						row[key] = int(row[key]) + int(now[key])
					report["sides"][side][unit] = row
			for key: String in own:
				report["own"][key] = e._plus(report["own"][key], own[key])
			report["rounds"] = int(report["rounds"]) + 1
			report["honors"] = int(report["honors"]) + honors
			report["wall_broken"] = int(report["wall_broken"]) + broke
			report["won"] = won
			report["why"] = why if not why.is_empty() else report["why"]
			report["at"] = e._s["clock"]
			report["read"] = false
			return
	var site: Dictionary = e._site(id)
	war["report"] = e._file({"kind": "battle", "site": id, "site_kind": "citadel", "place": "", "level": site["level"], "x": site["x"], "y": site["y"], "attacking": attacking, "won": won,
		"them": {"site": "", "name": e.Guilds.name_of(e, foe), "level": site["level"]}, "commander": "", "sides": sides, "strength": {"you": strength[0 if attacking else 1], "them": strength[1 if attacking else 0]},
		"towers": {}, "breach": "none", "base_damage_bp": 0, "loot": {}, "loot_waiting": {}, "speedup_s": 0, "no_bed": {}, "scouted": true, "overrun": false, "revenge": false, "why": why,
		"honors": honors, "ranks": {"you": e.Veterans.rank(e, HOME), "them": 0}, "rounds": 1, "wall_broken": broke, "own": own.duplicate(true)})
	for march: Dictionary in e._index.marches_to(id):
		if march["owner"] == HOME and march["phase"] == "busy":
			march["report"] = war["report"]


## The wall is gone. Whoever did the most of it rules; their armies there are the first garrison, and everyone else goes home.
static func _fall(e: RefCounted, id: String, war: Dictionary, now: int) -> void:
	var rules: Dictionary = e._c["wars"]
	var from: String = war["ruler"]
	var by: String = ""
	for guild: String in war["damage"]:
		if guild != from and throne_of(e, guild) == "" and (by == "" or int(war["damage"][guild]) > int(war["damage"][by]) or (war["damage"][guild] == war["damage"][by] and guild < by)):
			by = guild
	var sides: Array = _sides(e, id, war)
	_send_home(e, id, ["siege", "reinforce"], by)
	war["ruler"] = by
	war["reign"] = 0
	war["since"] = now
	war["voice_bp"] = FULL
	war["units"] = {}
	war["units_max"] = {}
	war["wall_max"] = rules["wall"]
	war["wall"] = int(rules["wall"]) * int(rules["new_wall_bp"]) / FULL
	war["damage"] = {}
	for march: Dictionary in e._index.marches_to(id):
		if march["phase"] == "busy" and march["order"] == "siege":
			march["order"] = "reinforce"
			march["ends"] = now + int(rules["garrison_s"])
			e._index.march(march["id"])
	e._emit("throne_taken", {"throne": id, "by": by, "name": e.Guilds.name_of(e, by), "from": from})
	war["first_at"] = int(war["opens_at"]) - (int(war["window"]) - 1) * DAY
	_end(e, id, war, now, true, from, sides)


# --- What the computer's guilds do ------------------------------------------

## Guilds that want the throne see to a gate and march when the window is near; the ruler's keep the garrison full.
static func _move(e: RefCounted, id: String, war: Dictionary, now: int) -> void:
	var rules: Dictionary = e._c["wars"]
	var soon: bool = now >= int(war["opens_at"]) - 2 * HOUR and now < int(war["closes_at"]) - int(rules["round_s"])
	var guilds: Array = war["fighting"].duplicate()
	if e._s["war_pick"] == id and war["ruler"] != OURS and throne_of(e, OURS) == "":
		guilds.append(OURS)
	if war["state"] != "open":
		for guild: String in guilds + ([war["ruler"]] if war["ruler"] != "" else []):
			for member: String in e.Guilds.members(e)[guild]:
				_muster(e, e._s["sites"][member])
	for guild: String in guilds:
		if _gates_held(e, id, guild) == 0:
			_take_gate(e, id, guild, now)
		elif soon:
			for member: String in e.Guilds.members(e)[guild]:
				var site: Dictionary = e._s["sites"][member]
				var army: Dictionary = _free_army(e, member, site)
				if army.is_empty():
					continue
				var lands: int = now + e._travel_s(member, "siege", e._spot(member), e._spot(id), army)
				if lands >= int(war["opens_at"]) - int(rules["muster_s"]) and lands < int(war["closes_at"]) - int(rules["round_s"]):
					e.Rivals._send(e, site, "siege", id, army)
	if war["ruler"] == "" or now < int(war["opens_at"]) - 3 * HOUR:
		return
	for member: String in e.Guilds.members(e).get(war["ruler"], []):
		var site: Dictionary = e._s["sites"][member]
		var army: Dictionary = _free_army(e, member, site)
		if not army.is_empty() and e._supply_of(army) <= room(e, id):
			e.Rivals._send(e, site, "reinforce", id, army)


## A guild at war trains up to a full march, a batch an hour, as the player could.
static func _muster(e: RefCounted, site: Dictionary) -> void:
	var army: Dictionary = e._c["army"]
	var short: int = e.supply_limit(site["level"]) * 11 / 10 - e._supply_of(site["units"])
	var batch: int = mini(short, int(army["max_batch_supply"]) + int(army["max_batch_supply_per_level"]) * (int(site["level"]) - 1))
	for unit: String in site["mix"]:
		if batch > 0 and e.Rivals._can_train(e, site, unit):
			e.Rivals._hire(e, site, unit, batch * int(site["mix"][unit]) / 100 / int(e._units[unit]["supply"]))


## Whether a colony's guild has it at a window that is open or a few hours away: then it does nothing else.
static func called(e: RefCounted, site: Dictionary, now: int) -> bool:
	var guild: String = e.Guilds.of(e, site["owner"])
	for id: String in CITADELS:
		var war: Dictionary = of(e, id)
		if war["state"] in ["announced", "between", "open"] and now >= int(war["opens_at"]) - 4 * HOUR and (war["ruler"] == guild or war["fighting"].has(guild) or (guild == OURS and e._s["war_pick"] == id)):
			return true
	return false


## The army a colony would send to a war, or {} if it's busy or not strong enough now.
static func _free_army(e: RefCounted, id: String, site: Dictionary) -> Dictionary:
	if site["plan"] != "" or not e.Rivals._march_of(e, id).is_empty():
		return {}
	var army: Dictionary = e.Rivals._army(e, site, 90)
	return army if e._supply_of(army) * FULL >= e.supply_limit(site["level"]) * int(e._c["wars"]["sends_supply_bp"]) else {}


static func _take_gate(e: RefCounted, id: String, guild: String, now: int) -> void:
	var wanted: Array = gates(e, id).filter(func(gate: String) -> bool:
		var holder: String = e._holder(gate).get("owner", "")
		return holder != HOME or not e.Field._enough(e, now))
	if wanted.is_empty():
		return
	var on_way: int = 0
	var best: String = ""
	for member: String in e.Guilds.members(e)[guild]:
		var march: Dictionary = e.Rivals._march_of(e, member)
		if not march.is_empty() and march["order"] == "attack" and march["phase"] == "out" and wanted.has(march["to_site"]):
			on_way += 1
		if not _free_army(e, member, e._s["sites"][member]).is_empty() and (best == "" or int(e._s["sites"][member]["level"]) > int(e._s["sites"][best]["level"])):
			best = member
	if on_way >= 2 or best == "":
		return
	var gate: String = wanted[e._roll(wanted.size())]
	var site: Dictionary = e._s["sites"][best]
	if e._attack_blocked(best, site["level"], gate) != "" or (e._holder(gate).get("owner", "") == HOME and not e.Rivals._may_touch_player(e, site, now)):
		return
	if e._holder(gate).get("owner", "") == HOME:
		e.Rivals._count_raid(e, best, gate, now)
	e.Rivals._send(e, site, "attack", gate, _free_army(e, best, site))


# --- What the player can do and see -----------------------------------------

## What so many steps of rams or wall add.
static func _works_bp(e: RefCounted, kind: String, steps: int) -> int:
	var out: int = 0
	for i in steps:
		out += int(e._c["wars"][kind]["bp_by_step"][i])
	return out


static func _work(e: RefCounted, id: String) -> Dictionary:
	var war: Dictionary = of(e, id)
	var ours: bool = war["ruler"] == OURS
	var rules: Dictionary = e._c["wars"]["mend" if ours else "rams"]
	var steps: int = int(war["works"].get(OURS, 0))
	var cost: Dictionary = {}
	for resource: String in ["alloy", "energy"]:  # each step costs more than the last, so nobody can afford every war in full
		cost[resource] = e._per_hour(resource) * int(rules["cost_h"]) * (steps + 1)
	var why: String = ""
	if e.nexus() < int(e._c["wars"]["works_from_nexus"]):
		why = "nexus_level"
	elif ours and war["state"] == "quiet":
		why = "not_open"
	elif not ours and throne_of(e, OURS) != "":
		why = "rules_one"
	elif steps >= (rules["bp_by_step"] as Array).size() or (ours and int(war["wall"]) >= int(war["wall_max"])):
		why = "works_full"
	else:
		why = e._lacks(cost)
	return {"cost": cost, "steps": steps, "most": (rules["bp_by_step"] as Array).size(), "step_bp": rules["bp_by_step"][mini(steps, (rules["bp_by_step"] as Array).size() - 1)], "blocked": why}


static func work(e: RefCounted, id: String) -> String:
	if not CITADELS.has(id):
		return "unknown"
	var step: Dictionary = _work(e, id)
	if step["blocked"] != "":
		return step["blocked"]
	e._pay(step["cost"])
	e._count("war_alloy", step["cost"]["alloy"])
	var war: Dictionary = of(e, id)
	war["works"][OURS] = int(step["steps"]) + 1
	war["points"] = int(war["points"]) + int(e._c["wars"]["points"]["work"])
	if war["ruler"] == OURS:
		var before: int = war["wall"]
		war["wall"] = mini(before + int(war["wall_max"]) * int(e._c["wars"]["mend"]["bp_by_step"][int(step["steps"])]) / FULL, war["wall_max"])
		if war["state"] == "open" and int(war["window"]) >= int(e._c["wars"]["windows"]):
			war["left"] = int(war["left"]) + int(war["wall"]) - before
	return ""


## The guilds that are in it against the ruler: what each broke, and what stands in its line now.
static func _sides(e: RefCounted, id: String, war: Dictionary) -> Array:
	var there: Dictionary = {}
	for march: Dictionary in e._index.marches_to(id):
		if march["phase"] == "busy" and march["order"] == "siege":
			var guild: String = e.Guilds.of(e, march["owner"])
			there[guild] = int(there.get(guild, 0)) + e._supply_of(march["army"])
	var out: Array = []
	var seen: Array = war["damage"].keys() + war["fighting"] + there.keys() + war["works"].keys()
	for guild: String in e.Guilds.members(e):
		if seen.has(guild) and guild != war["ruler"]:
			out.append({"guild": guild, "name": e.Guilds.name_of(e, guild), "damage": int(war["damage"].get(guild, 0)), "supply": int(there.get(guild, 0)), "works_bp": _works_bp(e, "rams", war["works"].get(guild, 0))})
	return out


static func status(e: RefCounted) -> Array:
	var out: Array = []
	for id: String in CITADELS:
		var war: Dictionary = of(e, id)
		var garrison: int = 0
		for alien: String in war["units"]:
			garrison += int(war["units"][alien]) * int(e._units[e._aliens[alien]]["supply"])
		for march: Dictionary in e._index.marches_to(id):
			if march["phase"] == "busy" and march["order"] == "reinforce":
				garrison += e._supply_of(march["army"])
		var next: int = 0
		for tier: Dictionary in e._c["wars"]["spoils"]:
			if int(war["points"]) < int(tier["points"]):
				next = tier["points"]
				break
		out.append({"id": id, "ruler": war["ruler"], "ruler_name": e.Guilds.name_of(e, war["ruler"]), "since": war["since"], "reign": war["reign"], "voice_bp": war["voice_bp"], "bonus": _bonus(e, id).duplicate(),
			"wall": war["wall"], "wall_max": war["wall_max"], "window_left": war["left"] if war["state"] == "open" else _most(e, war, int(war["window"]) + 1), "garrison": garrison, "gates": gates(e, id), "state": war["state"], "window": war["window"], "opens_at": war["opens_at"],
			"closes_at": war["closes_at"], "next_round": war["next_at"] if war["state"] == "open" else 0, "sides": _sides(e, id, war), "points": war["points"], "yours": war["yours"], "last": war["last"].duplicate(true), "next_spoils": next, "work": _work(e, id),
			"picked": e._s["war_pick"] == id, "blocked": siege_blocked(e, HOME, id)})
	return out
