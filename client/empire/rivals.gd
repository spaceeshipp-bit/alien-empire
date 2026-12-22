extends RefCounted
## What the computer's colonies do: rivals, each with a temperament from the
## build prompt, and guildmates. Every so often each one thinks: it takes back
## its healed, trains, grows, and may send one march. Their marches, fights,
## protection and hit budgets follow the player's rules in empire.gd. Their
## buildings aren't simulated one by one: a colony has every building at its
## level. e is the empire.

const FULL := 10000
const HOUR := 3600
const DAY := 86400
const HOME := "home"


static func settle_in(e: RefCounted, site: Dictionary) -> void:
	var rules: Dictionary = e._c["rivals"]
	var now: int = e._s["clock"]
	var kinds: Array = e._units.keys().filter(func(id: String) -> bool: return int(e._units[id]["max_per_army"]) == 0)
	# Two favorite units make most of the army, so scouting tells you what to bring.
	var first: String = kinds[e._roll(kinds.size())]
	kinds.erase(first)
	var second: String = kinds[e._roll(kinds.size())]
	kinds.erase(second)
	site["mix"] = {first: 50, second: 30, kinds[e._roll(kinds.size())]: 20}
	site["mix"].sort()
	var order: Array = e._c["base_defense"]["order"].duplicate()
	for i in order.size():
		var j: int = i + e._roll(order.size() - i)
		var kept: String = order[i]
		order[i] = order[j]
		order[j] = kept
	site["towers"] = order
	site["temper"] = _temper(e)
	site.merge({"units": {}, "wounded": {}, "res": {}, "res_at": now, "integrity": 100, "integrity_at": now, "hits": [], "grudges": {}, "note": "", "plays_until": 0,
		"rested_until": 0, "rested_from": "", "plan": "", "next_act": now + 120 + e._roll(int(rules["think_max_s"])), "next_level": now + int(rules["level_up_s"]) / 2 + e._roll(int(rules["level_up_s"])), "next_mood": now + int(rules["wildcard_switch_s"])})
	for id: String in e.RAIDED:
		site["res"][id] = e._secured(id, site["level"]) * HOUR + e._yield(id, site["level"]) * 3 * (2 + e._roll(10)) * HOUR
	_train(e, site, FULL, false)


static func _temper(e: RefCounted) -> String:
	var all: Array = e._c["rivals"]["temperaments"]
	var sum: int = 0
	for row: Dictionary in all:
		sum += int(row["weight"])
	var at: int = e._roll(sum)
	for row: Dictionary in all:
		at -= int(row["weight"])
		if at < 0:
			return row["id"]
	return all[0]["id"]


static func _temper_row(e: RefCounted, site: Dictionary) -> Dictionary:
	for row: Dictionary in e._c["rivals"]["temperaments"]:
		if row["id"] == site["temper"]:
			return row
	return {}


## Resources now, without changing the colony (x3600, like every stored amount).
static func stock(e: RefCounted, site: Dictionary, now: int) -> Dictionary:
	var out: Dictionary = {}
	for id: String in e.RAIDED:
		var cap: int = e._cap(id, site["level"], site["level"]) * HOUR
		out[id] = maxi(int(site["res"][id]), mini(cap, int(site["res"][id]) + e._yield(id, site["level"]) * 3 * (now - int(site["res_at"]))))
	return out


static func settle(e: RefCounted, site: Dictionary, now: int) -> void:
	site["res"] = stock(e, site, now)
	site["res_at"] = now


## Trains toward the army this level keeps: share_bp of what's missing, paid for unless it's a new colony.
static func _train(e: RefCounted, site: Dictionary, share_bp: int, pays: bool) -> void:
	var rules: Dictionary = e._c["rivals"]
	var keep: int = int(rules["garrison_supply"]) + int(rules["garrison_supply_per_level"]) * (int(site["level"]) - 1)
	if site["plan"] != "":
		keep = keep * int(rules["muster_bp"]) / FULL  # it means to attack the player, and a scout can see that
	for id: String in site["mix"]:
		var supply: int = e._units[id]["supply"]
		var wanted: int = maxi(keep * int(site["mix"][id]) / 100 / supply, 1)
		var missing: int = wanted - int(site["units"].get(id, 0)) - int(site["wounded"].get(id, 0))
		var count: int = (missing * share_bp + FULL - 1) / FULL if missing > 0 else 0
		if pays:
			for resource: String in e._units[id]["cost"]:
				count = mini(count, int(site["res"][resource]) / HOUR / int(e._units[id]["cost"][resource]))
			for resource: String in e._units[id]["cost"]:
				site["res"][resource] = int(site["res"][resource]) - count * int(e._units[id]["cost"][resource]) * HOUR
		if count > 0:
			site["units"][id] = int(site["units"].get(id, 0)) + count
	site["units"].sort()


static func _march_of(e: RefCounted, id: String) -> Dictionary:
	for march: Dictionary in e._s["marches"]:
		if march["owner"] == id:
			return march
	return {}


static func act(e: RefCounted, site: Dictionary, now: int) -> void:
	var rules: Dictionary = e._c["rivals"]
	var id: String = site["owner"]
	site["next_act"] = now + int(rules["think_min_s"]) + e._roll(int(rules["think_max_s"]) - int(rules["think_min_s"]))
	settle(e, site, now)
	site["units"] = e._plus(site["units"], site["wounded"])
	site["wounded"] = {}
	_train(e, site, rules["regrow_bp"], true)
	if int(site["next_level"]) <= now:
		if int(site["level"]) < int(e._c["max_level"]):
			site["level"] = int(site["level"]) + 1
		site["next_level"] = now + e._grow(rules["level_up_s"], rules["level_up_growth_bp"], int(site["level"]) - 1)
	elif e._roll(3) == 0:  # spends on its buildings, so what a scout finds changes
		for resource: String in e.RAIDED:
			site["res"][resource] = int(site["res"][resource]) / 2
	if site["temper"] == "wildcard" and int(site["next_mood"]) <= now:
		site["next_mood"] = now + int(rules["wildcard_switch_s"])
		site["mood"] = _temper(e)
	if not _march_of(e, id).is_empty():
		return
	if site["kind"] == "guild":
		_guild_act(e, site, id)
	else:
		_rival_act(e, site, id, now)


static func _army(e: RefCounted, site: Dictionary, share: int) -> Dictionary:
	var left: int = e.supply_limit(site["level"])
	var out: Dictionary = {}
	for unit: String in site["units"]:
		var n: int = mini(int(site["units"][unit]) * share / 100, left / int(e._units[unit]["supply"]))
		if n > 0:
			out[unit] = n
			left -= n * int(e._units[unit]["supply"])
	return out


static func _send(e: RefCounted, site: Dictionary, order: String, target: Variant, army: Dictionary) -> bool:
	if army.is_empty() and order != "scout":
		return false
	site["units"] = e._minus(site["units"], army)
	var to_site: String = "" if typeof(target) == TYPE_ARRAY else String(target)
	var march: Dictionary = e._depart(site["owner"], order, e._place(target), to_site, army)
	if order == "attack":
		_call_for_help(e, march)
	return true


## A guildmate whose troops can be there in time may help whoever of the guild is under attack.
static func _call_for_help(e: RefCounted, march: Dictionary) -> void:
	var target: String = march["to_site"]
	if target != HOME and e._kind(target) != "guild":
		return
	for id: String in e._s["sites"].keys():
		var site: Dictionary = e._s["sites"][id]
		if site["kind"] != "guild" or id == target or not _march_of(e, id).is_empty() or e._roll(FULL) >= int(e._c["rivals"]["help_bp"]):
			continue
		var army: Dictionary = _army(e, site, 60)
		if army.is_empty() or e._supply_of(army) > e._room_at(target):
			continue
		if int(e._s["clock"]) + e._travel_s(id, "reinforce", e._spot(id), e._spot(target), army) < int(march["arrives"]):
			_send(e, site, "reinforce", target, army)
			return


static func _targets(e: RefCounted, from: String, kinds: Array, tiles: int) -> Array:
	var here: Array = e._spot(from)
	var out: Array = []
	for id: String in e._s["sites"]:
		var site: Dictionary = e._s["sites"][id]
		if id != from and kinds.has(site["kind"]) and int(site.get("respawns", 0)) == 0 and e._distance(here, [site["x"], site["y"]]) <= tiles * 100:
			out.append(id)
	return out


static func _pick(e: RefCounted, from: Array) -> String:
	return from[e._roll(from.size())] if not from.is_empty() else ""


static func _gather(e: RefCounted, site: Dictionary, id: String) -> void:
	var free: Array = _targets(e, id, ["deposit"], 14).filter(func(at: String) -> bool:
		if absi(int(e._site(at)["level"]) - int(site["level"])) > 3:
			return false
		for march: Dictionary in e._s["marches"]:
			if march["to_site"] == at:
				return false
		return true)
	var target: String = _pick(e, free)
	if target != "":
		_send(e, site, "gather", target, _army(e, site, 40))


static func _guild_act(e: RefCounted, site: Dictionary, id: String) -> void:
	var roll: int = e._roll(100)
	var help: int = e._c["rivals"]["guild_gift_reinforce"]
	if roll < help and e._room_at(HOME) > 0:
		var army: Dictionary = _army(e, site, 35)
		if e._supply_of(army) <= e._room_at(HOME):
			_send(e, site, "reinforce", HOME, army)
	elif roll < help + 35:
		_gather(e, site, id)
	elif roll < help + 50:
		var nests: Array = _targets(e, id, ["nest", "monster"], 12).filter(func(at: String) -> bool: return int(e._site(at)["level"]) <= int(site["level"]))
		var target: String = _pick(e, nests)
		if target != "":
			_send(e, site, "attack", target, _army(e, site, 80))


static func _rival_act(e: RefCounted, site: Dictionary, id: String, now: int) -> void:
	if site["plan"] == "attack":  # its scout is back with a good report
		site["plan"] = ""
		if _may_raid_player(e, site, id, now):
			e._s["raids"] = e._s["raids"].filter(func(raid: Dictionary) -> bool: return now - int(raid["at"]) < DAY)
			e._s["raids"].append({"at": now, "by": id})
			_send(e, site, "attack", HOME, _army(e, site, 90))
			return
	var row: Dictionary = _temper_row(e, site)
	if site["temper"] == "wildcard" and site.has("mood"):
		for other: Dictionary in e._c["rivals"]["temperaments"]:
			if other["id"] == site["mood"]:
				row = other
	if String(site["note"]) == "" or int(site["plays_until"]) <= now:
		site["note"] = ""
		if e._roll(FULL) < int(row["note_bp"]):
			site["note"] = "ward_note" if row["id"] == "turtle" or e._roll(3) == 0 else "war_note"
			site["plays_until"] = now + int(e._c["boost_rules"]["plays_s"])
	var angry: bool = e._grudge(id, HOME) and row["id"] == "vengeful"
	var hit_player: int = int(e._c["rivals"]["vengeful_grudge"]) if angry else int(row["attack_player"])
	var roll: int = e._roll(100)
	if roll < hit_player:
		if _may_raid_player(e, site, id, now):
			site["plan"] = "scout"
			_train(e, site, FULL, true)
			_send(e, site, "scout", HOME, {})
			return
		roll = hit_player + e._roll(100 - hit_player)
	if roll < hit_player + int(row["attack_others"]):
		var weak: Array = _targets(e, id, ["guild", "rival", "monster", "nest", "deposit", "camp"], 14).filter(func(at: String) -> bool:
			var level: int = e._site(at)["level"]
			if level > int(site["level"]) + 1 or level < int(site["level"]) - 3 or e._attack_blocked(id, site["level"], at) != "":
				return false
			return e._holder(at).get("owner", "") != HOME or _may_touch_player(e, site, now))
		var target: String = _pick(e, weak)
		if target != "":
			_send(e, site, "attack", target, _army(e, site, 80))
	elif roll < hit_player + int(row["attack_others"]) + int(row["gather"]):
		_gather(e, site, id)
	elif e._roll(4) == 0:
		var spot: Array = e.WorldMap._near(e, e._spot(id), 3, 7)
		_send(e, site, "camp", spot, _army(e, site, 40))


## New players are left alone, on the map as well as at home, and nobody much stronger comes.
static func _may_touch_player(e: RefCounted, site: Dictionary, now: int) -> bool:
	return int(e._s["protected_until"]) <= now and int(site["level"]) - e.nexus() < int(e._c["fairness"]["stronger_by_levels"])


## The rules every raid on the player follows, and the build prompt's daily limit on the computer's.
static func _may_raid_player(e: RefCounted, site: Dictionary, id: String, now: int) -> bool:
	if not _may_touch_player(e, site, now) or e._attack_blocked(id, site["level"], HOME) != "":
		return false
	var today: int = 0
	for raid: Dictionary in e._s["raids"]:
		today += 1 if now - int(raid["at"]) < DAY else 0
	for march: Dictionary in e._s["marches"]:
		if march["to_site"] == HOME and (march["order"] == "attack" and march["phase"] == "out"):
			return false
	return today < int(e._c["fairness"]["ai_raids_per_day"])


## A march of theirs is home. A scout that liked what it saw at the player's base is followed by an attack within minutes.
static func welcome(e: RefCounted, march: Dictionary) -> void:
	var site: Dictionary = e._site(march["owner"])
	site["units"] = e._plus(site["units"], march["army"])
	site["wounded"] = e._plus(site["wounded"], march["wounded"])
	settle(e, site, e._s["clock"])
	for id: String in e.RAIDED:
		site["res"][id] = int(site["res"][id]) + int(march["load"].get(id, 0)) * HOUR
	if march["order"] == "scout" and site["plan"] == "scout":
		site["plan"] = "attack" if _dares(e, site) else ""
		if site["plan"] == "attack":
			site["next_act"] = int(e._s["clock"]) + 30 + e._roll(120)


## Compares its army with what the scout saw. Some go anyway, so the player gets defenses that hold as well.
static func _dares(e: RefCounted, site: Dictionary) -> bool:
	var rules: Dictionary = e._c["rivals"]
	if e._roll(FULL) < int(rules["reckless_bp"]):
		return true
	var mine: Array = []
	var army: Dictionary = _army(e, site, 90)
	for unit: String in army:
		mine.append(e._unit_stack(unit, army[unit], FULL, FULL))
	var theirs: Array = []
	for group: Dictionary in e._defenders(HOME):
		for unit: String in group["units"]:
			theirs.append(e._unit_stack(unit, group["units"][unit], FULL, FULL))
	e._tower_stacks(e.nexus(), e._towers_of(e.nexus(), e._c["base_defense"]["order"]), FULL, theirs)
	return e.Fight.strength(mine) * FULL / maxi(e.Fight.strength(theirs), 1) >= int(rules["dare_ratio_bp"])


## The player's scout was seen: some answer with the Ward Note.
static func warned(e: RefCounted, site: Dictionary, now: int) -> void:
	if (String(site["note"]) == "" or int(site["plays_until"]) <= now) and e._roll(4) == 0:
		site["note"] = "ward_note"
		site["plays_until"] = now + int(e._c["boost_rules"]["plays_s"])
