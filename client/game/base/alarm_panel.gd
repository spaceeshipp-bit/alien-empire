extends "res://game/base/panel.gd"
## An attack is on its way: who, when, how strong as far as the Watchtower can tell,
## and what the player can do about it before it lands.

const BuildingPanel := preload("res://game/base/building_panel.gd")


func title() -> String:
	return S.t("alarm.title")


func build() -> void:
	var coming: Array = shell.attacks()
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
	var help: Dictionary = empire().help()
	var call: Button = Look.button(S.t("answer.help_long"), func() -> void: order("call_help", [], S.t("help.called")), Palette.CLAN)
	call.disabled = not str(help["blocked"]).is_empty()
	add_child(call)
	if call.disabled:
		note(S.t("reason." + str(help["blocked"])), Palette.RIVAL)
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
