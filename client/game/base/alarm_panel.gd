extends "res://game/base/panel.gd"
## An attack is on its way: who, when, how strong as far as the Watchtower can tell,
## and what the player can do about it before it lands.

const Swarm := preload("res://game/base/swarm.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")


func title() -> String:
	return S.t("alarm.title" if not shell.attacks().is_empty() or not shell.swarm_nears() else "swarm.title")


func build() -> void:
	var coming: Array = shell.attacks()
	var swarm: Dictionary = Swarm.coming()
	if not swarm.is_empty():
		_swarm(swarm)
		if coming.is_empty():
			_ready_for(swarm)
			return
	if coming.is_empty():
		note(S.t("alarm.over"), Palette.CLAN)
		return
	for m: Dictionary in coming:
		var card: PanelContainer = Look.card(Color(Palette.DANGER, 0.12), Color(Palette.DANGER, 0.7))
		add_child(card)
		var box: VBoxContainer = Look.column(8)
		card.add_child(box)
		box.add_child(Look.label(S.t("alarm.from" if str(m["to_site"]) == EmpireRun.HOME else "alarm.from_away", [shell.site_name(str(m["owner"]), m["from"]), shell.site_name(str(m["to_site"]), m["to"])]), 25))
		progress(int(m["arrives"]), int(m["arrives"]) - int(m["departs"]), Palette.DANGER, box)
		if not m["army_known"]:
			note(S.t("alarm.unknown"), Palette.MUTED, box)
		else:
			box.add_child(BuildingPanel.units_strip(m["army"], 50))
	heading(S.t("alarm.do"))
	_help()
	_ward()
	var away: Array = shell.armies_out()
	if not away.is_empty():
		add_child(Look.button(S.t("alarm.recall", [away.size()]), func() -> void:
			for m: Dictionary in away:
				EmpireRun.command("recall", [m["id"]])
			shell.changed()))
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
