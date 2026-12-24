extends RefCounted
## Troops that hold a relic gate, and when they go home: a day after they took it, or once the war for its throne is over.

const EmpireRun := preload("res://game/empire_run.gd")
const Thrones := preload("res://game/base/thrones.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

## Those whose line the player waved off, by march and end.
static var dismissed: Dictionary = {}


## A war for the throne this gate leads to is announced or going on: whoever holds the gate stays for all of it.
static func in_war(gate: String) -> bool:
	return Thrones.all().any(func(t: Dictionary) -> bool: return Thrones.at_war(t) and (t["gates"] as Array).has(gate))


## When they go home and what that means.
static func words(gate: String, leaves_at: int) -> String:
	var now: int = EmpireRun.now()
	return S.t("garrison.war", [Clock.at(leaves_at, now)]) if in_war(gate) else S.t("garrison.leaves", [Clock.short(leaves_at - now), Clock.at(leaves_at, now)])


static func is_near(leaves_at: int) -> bool:
	return leaves_at > EmpireRun.now() and leaves_at - EmpireRun.now() <= int(EmpireRun.rules()["gates"]["warn_s"])


## The player's own garrisons in their last hour: [{"march", "gate", "name", "ends"}].
static func leaving() -> Array:
	var e: RefCounted = EmpireRun.current()
	var out: Array = []
	for m: Dictionary in e.marches():
		if str(m["owner"]) != EmpireRun.HOME or str(m["order"]) != "hold" or str(m["phase"]) != "busy" or not is_near(int(m["ends"])) or dismissed.has(_key(m["id"], m["ends"])):
			continue
		for site: Dictionary in e.world([int(m["to"][0]) - 1, int(m["to"][1]) - 1, 3, 3])["sites"]:
			if str(site["id"]) == str(m["to_site"]) and str(site["kind"]) == "gate":  # a wreck is held too
				out.append({"march": str(m["id"]), "gate": str(site["id"]), "name": title(str(site["name"])), "ends": int(m["ends"])})
	return out


static func title(given: String) -> String:
	return given if not given.is_empty() else S.t("garrison.gate")


static func wave_off(g: Dictionary) -> void:
	dismissed[_key(g["march"], g["ends"])] = true


static func _key(march: Variant, ends: int) -> String:
	return "%s %d" % [march, ends]


## One line for the base and the map. A tap leads to the gate.
static func strip(g: Dictionary, on_press: Callable) -> Button:
	var out: Button = Look.button("", on_press, Palette.EYE, 74)
	out.name = "Leaving_" + str(g["gate"])
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_stylebox_override("normal", Look.box(Color(0.13, 0.10, 0.03, 0.96), 14, Color(Palette.EYE, 0.7), 2))
	var row: HBoxContainer = Look.row(10)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(row)
	row.add_child(Look.picture(Plan.icon("gate"), 40))
	var said: VBoxContainer = Look.column(0)
	said.alignment = BoxContainer.ALIGNMENT_CENTER
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(said)
	for line: Array in [[S.t("garrison.strip", [g["name"]]), 21, Palette.TEXT], [S.t("garrison.then"), 18, Palette.MUTED]]:
		var text: Label = Look.label(line[0], line[1], line[2])
		text.clip_text = true
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		said.add_child(text)
	var left: Label = Look.label("", 22, Palette.EYE)
	row.add_child(left)
	out.set_meta("tick", func() -> void: left.text = Clock.short(int(g["ends"]) - EmpireRun.now()))
	(out.get_meta("tick") as Callable).call()
	return out
