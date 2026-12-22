extends "res://game/base/panel.gd"
## While you were away: what the empire did, shown once when the app comes back.

const Reports := preload("res://game/base/reports_panel.gd")


func title() -> String:
	return S.t("away.title")


func build() -> void:
	note(S.t("away.time", [Clock.short(EmpireRun.away_seconds)]))
	var piled: Dictionary = {}
	for b: Dictionary in empire().buildings():
		if Plan.PRODUCES.has(b["type"]):
			piled[Plan.PRODUCES[b["type"]]] = int(piled.get(Plan.PRODUCES[b["type"]], 0)) + int(b.get("waiting", 0))
	var words: String = Look.words(piled)
	if not words.is_empty():
		_line("alloy", S.t("away.waiting", [words]), Palette.YOU)
	var trained: Dictionary = {}
	for e: Dictionary in EmpireRun.away_events:
		match str(e["kind"]):
			"built":
				_line("builder", S.t("news.built", [S.t("building." + str(e.get("type", ""))), int(e.get("level", 1))]), Palette.HEAT)
			"trained":
				trained[e["unit"]] = int(trained.get(e["unit"], 0)) + int(e.get("count", 1))
			"healed":
				_line("army", S.t("news.healed"), Palette.CLAN)
			"boost_ended":
				_line("glass", S.t("news.boost_ended"), Palette.MUTED)
	if not trained.is_empty():
		_line("army", S.t("away.trained", [Look.army_words(trained)]), Palette.YOU)
	var since: int = EmpireRun.now() - EmpireRun.away_seconds
	for r: Dictionary in empire().reports():
		if int(r["at"]) >= since and not EmpireRun.has_read(r):
			var id: String = str(r["id"])
			var line: Button = Look.button(Reports.headline(r), func() -> void: shell.open("reports", id), Reports.color_of(r), 66)
			add_child(line)
	add_child(Look.button(S.t("away.ok"), func() -> void: shell.close()))


func _line(icon: String, text: String, color: Color) -> void:
	var row: HBoxContainer = Look.row(12)
	add_child(row)
	row.add_child(Look.picture(Plan.icon(icon), 36))
	row.add_child(Look.label(text, 22, color, true))
