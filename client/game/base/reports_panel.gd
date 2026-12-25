extends "res://game/base/panel.gd"
## What happened: battles and why they went the way they did, scouting, and who
## scouted you. arg: a report's id, to open that one.

const Threats := preload("res://game/base/threats.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")
const Swarm := preload("res://game/base/swarm.gd")
const Raids := preload("res://game/base/raids.gd")
const Advice := preload("res://game/base/advice.gd")
const Thrones := preload("res://game/base/thrones.gd")
const Moment := preload("res://game/base/throne_moment.gd")
const Rank := preload("res://game/base/rank.gd")
const FILTERS := ["all", "battles", "scouting"]
const ICONS := {"battle": "army", "scout": "map", "scouted_by": "alert", "gather": "alloy", "war": "throne"}

var _filter: String = "all"


func title() -> String:
	return S.t("reports.title")


func build() -> void:
	if not arg.is_empty():
		for r: Dictionary in empire().reports():
			if str(r["id"]) == arg:
				_open(r)
				return
		arg = ""
	var tabs: HBoxContainer = Look.row(8)
	add_child(tabs)
	for f: String in FILTERS:
		var tab: Button = Look.button(S.t("reports." + f), func() -> void:
			_filter = f
			rebuild(), Palette.YOU if f == _filter else Palette.MUTED, 60)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
	var shown: Array = empire().reports().filter(func(r: Dictionary) -> bool:
		return _filter == "all" or (str(r["kind"]) in ["battle", "war"]) == (_filter == "battles"))
	if shown.is_empty():
		note(S.t("reports.none"))
	for r: Dictionary in shown.slice(0, 40):
		_line(r)


## "Won at Ashfall", "Ashfall raided you", "Scouted Vantage"
static func headline(r: Dictionary) -> String:
	var key: String = "report." + str(r["kind"])
	if str(r["kind"]) == "war":
		return _war_headline(r)
	if str(r["kind"]) == "battle":
		if Swarm.is_one(r):
			return S.t("report.swarm.won" if r["won"] else "report.swarm.lost")
		if str(r["site_kind"]) == "citadel":
			return S.t("report.siege" if r["attacking"] else "report.siege.held", [Thrones.title(str(r["site"]))])
		if not r["attacking"] and not r["won"] and str(r["site_kind"]) in ["camp", "deposit", "gate", "wreck"]:
			return S.t("report.battle.%s_lost" % r["site_kind"], [place_of(r)])
		if r["attacking"] and r["won"] and str(r["site_kind"]) == "wreck":
			return S.t("report.battle.wreck_won")
		if str(r["site_kind"]) == "march":
			key = "report.ambush"
		key += (".attack" if r["attacking"] else ".defend") + (".won" if r["won"] else ".lost")
	return S.t(key, [place_of(r)])


## Who it was with: the attacker when you were attacked, whoever was met on the way, else where it happened.
static func place_of(r: Dictionary) -> String:
	var by_name: bool = str(r["kind"]) == "battle" and (not r["attacking"] or str(r["site_kind"]) == "march")
	var given: String = str(r["them"]["name"]) if by_name else str(r.get("place", ""))
	return given if not given.is_empty() else S.t("site." + str(r.get("site_kind", "monster")))


static func color_of(r: Dictionary) -> Color:
	if str(r["kind"]) == "war":
		return Thrones.COLORS[r["site"]]
	if str(r["kind"]) == "battle":
		return Palette.YOU if r["won"] else Palette.DANGER
	return Palette.RIVAL if str(r["kind"]) == "scouted_by" else Palette.TEXT


func _line(r: Dictionary) -> void:
	var fresh: bool = not EmpireRun.has_read(r)
	var color: Color = color_of(r)
	var line: Button = Look.button("", func() -> void:
		if shell.locked():
			return
		arg = str(r["id"])
		shell.reopen(), color, 92)
	line.name = "Report_" + str(r["id"])
	line.add_theme_stylebox_override("normal", Look.box(Color(Palette.PANEL_2, 0.9 if fresh else 0.45), 14, Color(color, 0.8 if fresh else 0.2), 2))
	add_child(line)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	line.add_child(margin)
	var row: HBoxContainer = Look.row(14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	row.add_child(Look.picture(Plan.icon(ICONS.get(str(r["kind"]), "reports")), 42))
	var box: VBoxContainer = Look.column(2)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	box.add_child(Look.label(headline(r), 23, color))
	var when: Label = Look.label("", 19, Palette.MUTED)
	box.add_child(when)
	live(func() -> void: when.text = Clock.ago(int(r["at"]), EmpireRun.now()))
	if fresh:
		row.add_child(Look.label(S.t("reports.new"), 19, Palette.EYE))


func _open(r: Dictionary) -> void:
	EmpireRun.mark_read(r)
	var back: Button = Look.button(S.t("reports.back"), func() -> void:
		arg = ""
		shell.reopen(), Palette.MUTED, 60)
	back.name = "Back"
	add_child(back)
	add_child(Look.label(headline(r), 30, color_of(r), true))
	note(Clock.at(int(r["at"]), EmpireRun.now()))
	match str(r["kind"]):
		"battle":
			_battle(r)
		"war":
			_war(r)
		"scout":
			_scouted(r["known"])
			_act(r)
		"scouted_by":
			note(S.t("report.scouted_by.about"), Palette.TEXT)
			_act(r)
		"gather":
			note(S.t("report.gather.about", [Look.words(r["stored"])]), Palette.TEXT)


static func _war_headline(r: Dictionary) -> String:
	var throne: String = Thrones.title(str(r["site"]))
	var ruler: String = str(r["ruler"])
	var taken: bool = ruler != str(r["from"])
	if ruler == Thrones.OURS:
		return S.t("report.war.won" if taken else "report.war.kept", [throne])
	if str(r["from"]) == Thrones.OURS:
		return S.t("report.war.lost", [throne, str(r["ruler_name"])])
	if ruler.is_empty():
		return S.t("report.war.nobody", [throne])
	return S.t("report.war.taken" if taken else "report.war.stayed", [throne, str(r["ruler_name"])])


## A whole war: who broke how much of the wall, what you did, and what it paid.
func _war(r: Dictionary) -> void:
	var card: PanelContainer = Look.card(Color(Palette.YOU, 0.08), Color(Palette.YOU, 0.4))
	add_child(card)
	var box: VBoxContainer = Look.column(6)
	card.add_child(box)
	box.add_child(Look.label(S.t("throne.points", [int(r["points"])]), 25, Palette.YOU))
	if int(r.get("yours", 0)) > 0:
		note(S.t("report.war.yours", [Clock.number(int(r["yours"]))]), Palette.TEXT, box)
	var paid: String = Thrones.spoils_words(r.get("reward", {}), int(r.get("speedup_s", 0)))
	note(S.t("report.earned", [paid]) if not paid.is_empty() else S.t("report.war.unpaid"), Palette.CLAN if not paid.is_empty() else Palette.MUTED, box)
	var sides: Array = (r["sides"] as Array).filter(func(side: Dictionary) -> bool: return int(side["damage"]) > 0)
	sides.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["damage"]) > int(b["damage"]))
	if not sides.is_empty():
		heading(S.t("throne.sides"))
	for side: Dictionary in sides:
		var row: HBoxContainer = Look.row(10)
		add_child(row)
		row.add_child(Look.label(Thrones.side_name(side["guild"], side["name"]), 23, Palette.CLAN if str(side["guild"]) == Thrones.OURS else Palette.RIVAL))
		row.add_child(Look.spacer())
		row.add_child(Look.label(S.t("throne.damage", [Clock.number(int(side["damage"]))]), 23))
	_to_throne(str(r["site"]))


func _to_throne(id: String) -> void:
	var go: Button = Look.button(S.t("moment.see"), func() -> void: shell.open("thrones", id), Thrones.COLORS[id])
	go.name = "SeeThrone"
	add_child(go)


func _battle(r: Dictionary) -> void:
	if str(r["site_kind"]) == "citadel":
		note(S.t("report.siege.rounds" if r["attacking"] else "report.siege.rounds_held", [int(r["rounds"]), Clock.number(int(r["wall_broken"]))]), Palette.TEXT)
	if str(r["site_kind"]) != "citadel" or r.has("own"):
		_toll(r)
	_honors(r)
	if Swarm.is_one(r) and not r["won"]:
		note(S.t("report.swarm.cost"), Palette.TEXT)
	# The reasons first: they are what a player can do better next time.
	if not (r["why"] as Array).is_empty():
		var card: PanelContainer = Look.card(Color(color_of(r), 0.10), Color(color_of(r), 0.45))
		add_child(card)
		var box: VBoxContainer = Look.column(8)
		card.add_child(box)
		box.add_child(Look.label(S.t("report.why_won" if r["won"] else "report.why_lost"), 23, color_of(r)))
		for w: Dictionary in r["why"]:
			note("•  " + reason_text(w), Palette.TEXT, box)
	var step: Dictionary = Advice.after(empire(), r)
	if not step.is_empty():
		add_child(Advice.card(shell, step))
	_strike_back(r)
	for side: String in ["you", "them"]:
		_side(S.t("report.side." + ("line" if side == "you" and str(r["site_kind"]) == "citadel" else side)), r["sides"].get(side, {}), side == "them")
	_act(r)


## What the fight did for the veteran rank, how far the next one is now, and whose rank helped.
func _honors(r: Dictionary) -> void:
	var now: Dictionary = empire().veteran()
	var ranks: Dictionary = r.get("ranks", {})
	var honors: int = int(r.get("honors", 0))
	var said: Array = Rank.against(int(ranks.get("you", 0)), int(ranks["them"]), true) if int(ranks.get("them", 0)) > 0 else []
	if honors != 0:
		var color: Color = Palette.EYE if honors > 0 else Palette.DANGER
		var card: PanelContainer = Look.card(Color(color, 0.10), Color(color, 0.5))
		card.name = "Honors"
		add_child(card)
		var row: HBoxContainer = Look.row(16)
		card.add_child(row)
		row.add_child(Rank.badge(int(now["rank"]), 78))
		var box: VBoxContainer = Look.column(6)
		row.add_child(box)
		box.add_child(Look.label(Rank.earned(honors), 28, color))
		Rank.progress(now, box)
	elif r["attacking"] and int(ranks.get("them", 0)) > 0 and str(now["blocked"]).is_empty() and str(r["site_kind"]) != "citadel":
		note(S.t("rank.unpaid"))
	if not said.is_empty():
		var line: Control = Rank.line(int(ranks["them"]), said[0], said[1])
		line.name = "Ranks"
		add_child(line)


## {"dead", "hurt"}: units only, since towers rebuild themselves.
static func toll(r: Dictionary) -> Dictionary:
	if r.has("own"):  # a siege: its rows are the whole guild's
		return {"dead": Advice.count(r["own"]["lost"]), "hurt": Advice.count(r["own"]["wounded"])}
	var dead: int = 0
	var hurt: int = 0
	for id: String in r["sides"]["you"]:
		if S.has("unit." + id):
			var stack: Dictionary = r["sides"]["you"][id]
			hurt += int(stack["wounded"])
			dead += maxi(0, int(stack["lost"]) - int(stack["wounded"]))
	if r["attacking"]:  # who found no bed was among the wounded until the army came home
		dead += Advice.count(r.get("no_bed", {}))
		hurt -= Advice.count(r.get("no_bed", {}))
	return {"dead": dead, "hurt": hurt}


## What it cost, in numbers, before anything else.
func _toll(r: Dictionary) -> void:
	var cost: Dictionary = toll(r)
	var dead: int = cost["dead"]
	var hurt: int = cost["hurt"]
	var row: HBoxContainer = Look.row(10)
	add_child(row)
	var no_bed: int = Advice.count(r.get("no_bed", {}))
	var taken: int = 0
	for id: String in r["loot"]:
		taken += int(r["loot"][id])
	var gained: bool = r["attacking"] or Swarm.is_one(r)
	for cell: Array in [["report.dead", dead, Palette.DANGER], ["report.hurt", hurt, Palette.RIVAL], [("report.earned.short" if Swarm.is_one(r) else "report.looted") if gained else "report.taken", taken, Palette.CLAN if gained else Palette.DANGER]]:
		if r.has("own") and str(cell[0]) not in ["report.dead", "report.hurt"]:
			continue  # nobody loots a citadel
		var card: PanelContainer = Look.card()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(card)
		var box: VBoxContainer = Look.column(0)
		card.add_child(box)
		var number: Label = Look.label(Clock.number(cell[1]), 34, cell[2] if int(cell[1]) > 0 else Palette.MUTED)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(number)
		var what: Label = Look.label(S.t(cell[0]), 18, Palette.MUTED)
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(what)
	if no_bed > 0:
		note(S.t("report.no_bed", [no_bed]), Palette.DANGER)
	var words: String = Look.words(r["loot"])
	if not words.is_empty():
		note(S.t("report.earned" if gained and Swarm.is_one(r) else ("report.loot" if gained else "report.robbed"), [words]), Palette.CLAN if gained else Palette.DANGER)
	if int(r.get("speedup_s", 0)) > 0:
		note(S.t("report.speedup", [Clock.short(int(r["speedup_s"]))]), Palette.EYE)
	var lying: String = Look.words(r.get("loot_waiting", {}))
	if not gained and not lying.is_empty():
		note(S.t("report.uncollected", [lying]), Palette.RIVAL)
	if r["overrun"] and not r["attacking"]:
		note(S.t("report.overrun", [str(r["them"]["name"])]), Palette.DANGER)
	elif not r["attacking"] and str(r["site_kind"]) == "camp" and not r["won"]:
		note(S.t("report.camp_taken", [str(r["them"]["name"]), int(EmpireRun.rules()["march"]["camp_s"]) / 3600]), Palette.DANGER)
	elif not r["attacking"] and str(r["site_kind"]) == "home" and not r["won"] and r.has("integrity"):
		note(S.t("report.integrity", [int(r["integrity"])]), Palette.DANGER)
	if Raids.rests_after(r):
		_said("Rest", Raids.rest, Palette.CLAN)
	if Raids.raid(r):
		_said("RaidSize", Raids.size, Palette.TEXT)


## The way back at whoever did it, or why there's none now.
func _strike_back(r: Dictionary) -> void:
	var site: String = str(r["them"]["site"])
	if r["attacking"] or site.is_empty() or site == "home":
		return
	var button: Button = Look.button(S.t("report.revenge", [str(r["them"]["name"])]), func() -> void: shell.show_site(site), Palette.DANGER)
	button.name = "Revenge"
	button.icon = Plan.icon("strike")
	add_child(button)
	var why: String = str(empire().preview("attack", site, {})["blocked"])
	if not why.is_empty() and why != "empty_army":
		button.disabled = true
		note(S.t("reason." + why), Palette.RIVAL)


## A reason with its unit, tower and resource ids turned into names.
static func reason_text(w: Dictionary) -> String:
	var args: Array = []
	for a: Variant in w.get("args", []):
		var text: String = str(a)
		if typeof(a) == TYPE_FLOAT:
			text = str(int(a))
		for kind: String in ["unit.%s", "tower.%s", "enemy.%s", "class.%s", "boost.%s"]:
			if S.has(kind % text):
				text = S.t((kind + ".short") % text if S.has((kind + ".short") % text) else kind % text)
				break
		args.append(text)
	return S.t("why." + str(w["key"]), args)


func _side(name_text: String, stacks: Dictionary, rival: bool) -> void:
	heading(name_text)
	var any: bool = false
	for id: String in stacks:
		var stack: Dictionary = stacks[id]
		if int(stack.get("sent", 0)) <= 0:
			continue
		any = true
		var row: HBoxContainer = Look.row(12)
		add_child(row)
		if S.has("unit." + id):
			row.add_child(UnitPortrait.make(id, 48, "rival" if rival else "yours"))
			row.add_child(Look.label(S.t("unit.%s.short" % id), 21))
		else:
			if S.has("enemy." + id):
				row.add_child(BuildingPanel.who(id, 48))
			row.add_child(Look.label(_other_name(id), 21))
		row.add_child(Look.spacer())
		row.add_child(Look.label("×%d" % int(stack["sent"]), 22))
		var lost := PackedStringArray()
		var gone: int = int(stack.get("lost", 0)) - int(stack.get("wounded", 0))
		if gone > 0:
			lost.append(S.t("report.lost", [gone]))
		if int(stack.get("wounded", 0)) > 0:
			lost.append(S.t("report.wounded", [int(stack["wounded"])]))
		var losses: Label = Look.label(" · ".join(lost) if not lost.is_empty() else S.t("report.unhurt"), 20, Palette.RIVAL if not lost.is_empty() else Palette.MUTED)
		losses.custom_minimum_size.x = 210
		losses.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(losses)
	if not any:
		note(S.t("report.nobody"))


static func _other_name(id: String) -> String:
	for kind: String in ["tower.", "enemy.", "stack."]:
		if S.has(kind + id):
			return S.t(kind + id)
	return id


func _scouted(known: Dictionary) -> void:
	if known.is_empty():
		note(S.t("report.scout.empty"))
		return
	if int(known.get("rank", 0)) > 0:
		var said: Array = Rank.against(int(empire().veteran()["rank"]), int(known["rank"]))
		var line: Control = Rank.line(int(known["rank"]), said[0], said[1])
		line.name = "Ranks"
		add_child(line)
	heading(S.t("report.army"))
	if (known.get("army", {}) as Dictionary).is_empty():
		note(S.t("report.nobody"))
	else:
		add_child(BuildingPanel.units_strip(known["army"], 58.0, BuildingPanel.Art.RIVAL))
	if known.has("holder"):  # whoever works it goes home with it, and can be met on the way
		heading(S.t("report.working", [Threats.owner_name(str(known["holder"]))]))
		if Look.words(known["load"]).is_empty():
			note(S.t("report.no_load"), Palette.TEXT)
		else:
			add_child(Look.price(known["load"], {}, 23))
		var leaves: int = int(known["leaves_at"])
		var when: Label = note("", Palette.TEXT)
		live(func() -> void: when.text = S.t("report.leaves", [Clock.short(leaves - EmpireRun.now()), Clock.at(leaves, EmpireRun.now())]) if leaves > EmpireRun.now() else S.t("report.left"))
		note(S.t("report.meet", [int(EmpireRun.rules()["fairness"]["gatherer_loss_max_bp"]) / 100]))
	var towers: Variant = known.get("towers", {})
	if typeof(towers) == TYPE_DICTIONARY and not (towers as Dictionary).is_empty():
		var parts := PackedStringArray()
		for id: String in towers:
			if int(towers[id]) > 0:
				parts.append("%d %s" % [int(towers[id]), _other_name(id)])
		heading(S.t("report.towers"))
		note(", ".join(parts), Palette.TEXT)
	for panel: GDScript in BuildingPanel.WINGS.values():
		var line: String = panel.scouted(known)
		if not line.is_empty():
			note(line, Palette.TEXT)
	if not (known.get("resources", {}) as Dictionary).is_empty():
		heading(S.t("report.stock"))
		add_child(Look.price(known["resources"], {}, 23))
	for boost: Variant in known.get("boosts", []):
		note(S.t("report.hears", [S.t("boost." + str(boost))]), Palette.HIVE)


## What to do next: go back there.
## The camp the winner set up where yours stood, while it's there, or "".
func _their_camp(r: Dictionary) -> String:
	if str(r["kind"]) != "battle" or str(r["site_kind"]) != "camp" or r["attacking"] or r["won"]:
		return ""
	for site: Dictionary in empire().world([int(r["x"]), int(r["y"]), 1, 1])["sites"]:
		if str(site["kind"]) == "camp" and str(site.get("owner", "")) == str(r["them"]["site"]):
			return str(site["id"])
	return ""


func _act(r: Dictionary) -> void:
	if str(r.get("site_kind", "")) == "citadel":
		_to_throne(str(r["site"]))
		return
	var theirs: String = _their_camp(r)
	if not theirs.is_empty():
		var go: Button = Look.button(S.t("report.drive_off"), func() -> void: shell.show_site(theirs), Palette.DANGER)
		go.name = "DriveOff"
		go.icon = Plan.icon("strike")
		add_child(go)
		return
	var site: String = str(r.get("site", ""))
	if site.is_empty() or site == "home" or empire().world()["sites"].all(func(s: Dictionary) -> bool: return str(s["id"]) != site):
		return  # a camp that was broken up is no longer on the map
	add_child(Look.button(S.t("report.show"), func() -> void: shell.show_site(site)))
