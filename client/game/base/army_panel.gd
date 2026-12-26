extends "res://game/base/panel.gd"
## All your troops: at home, away, wounded, in the shelter; and every march with its recall.

const Chances := preload("res://game/base/chances.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")
const Rank := preload("res://game/base/rank.gd")
const HeroPortrait := preload("res://game/hero_portrait.gd")

var _how: bool = false  # the rules of the ranks are open


func title() -> String:
	return S.t("army.title")


func build() -> void:
	var troops: Dictionary = empire().troops()
	var status: Dictionary = empire().status()
	note(S.t("army.limit", [int(status["army_supply"]), int(status["army_limit"])]))
	_veterans()
	_heroes()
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
		row.add_child(UnitPortrait.make(unit, 72))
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
	if empire().status().get("war_truce", false):
		note(S.t("throne.truce"), Palette.CLAN).name = "Truce"
	for m: Dictionary in marches:
		_march(m)
	BuildingPanel.shelter_card(self, self)


## Veteran rank: what it gives, how far the next is and what earns it.
func _veterans() -> void:
	var now: Dictionary = empire().veteran()
	var rank: int = now["rank"]
	var card: PanelContainer = Look.card(Color(Palette.PANEL_2, 0.75), Color(Rank.color_of(rank), 0.6))
	card.name = "Veterans"
	add_child(card)
	var box: VBoxContainer = Look.column(10)
	card.add_child(box)
	var head: HBoxContainer = Look.row(16)
	box.add_child(head)
	head.add_child(Rank.badge(rank, 92))
	var words: VBoxContainer = Look.column(4)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(words)
	words.add_child(Look.label(S.t("rank.title", [rank]) if rank > 0 else S.t("rank.title_none"), 28, Rank.color_of(rank).lightened(0.35)))
	note(S.t("rank.gives", [Rank.percent(rank)]) if rank > 0 else S.t("rank.each", [Rank.percent(1)]), Palette.TEXT, words)
	if not str(now["blocked"]).is_empty():
		note(S.t("rank.closed", [int(now["from_nexus"])]), Palette.RIVAL, box)
		return
	Rank.progress(now, box)
	if int(now["next_cost"]) > 0:
		note(S.t("rank.next_win", [int(now["win_pays"])]), Palette.EYE, box)
	if _how:
		var rules: Dictionary = EmpireRun.rules()["honors"]
		var lines := PackedStringArray([S.t("rank.rule.worthy", [int(rules["worthy_bp"]) / 100, int(rules["levels_below"])]),
			S.t("rank.rule.army", [ceili(float(empire().supply_limit(empire().nexus())) * int(rules["army_min_bp"]) / 10000)])])
		if int(now["pays_less_after"]) > 0:
			lines.append(S.t("rank.rule.less" if int(now["pays_less_after"]) > 1 else "rank.rule.less_one", [int(now["pays_less_after"]), Clock.at(int(now["day_ends"]), EmpireRun.now())]))
		else:
			lines.append(S.t("rank.rule.least", [Clock.at(int(now["day_ends"]), EmpireRun.now())]))
		lines.append(S.t("rank.rule.loss", [int(now["loss_costs"])]) + (" " + S.t("rank.rule.floor", [int(now["season_floor"])]) if int(now["season_floor"]) > 0 else ""))
		lines.append(S.t("rank.rule.none"))
		for text: String in lines:
			note("•  " + text, Palette.TEXT, box)
	var ends: Label = note("", Palette.MUTED, box)
	var keeps: String = S.t("rank.keeps", [int(now["season_keeps"])]) if rank > 0 else ""
	live(func() -> void: ends.text = (S.t("rank.season", [Clock.short(int(now["season_ends"]) - EmpireRun.now())]) + " " + keeps).strip_edges())
	var how: Button = Look.button(S.t("rank.how_less" if _how else "rank.how"), func() -> void:
		_how = not _how
		rebuild(), Palette.MUTED)
	how.name = "HowRanksWork"
	box.add_child(how)


## Who can lead them, and the way to all of them.
func _heroes() -> void:
	var all: Array = empire().heroes()
	var mine: Array = all.filter(func(c: Dictionary) -> bool: return not c["locked"])
	var out: Button = Look.button("", func() -> void: shell.open("heroes"), Palette.YOU, 124)
	out.name = "Heroes"
	add_child(out)
	var row: HBoxContainer = Look.row(10)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(row)
	var words: VBoxContainer = Look.column(2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(Look.label(S.t("heroes.title"), 25))
	words.add_child(Look.label(S.t("heroes.count", [mine.size(), all.size()]), 22, Palette.MUTED))
	for c: Dictionary in mine.slice(0, 5):
		row.add_child(HeroPortrait.make(c["id"], 92))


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
