extends RefCounted
## How a fight on the map resolves by itself (docs/milestones/EMPIRE.md): rounds
## in which every stack fires at the enemy stacks it can reach, both sides at
## once. Nothing is random, so the same armies always give the same result.
##
## A stack is {"id", "kind": unit | tower | wall | core, "class", "count",
## "hp_x100" and "attack_x100" for one of them, "threat_bp", "siege_bp", "row":
## {class: rating_bp}}. A stack picks targets by how big they are, how much fire
## they draw (threat) and how well it does against them (its rating, squared).
## Walls cover the towers and the Core from everything but aircraft; the
## garrison fights in front of them.

const FULL := 10000


## Plays the fight. Fills each stack's "left", "dealt", "to_units", "rated" (damage before ratings to
## units, and that times the rating) and "hurt_by" {enemy id: damage}. Returns the summary.
static func resolve(rules: Dictionary, attackers: Array, defenders: Array) -> Dictionary:
	for stack: Dictionary in attackers + defenders:
		stack["hp"] = int(stack["count"]) * int(stack["hp_x100"])
		stack["left"] = int(stack["count"])
		stack["dealt"] = 0
		stack["fired"] = 0
		stack["rated"] = 0
		stack["hurt_by"] = {}
	var structure_hp: int = _structure_hp(defenders)
	var has_base: bool = structure_hp > 0
	var rounds: int = 0
	while rounds < int(rules["max_rounds"]):
		if not _any_left(attackers) or (_core_down(defenders) if has_base else not _any_left(defenders)):
			break
		rounds += 1
		var walls_up: bool = _walls_up(defenders)
		var hits: Array = []
		_fire(rules, attackers, defenders, walls_up, hits)
		_fire(rules, defenders, attackers, false, hits)
		if hits.is_empty():
			break
		for hit: Array in hits:
			var target: Dictionary = hit[1]
			var damage: int = mini(int(hit[2]), int(target["hp"]))
			target["hp"] = int(target["hp"]) - damage
			hit[0]["dealt"] = int(hit[0]["dealt"]) + damage
			target["hurt_by"][hit[0]["id"]] = int(target["hurt_by"].get(hit[0]["id"], 0)) + damage
		for stack: Dictionary in attackers + defenders:
			stack["left"] = (int(stack["hp"]) + int(stack["hp_x100"]) - 1) / int(stack["hp_x100"])
	var damage_bp: int = 0
	var breach: String = "none"
	if has_base and not _any_left(attackers):
		damage_bp = (structure_hp - _structure_hp(defenders)) * FULL / structure_hp  # nobody left to breach anything
	elif has_base:
		damage_bp = (structure_hp - _structure_hp(defenders)) * FULL / structure_hp
		if _core_down(defenders):
			breach = "total"
			damage_bp = FULL
		elif damage_bp >= int(rules["breach"]["major"]["damage_bp"]):
			breach = "major"
		elif damage_bp >= int(rules["breach"]["partial"]["damage_bp"]):
			breach = "partial"
	elif not _any_left(defenders) and _any_left(attackers):
		breach = "total"
	return {"won": breach != "none", "breach": breach, "base_damage_bp": damage_bp, "rounds": rounds,
		"reasons": reasons(attackers, defenders, breach != "none")}


static func _any_left(stacks: Array) -> bool:
	for stack: Dictionary in stacks:
		if int(stack["hp"]) > 0:
			return true
	return false


static func _core_down(stacks: Array) -> bool:
	for stack: Dictionary in stacks:
		if stack["kind"] == "core":
			return int(stack["hp"]) <= 0
	return false


static func _walls_up(stacks: Array) -> bool:
	for stack: Dictionary in stacks:
		if stack["kind"] == "wall" and int(stack["hp"]) > 0:
			return true
	return false


static func _structure_hp(stacks: Array) -> int:
	var sum: int = 0
	for stack: Dictionary in stacks:
		if stack["kind"] != "unit":
			sum += int(stack["hp"])
	return sum


static func _fire(rules: Dictionary, shooters: Array, targets: Array, walls_up: bool, hits: Array) -> void:
	var weights := PackedInt64Array()
	weights.resize(targets.size())
	for shooter: Dictionary in shooters:
		if int(shooter["hp"]) <= 0 or int(shooter["attack_x100"]) == 0:
			continue
		var row: Dictionary = shooter["row"]
		var siege: int = shooter["siege_bp"]
		var flies: bool = shooter["class"] == "air"
		var total: int = 0
		for i in targets.size():
			var target: Dictionary = targets[i]
			var weight: int = 0
			if int(target["hp"]) > 0:
				weight = maxi(int(target["hp"]) * int(target["threat_bp"]) / FULL, 1)  # never 0, or the last scrap of a wall would stop everyone
				if target["kind"] == "unit":
					var rating: int = row[target["class"]]
					weight = weight * rating / FULL * rating / FULL
				elif walls_up and target["kind"] != "wall" and not flies:
					weight = 0
				elif siege > FULL:
					weight = weight * int(rules["siege_focus_bp"]) / FULL
			weights[i] = weight
			total += weight
		if total <= 0:
			continue
		var power: int = int(shooter["left"]) * int(shooter["attack_x100"])
		for i in targets.size():
			if weights[i] == 0:
				continue
			var target: Dictionary = targets[i]
			var fired: int = power * (weights[i] * FULL / total) / FULL
			var rating: int = siege
			if target["kind"] == "unit":
				rating = row[target["class"]]
				shooter["fired"] = int(shooter["fired"]) + fired
				shooter["rated"] = int(shooter["rated"]) + fired * rating / FULL
			if fired * rating >= FULL:
				hits.append([shooter, target, fired * rating / FULL])


## Hit points times damage per round, the build prompt's idea of power without its square root.
static func strength(stacks: Array) -> int:
	var hp: int = 0
	var attack: int = 0
	for stack: Dictionary in stacks:
		if stack["kind"] == "unit" or stack["kind"] == "tower":
			hp += int(stack["count"]) * int(stack["hp_x100"]) / 100
			attack += int(stack["count"]) * int(stack["attack_x100"]) / 100
	return isqrt(hp * attack)


static func isqrt(n: int) -> int:
	if n <= 0:
		return 0
	var x: int = n
	var y: int = (x + 1) / 2
	while y < x:
		x = y
		y = (x + n / x) / 2
	return x


## Why it went this way, most important first, what helped the winner before what helped the loser:
## {"key", "helped": attacker | defender, "value_bp", "unit", "against"}. value_bp is a ratio (10000 is
## even) or a share, by key:
##   numbers   the attacker's strength against the defender's
##   matchups  how well the attacker's units were matched, against the defender's
##   unit      one unit that did well or badly, and the enemy that decided it
##   towers    the share of the attacker's losses that towers caused
##   walls     the share of the attacker's damage that walls soaked
##   boosts    the attacker's bonuses against the defender's
static func reasons(attackers: Array, defenders: Array, won: bool) -> Array:
	var out: Array = []
	var weights: Array = []
	var add := func(key: String, attacker_helped: bool, value_bp: int, weight: int, unit: String = "", against: String = "") -> void:
		out.append({"key": key, "helped": "attacker" if attacker_helped else "defender", "value_bp": value_bp, "unit": unit, "against": against,
			"weight": weight + (1000000 if attacker_helped == won else 0)})
	var ratio: int = strength(attackers) * FULL / maxi(strength(defenders), 1)
	if absi(ratio - FULL) >= 1000:
		add.call("numbers", ratio > FULL, mini(ratio, 100000), mini(_away(ratio), 40000))
	var match_bp: int = _rating(attackers) * FULL / maxi(_rating(defenders), 1)
	if absi(match_bp - FULL) >= 1500:
		add.call("matchups", match_bp > FULL, match_bp, _away(match_bp) * 2)
	var boosts: int = _boost(attackers) * FULL / maxi(_boost(defenders), 1)
	if absi(boosts - FULL) >= 300:
		add.call("boosts", boosts > FULL, boosts, _away(boosts))
	var by_kind: Dictionary = {}
	var all: int = 0
	for stack: Dictionary in defenders:
		by_kind[stack["kind"]] = int(by_kind.get(stack["kind"], 0)) + int(stack["dealt"])
		all += int(stack["dealt"])
	var towers: int = int(by_kind.get("tower", 0)) * FULL / maxi(all, 1)
	if towers >= 2500:
		add.call("towers", false, towers, towers / 2)
	var walls: int = 0
	var soaked: int = 0
	for stack: Dictionary in defenders:
		for id: String in stack["hurt_by"]:
			soaked += int(stack["hurt_by"][id])
			if stack["kind"] == "wall":
				walls += int(stack["hurt_by"][id])
	walls = walls * FULL / maxi(soaked, 1)
	if walls >= 2500:
		add.call("walls", false, walls, walls / 3)
	_unit_reason(attackers, defenders, true, add)
	_unit_reason(defenders, attackers, false, add)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["weight"]) > int(b["weight"]) or (a["weight"] == b["weight"] and String(a["key"]) < String(b["key"])))
	for reason: Dictionary in out:
		reason.erase("weight")
	return out


static func _away(ratio_bp: int) -> int:
	return ratio_bp - FULL if ratio_bp >= FULL else FULL * FULL / maxi(ratio_bp, 1) - FULL


static func _rating(stacks: Array) -> int:
	var fired: int = 0
	var rated: int = 0
	for stack: Dictionary in stacks:
		if stack["kind"] == "unit":
			fired += int(stack["fired"])
			rated += int(stack["rated"])
	return rated * FULL / fired if fired > 0 else FULL


static func _boost(stacks: Array) -> int:
	var sum: int = 0
	var count: int = 0
	for stack: Dictionary in stacks:
		if stack["kind"] == "unit" or stack["kind"] == "tower":
			sum += int(stack["count"]) * int(stack.get("boost_bp", FULL))
			count += int(stack["count"])
	return sum / count if count > 0 else FULL


## The unit on this side that a strong enemy hurt most: what to bring less of, or what beat it.
static func _unit_reason(side: Array, enemies: Array, attacking: bool, add: Callable) -> void:
	var rows: Dictionary = {}
	for enemy: Dictionary in enemies:
		rows[enemy["id"]] = enemy["row"]
	var worst: int = 0
	var unit: String = ""
	var against: String = ""
	for stack: Dictionary in side:
		if stack["kind"] != "unit":
			continue
		for id: String in stack["hurt_by"]:
			if int(rows[id].get(stack["class"], FULL)) > FULL and int(stack["hurt_by"][id]) > worst:
				worst = stack["hurt_by"][id]
				unit = stack["id"]
				against = id
	if unit != "":
		add.call("unit", not attacking, 0, 3000, unit, against)
