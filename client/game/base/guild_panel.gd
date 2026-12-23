extends "res://game/base/panel.gd"
## The guild: its members, who has troops at whose base, and a way to help. The
## Relay Hall carries it all.

const Thrones := preload("res://game/base/thrones.gd")


func title() -> String:
	return S.t("guild.title")


var _picking: bool = false  # the list of goals is open
var _sure: String = ""  # the goal tapped once, when picking it would lose something


func build() -> void:
	_thrones()
	_goal()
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


## The two thrones: who has them, and the way to their screen.
func _thrones() -> void:
	for t: Dictionary in Thrones.all():
		var id: String = t["id"]
		var color: Color = Thrones.COLORS[id]
		var line: Button = Look.button("", func() -> void: shell.open("thrones", id), color, 120)
		line.name = "Throne_" + id
		add_child(line)
		var row: HBoxContainer = Look.row(14)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(row)
		row.add_child(Look.picture(load(Thrones.PICTURES[id]), 100))
		var box: VBoxContainer = Look.column(0)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(box)
		box.add_child(Look.label(Thrones.title(id), 27))
		box.add_child(Look.label(Thrones.ruler(t), 22, Palette.CLAN if str(t["ruler"]) == Thrones.OURS else color))
		var when: Label = Look.label("", 22, Palette.MUTED)
		box.add_child(when)
		live(func() -> void:
			var now: Dictionary = Thrones.of(id)
			when.text = Thrones.clock(now) if not now.is_empty() else "")


## What the guild works on together: how far it is, how much of that you did, and what it pays.
func _goal() -> void:
	var goal: Dictionary = empire().guild_goal()
	var card: PanelContainer = Look.card(Color(Palette.CLAN, 0.10), Color(Palette.CLAN, 0.5))
	card.name = "Goal"
	add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	box.add_child(Look.label(S.t("goal.title"), 24, Palette.CLAN))
	if not str(goal["blocked"]).is_empty():
		note(S.t("goal.locked", [int(EmpireRun.rules()["goals"]["from_nexus"])]), Palette.MUTED, box)
		return
	var on: String = str(goal["id"])
	for option: Dictionary in goal["options"]:
		if str(option["id"]) != on:
			continue
		var done: int = int(goal["done"])
		var need: int = int(goal["need"])
		box.add_child(Look.label("%s: %s" % [S.t("goal." + on), S.t("goal.of." + on, [done, need])], 22))
		var bar: ProgressBar = Look.bar(Palette.CLAN)
		bar.value = float(done) / maxf(1.0, need)
		box.add_child(bar)
		var yours: int = int(goal["yours"])
		note(S.t("goal.yours", [yours, done - yours]), Palette.TEXT, box)
		note(S.t("goal.about." + on), Palette.MUTED, box)
		box.add_child(_reward(option))
	if on.is_empty():
		note(S.t("goal.pick"), Palette.TEXT, box)
	elif not _picking:
		var change: Button = Look.button(S.t("goal.change"), func() -> void:
			_picking = true
			_sure = ""
			shell.reopen(), Palette.MUTED, 60)
		change.name = "ChangeGoal"
		box.add_child(change)
		return
	if int(goal["done"]) > 0:
		note(S.t("goal.loses", [int(goal["done"])]), Palette.RIVAL, box)
	for option: Dictionary in goal["options"]:
		var id: String = option["id"]
		if id == on:
			continue
		var pick: Button = Look.button("", func() -> void:
			if int(goal["done"]) > 0 and _sure != id:
				_sure = id
				shell.reopen()
				return
			_picking = false
			_sure = ""
			order("pick_goal", [id], S.t("goal.picked", [S.t("goal." + id)])), Palette.RIVAL if _sure == id else Palette.CLAN, 116)
		pick.name = "Pick_" + id
		box.add_child(pick)
		var inside: VBoxContainer = Look.column(2)
		inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		inside.alignment = BoxContainer.ALIGNMENT_CENTER
		inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pick.add_child(inside)
		inside.add_child(Look.label(S.t("goal.sure", [S.t("goal." + id), int(goal["done"])]) if _sure == id else "%s: %s" % [S.t("goal." + id), S.t("goal.need." + id, [int(option["need"])])], 22))
		inside.add_child(Look.label(S.t("goal.about." + id), 18, Palette.MUTED))
		inside.add_child(_reward(option, 18))


static func _reward(option: Dictionary, size: int = 21) -> Control:
	var out: HBoxContainer = Look.row(8)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(Look.label(S.t("goal.pays"), size, Palette.MUTED))
	if int(option["speedup_s"]) > 0:
		out.add_child(Look.label(S.t("swarm.speedups", [Clock.short(int(option["speedup_s"]))]), size, Palette.EYE))
	else:
		out.add_child(Look.price(option["reward"], {}, size))
	return out


## "15 Chorus glass" or "2h 30m of speed-ups", for a sentence.
static func reward_words(option: Dictionary) -> String:
	return S.t("swarm.speedups", [Clock.short(int(option["speedup_s"]))]) if int(option["speedup_s"]) > 0 else Look.words(option["reward"])


func _army(march: String) -> Dictionary:
	for m: Dictionary in empire().marches():
		if str(m["id"]) == march:
			return m["army"]
	return {}
