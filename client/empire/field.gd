extends RefCounted
## Fights away from the bases: a march that meets another on its way ("ambush"),
## and the rivals who come for what the player has out there. The player sees each
## of them coming, and can reinforce, recall, meet it on the way, or let go. e is
## the empire.

const FULL := 10000
const HOUR := 3600
const HOME := "home"
const STEPS := 24  # places along the way where they might meet


## Where and when an army of owner could meet a march: {"place", "at", "way"}, as early as it can, or {}.
static func meeting(e: RefCounted, owner: String, target: Dictionary, army: Dictionary, notice_s: int = 0) -> Dictionary:
	if target.is_empty() or target["phase"] == "busy":
		return {}
	var now: int = e._s["clock"]
	var left: int = int(target["arrives"]) - now
	var from: Array = e._spot(owner)
	var before: Array = []
	for i in range(1, STEPS):
		var at: int = now + left * i / STEPS
		if at - now < maxi(notice_s, 1):
			continue
		var point: Array = e._position(target, at)
		var place: Array = [int(point[0]) / 1000, int(point[1]) / 1000]
		if place == before or place == from:
			continue
		before = place
		var way: Dictionary = e._way(owner, "ambush", from, place)
		if not way.is_empty() and e._travel_s(owner, "ambush", from, place, army, way["length"]) <= at - now:
			return {"place": place, "at": at, "way": way}
	return {}


## Whether the march an ambush went for is still on the course it had.
static func missed(e: RefCounted, march: Dictionary) -> bool:
	var target: Dictionary = e._march(march["to_march"])
	return target.is_empty() or target["phase"] == "busy" or int(target["arrives"]) != int(march["to_arrives"])


## Who a hostile march is after: the player's march it means to meet, or the player's troops where it's going. {} for the base.
static func prey(e: RefCounted, march: Dictionary) -> Dictionary:
	return e._march(march["to_march"]) if march.get("to_march", "") != "" else e._holder(march["to_site"])


## A rival's loaded march on its way home, seen by our scout while it was gathering: worth meeting.
static func is_convoy(e: RefCounted, march: Dictionary) -> bool:
	return march["phase"] == "back" and int(march.get("seen", 0)) == 1 and e._kind(march["owner"]) == "rival" and e._sum(march["load"]) > 0


## What a march has with it at a moment, and what it would have packed up by then.
static func carried(e: RefCounted, march: Dictionary, at: int) -> Dictionary:
	if march["phase"] == "busy" and march["order"] == "gather":
		return e._plus(march["load"], e._gathered(march, mini(at, march["ends"])))
	if march["phase"] == "busy" and march["order"] == "hold" and e._kind(march["to_site"]) == "wreck":
		return e._plus(march["load"], e.Wrecks.stripped(e, march, mini(at, march["ends"])))
	return march["load"]


static func at_stake(e: RefCounted, march: Dictionary) -> Dictionary:
	var target: Dictionary = prey(e, march)
	if target.is_empty() or target["owner"] != HOME:
		return {}
	var load: Dictionary = e._scale(carried(e, target, march["arrives"]), e._c["fairness"]["gatherer_loss_max_bp"])
	return {"alloy": int(load.get("alloy", 0)), "energy": int(load.get("energy", 0)), "glass": int(load.get("glass", 0)), "troops": e._supply_of(target["army"]), "site": target["phase"] == "busy"}


## The fight an ambush would be, by empire.gd's _odds(), or -1 when we don't know what that march is made of.
static func odds(e: RefCounted, target: Dictionary, army: Dictionary, commander: String) -> int:
	if target.is_empty() or army.is_empty() or not e._army_known(target):
		return -1
	var both: Array = sides(e, target, army, commander)
	return e._odds(both[0], both[1])


## Both sides of that fight, or [] when we don't know what the march is made of.
static func sides(e: RefCounted, target: Dictionary, army: Dictionary, commander: String) -> Array:
	if target.is_empty() or army.is_empty() or not e._army_known(target):
		return []
	return [e._attack_stacks(HOME, army, commander if e._s["commanders"].has(commander) else "", 0, e._grudge(HOME, target["owner"])),
		e._attack_stacks(target["owner"], target["army"], target["commander"], 0, e._grudge(target["owner"], HOME))]


## They meet. The loser of a fight for cargo gives most of it up; an attack that is beaten turns home; one that wins goes on.
static func fight(e: RefCounted, march: Dictionary, now: int) -> void:
	var target: Dictionary = e._march(march["to_march"])
	var convoy: bool = march["owner"] == HOME and target["phase"] == "back"
	var sides: Array = [march, target]
	var place: Array = march["to"].duplicate()
	var stacks: Array = []
	var strength: Array = []
	for i in 2:
		var other: String = sides[1 - i]["owner"]
		stacks.append(e._attack_stacks(sides[i]["owner"], sides[i]["army"], sides[i]["commander"], 0, e._grudge(sides[i]["owner"], other)))
		strength.append(maxi(e.Fight.strength(stacks[i]), 1))
	var worthy: bool = march["owner"] == HOME and e._kind(target["owner"]) == "rival" and e.Veterans.worthy(e, strength[0], strength[1], e._supply_of(march["army"]), e._owner_level(target["owner"]))
	var result: Dictionary = e.Fight.resolve(e._c["fight"], stacks[0], stacks[1])
	var hurt: Array = []
	var dead: Dictionary = {}
	for i in 2:
		var fallen: Dictionary = {}
		for stack: Dictionary in stacks[i]:
			if int(stack["left"]) < int(stack["count"]):
				fallen[stack["id"]] = int(stack["count"]) - int(stack["left"])
		hurt.append(e._wounded_of(fallen, e._lives_bp(sides[i]["owner"], e._c["fight"]["attacker_wounded_bp"])))
		sides[i]["army"] = e._minus(sides[i]["army"], fallen)
		sides[i]["wounded"] = e._plus(sides[i]["wounded"], hurt[i])
		if i == 1 and target["owner"] == HOME:
			dead = e._minus(fallen, hurt[i])
	var loot: Dictionary = {}
	if result["won"]:
		loot = e._fit(e._scale(target["load"], int(e._c["fairness"]["gatherer_loss_max_bp"]) * (e._taper("raids") if convoy else FULL) / FULL), e._carry_of(march["army"], e._owner_level(march["owner"]), march["owner"]))
		target["load"] = e._minus(target["load"], loot)
		march["load"] = e._plus(march["load"], loot)
		if target["phase"] == "out":
			target["to"] = place.duplicate()
			target["to_site"] = ""
			e._go_home(target)
	if target["owner"] == HOME:
		e._bleed(dead, e._sum(loot))
	for i in 2:
		if sides[1 - i]["owner"] != HOME and e._site(sides[1 - i]["owner"]).has("grudges"):
			var grudges: Dictionary = e._site(sides[1 - i]["owner"])["grudges"]
			grudges[sides[i]["owner"]] = {"at": now, "hits": int(grudges.get(sides[i]["owner"], {}).get("hits", 0)) + 1}
	var me: int = 0 if march["owner"] == HOME else 1
	if sides[me]["owner"] != HOME:
		return
	var them: Dictionary = sides[1 - me]
	var won: bool = bool(result["won"]) == (me == 0)
	var filed: String = e._file({
		"kind": "battle", "site": "", "site_kind": "march", "place": "", "level": e._owner_level(them["owner"]), "x": place[0], "y": place[1],
		"attacking": me == 0, "won": won, "them": {"site": them["owner"], "name": e._site(them["owner"]).get("name", ""), "level": e._owner_level(them["owner"])},
		"commander": sides[me]["commander"], "sides": {"you": e._side(stacks[me], hurt[me]), "them": e._side(stacks[1 - me], hurt[1 - me])},
		"strength": {"you": strength[me], "them": strength[1 - me]}, "towers": {}, "breach": "none", "base_damage_bp": 0, "loot": loot, "loot_waiting": {}, "speedup_s": 0,
		"no_bed": {}, "scouted": false, "overrun": false, "revenge": e._grudge(HOME, them["owner"]), "why": e._why(result["reasons"], me == 0),
		"honors": e.Veterans.settle(e, won) if worthy else 0, "ranks": {"you": e.Veterans.rank(e, HOME), "them": e.Veterans.rank(e, them["owner"])},
	})
	sides[me]["report"] = filed
	if won:
		e.Goals.count(e, "raid", 1, HOME)
	e._emit("battle", {"site": "", "won": won, "attacking": me == 0, "report": filed})


static func _enough(e: RefCounted, now: int) -> bool:
	var recent: int = 0
	for raid: Dictionary in e._s["raids"]:
		recent += 1 if raid["on"] != HOME and now - int(raid["at"]) < HOUR else 0
	return recent >= int(e._c["prowl"]["per_hour"]) or e.Rivals._raids_today(e, now, false) >= int(e._c["fairness"]["ai_field_raids_per_day"])


## A rival who planned to come for a place of the player's sets out, if it's still worth it. Whether it did.
static func come(e: RefCounted, id: String, site: Dictionary, now: int) -> bool:
	var at: String = site["aim"]
	if e._holder(at).get("owner", "") != HOME or _enough(e, now) or not e.Rivals._may_touch_player(e, site, now) or e._attack_blocked(id, site["level"], at) != "" \
			or now - int(e._s["invasion"]["acted_at"]) > int(e._c["prowl"]["around_s"]):
		return false
	var army: Dictionary = e.Rivals._army(e, site, int(e._c["prowl"]["army_percent"]))
	if army.is_empty():
		return false
	e.Rivals._count_raid(e, id, at, now)
	e.Rivals._send(e, site, "attack", at, army)
	return true


## Something of the player's is out there: a camp, a gathering team, a gate, or a loaded march on its way home. While the
## player is around, a rival nearby may come for it, a few times an hour at most.
static func tempt(e: RefCounted, march: Dictionary) -> void:
	var rules: Dictionary = e._c["prowl"]
	var now: int = e._s["clock"]
	var moving: bool = march["phase"] == "back"
	if march["owner"] != HOME or int(e._s["protected_until"]) > now or e.nexus() < int(rules["from_nexus"]):
		return
	if now - int(e._s["invasion"]["acted_at"]) > int(rules["around_s"]) or (moving and e._sum(march["load"]) == 0):
		return
	if e._roll(FULL) >= int(rules["march_bp" if moving else "site_bp"]):
		return
	if _enough(e, now):
		return
	var able: Array = []
	for id: String in e._index.around(march["from"] if moving else march["to"], rules["tiles"]):
		var site: Dictionary = e._s["sites"][id]
		if site["kind"] == "rival" and e.Rivals._may_touch_player(e, site, now) and int(site["level"]) >= e.nexus() - 3 and site["plan"] == "" and e.Rivals._march_of(e, id).is_empty():
			able.append(id)
	while not able.is_empty():
		var id: String = able.pop_at(e._roll(able.size()))
		var site: Dictionary = e._s["sites"][id]
		if not moving:  # it comes once there's something to take, not at once
			site["plan"] = "ground"
			site["aim"] = march["to_site"]
			site["next_act"] = now + mini(int(march["ends"]) - now, 2 * HOUR) * (20 + e._roll(35)) / 100
			e._index.site(id)
			return
		var army: Dictionary = e.Rivals._army(e, site, int(rules["army_percent"]))
		if army.is_empty():
			continue
		var met: Dictionary = meeting(e, id, march, army, rules["notice_s"])
		if not met.is_empty():
			e.Rivals._count_raid(e, id, march["id"], now)
			site["units"] = e._minus(site["units"], army)
			e._ambush(id, march, army, "", met)
			return
