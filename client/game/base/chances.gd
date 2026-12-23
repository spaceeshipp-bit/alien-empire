extends RefCounted
## What opened out there for a while and pays whoever comes: the pieces of a Chorus ship, and rivals'
## loaded marches the player's scouts have seen. Chances, never alarms: nothing is lost by leaving one.

const EmpireRun := preload("res://game/empire_run.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

const NEAR := 40  # tiles around the base to look in: a ship's pieces come down within 24
const COLOR := Palette.YOU

## Those the player waved off, by id: no longer on the base, still in the list.
static var dismissed: Dictionary = {}
static var _home: Array = []  # [empire, when read, x, y]


## The ship's pieces on the map now, as world() tells them.
static func wrecks() -> Array:
	var e: RefCounted = EmpireRun.current()
	if _home.is_empty() or _home[0] != e.get_instance_id() or absi(EmpireRun.now() - int(_home[1])) > 60:  # a base moves only when it's overrun
		for site: Dictionary in e.world()["sites"]:
			if str(site["id"]) == EmpireRun.HOME:
				_home = [e.get_instance_id(), EmpireRun.now(), int(site["x"]), int(site["y"])]
	return e.world([_home[2] - NEAR, _home[3] - NEAR, NEAR * 2, NEAR * 2])["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "wreck")


## [{"id", "kind" (hull, core, convoy), "level", "tiles", "opens", "closes", "pays" {resource: n} for all of it, "by" (who holds it, "" for the
## Chorus), "after" [owner ids on their way], "mine" (your march there, or {}), "so_far" {resource: n}}], what closes first on top.
static func all() -> Array:
	var e: RefCounted = EmpireRun.current()
	var out: Array = []
	if e.nexus() < int(EmpireRun.rules()["wrecks"]["from_nexus"]):  # none comes down yet
		return _convoys(e, e.marches())
	var marches: Array = e.marches()
	for site: Dictionary in wrecks():
		var id: String = site["id"]
		var chance: Dictionary = {"id": id, "kind": str(site["piece"]), "level": int(site["level"]), "tiles": roundi(Vector2(int(site["x"]) - int(_home[2]), int(site["y"]) - int(_home[3])).length()),
			"opens": int(site["opens_at"]), "closes": int(site["closes_at"]), "pays": site["pays"], "by": str(site["owner"]), "after": [], "mine": {}, "so_far": site["stripped"]}
		for m: Dictionary in marches:
			if str(m["to_site"]) != id or str(m["order"]) == "scout" or str(m["phase"]) == "back":
				continue
			if str(m["owner"]) == EmpireRun.HOME:
				if chance["mine"].is_empty() or str(m["order"]) != "reinforce":
					chance["mine"] = m
			elif str(m["phase"]) == "out":
				chance["after"].append(str(m["owner"]))
		out.append(chance)
	out.append_array(_convoys(e, marches))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["closes"]) < int(b["closes"]))
	return out


## Rivals' marches on their way home with a load our scouts have seen. A win takes only a share of it.
static func _convoys(e: RefCounted, marches: Array) -> Array:
	var out: Array = []
	var friends: Array = e.guild().map(func(g: Dictionary) -> String: return str(g["id"]))
	for m: Dictionary in marches:
		if str(m["owner"]) == EmpireRun.HOME or friends.has(str(m["owner"])) or str(m["phase"]) != "back" or not m["army_known"]:
			continue
		var pays: Dictionary = {}
		for id: String in m["load"]:
			pays[id] = int(m["load"][id]) * int(EmpireRun.rules()["fairness"]["gatherer_loss_max_bp"]) / 10000
		if Look.words(pays).is_empty():
			continue
		var mine: Array = marches.filter(func(own: Dictionary) -> bool: return str(own["owner"]) == EmpireRun.HOME and str(own["to_march"]) == str(m["id"]) and str(own["phase"]) == "out")
		out.append({"id": str(m["id"]), "kind": "convoy", "level": 0, "tiles": 0, "opens": int(m["departs"]), "closes": int(m["arrives"]), "pays": pays, "by": str(m["owner"]), "after": [],
			"mine": mine[0] if not mine.is_empty() else {}, "so_far": {}, "army": m["army"]})
	return out


## Those the player hasn't waved off.
static func open() -> Array:
	return all().filter(func(c: Dictionary) -> bool: return not dismissed.has(c["id"]))


## What tells one state of the list from another: a screen built from it is built again when this changes.
static func key(list: Array) -> Array:
	return list.map(func(c: Dictionary) -> Array: return [c["id"], c["by"], c["after"], c["mine"].get("id", ""), c["mine"].get("phase", ""), EmpireRun.now() >= int(c["opens"])])


static func title(c: Dictionary) -> String:
	return S.t("chance." + str(c["kind"]))


static func icon(c: Dictionary) -> Texture2D:
	return Plan.icon({"hull": "hull", "core": "core"}.get(str(c["kind"]), "convoy"))


## "Opens in 12m", "Open for 1h 05m", and for a march "Home in 4m".
static func clock(c: Dictionary) -> String:
	var now: int = EmpireRun.now()
	if now < int(c["opens"]):
		return S.t("chance.opens", [Clock.short(int(c["opens"]) - now)])
	return S.t("chance.home" if c["kind"] == "convoy" else "chance.closes", [Clock.short(int(c["closes"]) - now)])


## What going now would take and bring: {"army", "seconds" to get there, "away" in all, "pays", "blocked", "odds_bp"}.
static func trip(c: Dictionary) -> Dictionary:
	var convoy: bool = c["kind"] == "convoy"
	var out: Dictionary = (load("res://game/base/threats.gd") as GDScript).call("relief", "ambush" if convoy else "attack", str(c["id"]))
	if out.is_empty():
		return {"army": {}, "seconds": 0, "away": 0, "pays": {}, "blocked": "unknown", "odds_bp": -1}
	var now: int = EmpireRun.now()
	var pays: Dictionary = (c["pays"] as Dictionary).duplicate()
	out["away"] = int(out["seconds"]) * 2
	if not convoy:
		var starts: int = maxi(now + int(out["seconds"]), int(c["opens"]))
		var stay: int = maxi(0, int(c["closes"]) - starts)
		var whole: int = maxi(1, int(EmpireRun.rules()["wrecks"]["open_s"]))
		for id: String in pays:  # what is stripped grows with the square of the time
			pays[id] = int(pays[id]) * stay / whole * stay / whole
		out["away"] = int(c["closes"]) + int(out["seconds"]) - now
	var sum: int = 0
	for id: String in pays:
		sum += int(pays[id])
	if sum > int(out["carry"]):
		for id: String in pays:
			pays[id] = int(pays[id]) * int(out["carry"]) / sum
	out["pays"] = pays
	return out


## One line for the base and the Army sheet: what it is, what it pays, how long it lasts. A tap opens the list with it on top.
static func strip(c: Dictionary, on_press: Callable) -> Button:
	var out: Button = Look.button("", on_press, COLOR)
	out.name = "Chance_" + str(c["id"])
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_stylebox_override("normal", Look.box(Color(0.04, 0.09, 0.16, 0.95), 14, Color(COLOR, 0.45), 2))
	var row: HBoxContainer = Look.row(10)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(row)
	row.add_child(Look.picture(icon(c), 40))
	var words: VBoxContainer = Look.column(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(Look.label(title(c), 21))
	var pays: HBoxContainer = Look.price(c["pays"], {}, 18)
	pays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(pays)
	var left: Label = Look.label("", 20, COLOR)
	row.add_child(left)
	out.set_meta("tick", func() -> void: left.text = clock(c))
	(out.get_meta("tick") as Callable).call()
	return out
