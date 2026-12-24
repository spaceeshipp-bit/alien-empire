extends RefCounted
## Everything on its way against the player, as one list: raids on the base, on a camp, a gathering
## team or a gate, on a march under way, and the Chorus. What the alarm shows, and in which order.

const EmpireRun := preload("res://game/empire_run.gd")
const Raids := preload("res://game/base/raids.gd")
const Chances := preload("res://game/base/chances.gd")
const Swarm := preload("res://game/base/swarm.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const Clock := preload("res://game/base/clock.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

## What lands within this many seconds comes first, whatever it's worth.
const SOON_S := 120
## What things weigh against each other in the order: alloy and energy 1 each.
const GLASS_WORTH := 100
const SUPPLY_WORTH := 18  # a Trooper's price over its supply
const GATE_WORTH := 1500  # the way across, on top of who stands on it
## Dearest to train first.
const BEST_FIRST := ["breacher_titan", "bulwark_mech", "aegis_walker", "ghost_infiltrator", "hornet_gunship", "trooper_squad"]

## Threats the player chose to let go, by id: still on the list, no longer in the bar.
static var let_go: Dictionary = {}
static var _names: Dictionary = {}  # site id -> name, which never changes in one empire
static var _names_of: int = 0


## [{"id", "kind" (home, swarm, camp, deposit, gate, wreck, march), "by" [owner ids], "arrives", "departs", "site", "mine" (your march there, or {}),
## "marches" (theirs: two that march together are one threat), "stake" {"loot" {resource: n}, "troops": n, "wins" {resource: n}}, "worth",
## "turns" (it turns back at the base, which has just been broken into)}]: what lands within SOON_S first, then by worth, and last who turns back.
static func all() -> Array:
	return of(EmpireRun.current().marches())


static func of(marches: Array) -> Array:
	var e: RefCounted = EmpireRun.current()
	var coming: Array = marches.filter(func(m: Dictionary) -> bool: return bool(m.get("hostile", false)))
	coming.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["arrives"]) < int(b["arrives"]))
	var out: Array = []
	var led: Dictionary = {}  # a march's id -> the threat it's part of
	for m: Dictionary in coming:
		var partner: String = str(m.get("with", ""))
		if led.has(partner):
			led[partner]["marches"].append(m)
			led[partner]["by"].append(str(m["owner"]))
			continue
		var after: String = str(m.get("to_march", ""))
		var mine: Dictionary = {}
		if str(m["to_site"]) != EmpireRun.HOME:
			for own: Dictionary in marches:
				if str(own["owner"]) == EmpireRun.HOME and (str(own["id"]) == after or (after.is_empty() and str(own["order"]) != "reinforce" and str(own["to_site"]) == str(m["to_site"]) and str(own["phase"]) == "busy")):
					mine = own
		var t: Dictionary = {"id": str(m["id"]), "kind": _kind(m, after, mine), "by": [str(m["owner"])], "arrives": int(m["arrives"]), "departs": int(m["departs"]),
			"site": str(m["to_site"]), "mine": mine, "marches": [m]}
		t["stake"] = _at_home(e) if t["kind"] == "home" else _held_by(mine, m.get("at_stake", {}))
		out.append(t)
		led[t["id"]] = t
	var swarm: Dictionary = Swarm.coming()
	if not swarm.is_empty():
		out.append({"id": "swarm%d" % int(swarm["arrives"]), "kind": "swarm", "by": [], "arrives": int(swarm["arrives"]), "departs": int(swarm["departs"]), "site": EmpireRun.HOME,
			"mine": {}, "marches": [], "stake": {"loot": {}, "troops": 0, "supply": 0, "wins": swarm["reward"]}})
	var rest: int = Raids.rest_until()
	for t: Dictionary in out:
		t["worth"] = _worth(t)
		t["turns"] = t["kind"] == "home" and (t["marches"] as Array).all(func(m: Dictionary) -> bool: return Raids.turns_back(m, rest))
	var soon: int = EmpireRun.now() + SOON_S
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["turns"] != b["turns"]:
			return b["turns"]
		var first: bool = int(a["arrives"]) <= soon
		if first != (int(b["arrives"]) <= soon):
			return first
		if int(a["worth"]) != int(b["worth"]):
			return int(a["worth"]) > int(b["worth"])
		return int(a["arrives"]) < int(b["arrives"]))
	return out


## Those that will come to a fight and that the player hasn't let go.
static func open() -> Array:
	return all().filter(func(t: Dictionary) -> bool: return not t["turns"] and not let_go.has(t["id"]))


static func _kind(m: Dictionary, after: String, mine: Dictionary) -> String:
	if str(m["to_site"]) == EmpireRun.HOME:
		return "home"
	if not after.is_empty():
		return "march"
	if str(mine.get("order", "")) == "hold" and Chances.wrecks().any(func(w: Dictionary) -> bool: return str(w["id"]) == str(m["to_site"])):
		return "wreck"
	return {"gather": "deposit", "hold": "gate"}.get(str(mine.get("order", "")), "camp")


## What raiders could find at home: the stores above the safe line, what waits in the producers, and who stands there.
static func _at_home(e: RefCounted) -> Dictionary:
	var loot: Dictionary = {}
	var have: Dictionary = e.resources()
	for id: String in have:
		loot[id] = maxi(0, int(have[id]["amount"]) - int(have[id]["safe"]))
	for b: Dictionary in e.buildings():
		if Plan.PRODUCES.has(str(b["type"])):
			loot[Plan.PRODUCES[str(b["type"])]] += int(b["waiting"])
	var home: Dictionary = _home(e)
	return {"loot": loot, "troops": _count(home), "supply": _supply(home), "wins": {}}


## What they'd take of the load by then, as the rules tell it, and who is there.
static func _held_by(mine: Dictionary, at_stake: Dictionary) -> Dictionary:
	return {"loot": {"alloy": int(at_stake.get("alloy", 0)), "energy": int(at_stake.get("energy", 0)), "glass": int(at_stake.get("glass", 0))}, "troops": _count(mine.get("army", {})), "supply": _supply(mine.get("army", {})), "wins": {}}


static func _worth(t: Dictionary) -> int:
	var out: int = GATE_WORTH if t["kind"] == "gate" else 0
	for part: String in ["loot", "wins"]:
		for id: String in t["stake"][part]:
			out += int(t["stake"][part][id]) * (GLASS_WORTH if id == "glass" else 1)
	return out + int(t["stake"]["supply"]) * SUPPLY_WORTH


static func _home(e: RefCounted) -> Dictionary:
	var out: Dictionary = {}
	var troops: Dictionary = e.troops()
	for unit: String in troops:
		out[unit] = int(troops[unit]["home"])
	return out


static func _count(units: Dictionary) -> int:
	var n: int = 0
	for id: String in units:
		n += int(units[id])
	return n


static func _supply(units: Dictionary) -> int:
	var n: int = 0
	for id: String in units:
		n += int(units[id]) * EmpireRun.supply(id)
	return n


# --- How it looks ---------------------------------------------------------------------------

## "Razor attacks your camp". Two names wouldn't fit in the bar: the list has them.
static func title(t: Dictionary) -> String:
	if t["kind"] == "swarm":
		return S.t("threat.swarm")
	var by: Array = t["by"]
	if t.get("turns", false):
		return S.t("raids.turns.title" if by.size() == 1 else "raids.turns.both", [owner_name(by[0])])
	if by.size() > 1:
		return S.t("threat.%s.both" % t["kind"])
	return S.t("threat." + str(t["kind"]), [owner_name(by[0])])


static func owner_name(id: String) -> String:
	var e: RefCounted = EmpireRun.current()
	if _names_of != e.get_instance_id():
		_names_of = e.get_instance_id()
		_names = {}
		for site: Dictionary in e.world()["sites"]:
			if not str(site["name"]).is_empty():
				_names[str(site["id"])] = str(site["name"])
	return str(_names.get(id, S.t("site.unknown")))


static func color(t: Dictionary) -> Color:
	return Palette.HIVE if t["kind"] == "swarm" else Palette.DANGER


static func picture(t: Dictionary) -> Texture2D:
	match str(t["kind"]):
		"swarm":
			return Art.alien("swarmer")
		"home":
			return Plan.icon("base")
		"gate":
			return Plan.icon("gate")
		"wreck":
			return Plan.icon("hull")
	return Art.texture("res://art/world/icons/%s.svg" % {"camp": "camp", "deposit": "gather", "march": "march"}[t["kind"]])


## What's at stake, in icons: troops, then the piles. For a swarm, what breaking it pays.
static func stake_row(t: Dictionary, size: int = 19, most: int = 3) -> HBoxContainer:
	var out: HBoxContainer = Look.row(5)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wins: bool = t["kind"] == "swarm"
	var piles: Dictionary = t["stake"]["wins" if wins else "loot"]
	if int(t["stake"]["troops"]) > 0:
		out.add_child(Look.picture(Plan.icon("army"), size + 5))
		out.add_child(Look.label(Clock.number(int(t["stake"]["troops"])), size))
		most -= 1
	for id: String in Look.RESOURCES.filter(func(r: String) -> bool: return int(piles.get(r, 0)) > 0).slice(0, most):
		out.add_child(Look.picture(Plan.icon(id), size + 5))
		out.add_child(Look.label(("+" if wins else "") + Clock.number(int(piles[id])), size, Palette.CLAN if wins else Palette.TEXT))
	if out.get_child_count() == 0:
		out.add_child(Look.label(S.t("threat.nothing"), size, Palette.MUTED))
	return out


# --- What can be done about it ------------------------------------------------------------------

## [{"id", "icon", "blocked": "" or a reason, "s": how long it takes, or 0}]
static func answers(t: Dictionary) -> Array:
	var e: RefCounted = EmpireRun.current()
	var out: Array = []
	var at_home: bool = t["kind"] in ["home", "swarm"]
	if at_home:
		out.append({"id": "help", "icon": "guild", "blocked": str(e.help()["blocked"]), "s": 0})
		if t["kind"] == "home":  # nobody dies to a swarm, and the hidden don't fight
			var fits: Dictionary = _to_shelter(e)
			out.append({"id": "shelter", "icon": "shelter", "blocked": "" if not fits.is_empty() else ("no_troops" if _count(_home(e)) == 0 else "shelter_full"), "s": 0})
		for b: Dictionary in e.boosts():
			if str(b["id"]) == "ward_note":
				out.append({"id": "ward", "icon": "glass", "blocked": str(b["blocked"]), "s": 0})
		out.append({"id": "recall", "icon": "recall", "blocked": "" if not armies_out().is_empty() else "nobody_out", "s": 0})
	if not at_home and t["kind"] != "march":
		_sending(out, t, "reinforce", str(t["site"]))
	if t["kind"] != "swarm":
		_sending(out, t, "ambush", str(t["id"]))
	if not at_home:
		if not (t["mine"] as Dictionary).is_empty() and str(t["mine"]["phase"]) != "back":
			out.append({"id": "recall", "icon": "recall", "blocked": "", "s": 0})
		out.append({"id": "let_go", "icon": "letgo", "blocked": "", "s": 0})
	return out


static func _sending(out: Array, t: Dictionary, order: String, target: String) -> void:
	var sent: Dictionary = relief(order, target)
	if sent.is_empty():
		return
	var late: bool = str(sent["blocked"]).is_empty() and int(sent["seconds"]) >= int(t["arrives"]) - EmpireRun.now()
	out.append({"id": order, "icon": "army" if order == "reinforce" else "strike", "blocked": "too_late" if late else str(sent["blocked"]), "s": int(sent["seconds"]), "odds_bp": int(sent["odds_bp"]) if order == "ambush" else -1})


## The strongest army at home, sent there: {"army", "seconds", "blocked", "carry", "odds_bp"}, or {} if that order can't be given for such a target.
static func relief(order: String, target: String) -> Dictionary:
	var e: RefCounted = EmpireRun.current()
	if not (e.ORDERS as Array).has(order):
		return {}
	var home: Dictionary = _home(e)
	var army: Dictionary = {}
	var room: int = e.supply_limit(e.nexus())
	for unit: String in BEST_FIRST:
		var each: int = maxi(1, EmpireRun.supply(unit))
		var n: int = mini(int(home.get(unit, 0)), room / each)
		var most: int = _most(unit)
		n = mini(n, most) if most > 0 else n
		if n > 0:
			army[unit] = n
			room -= n * each
	var seen: Dictionary = e.preview(order, target, army)
	while str(seen["blocked"]) == "no_room" and _count(army) > 1:  # as many as there's room for
		for unit: String in army.keys():
			army[unit] = int(army[unit]) * 3 / 4
			if int(army[unit]) == 0:
				army.erase(unit)
		seen = e.preview(order, target, army)
	if str(seen["blocked"]) in ["bad_target", "unknown"]:
		return {}
	return {"army": army, "seconds": int(seen["seconds"]), "blocked": "no_troops" if army.is_empty() else str(seen["blocked"]), "carry": int(seen["carry"]), "odds_bp": int(seen["odds_bp"])}


static func _most(unit: String) -> int:
	for row: Dictionary in EmpireRun.config()["raids"]["units"]:
		if str(row["id"]) == unit:
			return int(row["max_per_army"])
	return 0


static func _to_shelter(e: RefCounted) -> Dictionary:
	return (load("res://game/base/building_panel.gd") as GDScript).call("fitting", e, _home(e))


## Marches of yours that could still turn round to defend.
static func armies_out() -> Array:
	return EmpireRun.current().marches().filter(func(m: Dictionary) -> bool:
		return str(m["owner"]) == EmpireRun.HOME and str(m["phase"]) != "back" and str(m["order"]) != "scout")


## Does it. Returns [the reason it was refused or "", what to say when it went through].
static func answer(what: String, t: Dictionary) -> Array:
	var e: RefCounted = EmpireRun.current()
	match what:
		"help":
			return [EmpireRun.command("call_help"), S.t("help.called")]
		"shelter":
			return [EmpireRun.command("shelter", [_to_shelter(e)]), S.t("shelter.went_in")]
		"ward":
			return [EmpireRun.command("set_boost", ["ward_note"]), S.t("boost.started")]
		"recall":
			var refused: String = ""
			for m: Dictionary in (armies_out() if t["kind"] in ["home", "swarm"] else [t["mine"]]):
				var why: String = EmpireRun.command("recall", [m["id"]])
				refused = why if refused.is_empty() else refused
			return [refused, S.t("march.recalled")]
		"let_go":
			for m: Dictionary in t["marches"]:  # the second of two would come back as a threat of its own
				let_go[str(m["id"])] = true
			return ["", S.t("threat.let_go")]
	var to: String = str(t["site"]) if what == "reinforce" else str(t["id"])
	var sent: Dictionary = relief(what, to)
	if sent.is_empty():
		return ["bad_target", ""]
	return [EmpireRun.command("send", [what, to, sent["army"]]), S.t("threat.sent", [_count(sent["army"]), Clock.short(int(sent["seconds"]))])]


## Fills row with the answers as buttons: a picture, a word, and how long it takes. done(id) runs on a tap.
static func add_answers(row: HBoxContainer, t: Dictionary, done: Callable) -> void:
	for a: Dictionary in answers(t):
		var b: Button = Look.button("", done.bind(str(a["id"])), color(t), 92)
		b.name = "Answer_" + str(a["id"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("normal", Look.box(Color(0.07, 0.10, 0.19, 0.97), 14, Color(color(t), 0.8), 2))
		b.add_theme_stylebox_override("disabled", Look.box(Color(0.05, 0.08, 0.14, 0.97), 14, Color(Palette.MUTED, 0.25), 2))
		var column: VBoxContainer = Look.column(0)
		column.set_anchors_preset(Control.PRESET_FULL_RECT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(column)
		column.add_child(Look.picture(Plan.icon(a["icon"]), 34))
		for line: Array in [["Word", 18, Palette.TEXT], ["Time", 16, Palette.EYE]]:
			var text: Label = Look.label("", line[1], line[2])
			text.name = line[0]
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			column.add_child(text)
		row.add_child(b)
	freshen(row, t)


## What an ambush now would be up against: [text, color], or [] when it can't be sent.
static func ambush_odds(t: Dictionary) -> Array:
	for a: Dictionary in answers(t):
		if a["id"] == "ambush" and str(a["blocked"]).is_empty():
			var odds: int = int(a["odds_bp"])
			if odds < 0:
				return [S.t("answer.ambush_blind"), Palette.MUTED]
			return [S.t("answer.ambush_odds", [odds / 100]), Palette.CLAN if odds >= 10000 else Palette.RIVAL]
	return []


## Which of the buttons work now, and what they say.
static func freshen(row: Container, t: Dictionary) -> void:
	var now: Dictionary = {}
	for a: Dictionary in answers(t):
		now[a["id"]] = a
	for b: Button in row.get_children():
		var id: String = str(b.name).trim_prefix("Answer_")
		var a: Dictionary = now.get(id, {"blocked": "gone", "s": 0})
		b.disabled = not str(a["blocked"]).is_empty()
		b.modulate = Color(0.75, 0.75, 0.8) if b.disabled else Color.WHITE
		var word: String = S.t("answer.recall_one" if id == "recall" and not t["kind"] in ["home", "swarm"] else "answer." + id)
		if a["blocked"] == "too_late":
			word = S.t("answer.too_late")
		(b.get_child(0).get_node("Word") as Label).text = word
		var takes: Label = b.get_child(0).get_node("Time")
		takes.visible = int(a["s"]) > 0 and not b.disabled
		takes.text = Clock.short(int(a["s"]))
