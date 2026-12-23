extends PanelContainer
## The first few minutes, one step at a time: collect, upgrade, train, scout, attack.
## A step is done when the player has done it, however they got there; "Show me"
## takes them to it. Sits above the navigation, on the base and on the map.

const EmpireRun := preload("res://game/empire_run.gd")
const Chances := preload("res://game/base/chances.gd")
const Look := preload("res://game/base/look.gd")
const Advice := preload("res://game/base/advice.gd")
const Swarm := preload("res://game/base/swarm.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

## What each step waits for: the commands of EmpireRun.did that finish it.
const STEPS := ["collect", "upgrade", "train", "send_scout", "send_attack"]

## Told no, it doesn't point at the Rift again for this long.
const RIFT_REST_S := 900
const GOAL_REST_S := 14400

static var _rift_after: int = 0
static var _goal_after: int = 0
var _chance: Dictionary = {}  # what "chance" is about

var shell: Control
var _step: String = ""
var _text: Label
var _count: Label


## The first step not done yet, or "" after the last or once the player closed it.
static func step() -> String:
	if EmpireRun.did.has("guide_closed"):
		return ""
	for s: String in STEPS:
		if not EmpireRun.did.has(s):
			return s
	return ""


func _ready() -> void:
	add_theme_stylebox_override("panel", Look.box(Color(0.05, 0.10, 0.19, 0.97), 18, Palette.EYE, 2, 14))
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = 14
	offset_right = -14
	offset_bottom = -shell.BOTTOM - 12
	offset_top = offset_bottom - 96
	var row: HBoxContainer = Look.row(10)
	add_child(row)
	var words: VBoxContainer = Look.column(2)
	row.add_child(words)
	_count = Look.label("", 18, Palette.EYE)
	words.add_child(_count)
	_text = Look.label("", 21, Palette.TEXT, true)
	words.add_child(_text)
	var show_me: Button = Look.button(S.t("guide.show"), func() -> void: _go(), Palette.EYE, 68)
	show_me.name = "ShowMe"
	row.add_child(show_me)
	var shut: Button = Look.button("×", func() -> void:
		if _step == "rift":
			_rift_after = EmpireRun.now() + RIFT_REST_S
		elif _step == "goal":
			_goal_after = EmpireRun.now() + GOAL_REST_S
		elif _step == "chance":
			Chances.dismissed[_chance["id"]] = true
		else:
			EmpireRun.mark_done("swarm_seen" if _step == "swarm" else "guide_closed")
		refresh(), Palette.MUTED, 68)
	shut.name = "CloseGuide"
	shut.custom_minimum_size.x = 56
	row.add_child(shut)
	refresh()


func refresh() -> void:
	_step = step()
	var swarm: Dictionary = Swarm.coming()
	if not swarm.is_empty() and bool(swarm["first"]) and not EmpireRun.did.has("swarm_seen"):
		_step = "swarm"
	elif _step.is_empty() and EmpireRun.now() >= _goal_after and _no_goal():
		_step = "goal"
	elif _step.is_empty() and EmpireRun.now() >= _rift_after and (Advice.long_wait(shell) or Advice.all_waits(shell)):
		_chance = _free_chance()
		_step = "rift" if _chance.is_empty() else "chance"
	visible = not _step.is_empty() and not shell.covered() and not shell.quiet
	if not _step.is_empty():
		_count.text = S.t("guide.next" if Advice.all_waits(shell) else "guide.wait") if _step in ["rift", "chance"] else S.t("goal.title") if _step == "goal" else S.t("guide.first_swarm") if _step == "swarm" else S.t("guide.count", [STEPS.find(_step) + 1, STEPS.size()])
		var gate: Dictionary = EmpireRun.current().rift()
		_text.text = S.t("guide.chance", [Chances.title(_chance), Chances.clock(_chance)]) if _step == "chance" else S.t("guide." + _step, [int(gate["level"]), Look.words(gate["first_clear"])])


func _go() -> void:
	match _step:
		"goal":
			shell.open("guild")
		"chance":
			shell.open("chances", str(_chance["id"]))
		"rift":
			shell.open_type("rift_gate")
		"swarm":
			shell.open("alarm")
		"collect":
			shell.show_building.emit("alloy_extractor")
		"upgrade":
			shell.open_type("command_nexus")
		"train":
			shell.open_type("barracks")
		_:
			shell.show_site(_easy_site())


## Something open now that an army at home could be sent to, not waved off and not already ours.
static func _free_chance() -> Dictionary:
	for c: Dictionary in Chances.open():
		if (c["mine"] as Dictionary).is_empty() and int(c["opens"]) <= EmpireRun.now() and str(Chances.trip(c)["blocked"]).is_empty():
			return c
	return {}


## The guild could work on something and doesn't.
static func _no_goal() -> bool:
	var goal: Dictionary = EmpireRun.current().guild_goal()
	return str(goal["blocked"]).is_empty() and str(goal["id"]).is_empty()


## The nearest stray Chorus of the lowest level: something a new army can beat.
static func _easy_site() -> String:
	var home := Vector2.ZERO
	var sites: Array = EmpireRun.current().world()["sites"]
	for site: Dictionary in sites:
		if str(site["kind"]) == "home":
			home = Vector2(site["x"], site["y"])
	var best: String = ""
	var best_cost: float = INF
	for site: Dictionary in sites:
		if str(site["kind"]) != "monster" or int(site["respawns"]) > 0:
			continue
		var cost: float = float(site["level"]) * 100.0 + home.distance_to(Vector2(site["x"], site["y"]))
		if cost < best_cost:
			best_cost = cost
			best = str(site["id"])
	return best
