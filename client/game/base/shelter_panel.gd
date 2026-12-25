extends RefCounted
## The Deep Shelter's part of its building sheet: how much it holds and who is in it,
## and what those inside do when a raid comes. Hide or sally is one choice for all of
## them, so each card says what it gives and what it costs.

const S := preload("res://game/strings.gd")
const Look := preload("res://game/base/look.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")


static func show(panel: Control) -> void:
	var e: RefCounted = panel.empire()
	var room: Dictionary = e.shelter_room()
	if str(room.get("blocked", "locked")) != "":
		return  # closed, or still being built
	var card: PanelContainer = Look.card()
	card.name = "Room"
	panel.add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	box.add_child(Look.label(S.t("shelter.room", [int(room["supply"]), int(room["limit"])]), 24, Palette.YOU))
	var bar: ProgressBar = Look.bar(Palette.YOU)
	bar.value = clampf(float(room["supply"]) / maxf(1.0, float(room["limit"])), 0.0, 1.0)
	box.add_child(bar)
	panel.note(S.t("shelter.share", [int(room["share_bp"]) / 100]), Palette.MUTED, box)
	if int(room["counts_as"]) < e.nexus():
		panel.note(S.t("shelter.behind", [e.nexus()]), Palette.RIVAL, box).name = "Behind"
	_doors(panel, room, box)
	panel.heading(S.t("shelter.stance.title"))
	var delay: int = e._c["shelter"]["stance_delay_s"]
	var next: String = room["stance_next"]
	if not next.is_empty():
		var going: PanelContainer = Look.card(Color(Palette.HEAT, 0.14), Palette.HEAT)
		going.name = "Changing"
		panel.add_child(going)
		var column: VBoxContainer = Look.column(8)
		going.add_child(column)
		column.add_child(Look.label(S.t("shelter.changing", [S.t("shelter.stance." + next)]), 24, Palette.HEAT))
		panel.progress(int(room["stance_changes_at"]), delay, Palette.HEAT, column)
	for stance: String in room["stances"]:
		_stance(panel, room, stance, delay)
	panel.note(S.t("shelter.stance.about", [Clock.short(delay)]))
	panel.note(S.t("shelter.scout"))


## Who is inside, and the ways in and out.
static func _doors(panel: Control, room: Dictionary, box: VBoxContainer) -> void:
	var troops: Dictionary = panel.empire().troops()
	var hidden: Dictionary = {}
	var home: Dictionary = {}
	for unit: String in troops:
		if int(troops[unit]["sheltered"]) > 0:
			hidden[unit] = int(troops[unit]["sheltered"])
		if int(troops[unit]["home"]) > 0:
			home[unit] = int(troops[unit]["home"])
	if int(room["supply"]) > int(room["limit"]):
		panel.note(S.t("shelter.over"), Palette.MUTED, box)
	var fit: Dictionary = panel.fitting(panel.empire(), home)
	var row: HBoxContainer = Look.row(12)
	if not hidden.is_empty():
		box.add_child(panel.units_strip(hidden))
		var out: Button = Look.button(S.t("shelter.out"), func() -> void: panel.order("unshelter", [], S.t("shelter.came_out")), Palette.MUTED)
		out.name = "Unshelter"
		row.add_child(out)
	var into: Button = Look.button(S.t("shelter.in"), func() -> void: panel.order("shelter", [fit], S.t("shelter.went_in")))
	into.name = "Shelter"
	into.disabled = fit.is_empty()
	row.add_child(into)
	for button in row.get_children():
		(button as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(row)


static func _stance(panel: Control, room: Dictionary, stance: String, delay: int) -> void:
	var on: bool = room["stance"] == stance
	var changing: bool = not str(room["stance_next"]).is_empty()
	var card: PanelContainer = Look.card(Color(Palette.EYE, 0.12) if on else Color(Palette.PANEL_2, 0.75), Palette.EYE if on else Color.TRANSPARENT)
	card.name = "Stance_" + stance
	panel.add_child(card)
	var row: HBoxContainer = Look.row(12)
	card.add_child(row)
	var words: VBoxContainer = Look.column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Look.label(S.t("shelter.stance." + stance), 24, Palette.EYE if on else Palette.TEXT))
	var gain: String = S.t("shelter.hide.gain")
	if stance == "sally":
		gain = S.t("shelter.sally.gain", [int(room["sally_round"])])
		if int(room["sally_attack_bp"]) > 0:
			gain = S.t("shelter.sally.harder", [int(room["sally_round"]), int(room["sally_attack_bp"]) / 100])
	words.add_child(Look.label(gain, 22, Palette.YOU, true))
	words.add_child(Look.label(S.t("shelter.%s.cost" % stance), 22, Palette.RIVAL, true))
	if on and not changing:
		row.add_child(Look.label(S.t("shelter.on"), 23, Palette.EYE))
		return
	if changing and not on:
		return  # it is on its way there
	var button: Button = Look.button(S.t("shelter.keep") if on else S.t("shelter.choose", [Clock.short(delay)]), func() -> void:
		panel.order("set_shelter_stance", [stance], S.t("shelter.kept" if on else "shelter.started", [S.t("shelter.stance." + stance)])), Palette.YOU)
	button.name = "Set_" + stance
	button.custom_minimum_size.x = 190
	row.add_child(button)


## What a scout's report of a base says of its shelter, or "".
static func scouted(known: Dictionary) -> String:
	if not known.has("shelter"):
		return ""
	return S.t("report.shelter", [int(known["shelter"]["level"]), int(known["shelter"]["limit"])])
