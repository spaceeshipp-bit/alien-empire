extends "res://game/base/panel.gd"
## All your troops: at home, away, wounded, in the shelter; and every march with its recall.

const Chances := preload("res://game/base/chances.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")


func title() -> String:
	return S.t("army.title")


func build() -> void:
	var troops: Dictionary = empire().troops()
	var status: Dictionary = empire().status()
	note(S.t("army.limit", [int(status["army_supply"]), int(status["army_limit"])]))
	var any: bool = false
	for unit: String in troops:
		var t: Dictionary = troops[unit]
		if int(t["home"]) + int(t["away"]) + int(t["wounded"]) + int(t["sheltered"]) + int(t["training"]) == 0:
			continue
		any = true
		var card: PanelContainer = Look.card()
		add_child(card)
		var row: HBoxContainer = Look.row(14)
		card.add_child(row)
		row.add_child(UnitPicture.make(unit, 72))
		var box: VBoxContainer = Look.column(4)
		row.add_child(box)
		box.add_child(Look.label(S.t("unit." + unit), 23))
		var parts := PackedStringArray()
		for where: String in ["home", "away", "wounded", "sheltered", "training"]:
			if int(t[where]) > 0:
				parts.append(S.t("army." + where, [int(t[where])]))
		note(" · ".join(parts), Palette.MUTED, box)
	if not any:
		note(S.t("army.none"))
	var chances: Array = Chances.all()
	if not chances.is_empty():
		heading(S.t("chance.title"))
	for c: Dictionary in chances:
		var id: String = c["id"]
		var line: Button = Chances.strip(c, func() -> void: shell.open("chances", id))
		live(line.get_meta("tick"))
		add_child(line)
	var marches: Array = shell.own_marches()
	heading(S.t("army.marches", [marches.size()]))
	var upkeep: int = int(empire().resources()["alloy"]["upkeep"])
	if upkeep > 0:
		note(S.t("stock.upkeep", [Clock.number(upkeep)]), Palette.RIVAL)
	if marches.is_empty():
		note(S.t("army.no_marches"))
	for m: Dictionary in marches:
		_march(m)
	BuildingPanel.shelter_card(self, self)


func _march(m: Dictionary) -> void:
	var card: PanelContainer = Look.card()
	add_child(card)
	var row: HBoxContainer = Look.row(12)
	card.add_child(row)
	var box: VBoxContainer = Look.column(6)
	row.add_child(box)
	var where: String = shell.site_name(str(m.get("to_site", "")), m["to"])
	box.add_child(Look.label(S.t("march.%s.%s" % [m["order"], m["phase"]], [where]), 22))
	if not (m["army"] as Dictionary).is_empty():
		box.add_child(BuildingPanel.units_strip(m["army"], 46))
	if int(m["arrives"]) > EmpireRun.now():
		progress(int(m["arrives"]), int(m["arrives"]) - int(m["departs"]), Palette.YOU, box)
	if str(m["phase"]) != "back":
		var id: String = str(m["id"])
		var button: Button = Look.button(S.t("march.recall"), func() -> void: order("recall", [m["id"]], S.t("march.recalled")), Palette.RIVAL, 64)
		button.name = "Recall_" + id
		row.add_child(button)
	_fortify(m, box)


## Alloy into a wall where they stand: it's for everyone there, until the place changes hands.
func _fortify(m: Dictionary, box: Control) -> void:
	if str(m["phase"]) != "busy" or not empire().has_method("fortify_cost"):
		return
	var wall: Dictionary = empire().fortify_cost(str(m["id"]))
	if str(wall["blocked"]) == "bad_target":
		return
	note(S.t("fortify.steps", [int(wall["steps"]), int(wall["most"])]), Palette.MUTED, box)
	if str(wall["blocked"]) == "max_level":
		return
	box.add_child(Look.price(wall["cost"], empire().resources(), 20))
	var build: Button = Look.button(S.t("fortify.build"), func() -> void: order("fortify", [m["id"]], S.t("fortify.built")), Palette.YOU)
	build.name = "Fortify_" + str(m["id"])
	build.disabled = not str(wall["blocked"]).is_empty()
	box.add_child(build)
