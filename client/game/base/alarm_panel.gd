extends "res://game/base/panel.gd"
## Everything on its way, most pressing first: who, what is at stake, when, how strong as far
## as the Watchtower can tell, and what can be done about each. arg: the threat to show first.

const Threats := preload("res://game/base/threats.gd")
const Swarm := preload("res://game/base/swarm.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")


var _shown: Array = []  # the ids, as built


func title() -> String:
	var all: Array = Threats.all()
	if not all.is_empty() and all[0]["turns"]:  # those come last
		return S.t("raids.turning.title")
	all = all.filter(func(t: Dictionary) -> bool: return not t["turns"])
	if all.size() > 1:
		return S.t("alarm.title_more", [all.size()])
	return S.t("alarm.title" if all.is_empty() or all[0]["kind"] != "swarm" else "swarm.title")


static func _ids(all: Array) -> Array:
	return all.map(func(t: Dictionary) -> String: return str(t["id"]))


## Whether something else is coming by now than when this was built.
func outdated() -> bool:
	var now: Array = _ids(Threats.all())
	var then: Array = _shown.duplicate()
	now.sort()
	then.sort()
	return now != then


func build() -> void:
	var all: Array = Threats.all()
	_shown = _ids(all)
	if all.is_empty():
		note(S.t("alarm.over"), Palette.CLAN)
		return
	var picked: Callable = func(t: Dictionary) -> bool: return str(t["id"]) == arg
	for t: Dictionary in all.filter(picked) + all.filter(func(t: Dictionary) -> bool: return not picked.call(t)):
		if t["kind"] != "swarm":
			_threat(t)
			continue
		_swarm(Swarm.coming())
		if all.size() == 1:
			_ready_for(Swarm.coming())
		else:
			_answers(t, self)
	if all.any(func(t: Dictionary) -> bool: return t["kind"] == "home" and not t["turns"]):
		_before_a_raid()


func _threat(t: Dictionary) -> void:
	var color: Color = Threats.color(t)
	var gone: bool = Threats.let_go.has(t["id"]) or t["turns"]
	var card: PanelContainer = Look.card(Color(color, 0.05 if gone else 0.12), Color(color, 0.3 if gone else 0.7))
	card.name = "Threat_" + str(t["id"])
	add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	var row: HBoxContainer = Look.row(12)
	box.add_child(row)
	row.add_child(Look.picture(Threats.picture(t), 48))
	var words: VBoxContainer = Look.column(4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(Look.label(Threats.title(t), 24, Palette.TEXT, true))
	if (t["by"] as Array).size() > 1:
		words.add_child(Look.label(S.t("threat.both", t["by"].map(Threats.owner_name)), 20, Palette.TEXT))
	if t["turns"]:
		progress(int(t["arrives"]), int(t["arrives"]) - int(t["departs"]), Palette.CLAN, box)
		note(S.t("raids.turns"), Palette.CLAN, box)
		return
	var stake: HBoxContainer = Look.row(8)
	stake.add_child(Look.label(S.t("threat.stake"), 19, Palette.MUTED))
	stake.add_child(Threats.stake_row(t, 21, 4))
	words.add_child(stake)
	progress(int(t["arrives"]), int(t["arrives"]) - int(t["departs"]), color, box)
	var army: Dictionary = {}
	for m: Dictionary in t["marches"]:
		if m["army_known"]:
			for unit: String in m["army"]:
				army[unit] = int(army.get(unit, 0)) + int(m["army"][unit])
	if army.is_empty():
		note(S.t("alarm.unknown" if t["kind"] == "home" else "alarm.unknown_away"), Palette.MUTED, box)
	else:
		box.add_child(BuildingPanel.units_strip(army, 50, BuildingPanel.Art.RIVAL))
	if gone:
		note(S.t("threat.gone"), Palette.MUTED, box)
	else:
		_answers(t, box)


func _answers(t: Dictionary, into: Control) -> void:
	var id: String = t["id"]
	var row: HBoxContainer = Look.row(8)
	into.add_child(row)
	Threats.add_answers(row, t, func(what: String) -> void: shell.answer(what, id))
	var odds: Label = note("", Color.WHITE, into)
	odds.name = "AmbushOdds"
	var why: Label = note("", Palette.MUTED, into)
	live(func() -> void:
		Threats.freshen(row, t)
		var said: Array = Threats.ambush_odds(t)
		odds.visible = not said.is_empty()
		if odds.visible:
			odds.text = said[0]
			odds.modulate = said[1]
		var refused := PackedStringArray()
		for a: Dictionary in Threats.answers(t):
			if not str(a["blocked"]).is_empty():
				refused.append("%s: %s" % [S.t("answer." + str(a["id"])), S.t("reason." + str(a["blocked"]))])
		why.text = "\n".join(refused)
		why.visible = not refused.is_empty())


## Before a raid on the base: nothing left lying about, and the shelter.
func _before_a_raid() -> void:
	for boost: Dictionary in empire().boosts():
		if str(boost["id"]) == "ward_note" and bool(boost["active"]):
			note(S.t("alarm.ward_on"), Palette.CLAN)
	var piled: int = 0
	for b: Dictionary in empire().buildings():
		piled += int(b.get("waiting", 0))
	if piled > 0:
		var collect: Button = Look.button(S.t("alarm.collect", [Clock.number(piled)]), func() -> void:
			for b: Dictionary in empire().buildings():
				if int(b.get("waiting", 0)) > 0:
					EmpireRun.command("collect", [b["id"]])
			shell.changed())
		collect.name = "CollectAll"
		add_child(collect)
	BuildingPanel.shelter_card(self, self)


## The Chorus: what's coming, and what it means either way.
func _swarm(i: Dictionary) -> void:
	if not EmpireRun.did.has("swarm_seen"):
		EmpireRun.mark_done("swarm_seen")
	var card: PanelContainer = Look.card(Color(Palette.HIVE, 0.14), Color(Palette.HIVE, 0.8))
	card.name = "Swarm"
	add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	box.add_child(Look.label(S.t("swarm.coming"), 25, Palette.TEXT, true))
	progress(int(i["arrives"]), int(i["arrives"]) - int(i["departs"]), Palette.HIVE, box)
	box.add_child(BuildingPanel.units_strip(i["army"], 50))
	var share: int = Swarm.share(i)
	note(S.t("swarm.strength", [share]), Palette.CLAN if share >= 100 else Palette.RIVAL, box)
	note(S.t("swarm.win", [Look.words(i["reward"])]), Palette.TEXT, box)
	note(S.t("swarm.lose"), Palette.TEXT, box)


## How to be ready for it, with the button for each step.
func _ready_for(i: Dictionary) -> void:
	heading(S.t("swarm.first" if bool(i["first"]) else "swarm.ready"))
	var home: int = 0
	var hidden: int = 0
	var troops: Dictionary = empire().troops()
	for unit: String in troops:
		home += int(troops[unit]["home"])
		hidden += int(troops[unit]["sheltered"])
	note(S.t("swarm.troops", [home]), Palette.TEXT)
	var away: Array = shell.armies_out()
	if not away.is_empty():
		var recall: Button = Look.button(S.t("alarm.recall", [away.size()]), func() -> void:
			for m: Dictionary in away:
				EmpireRun.command("recall", [m["id"]])
			shell.changed())
		recall.name = "SwarmRecall"
		add_child(recall)
	if hidden > 0:
		var out: Button = Look.button(S.t("swarm.unshelter", [hidden]), func() -> void: order("unshelter", [], S.t("shelter.came_out")))
		out.name = "SwarmUnshelter"
		add_child(out)
	note(S.t("swarm.ward"), Palette.TEXT)
	_ward()
	var guns: int = 0
	var towers: Dictionary = empire().status()["towers"]
	for id: String in towers:
		guns += int(towers[id])
	note(S.t("swarm.towers", [guns]), Palette.TEXT)
	add_child(Look.button(S.t("next.go", [S.t("building.command_nexus")]), func() -> void: shell.open_type("command_nexus")))
	note(S.t("swarm.help"), Palette.TEXT)
	_help()


func _help() -> void:
	var help: Dictionary = empire().help()
	var call: Button = Look.button(S.t("answer.help_long"), func() -> void: order("call_help", [], S.t("help.called")), Palette.CLAN)
	call.disabled = not str(help["blocked"]).is_empty()
	add_child(call)
	if call.disabled:
		note(S.t("reason." + str(help["blocked"])), Palette.RIVAL)


func _ward() -> void:
	for boost: Dictionary in empire().boosts():
		if str(boost["id"]) != "ward_note":
			continue
		if bool(boost["active"]):
			note(S.t("alarm.ward_on"), Palette.CLAN)
			return
		var play: Button = Look.button(S.t("alarm.ward"), func() -> void: order("set_boost", ["ward_note"], S.t("boost.started")), Palette.ION)
		play.disabled = not str(boost["blocked"]).is_empty()
		add_child(play)
		if play.disabled:
			note(S.t("reason." + str(boost["blocked"])), Palette.RIVAL)
