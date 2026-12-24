extends "res://game/base/panel.gd"
## While you were away: what the empire did, shown once when the app comes back.

const Swarm := preload("res://game/base/swarm.gd")
const Raids := preload("res://game/base/raids.gd")
const Advice := preload("res://game/base/advice.gd")
const Moment := preload("res://game/base/throne_moment.gd")
const Thrones := preload("res://game/base/thrones.gd")
const Reports := preload("res://game/base/reports_panel.gd")
const Rank := preload("res://game/base/rank.gd")


func title() -> String:
	return S.t("away.title")


func build() -> void:
	note(S.t("away.time", [Clock.short(EmpireRun.away_seconds)]))
	var worst: Dictionary = _losses()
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
			"researched":
				_line("lab", S.t("news.researched", [S.t("research." + str(e["node"])), int(e["level"])]), Palette.ION)
			"healed":
				_line("army", S.t("news.healed"), Palette.CLAN)
			"boost_ended":
				_line("glass", S.t("news.boost_ended"), Palette.MUTED)
	var ranked: Dictionary = {}
	for e: Dictionary in EmpireRun.away_events:
		if str(e["kind"]) in ["rank_up", "rank_lost", "season_over"]:
			ranked[e["kind"]] = e  # only how each ended
	for kind: String in ranked:
		var said: Dictionary = Rank.words(ranked[kind])
		add_child(Rank.line(int(ranked[kind]["rank"]), said["title"] + ("" if str(said["text"]).is_empty() else ". " + said["text"]), Palette.EYE if kind == "rank_up" else Palette.RIVAL))
	for e: Dictionary in EmpireRun.away_events:
		if Moment.KINDS.has(str(e["kind"])):
			var throne: String = str(e["throne"])
			var line: Button = Look.button(Moment.words(e)["title"], func() -> void: shell.open("thrones", throne), Thrones.COLORS[throne])
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.name = "Away_" + throne
			add_child(line)
	if not trained.is_empty():
		_line("army", S.t("away.trained", [Look.army_words(trained)]), Palette.YOU)
	for r: Dictionary in _missed():
		if r == worst:
			continue
		var id: String = str(r["id"])
		var line: Button = Look.button(Reports.headline(r), func() -> void: shell.open("reports", id), Reports.color_of(r), 66)
		add_child(line)
	add_child(Look.button(S.t("away.ok"), func() -> void: shell.close()))


func _line(icon: String, text: String, color: Color) -> void:
	var row: HBoxContainer = Look.row(12)
	add_child(row)
	row.add_child(Look.picture(Plan.icon(icon), 36))
	row.add_child(Look.label(text, 22, color, true))


func _missed() -> Array:
	var since: int = EmpireRun.now() - EmpireRun.away_seconds
	return empire().reports().filter(func(r: Dictionary) -> bool: return not EmpireRun.has_read(r) \
			and (int(r["at"]) >= since or Advice.count(r.get("no_bed", {})) > 0))  # or its wounded came home to no bed since


## The bad news first: what raids took and who died, then the worst of them and what to do about it.
## Returns that report, or {} after a quiet night.
func _losses() -> Dictionary:
	var falls: int = 0  # raids that broke into the base
	var out: int = 0  # fights lost at a camp, a team, a gate, a wreck or on the way
	var ended: bool = false
	var dead: int = 0
	var hurt: int = 0
	var taken: Dictionary = {}
	var worst: Dictionary = {}
	var overrun: String = ""
	for r: Dictionary in _missed():
		if str(r["kind"]) != "battle":
			continue
		var toll: Dictionary = Reports.toll(r)
		dead += int(toll["dead"])
		hurt += int(toll["hurt"])
		if r["attacking"] or r["won"] or Swarm.is_one(r):
			continue
		falls += 1 if Raids.broke_in(r) else 0
		out += 0 if Raids.broke_in(r) else 1
		ended = ended or Raids.broke_in(r) and int(r["at"]) >= EmpireRun.now() - EmpireRun.away_seconds
		for id: String in r["loot"]:
			taken[id] = int(taken.get(id, 0)) + int(r["loot"][id])
		if r["overrun"]:
			overrun = str(r["them"]["name"])
		if worst.is_empty() or r["overrun"] and not worst["overrun"] or r["overrun"] == worst["overrun"] and int(toll["dead"]) + Advice.count(r["loot"]) > int(Reports.toll(worst)["dead"]) + Advice.count(worst["loot"]):
			worst = r
	if falls + out == 0 and dead == 0:
		return {}
	var card: PanelContainer = Look.card(Color(Palette.DANGER, 0.12), Color(Palette.DANGER, 0.6))
	card.name = "Losses"
	add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	if falls > 0:
		box.add_child(Look.label(S.t("away.raided" if falls == 1 else "away.raided_more", [falls]), 28, Palette.DANGER, true))
	if out > 0:
		box.add_child(Look.label(S.t("away.lost_out" if out == 1 else "away.lost_out_more", [out]), 28 if falls == 0 else 22, Palette.DANGER, true))
	if not overrun.is_empty():
		note(S.t("report.overrun", [overrun]), Palette.TEXT, box)
	if dead + hurt > 0:
		note(S.t("away.dead", [dead, hurt]), Palette.TEXT, box)
	var words: String = Look.words(taken)
	if not words.is_empty():
		note(S.t("report.robbed", [words]), Palette.TEXT, box)
	if not worst.is_empty():
		if not (worst["why"] as Array).is_empty():
			note(Reports.reason_text(worst["why"][0]), Palette.TEXT, box)
		var id: String = str(worst["id"])
		var open: Button = Look.button(Reports.headline(worst), func() -> void: shell.open("reports", id), Palette.DANGER)
		open.name = "Worst"
		box.add_child(open)
	if ended:
		note(S.t("raids.ended"), Palette.CLAN, box).name = "Ended"
		_said("Rest", func() -> String: return Raids.rest() if Raids.rest_until() > 0 else S.t("raids.again"), Palette.CLAN if Raids.rest_until() > 0 else Palette.RIVAL, box)
	var step: Dictionary = Advice.after(empire(), worst) if not worst.is_empty() else Advice.for_beds(empire())
	if not step.is_empty():
		add_child(Advice.card(shell, step))
	return worst
