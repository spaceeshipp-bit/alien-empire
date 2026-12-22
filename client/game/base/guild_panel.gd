extends "res://game/base/panel.gd"
## The guild: its members, who has troops at whose base, and a way to help. The
## Relay Hall carries it all.


func title() -> String:
	return S.t("guild.title")


func build() -> void:
	note(S.t("guild.about"))
	if not empire().buildings().any(func(b: Dictionary) -> bool: return str(b["type"]) == "relay_hall" and int(b["level"]) > 0):
		note(S.t("guild.needs_hall"), Palette.RIVAL)
	for member: Dictionary in empire().guild():
		var card: PanelContainer = Look.card(Color(Palette.CLAN, 0.10), Color(Palette.CLAN, 0.4))
		add_child(card)
		var row: HBoxContainer = Look.row(12)
		card.add_child(row)
		var box: VBoxContainer = Look.column(4)
		row.add_child(box)
		var site: String = str(member["site"])
		box.add_child(Look.label(S.t("guild.member", [member["name"], int(member["level"])]), 24))
		var troops: Dictionary = member.get("helping", {})
		if not troops.is_empty():
			note(S.t("guild.here", [Look.army_words(troops)]), Palette.CLAN, box)
		var sent: Dictionary = {}
		for m: Dictionary in shell.own_marches():
			if str(m["order"]) == "reinforce" and str(m.get("to_site", "")) == site:
				sent = m["army"]
		if not sent.is_empty():
			note(S.t("guild.there", [Look.army_words(sent)]), Palette.YOU, box)
		elif troops.is_empty():
			note(S.t("guild.quiet"), Palette.MUTED, box)
		var help: Button = Look.button(S.t("guild.reinforce"), func() -> void: shell.show_site(site), Palette.CLAN, 64)
		help.name = "Reinforce_" + site
		row.add_child(help)
