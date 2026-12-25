extends RefCounted
## The Salvage Yard's part of its building sheet: the debris in it, what it is made
## into, what still lies out on the map and for how long, and how far the Fallen Ship is.

const S := preload("res://game/strings.gd")
const Look := preload("res://game/base/look.gd")
const Clock := preload("res://game/base/clock.gd")
const Plan := preload("res://game/base/plan.gd")
const EmpireRun := preload("res://game/empire_run.gd")
const Palette := preload("res://art/palette.gd")


static func show(panel: Control) -> void:
	var s: Dictionary = panel.empire().salvage()
	if str(s["blocked"]) != "":
		return  # closed, or still being built
	var card: PanelContainer = Look.card()
	card.name = "Debris"
	panel.add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	var held: Label = Look.label("", 24, Palette.YOU)
	box.add_child(held)
	var bar: ProgressBar = Look.bar(Palette.HEAT)
	box.add_child(bar)
	var part: Label = panel.note("", Palette.MUTED, box)
	panel.note(S.t("salvage.rate", [Clock.number(int(s["rate_per_hour"]))]), Palette.TEXT, box)
	var idle: Label = panel.note("", Palette.RIVAL, box)
	idle.name = "Idle"
	panel.live(func() -> void:
		var now: Dictionary = panel.empire().salvage()
		if str(now["blocked"]) != "":
			return
		held.text = S.t("salvage.held", [Clock.number(int(now["debris"])), Clock.number(int(now["store"]))])
		bar.value = clampf(float(now["debris"]) / maxf(1.0, float(now["store"])), 0.0, 1.0)
		part.text = S.t("salvage.chorus", [Clock.number(int(now["chorus"]))])
		part.visible = int(now["chorus"]) > 0
		idle.text = S.t("salvage.empty") if int(now["debris"]) == 0 else S.t("salvage.no_chorus")
		idle.visible = int(now["debris"]) == 0 or (now["output"] == "glass" and int(now["chorus"]) == 0))
	panel.heading(S.t("salvage.output.title"))
	for output: String in s["outputs"]:
		_output(panel, s, output)
	panel.note(S.t("salvage.output.about"))
	_field(panel, s["field"])
	_ship(panel, s["ship"])
	panel.note(S.t("salvage.scout"))


static func _output(panel: Control, s: Dictionary, output: String) -> void:
	var on: bool = s["output"] == output
	var card: PanelContainer = Look.card(Color(Palette.EYE, 0.12) if on else Color(Palette.PANEL_2, 0.75), Palette.EYE if on else Color.TRANSPARENT)
	card.name = "Output_" + output
	panel.add_child(card)
	var row: HBoxContainer = Look.row(12)
	card.add_child(row)
	row.add_child(Look.picture(Plan.icon("alloy" if output == "resources" else "glass"), 56))
	var words: VBoxContainer = Look.column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Look.label(S.t("salvage.output." + output), 24, Palette.EYE if on else Palette.TEXT))
	words.add_child(Look.label(S.t("salvage.gives.resources") if output == "resources" else S.t("salvage.gives.glass", [Clock.number(int(s["glass_each"]))]), 22, Palette.MUTED, true))
	if on:
		row.add_child(Look.label(S.t("salvage.on"), 23, Palette.EYE))
		return
	var button: Button = Look.button(S.t("salvage.choose"), func() -> void:
		panel.order("set_salvage", [output], S.t("salvage.started", [S.t("salvage.output." + output)])), Palette.YOU)
	button.name = "Make_" + output
	button.custom_minimum_size.x = 150
	row.add_child(button)


static func _field(panel: Control, field: Array) -> void:
	if field.is_empty():
		return
	panel.heading(S.t("salvage.field.title"))
	for spot: Dictionary in field:
		var ends: int = int(spot["taken_at"]) if int(spot["taken_at"]) > 0 else int(spot["ends"])
		var taken: bool = int(spot["taken_at"]) > 0
		var card: PanelContainer = Look.card()
		card.name = "Field_%d_%d" % [int(spot["x"]), int(spot["y"])]
		panel.add_child(card)
		var box: VBoxContainer = Look.column(2)
		card.add_child(box)
		box.add_child(Look.label(S.t("salvage.field", [Clock.number(int(spot["debris"])), int(spot["x"]), int(spot["y"])]), 23))
		var left: Label = Look.label("", 22, Palette.RIVAL if taken else Palette.MUTED, true)
		box.add_child(left)
		panel.live(func() -> void: left.text = S.t("salvage.field.taken" if taken else "salvage.field.ends", [Clock.short(maxi(0, ends - EmpireRun.now()))]))
	panel.note(S.t("salvage.field.about"))


static func _ship(panel: Control, ship: Dictionary) -> void:
	panel.heading(S.t("salvage.ship.title"))
	var card: PanelContainer = Look.card()
	card.name = "Ship"
	panel.add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	if ship["done"]:
		box.add_child(Look.label(S.t("salvage.ship.done"), 23, Palette.EYE, true))
		return
	for part: Dictionary in ship["parts"]:
		var row: HBoxContainer = Look.row(12)
		box.add_child(row)
		row.add_child(Look.picture(Plan.icon(part["piece"]), 44))
		var column: VBoxContainer = Look.column(4)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		column.add_child(Look.label(S.t("salvage.ship.part." + str(part["piece"]), [mini(int(part["have"]), int(part["need"])), int(part["need"])]), 22))
		var bar: ProgressBar = Look.bar(Palette.EYE)
		bar.value = clampf(float(part["have"]) / maxf(1.0, float(part["need"])), 0.0, 1.0)
		column.add_child(bar)
	panel.note(S.t("salvage.ship.about"), Palette.MUTED, box)


## What a scout's report of a base says of its Yard, or "".
static func scouted(known: Dictionary) -> String:
	if not known.has("salvage"):
		return ""
	var yard: Dictionary = known["salvage"]
	return S.t("report.salvage" if int(yard["debris"]) > 0 else "report.salvage.empty", [int(yard["level"]), Clock.number(int(yard["debris"]))])
