extends "res://game/base/panel.gd"
## The guild: its members, who has troops at whose base, and a way to help. The
## Relay Hall carries it all.


func title() -> String:
	return S.t("guild.title")


func build() -> void:
	note(S.t("guild.about"))
	var hall: bool = empire().buildings().any(func(b: Dictionary) -> bool: return str(b["type"]) == "relay_hall" and int(b["level"]) > 0)
	if not hall:
		note(S.t("guild.needs_hall"), Palette.RIVAL)
	for member: Dictionary in empire().guild():
		var card: PanelContainer = Look.card(Color(Palette.CLAN, 0.10), Color(Palette.CLAN, 0.4))
		add_child(card)
		var row: HBoxContainer = Look.row(12)
		card.add_child(row)
		var box: VBoxContainer = Look.column(4)
		row.add_child(box)
		var site: String = str(member["id"])
		box.add_child(Look.label(S.t("guild.member", [member["name"], int(member["level"])]), 24))
		if int(member["attacked_at"]) > 0:
			progress(int(member["attacked_at"]), 600, Palette.DANGER, box)
			note(S.t("guild.attacked"), Palette.DANGER, box)
		var theirs: Dictionary = _army(str(member["helping"]))
		if not theirs.is_empty():
			note(S.t("guild.here", [Look.army_words(theirs)]), Palette.CLAN, box)
		var yours: Dictionary = _army(str(member["helped"]))
		if not yours.is_empty():
			note(S.t("guild.there", [Look.army_words(yours)]), Palette.YOU, box)
		elif theirs.is_empty() and int(member["attacked_at"]) == 0:
			note(S.t("guild.quiet"), Palette.MUTED, box)
		var help: Button = Look.button(S.t("guild.reinforce"), func() -> void: shell.show_site(site), Palette.CLAN, 64)
		help.name = "Reinforce_" + site
		help.disabled = not hall
		row.add_child(help)


func _army(march: String) -> Dictionary:
	for m: Dictionary in empire().marches():
		if str(m["id"]) == march:
			return m["army"]
	return {}
