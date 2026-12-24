extends "res://game/base/panel.gd"
## A throne and the war for it, over the whole screen: who rules, what it gives, the wall, who is
## breaking it, and the one thing to do next. arg: the citadel's id; the other one is a tap away.

const Garrison := preload("res://game/base/garrison.gd")
const Thrones := preload("res://game/base/thrones.gd")
const Threats := preload("res://game/base/threats.gd")
const Advice := preload("res://game/base/advice.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")

var _shown: Array = []


## The shell gives this sheet the whole screen.
func tall() -> bool:
	return true


func title() -> String:
	return S.t("throne.title")


func outdated() -> bool:
	return Thrones.key(Thrones.of(arg)) != _shown


func build() -> void:
	var both: Array = Thrones.all()
	if both.is_empty():
		note(S.t("throne.none"))
		return
	if Thrones.of(arg).is_empty():
		arg = _liveliest(both)
	var t: Dictionary = Thrones.of(arg)
	_shown = Thrones.key(t)
	_tabs(both)
	_top(t)
	_next(t)
	if Thrones.at_war(t):
		_yours(t)
	_wall(t)
	if Thrones.at_war(t) or (t["sides"] as Array).any(func(side: Dictionary) -> bool: return int(side["damage"]) > 0):
		_sides(t)
	_gates(t)
	_voice(t)
	_choice(both)


## The one to open on: a window that's open, then a war, then what comes first.
static func _liveliest(both: Array) -> String:
	for state: String in ["open", "between", "announced"]:
		for t: Dictionary in both:
			if str(t["state"]) == state:
				return str(t["id"])
	var first: Dictionary = both[0]
	for t: Dictionary in both:
		if int(t["opens_at"]) < int(first["opens_at"]):
			first = t
	return str(first["id"])


func _tabs(both: Array) -> void:
	var row: HBoxContainer = Look.row(8)
	add_child(row)
	for t: Dictionary in both:
		var id: String = t["id"]
		var tab: Button = Look.button(Thrones.title(id), func() -> void:
			arg = id
			shell.reopen(), Thrones.COLORS[id] if id == arg else Palette.MUTED)
		tab.name = "Tab_" + id
		tab.icon = load(Thrones.PICTURES[id])
		tab.add_theme_constant_override("icon_max_width", 48)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tab)


func _top(t: Dictionary) -> void:
	var color: Color = Thrones.COLORS[t["id"]]
	var scene: Control = Thrones.scene(t["id"], 400.0)
	add_child(scene)
	var words: VBoxContainer = Look.column(0)
	words.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	words.grow_vertical = Control.GROW_DIRECTION_BEGIN
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(words)
	words.add_child(_center(Look.label(Thrones.title(t["id"]).to_upper(), 46, Color.WHITE)))
	words.add_child(_center(Look.label(Thrones.ruler(t), 26, Palette.CLAN if str(t["ruler"]) == Thrones.OURS else color)))
	if int(t["reign"]) > 0:
		words.add_child(_center(Look.label(S.t("throne.reign", [int(t["reign"])]), 22, Palette.MUTED)))
	var when: Label = _center(Look.label("", 26, Palette.EYE if str(t["state"]) == "open" else Palette.TEXT))
	words.add_child(when)
	live(func() -> void:
		var now: Dictionary = Thrones.of(arg)
		when.text = Thrones.clock(now) if not now.is_empty() else "")


static func _center(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.09, 0.9))
	return label


func _next(t: Dictionary) -> void:
	var step: Dictionary = Thrones.step(t)
	var box: VBoxContainer = _card(S.t("next.title"), Palette.EYE)
	box.get_parent().name = "ThroneStep"
	var text: Label = Look.label(step["text"], 24, Palette.TEXT, true)
	box.add_child(text)
	live(func() -> void:
		var now: Dictionary = Thrones.of(arg)
		if not now.is_empty():
			text.text = Thrones.step(now)["text"])
	if not (step["army"] as Dictionary).is_empty():
		box.add_child(BuildingPanel.units_strip(step["army"], 46))
		note(S.t("throne.there_in", [Clock.short(int(step["seconds"])), _supply(step["army"]), int(empire().status()["army_supply"])]), Palette.MUTED, box)
	if str(step["do"]) == "work":
		box.add_child(Look.price(t["work"]["cost"], empire().resources(), 23))
	if not str(step["do"]).is_empty():
		var go: Button = Look.button(step["button"], func() -> void: _do(step), Palette.EYE)
		go.name = "ThroneGo"
		go.icon = Plan.icon({"gate": "gate", "work": "builder"}.get(step["do"], "army"))
		box.add_child(go)


static func _supply(army: Dictionary) -> int:
	var out: int = 0
	for unit: String in army:
		out += int(army[unit]) * EmpireRun.supply(unit)
	return out


func _do(step: Dictionary) -> void:
	match str(step["do"]):
		"gate":
			shell.show_site(step["to"])
		"heal", "train":
			shell.open_type(step["to"])
		"work":
			order("war_work", [arg], S.t("throne.paid"))
		"siege", "garrison":
			var what: String = "siege" if step["do"] == "siege" else "reinforce"
			var sent: Dictionary = Threats.relief(what, arg)
			order("send", [what, arg, sent["army"]], S.t("threat.sent", [Threats._count(sent["army"]), Clock.short(int(sent["seconds"]))]))


## Your own part: the rounds, what your army did in the last one, your points and what they pay.
func _yours(t: Dictionary) -> void:
	var box: VBoxContainer = _card(S.t("throne.your_part"), Palette.YOU)
	box.get_parent().name = "YourPart"
	if Thrones.truce():
		note(S.t("throne.truce"), Palette.CLAN, box).name = "Truce"
	if str(t["state"]) == "open":
		var round_s: int = int(Thrones.rules().get("round_s", 900))
		var most: int = (int(t["closes_at"]) - int(t["opens_at"])) / round_s
		var at: Label = Look.label("", 24)
		var bar: ProgressBar = Look.bar(Palette.EYE)
		box.add_child(at)
		box.add_child(bar)
		live(func() -> void:
			var now: Dictionary = Thrones.of(arg)
			if now.is_empty():
				return
			var left: int = maxi(0, int(now["next_round"]) - EmpireRun.now())
			at.text = S.t("throne.round", [clampi(most - (int(now["closes_at"]) - int(now["next_round"])) / round_s, 1, most), most, Clock.short(left)])
			bar.value = clampf(1.0 - float(left) / round_s, 0.0, 1.0))
	var last: Dictionary = t.get("last", {})
	if last.is_empty():
		note(S.t("throne.no_round"), Palette.MUTED, box)
	else:
		box.add_child(Look.label(S.t("throne.last", [Clock.ago(int(last["at"]), EmpireRun.now())]), 22, Palette.MUTED))
		var did: String = S.t("throne.last." + ("broke" if last["attacking"] else "held" if last["won"] else "fell"), [Clock.number(int(last["broke"]))])
		if last["attacking"] and not last["won"]:
			did += " " + S.t("throne.last.thrown")
		note(did, Palette.TEXT, box)
		note(S.t("throne.last.cost", [Advice.count(last["lost"]), Advice.count(last["wounded"]), int(last["left"])]), Palette.RIVAL if Advice.count(last["lost"]) > 0 else Palette.MUTED, box)
	var mine: Dictionary = Thrones.yours(t)
	if not mine.is_empty():
		box.add_child(BuildingPanel.units_strip(mine["army"], 42))
		var home: Button = Look.button(S.t("throne.pull_out"), func() -> void: order("recall", [mine["id"]], S.t("march.recalled")), Palette.MUTED)
		home.name = "PullOut"
		home.icon = Plan.icon("recall")
		box.add_child(home)
	var points: int = int(t["points"])
	var next: Dictionary = {}
	var sure: String = ""
	for tier: Dictionary in Thrones.spoils(t):
		if tier["reached"]:
			sure = tier["words"]
		elif next.is_empty():
			next = tier
	box.add_child(Look.label(S.t("throne.points", [points]) if next.is_empty() else S.t("throne.points_of", [points, next["points"]]), 24, Palette.YOU))
	if not next.is_empty():
		var bar: ProgressBar = Look.bar(Palette.YOU)
		bar.value = float(points) / next["points"]
		box.add_child(bar)
	if not sure.is_empty():
		note(S.t("throne.sure", [sure]), Palette.CLAN, box)
	if not next.is_empty():
		note(S.t("throne.next_spoils", [next["points"], next["words"]]), Palette.TEXT, box)
	var gives: Dictionary = Thrones.rules().get("points", {})
	if not gives.is_empty():
		note(S.t("throne.points_how", [int(gives["round"]), int(gives["work"])]), Palette.MUTED, box)


func _wall(t: Dictionary) -> void:
	var color: Color = Thrones.COLORS[t["id"]]
	var box: VBoxContainer = _card("", color)
	box.get_parent().name = "Wall"
	var head: HBoxContainer = Look.row(10)
	box.add_child(head)
	head.add_child(Look.label(S.t("throne.wall"), 24, color))
	head.add_child(Look.spacer())
	head.add_child(Look.label(S.t("throne.of", [Clock.number(int(t["wall"])), Clock.number(int(t["wall_max"]))]), 24))
	var bar: ProgressBar = Look.bar(color, 18)
	bar.value = float(t["wall"]) / maxf(1.0, float(t["wall_max"]))
	box.add_child(bar)
	if t.has("window_left") and Thrones.at_war(t):
		note(S.t("throne.window_left", [Clock.number(int(t["window_left"]))]), Palette.MUTED, box)
	if int(t["garrison"]) > 0:
		box.add_child(Look.label(S.t("throne.garrison", [Clock.number(int(t["garrison"]))]), 23))
	elif not str(t["ruler"]).is_empty() or Thrones.at_war(t):  # before that the Chorus's guard hasn't gathered
		box.add_child(Look.label(S.t("throne.no_garrison"), 23))
	var work: Dictionary = t["work"]
	if Thrones.at_war(t) and int(work.get("most", 0)) > 0:
		var ours: bool = str(t["ruler"]) == Thrones.OURS
		note(S.t("throne.mend_steps" if ours else "throne.rams_steps", [int(work["steps"]), int(work["most"])]), Palette.TEXT, box)


## Who is breaking the wall. Whoever did the most of it rules when it's gone.
func _sides(t: Dictionary) -> void:
	var box: VBoxContainer = _card(S.t("throne.sides"), Palette.RIVAL)
	box.get_parent().name = "Sides"
	var sides: Array = (t["sides"] as Array).duplicate()
	sides.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["damage"]) > int(b["damage"]))
	if sides.is_empty():
		note(S.t("throne.no_sides"), Palette.MUTED, box)
		return
	note(S.t("throne.most_rules"), Palette.MUTED, box)
	var most: float = maxf(1.0, float(sides[0]["damage"]))
	for side: Dictionary in sides:
		var ours: bool = str(side["guild"]) == Thrones.OURS
		var color: Color = Palette.CLAN if ours else Palette.RIVAL
		var row: HBoxContainer = Look.row(10)
		box.add_child(row)
		row.add_child(Look.label(Thrones.side_name(side["guild"], side["name"]), 23, color))
		row.add_child(Look.spacer())
		row.add_child(Look.label(S.t("throne.damage", [Clock.number(int(side["damage"]))]), 23))
		var bar: ProgressBar = Look.bar(color, 12)
		bar.value = float(side["damage"]) / most
		box.add_child(bar)
		var there := PackedStringArray()
		if int(side["supply"]) > 0:
			there.append(S.t("throne.in_lines", [Clock.number(int(side["supply"]))]))
		if int(side["works_bp"]) > 0:
			there.append(S.t("throne.has_rams", [Look.percent(int(side["works_bp"]))]))
		if not there.is_empty():
			note(" · ".join(there), Palette.MUTED, box)


func _gates(t: Dictionary) -> void:
	var box: VBoxContainer = _card(S.t("throne.gates"), Palette.TEXT)
	box.get_parent().name = "Gates"
	note(S.t("throne.gates_about", [Look.percent(int(Thrones.rules().get("gate_bp", 0)))]), Palette.MUTED, box)
	var row := GridContainer.new()
	row.columns = 2
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	box.add_child(row)
	for g: Dictionary in Thrones.gates(t):
		var id: String = g["id"]
		var color: Color = {"ours": Palette.CLAN, "theirs": Palette.RIVAL}.get(g["whose"], Palette.HIVE)
		var there: Button = Look.button({"ours": S.t("throne.gate_yours" if g["yours"] else "throne.our_guild"), "theirs": g["name"]}.get(g["whose"], S.t("throne.gate_chorus")), func() -> void: shell.show_site(id), color)
		there.name = "Gate_" + id
		there.icon = Plan.icon("gate")
		there.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		there.clip_text = true
		row.add_child(there)
		if g["yours"] and int(g["leaves_at"]) > EmpireRun.now():
			var stays: Label = note("", Palette.EYE, box)
			live(func() -> void: stays.text = Garrison.words(id, int(g["leaves_at"])))


func _voice(t: Dictionary) -> void:
	var color: Color = Thrones.COLORS[t["id"]]
	var box: VBoxContainer = _card(S.t("throne.voice"), color)
	box.get_parent().name = "Voice"
	note(S.t("throne.voice_about"), Palette.MUTED, box)
	for line: String in Thrones.voice_lines(t):
		box.add_child(Look.label(line, 26))
	if int(t.get("voice_bp", 10000)) < 10000:
		note(S.t("throne.faded", [Look.percent(int(t["voice_bp"]))]), Palette.RIVAL, box)


## Which throne the guild fights for, and at what hour.
func _choice(both: Array) -> void:
	var box: VBoxContainer = _card(S.t("throne.choice"), Palette.CLAN)
	box.get_parent().name = "Choice"
	note(S.t("throne.pick_about"), Palette.MUTED, box)
	var row: HBoxContainer = Look.row(8)
	box.add_child(row)
	var picked: String = ""
	for t: Dictionary in both:
		if t.get("picked", false):
			picked = t["id"]
	for id: String in both.map(func(t: Dictionary) -> String: return str(t["id"])) + [""]:
		var pick: Button = Look.button(Thrones.title(id) if not id.is_empty() else S.t("throne.pick_none"), func() -> void:
			order("pick_war", [id], S.t("throne.picked", [Thrones.title(id)]) if not id.is_empty() else S.t("throne.picked_none")), Palette.CLAN if id == picked else Palette.MUTED)
		pick.name = "PickWar_" + (id if not id.is_empty() else "none")
		pick.disabled = id == picked
		if id == picked:
			pick.add_theme_color_override("font_disabled_color", Palette.TEXT)
			pick.add_theme_stylebox_override("disabled", Look.box(Color(Palette.CLAN, 0.35), 14, Palette.CLAN, 2))
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(pick)
	note(S.t("throne.hour_about"), Palette.MUTED, box)
	var hours: HBoxContainer = Look.row(8)
	box.add_child(hours)
	var opens: int = int(both[0]["opens_at"])
	var hour: int = posmod(opens, 86400) / 3600
	for by: int in [-1, 1]:
		var move: Button = Look.button("−" if by < 0 else "+", func() -> void: order("set_war_hour", [posmod(hour + by, 24)]), Palette.CLAN)
		move.name = "HourBack" if by < 0 else "HourOn"
		move.custom_minimum_size.x = 120
		if by > 0:
			var at: Label = Look.label(S.t("throne.hour", [hour_of(opens), hour_of(opens + int(both[0]["closes_at"]) - int(both[0]["opens_at"]))]), 28)
			at.name = "WarHour"
			at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			at.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hours.add_child(at)
		hours.add_child(move)


## "20:30" on this phone's clock.
static func hour_of(unix: int) -> String:
	return Clock.at(unix, unix)


func _card(head: String, color: Color) -> VBoxContainer:
	var card: PanelContainer = Look.card(Color(color, 0.07), Color(color, 0.4))
	add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	if not head.is_empty():
		box.add_child(Look.label(head, 24, color))
	return box
