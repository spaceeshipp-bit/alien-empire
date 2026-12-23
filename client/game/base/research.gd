extends RefCounted
## The Research Lab's sheet: what's being researched, and four branches of three things
## each. A card says what it makes better, what it gives now and next, and what the next
## level costs, takes and needs.

const S := preload("res://game/strings.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const Palette := preload("res://art/palette.gd")
const BRANCHES := ["weapons", "defense", "raid", "economy"]
const COLORS := {"weapons": Palette.DANGER, "defense": Palette.YOU, "raid": Palette.RIVAL, "economy": Palette.CLAN}


## The Lab has nothing to do and could start something.
static func idle(e: RefCounted) -> bool:
	return ready_to_start(e.lab())


static func ready_to_start(lab: Dictionary) -> bool:
	return str(lab["node"]).is_empty() and (lab["nodes"] as Array).any(func(n: Dictionary) -> bool: return str(n["blocked"]).is_empty())


## Only a higher Lab opens anything more.
static func needs_level(lab: Dictionary) -> bool:
	return str(lab["node"]).is_empty() and (lab["nodes"] as Array).all(func(n: Dictionary) -> bool: return str(n["blocked"]) in ["lab_level", "max_level"]) \
			and (lab["nodes"] as Array).any(func(n: Dictionary) -> bool: return str(n["blocked"]) == "lab_level")


static func words(id: String) -> String:
	return S.t("research." + id)


static func show(panel: Control) -> void:
	var lab: Dictionary = panel.empire().lab()
	if int(lab["level"]) < 1:
		return  # still being built
	var running: Dictionary = {}
	for n: Dictionary in lab["nodes"]:
		if n["id"] == lab["node"]:
			running = n
	if panel.branch.is_empty():
		panel.branch = running.get("branch", BRANCHES[0])
	_now(panel, lab, running)
	var tabs: HBoxContainer = Look.row(6)
	panel.add_child(tabs)
	for branch: String in BRANCHES:
		var on: bool = branch == panel.branch
		var tab: Button = Look.button(S.t("research.branch." + branch), func() -> void:
			panel.branch = branch
			panel.rebuild(), COLORS[branch] if on else Palette.MUTED)
		tab.name = "Branch_" + branch
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 21)
		tabs.add_child(tab)
	for n: Dictionary in lab["nodes"]:
		if n["branch"] == panel.branch:
			_card(panel, n, n["id"] == lab["node"])
	if panel.branch != "economy":
		panel.note(S.t("research.pool"))


static func _now(panel: Control, lab: Dictionary, running: Dictionary) -> void:
	if running.is_empty():
		var can: bool = ready_to_start(lab)
		panel.note(S.t("research.none" if can else "reason.lab_level" if needs_level(lab) else "research.none_ready"), Palette.EYE if can else Palette.MUTED)
		return
	var card: PanelContainer = Look.card(Color(Palette.ION, 0.14), Palette.ION)
	card.name = "Researching"
	panel.add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	box.add_child(Look.label(S.t("research.going", [words(running["id"]), int(running["level"]) + 1]), 24, Palette.ION))
	panel.progress(int(lab["ends"]), int(lab["ends"]) - int(lab["starts"]), Palette.ION, box)
	panel.hurry("research", "", int(lab["ends"]), box)


static func _card(panel: Control, n: Dictionary, running: bool) -> void:
	var id: String = n["id"]
	var color: Color = COLORS[n["branch"]]
	var card: PanelContainer = Look.card(Color(color, 0.09), Color(color, 0.4))
	card.name = "Node_" + id
	panel.add_child(card)
	var box: VBoxContainer = Look.column(7)
	card.add_child(box)
	var head: HBoxContainer = Look.row(10)
	box.add_child(head)
	head.add_child(Look.label(words(id), 25, color))
	head.add_child(Look.spacer())
	head.add_child(Look.label(S.t("research.level", [int(n["level"]), int(n["most"])]), 21, Palette.MUTED))
	panel.note(S.t("research.%s.about" % id), Palette.TEXT, box)
	var top: bool = int(n["level"]) >= int(n["most"])
	var gives: HBoxContainer = Look.row(18)
	box.add_child(gives)
	gives.add_child(Look.label(S.t("research.now", [Look.percent(int(n["bonus_bp"]), 2)]), 23))
	if top:
		gives.add_child(Look.label(S.t("research.top"), 23, Palette.EYE))
		return
	gives.add_child(Look.label(S.t("research.next", [Look.percent(int(n["bonus_bp"]) + int(n["step_bp"]), 2)]), 23, Palette.EYE))
	if running:
		return  # the card above has its clock
	gives.add_child(Look.spacer())
	gives.add_child(Look.seconds(int(n["seconds"])))
	box.add_child(Look.price(n["cost"], panel.empire().resources()))
	var start: Button = Look.button(S.t("research.button", [int(n["level"]) + 1]), func() -> void: panel.order("research", [id], S.t("research.started", [words(id)])), color)
	start.name = "Research_" + id
	start.icon = Plan.icon("lab")
	box.add_child(start)
	var why: Label = panel.note("", Palette.RIVAL, box)
	panel.live(func() -> void:
		var reason: String = ""
		for now: Dictionary in panel.empire().lab()["nodes"]:
			if now["id"] == id:
				reason = str(now["blocked"])
		start.disabled = not reason.is_empty()
		start.visible = reason != "lab_level"
		why.visible = not reason.is_empty()
		why.text = "" if reason.is_empty() else S.t("research.needs_lab", [int(n["needs_lab"])]) if reason == "lab_level" else S.t("research.busy") if reason == "queue_busy" else S.t("reason." + reason))
