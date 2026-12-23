extends RefCounted
## The best next step after a fight that cost something: one plain sentence and the
## screen that does it. Read from the empire as it is now, never a purchase, and
## nothing when there's nothing useful to say.

const EmpireRun := preload("res://game/empire_run.gd")
const Swarm := preload("res://game/base/swarm.gd")
const Look := preload("res://game/base/look.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")
const Clock := preload("res://game/base/clock.gd")
const Plan := preload("res://game/base/plan.gd")

## Below this share of their strength (percent), better troops wouldn't have saved it.
const HOPELESS := 50


## {"text", "go", "to"}: go is "building", "plot", "site" or "collect" and to its type or id. {} for none.
static func after(e: RefCounted, r: Dictionary) -> Dictionary:
	var beds: Dictionary = for_beds(e)
	if not beds.is_empty():
		return beds
	if not r["won"] and str(r["site_kind"]) == "citadel":
		return {"text": S.t("next.siege" if r["attacking"] else "next.garrison"), "go": "throne", "to": str(r["site"])}
	if not r["won"] and Swarm.is_one(r):
		var better: Dictionary = _counter(e, r)
		return better if not better.is_empty() else {"text": S.t("next.swarm"), "go": "building", "to": "command_nexus"}
	if not r["won"] and str(r["site_kind"]) != "home" and (not r["attacking"] or str(r["site_kind"]) == "march"):
		return _counter(e, r)  # out there, no wall or shelter helps
	if not r["won"]:
		return _lost_attack(e, r) if r["attacking"] else _lost_base(e, r)
	return _heal(e)


## Wounded who will die, or can't be taken in, unless something is done now.
static func for_beds(e: RefCounted) -> Dictionary:
	var h: Dictionary = e.hospital()
	var free: int = maxi(0, int(h["beds"]) - int(h["wounded"]))
	var coming: int = 0
	for m: Dictionary in e.marches():
		if str(m["owner"]) == EmpireRun.HOME:
			coming += count(m["wounded"])
	if coming <= free and (free > 0 or int(h["wounded"]) == 0):
		return {}
	var go: Dictionary = _hospital(e)
	if coming > free:
		go["text"] = S.t("next.beds_short", [coming, free, coming - free])
	elif int(h["heal_ends"]) > EmpireRun.now():
		go["text"] = S.t("next.beds_healing", [int(h["beds"]), Clock.short(int(h["heal_ends"]) - EmpireRun.now())])
	else:
		go["text"] = S.t("next.beds_full", [int(h["beds"])])
	return go


static func _heal(e: RefCounted) -> Dictionary:
	var h: Dictionary = e.hospital()
	if int(h["wounded"]) == 0 or int(h["heal_ends"]) > EmpireRun.now():
		return {}
	var go: Dictionary = _hospital(e)
	go["text"] = S.t("next.heal", [int(h["wounded"])])
	return go


## Without a Hospital the wounded lie in the few beds under the Nexus and can still be healed from its plot's place.
static func _hospital(e: RefCounted) -> Dictionary:
	if _has(e, "hospital"):
		return {"go": "building", "to": "hospital"}
	return {"go": "plot", "to": "hospital"}


static func _lost_attack(e: RefCounted, r: Dictionary) -> Dictionary:
	if not bool(r.get("scouted", true)):
		return {"text": S.t("next.scout"), "go": "site", "to": str(r["site"])}
	var share: int = _share(r)
	if share < HOPELESS:
		return {"text": S.t("next.too_strong", [share, int(r["level"])]), "go": "map", "to": ""}
	var counter: Dictionary = _counter(e, r)
	return counter if not counter.is_empty() else {"text": S.t("next.more", [share]) if share < 100 else S.t("next.more_even"), "go": "building", "to": "barracks"}


static func _lost_base(e: RefCounted, r: Dictionary) -> Dictionary:
	if _share(r) < HOPELESS:
		return {"text": S.t("next.shelter", [_share(r)]), "go": "building", "to": "command_nexus"}
	var counter: Dictionary = _counter(e, r)
	return counter if not counter.is_empty() else {"text": S.t("next.walls"), "go": "building", "to": "command_nexus"}


static func _share(r: Dictionary) -> int:
	return int(r["strength"]["you"]) * 100 / maxi(1, int(r["strength"]["them"]))


## What beats most of what they brought, and where it's trained.
static func _counter(e: RefCounted, r: Dictionary) -> Dictionary:
	var classes: Dictionary = {}
	for t: Dictionary in e.trainable():
		classes[str(t["unit"])] = str(t["class"])
	for alien: Dictionary in EmpireRun.config()["enemies"]["enemies"]:
		classes[str(alien["id"])] = str(alien["class"])
	var main: String = ""
	var most: int = 0
	for id: String in r["sides"]["them"]:
		if classes.has(id) and int(r["sides"]["them"][id]["damage"]) > most:
			most = int(r["sides"]["them"][id]["damage"])
			main = id
	if main.is_empty():
		return {}
	var versus: Dictionary = EmpireRun.config()["raids"]["versus"]
	for t: Dictionary in e.trainable():
		if str(versus[str(t["class"])][classes[main]]) != "strong":
			continue
		var unit: String = S.t("unit.%s.short" % str(t["unit"]))
		var foe: String = S.t("unit.%s.short" % main) if S.has("unit.%s.short" % main) else S.t("enemy." + main)
		var where: String = str(t["building"])
		if not _has(e, where):
			return {"text": S.t("next.counter_build", [unit, foe, S.t("building." + where)]), "go": "plot", "to": where}
		if str(t["blocked"]) == "locked":
			return {"text": S.t("next.counter_level", [unit, foe, S.t("building." + where), int(t["building_level"])]), "go": "building", "to": where}
		return {"text": S.t("next.counter", [unit, foe]), "go": "building", "to": where}
	return {}


static func _has(e: RefCounted, type: String) -> bool:
	return e.buildings().any(func(b: Dictionary) -> bool: return str(b["type"]) == type and int(b["level"]) > 0)


## Nothing left to order: the builders and the army are at work or can't start anything, nothing
## waits to be collected, and nobody is coming. Then the Rift is what's open.
static func all_waits(shell: Control) -> bool:
	var e: RefCounted = EmpireRun.current()
	if not _has(e, "rift_gate") or not shell.attacks().is_empty() or not Swarm.coming().is_empty() or str(e.hospital()["blocked"]).is_empty():
		return false
	for b: Dictionary in e.buildings():
		if str(b["blocked"]).is_empty() or (int(b["waiting"]) > 0 and int(b["waiting"]) * 4 >= int(b["waiting_cap"])):
			return false
	if e.buildable().any(func(o: Dictionary) -> bool: return str(o["blocked"]).is_empty()):
		return false
	# A handful of recruits is no reason to stay: a tenth of the army limit is.
	var limit: int = int(e.status()["army_limit"])
	if e.trainable().any(func(t: Dictionary) -> bool: return str(t["blocked"]).is_empty() and int(t["max"]) * int(t["supply"]) * 10 >= limit):
		return false
	if shell.own_marches().any(func(m: Dictionary) -> bool: return str(m["order"]) != "scout"):
		return true
	return e.troops().values().all(func(row: Dictionary) -> bool: return int(row["home"]) == 0)


## In the first half hour: nothing worth doing can start for a while yet, so a Rift level fits in. Sooner than all_waits(): the army may
## be home: whether it can win anything out there only the player can judge.
const NEW_S := 1800
const LONG_S := 90
const RIFT_LEVEL_S := 240

static func long_wait(shell: Control) -> bool:
	if EmpireRun.age() > NEW_S:
		return false
	var e: RefCounted = EmpireRun.current()
	var now: int = EmpireRun.now()
	var swarm: Dictionary = Swarm.coming()
	if not _has(e, "rift_gate") or not shell.attacks().is_empty() or (not swarm.is_empty() and int(swarm["arrives"]) - now < RIFT_LEVEL_S) or str(e.hospital()["blocked"]).is_empty():
		return false
	if shell.own_marches().any(func(m: Dictionary) -> bool: return int(m["arrives"]) > now and int(m["arrives"]) - now < LONG_S and str(m["phase"]) == "back"):
		return false
	var crew: int = 0  # until a builder is free
	var status: Dictionary = e.status()
	var buildings: Array = e.buildings()
	if int(status["builders_busy"]) >= int(status["builders"]):
		crew = 1 << 30
		for b: Dictionary in buildings:
			if int(b["upgrade_ends"]) > 0:
				crew = mini(crew, int(b["upgrade_ends"]) - now)
	for b: Dictionary in buildings:
		if _within(e, buildings, str(b["blocked"]), b["upgrade_cost"], crew):
			return false
	if e.buildable().any(func(o: Dictionary) -> bool: return _within(e, buildings, str(o["blocked"]), o["cost"], crew)):
		return false
	var limit: int = int(status["army_limit"])
	return not e.trainable().any(func(t: Dictionary) -> bool: return str(t["blocked"]).is_empty() and int(t["max"]) * int(t["supply"]) * 10 >= limit)


## Whether this could start within LONG_S: a builder is free by then, and what's missing is made or lies ready by then.
static func _within(e: RefCounted, buildings: Array, blocked: String, cost: Dictionary, crew: int) -> bool:
	if blocked.is_empty():
		return true
	if not blocked in ["not_enough_alloy", "not_enough_energy", "builders_busy"] or crew >= LONG_S:
		return false
	var have: Dictionary = e.resources()
	for id: String in cost:
		var there: int = int(have[id]["amount"]) + int(have[id]["per_hour"]) * LONG_S / 3600
		for b: Dictionary in buildings:
			if Plan.PRODUCES.get(str(b["type"]), "") == id:
				there += int(b["waiting"])
		if there < int(cost[id]):
			return false
	return true


static func count(units: Dictionary) -> int:
	var n: int = 0
	for id: String in units:
		n += int(units[id])
	return n


## The card that says it, with its button.
static func card(shell: Control, step: Dictionary) -> Control:
	var out: PanelContainer = Look.card(Color(Palette.EYE, 0.08), Color(Palette.EYE, 0.6))
	out.name = "NextStep"
	var box: VBoxContainer = Look.column(10)
	out.add_child(box)
	box.add_child(Look.label(S.t("next.title"), 23, Palette.EYE))
	box.add_child(Look.label(step["text"], 22, Palette.TEXT, true))
	var to: String = step["to"]
	var go: String = step["go"]
	var button: Button = Look.button(S.t("next.go_map") if go in ["site", "map"] else S.t("moment.see") if go == "throne" else S.t("next.go", [S.t("building." + to)]),
			func() -> void: _open(shell, go, to), Palette.EYE)
	button.name = "GoNext"
	box.add_child(button)
	return out


static func _open(shell: Control, go: String, to: String) -> void:
	match go:
		"throne":
			shell.open("thrones", to)
		"building":
			shell.open_type(to)
		"plot":
			shell.open_plot(to)
		"site":
			shell.show_site(to)
		"map":
			shell.go("map")
