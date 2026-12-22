extends "res://game/base/panel.gd"
## An empty plot: what could stand here, and its price. arg: the building's type.


func title() -> String:
	return S.t("building." + arg)


func build() -> void:
	var offer: Dictionary = _offer()
	if offer.is_empty():
		shell.close.call_deferred()
		return
	var head: HBoxContainer = Look.row(16)
	add_child(head)
	head.add_child(Look.picture(Plan.sprite(arg, 1), 170))
	var about: VBoxContainer = Look.column()
	about.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(about)
	note(S.t("building.%s.about" % arg), Palette.TEXT, about)
	var row: HBoxContainer = Look.row(16)
	add_child(row)
	row.add_child(Look.price(offer["cost"], empire().resources(), 24))
	row.add_child(Look.seconds(int(offer["build_s"]), 24))
	var button: Button = Look.button(S.t("plot.build"), func() -> void:
		if order("build", [arg, Plan.free_slot(empire().buildings())], S.t("plot.started", [S.t("building." + arg)])):
			shell.close())
	button.name = "Build"
	add_child(button)
	var why: Label = note("", Palette.RIVAL)
	live(func() -> void:
		var reason: String = str(_offer().get("blocked", ""))
		button.disabled = not reason.is_empty()
		why.text = "" if reason.is_empty() else (S.t("plot.needs_nexus", [_needs()]) if reason == "needs_nexus" else S.t("reason." + reason)))


func _offer() -> Dictionary:
	for o: Dictionary in empire().buildable():
		if str(o["type"]) == arg:
			return o
	return {}


func _needs() -> int:
	for rule: Dictionary in EmpireRun.rules()["buildings"]:
		if str(rule["id"]) == arg:
			return int(rule["unlock_nexus"])
	return 1
