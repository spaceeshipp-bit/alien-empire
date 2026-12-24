extends "res://game/base/panel.gd"
## What's open out there: what it pays, how long it lasts, who else is after it, and what going costs. arg: the one to show first.

const Chances := preload("res://game/base/chances.gd")
const Threats := preload("res://game/base/threats.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")

var _shown: Array = []


func title() -> String:
	return S.t("chance.title")


## Whether something changed since this was built: one opened or closed, or someone set out for it.
func outdated() -> bool:
	return Chances.key(Chances.all()) != _shown


func build() -> void:
	var all: Array = Chances.all()
	_shown = Chances.key(all)
	if all.is_empty():
		note(S.t("chance.none"))
	var picked: Callable = func(c: Dictionary) -> bool: return str(c["id"]) == arg
	for c: Dictionary in all.filter(picked) + all.filter(func(c: Dictionary) -> bool: return not picked.call(c)):
		_chance(c)


func _chance(c: Dictionary) -> void:
	var card: PanelContainer = Look.card(Color(Chances.COLOR, 0.07), Color(Chances.COLOR, 0.4))
	card.name = "Card_" + str(c["id"])
	add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	var head: HBoxContainer = Look.row(12)
	box.add_child(head)
	head.add_child(Look.picture(Chances.icon(c), 56))
	var words: VBoxContainer = Look.column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(words)
	words.add_child(Look.label(Chances.title(c), 25))
	var when: Label = Look.label("", 21, Chances.COLOR)
	words.add_child(when)
	if int(c["level"]) > 0:
		head.add_child(Look.label(S.t("chance.where", [int(c["level"]), int(c["tiles"])]), 19, Palette.MUTED))
	live(func() -> void: when.text = Chances.clock(c))
	_who(c, box)
	var mine: Dictionary = c["mine"]
	if not mine.is_empty():
		_yours(c, mine, box)
		return
	var trip: Dictionary = Chances.trip(c)
	if not Look.words(trip["pays"]).is_empty():
		_fact("chance.pays", Look.price(trip["pays"]), box)
	if c["kind"] != "convoy":
		_fact("chance.whole", Look.price(c["pays"]), box)
	if not (trip["army"] as Dictionary).is_empty():
		_fact("chance.sends", BuildingPanel.units_strip(trip["army"], 46), box)
		if int(trip["seconds"]) > 0:
			note(S.t("chance.away", [Clock.short(int(trip["seconds"])), Clock.short(int(trip["away"]))]), Palette.TEXT, box)
	if c["kind"] == "convoy" and not (c["army"] as Dictionary).is_empty():
		_fact("chance.guards", BuildingPanel.units_strip(c["army"], 46, BuildingPanel.Art.RIVAL), box)
	var odds: int = int(trip["odds_bp"])
	if odds >= 0:
		note(S.t("chance.odds", [odds / 100]), Palette.TEXT if odds >= 10000 else Palette.RIVAL, box)
	elif c["kind"] != "convoy":
		note(S.t("chance.unscouted"), Palette.MUTED, box)
	if c["kind"] == "convoy" and int(empire().status()["protected_until"]) > 0:
		note(S.t("chance.protection"), Palette.RIVAL, box)
	var row: HBoxContainer = Look.row(10)
	box.add_child(row)
	var go: Button = _button("Go", S.t("answer.ambush" if c["kind"] == "convoy" else "chance.go"), "strike" if c["kind"] == "convoy" else "army", func() -> void:
		var now: Dictionary = Chances.trip(c)
		order("send", ["ambush" if c["kind"] == "convoy" else "attack", str(c["id"]), now["army"]], S.t("threat.sent", [Threats._count(now["army"]), Clock.short(int(now["seconds"]))])), row)
	if c["kind"] != "convoy":
		var look: Button = _button("Scout", S.t("chance.scout"), "map", func() -> void: order("send", ["scout", str(c["id"]), {}], S.t("chance.scouting")), row)
		look.disabled = not str(empire().preview("scout", str(c["id"]), {})["blocked"]).is_empty()
	if not Chances.dismissed.has(c["id"]):
		_button("Skip", S.t("chance.skip"), "letgo", func() -> void:
			Chances.dismissed[c["id"]] = true
			shell.changed(), row)
	var why: Label = note("", Palette.MUTED, box)
	live(func() -> void:
		var blocked: String = str(Chances.trip(c)["blocked"])
		go.disabled = not blocked.is_empty()
		why.visible = go.disabled
		why.text = S.t("reason." + blocked) if go.disabled else "")


func _who(c: Dictionary, box: Control) -> void:
	if c["kind"] == "convoy":
		note(S.t("chance.belongs", [Threats.owner_name(c["by"])]), Palette.TEXT, box)
		return
	if str(c["by"]) != EmpireRun.HOME:
		note(S.t("chance.chorus") if str(c["by"]).is_empty() else S.t("chance.held", [Threats.owner_name(c["by"])]), Palette.TEXT, box)
	var after: Array = c["after"].map(Threats.owner_name)
	note(S.t("chance.nobody") if after.is_empty() else S.t("chance.after", [", ".join(after)]), Palette.MUTED if after.is_empty() else Palette.RIVAL, box)


func _yours(c: Dictionary, mine: Dictionary, box: Control) -> void:
	if str(mine["phase"]) == "out":
		progress(int(mine["arrives"]), int(mine["arrives"]) - int(mine["departs"]), Palette.YOU, box)
	else:
		var holds: HBoxContainer = Look.row(6)
		_fact("chance.so_far", holds, box)
		live(func() -> void:
			for old: Node in holds.get_children():
				holds.remove_child(old)
				old.queue_free()
			for now: Dictionary in Chances.wrecks():
				if str(now["id"]) == str(c["id"]):
					holds.add_child(Look.price(now["stripped"])))
		_fact("chance.whole", Look.price(c["pays"]), box)
		note(S.t("chance.stay"), Palette.TEXT, box)
	var row: HBoxContainer = Look.row(10)
	box.add_child(row)
	_button("Bring", S.t("chance.leave" if str(mine["phase"]) == "busy" else "march.recall"), "recall", func() -> void: order("recall", [mine["id"]], S.t("march.recalled")), row)
	if str(mine["phase"]) == "busy":
		var help: Button = _button("Help", S.t("answer.reinforce"), "army", func() -> void:
			var sent: Dictionary = Threats.relief("reinforce", str(c["id"]))
			order("send", ["reinforce", str(c["id"]), sent["army"]], S.t("threat.sent", [Threats._count(sent["army"]), Clock.short(int(sent["seconds"]))])), row)
		live(func() -> void:
			var sent: Dictionary = Threats.relief("reinforce", str(c["id"]))
			help.disabled = sent.is_empty() or not str(sent["blocked"]).is_empty())


## A quiet word and what it's about, on one line.
func _fact(what: String, about: Control, box: Control) -> void:
	var row: HBoxContainer = Look.row(10)
	box.add_child(row)
	var word: Label = Look.label(S.t(what), 19, Palette.MUTED)
	word.custom_minimum_size.x = 150
	row.add_child(word)
	row.add_child(about)


func _button(id: String, text: String, picture: String, on_press: Callable, row: Control) -> Button:
	var out: Button = Look.button(text, on_press, Chances.COLOR if id in ["Go", "Help"] else Palette.MUTED, 70)
	out.name = id
	out.icon = Plan.icon(picture)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(out)
	return out
