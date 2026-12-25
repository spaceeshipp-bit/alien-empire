extends RefCounted
## The Veil Spire's part of its building sheet: the lie its veil tells, how long it
## holds, and who sees through it. Each veil shows what a scout would report of the
## troops at home right now, so the choice is made on the player's own numbers.

const S := preload("res://game/strings.gd")
const Look := preload("res://game/base/look.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")
const FULL := 10000


static func show(panel: Control) -> void:
	var v: Dictionary = panel.empire().veil()
	if str(v["blocked"]) != "":
		return  # closed, or still being built
	var up: String = v["kind"]
	var resting: bool = up.is_empty() and int(v["rests_until"]) > 0
	if not up.is_empty():
		var card: PanelContainer = Look.card(Color(Palette.EYE, 0.12), Palette.EYE)
		card.name = "Up"
		panel.add_child(card)
		var box: VBoxContainer = Look.column(8)
		card.add_child(box)
		box.add_child(Look.label(S.t("veil.up." + up), 24, Palette.EYE))
		panel.progress(int(v["ends"]), int(v["lasts_s"]), Palette.EYE, box)
		box.add_child(Look.label(shown(panel.empire(), int(v["shows"][up])), 22, Palette.TEXT, true))
		var down: Button = Look.button(S.t("veil.drop"), func() -> void: panel.order("drop_veil", [], S.t("veil.dropped")), Palette.MUTED)
		down.name = "Drop"
		box.add_child(down)
		panel.note(S.t("veil.drop.about", [Clock.short(int(v["rest_s"]))]), Palette.MUTED, box)
	elif resting:
		var card: PanelContainer = Look.card(Color(Palette.HEAT, 0.14), Palette.HEAT)
		card.name = "Resting"
		panel.add_child(card)
		var box: VBoxContainer = Look.column(8)
		card.add_child(box)
		box.add_child(Look.label(S.t("veil.resting"), 24, Palette.HEAT))
		panel.progress(int(v["rests_until"]), int(v["rest_s"]), Palette.HEAT, box)
		panel.note(S.t("veil.resting.about"), Palette.MUTED, box)
	if up.is_empty():
		panel.heading(S.t("veil.title"))
		for kind: String in v["kinds"]:
			_kind(panel, v, kind, resting)
		panel.note(S.t("veil.about", [Clock.short(int(v["lasts_s"])), Clock.short(int(v["rest_s"]))]))
	panel.note(S.t("veil.seen_through", [int(v["seen_through_from_tower"])]), Palette.RIVAL).name = "SeenThrough"
	panel.note(S.t("veil.only_counts"))


static func _kind(panel: Control, v: Dictionary, kind: String, resting: bool) -> void:
	var card: PanelContainer = Look.card()
	card.name = "Veil_" + kind
	panel.add_child(card)
	var row: HBoxContainer = Look.row(12)
	card.add_child(row)
	var words: VBoxContainer = Look.column(4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Look.label(S.t("veil.kind." + kind), 24))
	words.add_child(Look.label(S.t("veil.for." + kind), 22, Palette.MUTED, true))
	words.add_child(Look.label(shown(panel.empire(), int(v["shows"][kind])), 22, Palette.YOU, true))
	words.add_child(Look.price({"glass": int(v["glass"])}, panel.empire().resources()))
	var button: Button = Look.button(S.t("veil.raise"), func() -> void: panel.order("raise_veil", [kind], S.t("veil.raised." + kind)), Palette.YOU)
	button.name = "Raise_" + kind
	button.custom_minimum_size.x = 150
	button.disabled = resting
	row.add_child(button)


## "Trooper Squad: scouts count 130, you have 100 at home.", for the largest group at home.
static func shown(e: RefCounted, bp: int) -> String:
	var most: String = ""
	var troops: Dictionary = e.troops()
	for unit: String in troops:
		if int(troops[unit]["home"]) > 0 and (most.is_empty() or int(troops[unit]["home"]) > int(troops[most]["home"])):
			most = unit
	if most.is_empty():
		return S.t("veil.shows.none", [absi(bp - FULL) / 100]) if bp > FULL else S.t("veil.shows.none.fewer", [absi(bp - FULL) / 100])
	var home: int = troops[most]["home"]
	return S.t("veil.shows", [S.t("unit." + most), maxi(home * bp / FULL, 1), home])


## What a scout's report says when it saw through a veil, or "".
static func scouted(known: Dictionary) -> String:
	return S.t("report.veiled") if bool(known.get("veiled", false)) else ""
