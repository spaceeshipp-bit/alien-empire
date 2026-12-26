extends RefCounted
## What the computer's colonies do: rivals, each with a temperament from the
## build prompt, and guildmates. Every so often each one thinks: it takes back
## its healed, trains, grows, and may send one march. Their marches, fights,
## protection and hit budgets follow the player's rules in empire.gd: they pay
## for troops, wait for training, and train only what their level unlocks. Their
## buildings aren't simulated one by one: a colony has every building at its level.
##
## A rival knows of the player only what its own scout saw (site["saw"]) and what
## anyone sees on the map: marches leaving, but not who is in them. It trains a
## counter to what it saw, strikes if that looks good enough, and prefers the
## moment after an army of the player's marches out. e is the empire.

const FULL := 10000
const HOUR := 3600
const DAY := 86400
const HOME := "home"


static func settle_in(e: RefCounted, site: Dictionary) -> void:
	var rules: Dictionary = e._c["rivals"]
	var now: int = e._s["clock"]
	var kinds: Array = e._units.keys().filter(func(id: String) -> bool: return int(e._units[id]["max_per_army"]) == 0 and not e._units[id]["retired"])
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
		"rested_until": 0, "rested_from": "", "plan": "", "raids_won": 0, "rift_best": int(site["level"]) * 2 + e._roll(int(site["level"]) + 2), "next_act": now + 120 + e._roll(int(rules["think_max_s"])), "next_level": now + int(rules["level_up_s"]) / 2 + e._roll(int(rules["level_up_s"])), "next_mood": now + int(rules["wildcard_switch_s"])})
	for id: String in e.RAIDED:
		site["res"][id] = e._secured(id, site["level"]) * HOUR + e._yield(id, site["level"]) * 3 * (2 + e._roll(10)) * HOUR
	_train(e, site, FULL)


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


static func _can_train(e: RefCounted, site: Dictionary, unit: String) -> bool:
	var level: int = site["level"]
	return not e._units[unit]["retired"] and level >= int(e._units[unit]["building_level"]) and level >= int(e._buildings[e._units[unit]["building"]]["unlock_nexus"])


## The army this level keeps, in supply. One that means to attack the player gathers more, and a scout can see that.
static func _keeps(e: RefCounted, site: Dictionary) -> int:
	var rules: Dictionary = e._c["rivals"]
	return int(rules["garrison_supply"]) + int(rules["garrison_supply_per_level"]) * (int(site["level"]) - 1)


## Trains toward the usual army: share_bp of what's missing.
static func _train(e: RefCounted, site: Dictionary, share_bp: int) -> void:
	var mix: Dictionary = {}
	var sum: int = 0
	for id: String in site["mix"]:
		if _can_train(e, site, id):
			mix[id] = int(site["mix"][id])
			sum += int(site["mix"][id])
	if mix.is_empty():
		mix = {"aegis_walker": 100}
		sum = 100
	for id: String in mix:
		var wanted: int = maxi(_keeps(e, site) * int(mix[id]) / sum / int(e._units[id]["supply"]), 1)
		var missing: int = wanted - int(site["units"].get(id, 0)) - int(site["wounded"].get(id, 0))
		if missing > 0:
			_hire(e, site, id, (missing * share_bp + FULL - 1) / FULL)


## Trains count of a unit. Returns the seconds the player would need for it.
static func _hire(e: RefCounted, site: Dictionary, id: String, count: int) -> int:
	if count <= 0:
		return 0
	site["units"][id] = int(site["units"].get(id, 0)) + count
	site["units"].sort()
	return int(e._units[id]["train_s"]) * count * FULL / (FULL + int(e._c["army"]["train_speed_per_level_bp"]) * (int(site["level"]) - 1))


## The units this colony can train, best against an army first: what they do to it, against what it does to them.
static func _counters(e: RefCounted, site: Dictionary, army: Dictionary) -> Array:
	var worth: Dictionary = {}
	for id: String in e._units:
		if int(e._units[id]["max_per_army"]) > 0 or not _can_train(e, site, id):
			continue
		var row: Dictionary = e._unit_rows[e._units[id]["class"]]
		var gives: int = 1
		var takes: int = 1
		for unit: String in army:
			var supply: int = int(army[unit]) * int(e._units[unit]["supply"])
			gives += supply * int(row[e._units[unit]["class"]])
			takes += supply * int(e._unit_rows[e._units[unit]["class"]][e._units[id]["class"]])
		worth[id] = gives * 1000 / takes
	var out: Array = worth.keys()
	out.sort_custom(func(a: String, b: String) -> bool: return int(worth[a]) > int(worth[b]) or (worth[a] == worth[b] and a < b))
	return out


static func _march_of(e: RefCounted, id: String) -> Dictionary:
	var all: Array = e._index.marches_by(id)
	return all[0] if not all.is_empty() else {}


static func act(e: RefCounted, site: Dictionary, now: int) -> void:
	var rules: Dictionary = e._c["rivals"]
	var id: String = site["owner"]
	site["next_act"] = now + int(rules["think_min_s"]) + e._roll(int(rules["think_max_s"]) - int(rules["think_min_s"]))
	settle(e, site, now)
	site["units"] = e._plus(site["units"], site["wounded"])
	site["wounded"] = {}
	for unit: String in site["units"].keys():  # from a save before they retired: the new ones take their place
		if e._units[unit]["retired"]:
			site["units"].erase(unit)
	_train(e, site, rules["regrow_bp"])  # free: what it has is what a raid can take
	if int(site["next_level"]) <= now:
		if int(site["level"]) < int(e._c["max_level"]):
			site["level"] = int(site["level"]) + 1
		site["next_level"] = now + e._grow(rules["level_up_s"], rules["level_up_growth_bp"], int(site["level"]) - 1)
	elif e._roll(3) == 0:  # spends on its buildings, so what a scout finds changes
		for resource: String in e.RAIDED:
			var safe: int = e._secured(resource, site["level"]) * HOUR
			site["res"][resource] = mini(int(site["res"][resource]), safe + maxi(int(site["res"][resource]) - safe, 0) / 2)
	if int(site["rift_best"]) < int(site["level"]) * 4 and e._roll(8) == 0:
		site["rift_best"] = int(site["rift_best"]) + 1
	if site["temper"] == "wildcard" and int(site["next_mood"]) <= now:
		site["next_mood"] = now + int(rules["wildcard_switch_s"])
		site["mood"] = _temper(e)
	if not _march_of(e, id).is_empty() or (site["plan"] == "" and e.Wars.called(e, site, now)):
		return
	if site["kind"] == "guild":
		_guild_act(e, site, id)
	else:
		_rival_act(e, site, id, now)


## An army for a march: a share of everyone at home, up to the supply limit. first lists the units to take before others.
static func _army(e: RefCounted, site: Dictionary, share: int, first: Array = [], limit_bp: int = FULL) -> Dictionary:
	var left: int = e.supply_limit(site["level"]) * limit_bp / FULL
	var out: Dictionary = {}
	for unit: String in first + site["units"].keys().filter(func(id: String) -> bool: return not first.has(id)):
		var n: int = mini(int(site["units"].get(unit, 0)) * share / 100, left / int(e._units[unit]["supply"]))
		if n > 0:
			out[unit] = n
			left -= n * int(e._units[unit]["supply"])
	out.sort()
	return out


static func _send(e: RefCounted, site: Dictionary, order: String, target: Variant, army: Dictionary, more: Dictionary = {}) -> Dictionary:
	if army.is_empty() and order != "scout":
		return {}
	site["units"] = e._minus(site["units"], army)
	var to_site: String = "" if typeof(target) == TYPE_ARRAY else String(target)
	var march: Dictionary = e._depart(site["owner"], order, e._place(target), to_site, army, "", more)
	if order == "attack":
		_call_for_help(e, march)
	return march


## Guildmates who could send troops that arrive before this attack: [{"site", "army"}].
static func helpers(e: RefCounted, march: Dictionary) -> Array:
	var target: String = march["to_site"]
	var out: Array = []
	var room: int = e._room_at(target)
	for id: String in e._index.of_kind("guild"):
		var site: Dictionary = e._s["sites"][id]
		if id == target or not _march_of(e, id).is_empty() or e.Wars.called(e, site, e._s["clock"]):
			continue
		var army: Dictionary = _army(e, site, 60)
		if army.is_empty() or e._supply_of(army) > room:
			continue
		if int(e._s["clock"]) + e._travel_s(id, "reinforce", e._spot(id), e._spot(target), army) < int(march["arrives"]):
			out.append({"site": site, "army": army})
			room -= e._supply_of(army)
	return out


## The player called: everyone who can make it comes.
static func answer(e: RefCounted, march: Dictionary) -> void:
	for helper: Dictionary in helpers(e, march):
		_send(e, helper["site"], "reinforce", march["to_site"], helper["army"])


## Without being asked, one guildmate may help whoever of the guild is attacked.
static func _call_for_help(e: RefCounted, march: Dictionary) -> void:
	if march["to_site"] != HOME and e._kind(march["to_site"]) != "guild":
		return
	if e._roll(FULL) < int(e._c["rivals"]["help_bp"]):
		var able: Array = helpers(e, march)
		if not able.is_empty():
			var one: Dictionary = able[e._roll(able.size())]
			_send(e, one["site"], "reinforce", march["to_site"], one["army"])


## The best of the ones worth most, not always the same.
static func _pick_worth(e: RefCounted, from: Array, worth: Callable) -> String:
	from.sort_custom(func(a: String, b: String) -> bool: return int(worth.call(a)) > int(worth.call(b)) or (worth.call(a) == worth.call(b) and a < b))
	return _pick(e, from.slice(0, 3))


static func _targets(e: RefCounted, from: String, kinds: Array, tiles: int) -> Array:
	var here: Array = e._spot(from)
	var out: Array = []
	for id: String in e._index.around(here, tiles):
		var site: Dictionary = e._s["sites"][id]
		if id != from and kinds.has(site["kind"]) and int(site.get("respawns", 0)) == 0 and e._distance(here, [site["x"], site["y"]]) <= tiles * 100:
			out.append(id)
	return out


static func _pick(e: RefCounted, from: Array) -> String:
	return from[e._roll(from.size())] if not from.is_empty() else ""


static func _gather(e: RefCounted, site: Dictionary, id: String) -> void:
	var free: Array = _targets(e, id, ["deposit"], 14).filter(func(at: String) -> bool:
		if not _in_band(e, site, at):
			return false
		return e._index.marches_to(at).is_empty())
	var target: String = _pick_worth(e, free, func(at: String) -> int: return e._site(at)["level"])
	if target != "":
		_send(e, site, "gather", target, _army(e, site, 40))


## The player's Nexus bands hold for rivals too.
static func _in_band(e: RefCounted, site: Dictionary, at: String) -> bool:
	var gap: int = int(e._site(at)["level"]) - int(site["level"])
	return gap <= int(e._c["map"]["tier_above_nexus"]) and -gap <= int(e._c["map"]["tier_below_nexus"])


static func _guild_act(e: RefCounted, site: Dictionary, id: String) -> void:
	e.Goals.helped(e, id)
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
	if site["plan"] == "ground":
		site["plan"] = ""
		if e.Field.come(e, id, site, now):
			return
	if site["plan"] == "attack":
		site["plan"] = ""
		if _may_raid_player(e, site, id, now):
			var full: bool = e._supply_of(site["units"]) * 100 >= e.supply_limit(site["level"]) * 90 or int(site.get("musters", 0)) >= int(e._c["rivals"]["musters"])
			if full and now - int(site["saw"]["at"]) > int(e._c["rivals"]["look_again_s"]):  # a last look before it goes
				site["plan"] = "scout"
				_send(e, site, "scout", HOME, {})
				return
			var plan: Array = _raid_plan(e, site) if full else []
			if not plan.is_empty():
				_count_raid(e, id, HOME, now)
				if e._roll(2) == 0 or plan.size() > 1:  # two who agree on a raid prepare for it
					for one: Dictionary in plan:
						if String(one["site"]["note"]) == "" or int(one["site"]["plays_until"]) <= now:
							one["site"]["note"] = "war_note"
							one["site"]["plays_until"] = now + int(e._c["boost_rules"]["plays_s"])
				_raid(e, plan)
				return
			if int(site.get("musters", 0)) < int(e._c["rivals"]["musters"]):  # not yet: another batch first
				var takes: int = _prepare(e, site)
				if takes > 0:
					site["musters"] = int(site.get("musters", 0)) + 1
					site["plan"] = "attack"
					site["next_act"] = now + takes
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
	var hit_player: int = mini(int(row["attack_player"]) + _anger(e, site, id, row), 90)
	var roll: int = e._roll(100)
	if roll < hit_player:
		if _may_raid_player(e, site, id, now):
			site["plan"] = "scout"
			_send(e, site, "scout", HOME, {})
			return
		roll = hit_player + e._roll(100 - hit_player)
	if roll < hit_player + int(row["attack_others"]):
		_fight_for_ground(e, site, id, now)
	elif roll < hit_player + int(row["attack_others"]) + int(row["gather"]):
		_gather(e, site, id)
		if _march_of(e, id).is_empty():  # everything good is taken
			_fight_for_ground(e, site, id, now)
	elif e._roll(4) == 0:
		var spot: Array = e.WorldMap._near(e, e._spot(id), 5, 10)
		for bridge: Dictionary in e.Roads.net(e)["bridges"]:  # one near a bridge may close it
			if e._distance(e._spot(id), [bridge["x"], bridge["y"]]) <= 1400 and e._site_at([bridge["x"], bridge["y"]]) == "" and e._roll(2) == 0:
				spot = [bridge["x"], bridge["y"]]
		_send(e, site, "camp", spot, _army(e, site, 40))


## How much likelier a grudge makes an attack on the player, in percent. The vengeful hardly think of anything else.
static func _anger(e: RefCounted, site: Dictionary, id: String, row: Dictionary) -> int:
	if not e._grudge(id, HOME):
		return 0
	var rules: Dictionary = e._c["rivals"]
	return int(rules["vengeful_grudge"]) if row["id"] == "vengeful" else mini(int(site["grudges"][HOME]["hits"]) * int(rules["grudge_per_hit"]), int(rules["grudge_max"]))


## Deposits and camps others hold, guildmates and other rivals: the better the ground, the likelier the fight.
static func _fight_for_ground(e: RefCounted, site: Dictionary, id: String, now: int) -> void:
	var may: bool = _may_touch_player(e, site, now) and _raids_today(e, now, false) < int(e._c["fairness"]["ai_field_raids_per_day"])
	var weak: Array = _targets(e, id, ["guild", "rival", "monster", "nest", "deposit", "camp", "gate"], 14).filter(func(at: String) -> bool:
		var level: int = e._site(at)["level"]
		if level > int(site["level"]) + 2 or level < int(site["level"]) - 3 or e._attack_blocked(id, site["level"], at) != "":
			return false
		return e._holder(at).get("owner", "") != HOME or may)
	var target: String = _pick_worth(e, weak, func(at: String) -> int:
		return int(e._site(at)["level"]) * {"deposit": 3, "camp": 2, "gate": 3}.get(e._kind(at), 1) + (10 if e._holder(at).get("owner", "") == HOME and e._grudge(id, HOME) else 0))
	if target == "":
		return
	if e._holder(target).get("owner", "") == HOME:
		_count_raid(e, id, target, now)
	_send(e, site, "attack", target, _army(e, site, 80))


static func _count_raid(e: RefCounted, id: String, at: String, now: int) -> void:
	e._s["raids"] = e._s["raids"].filter(func(raid: Dictionary) -> bool: return now - int(raid["at"]) < DAY)
	e._s["raids"].append({"at": now, "by": id, "on": at})


static func _raids_today(e: RefCounted, now: int, on_base: bool) -> int:
	var n: int = 0
	for raid: Dictionary in e._s["raids"]:
		n += 1 if now - int(raid["at"]) < DAY and (raid["on"] == HOME) == on_base else 0
	return n


## New players are left alone, on the map as well as at home, and nobody comes who is too far above them.
static func _may_touch_player(e: RefCounted, site: Dictionary, now: int) -> bool:
	return int(e._s["protected_until"]) <= now and not e._spared() and int(site["level"]) - e.nexus() <= int(e._c["fairness"]["raider_levels_above_most"])


## The rules every raid on the player follows, and the build prompt's daily limit on the computer's.
static func _may_raid_player(e: RefCounted, site: Dictionary, id: String, now: int) -> bool:
	if not _may_touch_player(e, site, now) or e._attack_blocked(id, site["level"], HOME) != "":
		return false
	if e._distance(e._spot(id), e._spot(HOME)) > int(e._c["rivals"]["raid_tiles"]) * 100 or e.Wars.truce(e) or e._repairs_until() > 0:
		return false
	return e._attack_on_home().is_empty() and _raids_today(e, now, true) < int(e._c["fairness"]["ai_raids_per_day"])


## An army of the player's marches out, for all to see. A rival whose scout was there lately may take its chance.
static func noticed(e: RefCounted) -> void:
	var now: int = e._s["clock"]
	var rules: Dictionary = e._c["rivals"]
	for id: String in e._index.around(e._spot(HOME), rules["raid_tiles"]):
		var site: Dictionary = e._s["sites"][id]
		if site["kind"] != "rival" or not site.has("saw") or now - int(site["saw"]["at"]) > int(rules["memory_s"]) or site["plan"] != "" or not _march_of(e, id).is_empty():
			continue
		var row: Dictionary = _temper_row(e, site)
		if e._roll(100) < int(row["attack_player"]) + _anger(e, site, id, row) and _may_raid_player(e, site, id, now):
			site["plan"] = "attack"
			site["next_act"] = now + 20 + e._roll(60)
			e._index.site(id)
			return


## A march of theirs is home. A scout that liked what it saw at the player's base is followed by an attack within minutes.
static func welcome(e: RefCounted, march: Dictionary) -> void:
	var site: Dictionary = e._site(march["owner"])
	site["units"] = e._plus(site["units"], march["army"])
	site["wounded"] = e._plus(site["wounded"], march["wounded"])
	settle(e, site, e._s["clock"])
	for id: String in e.RAIDED:
		site["res"][id] = int(site["res"][id]) + int(march["load"].get(id, 0)) * HOUR
	if march["order"] == "scout" and site["plan"] == "scout":
		site["plan"] = "attack"
		site["musters"] = 0
		site["next_act"] = int(e._s["clock"]) + 30 + _prepare(e, site)
		e._index.site(march["owner"])


## Trains counters to what the scout saw, one batch as large as the player's own could be. Returns how long that takes.
static func _prepare(e: RefCounted, site: Dictionary) -> int:
	var best: Array = _counters(e, site, site["saw"]["army"])
	if best.is_empty() or site["saw"]["army"].is_empty():
		return 0
	var army: Dictionary = e._c["army"]
	var room: int = _keeps(e, site) * int(e._c["rivals"]["muster_bp"]) / FULL - e._supply_of(site["units"])
	var batch: int = mini(room, int(army["max_batch_supply"]) + int(army["max_batch_supply_per_level"]) * (int(site["level"]) - 1))
	return _hire(e, site, best[0], batch / int(e._units[best[0]]["supply"]))


## The armies it would raid the player with: its own, and with luck one of a guildmate's, [{"site", "army"}].
## Empty unless that looks good against what its scout saw, less what has marched out since. Some take worse odds.
static func _raid_plan(e: RefCounted, site: Dictionary) -> Array:
	if not site.has("saw"):
		return []
	var rules: Dictionary = e._c["rivals"]
	var needs: int = int(rules["reckless_odds_bp"]) if e._roll(FULL) < int(rules["sworn_reckless_bp" if _sworn(e, site["owner"]) else "reckless_bp"]) else int(rules["dare_odds_bp"])
	var saw: Dictionary = site["saw"].duplicate(true)
	# It can't tell which units left, only how large the armies out are now and were then, and which will be home before it
	# gets there.
	var there: int = maxi(e._supply_of(saw["army"]), 1)
	var arrive: int = int(e._s["clock"]) + e._travel_s(site["owner"], "attack", e._spot(site["owner"]), e._spot(HOME), site["units"])
	var left: int = there + int(saw["out"]) - e._supply_out(arrive)
	for unit: String in saw["army"]:
		saw["army"][unit] = int(saw["army"][unit]) * maxi(left, 0) / there
	saw["army"] = e._clean(saw["army"])
	var plan: Array = [{"site": site, "army": _army(e, site, 100, _counters(e, site, saw["army"]), _brings_bp(e, site["owner"]))}]
	# Only while the player is around to break one of them on its way: a base left for the night faces one army at a time.
	var around: bool = int(e._s["clock"]) - int(e._s["invasion"]["acted_at"]) < int(e._c["prowl"]["around_s"])
	var ally: Dictionary = _ally(e, site) if around and e._roll(FULL) < int(rules["joint_bp"]) else {}
	if not ally.is_empty():
		plan.append({"site": ally, "army": {}})
		for one: Dictionary in plan:  # together they bring more than one march could: against towers, a helped base and a warned player
			one["army"] = _army(e, one["site"], 100, _counters(e, one["site"], saw["army"]), maxi(int(rules["joint_supply_bp"]) * e._raiders_bp() / FULL, _brings_bp(e, one["site"]["owner"])))
	for one: Dictionary in plan:  # the second meets whoever is left
		var them: Array = e._seen_stacks(saw, e.nexus(), true, FULL)
		if e._odds(e._attack_stacks(one["site"]["owner"], one["army"], "", e.nexus(), false), them) >= needs:
			return plan
		for stack: Dictionary in them:
			if stack["kind"] == "unit" and saw["army"].has(stack["id"]):
				saw["army"][stack["id"]] = int(stack["left"])
		saw["army"] = e._clean(saw["army"])
	return []


## The player attacked this one again and again: it brings more troops and misjudges its chances less often.
static func _sworn(e: RefCounted, id: String) -> bool:
	return e._enemy_until(id) > 0 and int(e._site(id)["grudges"][HOME]["hits"]) >= int(e._c["rivals"]["sworn_hits"])


## What a sworn enemy brings on top of its supply limit: more with every attack on it, up to a limit that is lower for one
## below the player's Nexus level. 0 for anyone else.
static func sworn_supply(e: RefCounted, id: String, more_hits: int = 0) -> int:
	var rules: Dictionary = e._c["rivals"]
	var hits: int = more_hits + (int(e._site(id)["grudges"][HOME]["hits"]) if e._enemy_until(id) > 0 else 0)
	var most: int = rules["sworn_supply_most" if int(e._site(id)["level"]) >= e.nexus() else "sworn_supply_most_below"]
	return mini(int(rules["sworn_supply"]) + hits - int(rules["sworn_hits"]), most) if hits >= int(rules["sworn_hits"]) else 0


## How large an army it brings against the player, as a share of its supply limit: a sworn enemy calls up a few more. A young base and one left for more than an hour face smaller ones.
static func _brings_bp(e: RefCounted, id: String) -> int:
	var bp: int = FULL + sworn_supply(e, id) * FULL / e.supply_limit(e._site(id)["level"])
	bp = bp * e._raiders_bp() / FULL
	return bp * int(e._c["fairness"]["away_army_bp"]) / FULL if e._away() else bp


## A rival of the same guild who is free to raid the player too, or {}. Only for an enemy does one above the player join in.
static func _ally(e: RefCounted, site: Dictionary) -> Dictionary:
	var guild: String = site.get("guild", "")
	var angry: bool = _sworn(e, site["owner"])
	var able: Array = e._index.around(e._spot(HOME), e._c["rivals"]["raid_tiles"]).filter(func(id: String) -> bool:
		var other: Dictionary = e._s["sites"][id]
		return other["kind"] == "rival" and id != site["owner"] and (angry or int(other["level"]) <= e.nexus()) and other.get("guild", "") == guild and _march_of(e, id).is_empty() \
			and _may_raid_player(e, other, id, e._s["clock"]))
	return e._s["sites"][_pick(e, able)] if not able.is_empty() else {}


## Sends the raid. Two marches time it so that the second lands right after the first, and either can be broken on its way.
static func _raid(e: RefCounted, plan: Array) -> void:
	var now: int = e._s["clock"]
	var lands: int = 0
	for one: Dictionary in plan:
		lands = maxi(lands, now + int(e._travel_s(one["site"]["owner"], "attack", e._spot(one["site"]["owner"]), e._spot(HOME), one["army"])))
	var before: Dictionary = {}
	for one: Dictionary in plan:
		var more: Dictionary = {}
		if plan.size() > 1:
			more = {"arrives": lands + (0 if before.is_empty() else int(e._c["rivals"]["joint_gap_s"])), "with": before.get("id", ""), "second": 0 if before.is_empty() else 1}
		var march: Dictionary = _send(e, one["site"], "attack", HOME, one["army"], more)
		if not before.is_empty() and not march.is_empty():
			before["with"] = march["id"]
		before = march


## The player's scout was seen: some answer with the Ward Note.
static func warned(e: RefCounted, site: Dictionary, now: int) -> void:
	if (String(site["note"]) == "" or int(site["plays_until"]) <= now) and e._roll(4) == 0:
		site["note"] = "ward_note"
		site["plays_until"] = now + int(e._c["boost_rules"]["plays_s"])
