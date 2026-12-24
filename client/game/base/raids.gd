extends RefCounted
## What protects the base from raids for now, in words: the rest after rivals broke in, and that raiding armies
## are smaller while the colony is young. Nothing here once it no longer applies.

const EmpireRun := preload("res://game/empire_run.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

## The rest whose line the player waved off, by its end.
static var dismissed: int = 0


## Until when no rival raids the base, or 0. Nothing the player does ends it early.
static func rest_until() -> int:
	return int(EmpireRun.current().status()["repairs_until"])


static func shows_strip() -> bool:
	return rest_until() > EmpireRun.now() and dismissed != rest_until()


static func wave_off() -> void:
	dismissed = rest_until()


## Whether this march of theirs gets to the base only to turn round.
static func turns_back(march: Dictionary, until: int) -> bool:
	return str(march["to_site"]) == EmpireRun.HOME and int(march["arrives"]) < until


## "No rival raids your base for 5h 40m.", or "" when they may. key: how much to say.
static func rest(key: String = "raids.rest") -> String:
	var left: int = rest_until() - EmpireRun.now()
	return S.t(key, [Clock.short(left)]) if left > 0 else ""


## How big the armies that raid the base are, and when they reach full size, or "" when they have.
static func size() -> String:
	var status: Dictionary = EmpireRun.current().status()
	var left: int = int(status["raiders_grow_until"]) - EmpireRun.now()
	return S.t("raids.size", [int(status["raiders_bp"]) / 100, Clock.short(left)]) if left > 0 and int(status["raiders_bp"]) < 10000 else ""


## Whether this is the report of the break-in that the rest is for.
static func rests_after(r: Dictionary) -> bool:
	return broke_in(r) and rest_until() > 0 and int(r["at"]) + int(EmpireRun.rules()["fairness"]["fell_rest_s"]) == rest_until()


## A rival's raid on the base that got through.
static func broke_in(r: Dictionary) -> bool:
	return raid(r) and not r["won"]


static func raid(r: Dictionary) -> bool:
	return str(r["kind"]) == "battle" and not r["attacking"] and str(r["site_kind"]) == "home" and not bool(r.get("invasion", false))


## One line on the base. A tap opens the Watchtower, which says the rest.
static func strip(on_press: Callable) -> Button:
	var out: Button = Look.button("", on_press, Palette.CLAN, 74)
	out.name = "Repairs"
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_stylebox_override("normal", Look.box(Color(0.03, 0.11, 0.09, 0.96), 14, Color(Palette.CLAN, 0.6), 2))
	var row: HBoxContainer = Look.row(10)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(row)
	row.add_child(Look.picture(Plan.icon("shelter"), 40))
	var said: VBoxContainer = Look.column(0)
	said.alignment = BoxContainer.ALIGNMENT_CENTER
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(said)
	for line: Array in [["raids.strip", 21, Palette.TEXT], ["raids.strip.why", 18, Palette.MUTED]]:
		var text: Label = Look.label(S.t(line[0]), line[1], line[2])
		text.clip_text = true
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		said.add_child(text)
	var left: Label = Look.label("", 22, Palette.CLAN)
	row.add_child(left)
	out.set_meta("tick", func() -> void: left.text = Clock.short(rest_until() - EmpireRun.now()))
	(out.get_meta("tick") as Callable).call()
	return out
