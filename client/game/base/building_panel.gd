extends "res://game/base/panel.gd"
## One building: what it does, its upgrade, and its own controls. arg: its id.

const Art := preload("res://game/art.gd")
const AbilityText := preload("res://game/ability_text.gd")
const AbilityButton := preload("res://game/ability_button.gd")
const Raids := preload("res://game/base/raids.gd")
const Threats := preload("res://game/base/threats.gd")
const Advice := preload("res://game/base/advice.gd")
const Stepper := preload("res://game/base/stepper.gd")
const Research := preload("res://game/base/research.gd")
const Campaign := preload("res://game/campaign.gd")
const WINGS := {"deep_shelter": preload("res://game/base/shelter_panel.gd"), "salvage_yard": preload("res://game/base/salvage_panel.gd"), "veil_spire": preload("res://game/base/veil_panel.gd")}

var _picked: String = ""  # the commander for the Rift
var _spelled_out: bool = false  # the Rift's numbers, in words too
var branch: String = ""  # the Lab's, as picked
var _counts: Dictionary = {}  # unit id -> how many the player set


func title() -> String:
	var b: Dictionary = building()
	return "" if b.is_empty() else S.t("building.title", [S.t("building." + str(b["type"])), int(b["level"])])


func building() -> Dictionary:
	for b: Dictionary in empire().buildings():
		if str(b["id"]) == arg:
			return b
	return {}


func tall() -> bool:
	return (str(building().get("type", "")) == "research_lab" or WINGS.has(str(building().get("type", "")))) and int(building()["level"]) > 0


func build() -> void:
	var b: Dictionary = building()
	if b.is_empty():
		shell.close.call_deferred()
		return
	var type: String = b["type"]
	var head: HBoxContainer = Look.row(16)
	head.add_child(Look.picture(Plan.sprite(type, int(b["level"])), 148))
	var about: VBoxContainer = Look.column(8)
	about.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(about)
	note(S.t("building.%s.about" % type), Palette.TEXT, about)
	if type != "rift_gate" or int(empire().rift()["best"]) == 0:  # later, the level itself needs the room
		add_child(head)
	else:
		head.queue_free()
	match type:
		"alloy_extractor", "fusion_reactor":
			_collect(b)
			_upgrade(b)
		"warehouse":
			_stock()
			_upgrade(b)
		"barracks", "vehicle_factory", "airfield":
			_train(type)
			_upgrade(b)
		"hospital":
			_heal()
			_upgrade(b)
		"watchtower":
			_watch()
			_upgrade(b)
		"relay_hall":
			add_child(Look.button(S.t("relay.open"), func() -> void: shell.open("guild"), Palette.CLAN))
			_upgrade(b)
		"research_lab":
			var first: bool = Research.needs_level(empire().lab())  # then its own level is what to go for
			if first:
				_upgrade(b)
			Research.show(self)
			if not first:
				_upgrade(b)
		"resonance_chamber":
			_notes()
			_upgrade(b)
		"rift_gate":
			_rift()
			_upgrade(b)
		"command_nexus":
			_upgrade(b)
			_next_nexus(b)
			shelter(self)
		"deep_shelter", "salvage_yard", "veil_spire":
			WINGS[type].show(self)
			_upgrade(b)


# --- The upgrade ------------------------------------------------------------------

func _upgrade(b: Dictionary) -> void:
	var card: PanelContainer = Look.card()
	add_child(card)
	var box: VBoxContainer = Look.column(10)
	card.add_child(box)
	var level: int = int(b["level"])
	if int(b["upgrade_ends"]) > 0:
		box.add_child(Look.label(S.t("upgrade.going" if level > 0 else "upgrade.building", [level + 1]), 24, Palette.HEAT))
		progress(int(b["upgrade_ends"]), int(b["upgrade_s"]), Palette.HEAT, box)
		hurry("build", str(b["id"]), int(b["upgrade_ends"]), box)
		return
	if str(b["blocked"]) == "max_level":
		note(S.t("upgrade.top"), Palette.EYE, box)
		return
	box.add_child(Look.label(S.t("upgrade.title", [level + 1]), 24, Palette.YOU))
	note(S.t("building.%s.gain" % b["type"]), Palette.MUTED, box)
	var row: HBoxContainer = Look.row(16)
	box.add_child(row)
	row.add_child(Look.price(b["upgrade_cost"], empire().resources()))
	row.add_child(Look.seconds(int(b["upgrade_s"])))
	var button: Button = Look.button(S.t("upgrade.button", [level + 1]), func() -> void:
		order("upgrade", [arg], S.t("upgrade.started", [S.t("building." + str(b["type"]))])))
	button.name = "Upgrade"
	button.icon = Plan.icon("up")
	box.add_child(button)
	var why: Label = note("", Palette.RIVAL, box)
	live(func() -> void: _blocked(button, why, str(building().get("blocked", ""))))


func _blocked(button: Button, why: Label, reason: String) -> void:
	button.disabled = not reason.is_empty()
	why.visible = not reason.is_empty()
	why.text = "" if reason.is_empty() else S.t("reason." + reason)


# --- What each one does --------------------------------------------------------------

func _collect(b: Dictionary) -> void:
	var resource: String = Plan.PRODUCES[b["type"]]
	var card: PanelContainer = Look.card()
	add_child(card)
	var row: HBoxContainer = Look.row(16)
	card.add_child(row)
	var left: VBoxContainer = Look.column(8)
	row.add_child(left)
	var text: Label = Look.label("", 23)
	left.add_child(text)
	var bar: ProgressBar = Look.bar(Look.RESOURCE_COLORS[resource])
	left.add_child(bar)
	note(S.t("collect.risk"), Palette.MUTED, left)
	var button: Button = Look.button(S.t("collect.button"), func() -> void: order("collect", [arg]))
	button.name = "Collect"
	button.icon = Plan.icon(resource)
	button.custom_minimum_size.x = 190
	row.add_child(button)
	live(func() -> void:
		var now: Dictionary = building()
		var waiting: int = int(now["waiting"])
		text.text = S.t("collect.waiting", [Clock.number(waiting), Clock.number(int(now["waiting_cap"]))])
		bar.value = float(waiting) / maxf(1.0, float(now["waiting_cap"]))
		button.disabled = waiting <= 0)


func _stock() -> void:
	var have: Dictionary = empire().resources()
	for id: String in Look.RESOURCES:
		if not have.has(id):
			continue
		var r: Dictionary = have[id]
		var row: HBoxContainer = Look.row(14)
		add_child(row)
		row.add_child(Look.picture(Plan.icon(id), 46))
		var box: VBoxContainer = Look.column(5)
		row.add_child(box)
		var text: Label = Look.label("", 22)
		var bar: ProgressBar = Look.bar(Look.RESOURCE_COLORS[id])
		box.add_child(text)
		box.add_child(bar)
		box.add_child(Look.label(S.t("stock.safe", [Clock.number(int(r["safe"])), Clock.number(int(r["per_hour"]))]), 19, Palette.MUTED))
		if int(r["upkeep"]) > 0:
			box.add_child(Look.label(S.t("stock.upkeep", [Clock.number(int(r["upkeep"]))]), 19, Palette.RIVAL))
		live(func() -> void:
			var now: Dictionary = empire().resources()[id]
			text.text = S.t("stock.line", [S.t("resource." + id), Clock.number(int(now["amount"])), Clock.number(int(now["cap"]))])
			bar.value = float(now["amount"]) / maxf(1.0, float(now["cap"])))


func _train(type: String) -> void:
	for t: Dictionary in empire().trainable():
		if str(t["building"]) == type:
			_unit_card(t)


func _unit_card(t: Dictionary) -> void:
	var unit: String = t["unit"]
	var have: Dictionary = empire().troops().get(unit, {})
	var card: PanelContainer = Look.card()
	card.name = "Unit_" + unit
	add_child(card)
	var box: VBoxContainer = Look.column(8)
	card.add_child(box)
	var row: HBoxContainer = Look.row(14)
	box.add_child(row)
	var picture: Control = UnitPortrait.make(unit, 92)
	row.add_child(picture)
	var side: VBoxContainer = Look.column(4)
	row.add_child(side)
	var name_row: HBoxContainer = Look.row()
	side.add_child(name_row)
	name_row.add_child(Look.label(S.t("unit." + unit), 24))
	name_row.add_child(Look.spacer())
	name_row.add_child(Look.label(S.t("train.home", [int(have.get("home", 0))]), 20, Palette.YOU))
	note(S.t("unit.%s.job" % unit), Palette.MUTED, side)
	if int(have.get("training", 0)) > 0:
		box.add_child(Look.label(S.t("train.going", [int(have["training"])]), 21, Palette.HEAT))
		progress(int(have["training_ends"]), int(t["train_s"]) * int(have["training"]), Palette.HEAT, box)
		hurry("train", unit, int(have["training_ends"]), box)
	var reason: String = str(t["blocked"])
	if not reason.is_empty():
		var opens: bool = reason == "locked" and int(t["building_level"]) > int(building()["level"])
		if reason != "queue_busy" or int(have.get("training", 0)) == 0:
			note(S.t("train.opens", [int(t["building_level"])]) if opens else S.t("reason." + reason), Palette.RIVAL, box)
		return
	var most: int = int(t["max"])
	var foot: HBoxContainer = Look.row(10)
	box.add_child(foot)
	var stepper: Stepper = Stepper.new()
	stepper.setup(clampi(int(_counts.get(unit, mini(most, 5))), mini(1, most), most), mini(1, most), most)
	foot.add_child(stepper)
	var button: Button = Look.button("", func() -> void:
		order("train", [unit, stepper.value], S.t("train.started", [stepper.value, S.t("unit.%s.short" % unit)])))
	button.name = "Train"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = most <= 0
	foot.add_child(button)
	var bill: HBoxContainer = Look.row(16)
	box.add_child(bill)
	var show_bill: Callable = func(count: int) -> void:
		_counts[unit] = count
		button.text = S.t("train.button", [count])
		for child in bill.get_children():
			child.queue_free()
		var cost: Dictionary = {}
		for id: String in t["cost"]:
			cost[id] = int(t["cost"][id]) * maxi(1, count)
		bill.add_child(Look.price(cost, empire().resources()))
		bill.add_child(Look.seconds(int(t["train_s"]) * maxi(1, count)))
	stepper.changed.connect(show_bill)
	show_bill.call(stepper.value)


func _heal() -> void:
	var h: Dictionary = empire().hospital()
	var short: Dictionary = Advice.for_beds(empire())
	if not short.is_empty():
		note(short["text"], Palette.DANGER)
	var card: PanelContainer = Look.card()
	add_child(card)
	var box: VBoxContainer = Look.column(10)
	card.add_child(box)
	var hurt: Dictionary = {}
	for unit: String in empire().troops():
		var n: int = int(empire().troops()[unit]["wounded"])
		if n > 0:
			hurt[unit] = n
	box.add_child(Look.label(S.t("heal.beds", [int(h["wounded"]), int(h["beds"])]), 24))
	if hurt.is_empty():
		note(S.t("heal.none"), Palette.CLAN, box)
		return
	box.add_child(units_row(hurt))
	if int(h["heal_ends"]) > 0:
		progress(int(h["heal_ends"]), int(h["heal_s"]), Palette.CLAN, box)
		hurry("heal", "", int(h["heal_ends"]), box)
		return
	var row: HBoxContainer = Look.row(16)
	box.add_child(row)
	if Advice.count(h["heal_cost"]) > 0:
		row.add_child(Look.price(h["heal_cost"], empire().resources()))
	else:
		row.add_child(Look.label(S.t("hospital.free", [int(EmpireRun.rules()["fight"]["heal_free_below_nexus"])]), 21, Palette.CLAN))
	row.add_child(Look.seconds(int(h["heal_s"])))
	var button: Button = Look.button(S.t("heal.button"), func() -> void: order("heal", [], S.t("heal.started")), Palette.CLAN)
	button.name = "Heal"
	box.add_child(button)
	var why: Label = note("", Palette.RIVAL, box)
	live(func() -> void: _blocked(button, why, str(empire().hospital()["blocked"])))


func _watch() -> void:
	var coming: Array = shell.attacks()
	var turning: int = Threats.all().filter(func(t: Dictionary) -> bool: return t["turns"]).size()
	if turning > 0:
		note(S.t("raids.turning", [turning]), Palette.CLAN)
	elif coming.is_empty():
		note(S.t("watch.quiet"), Palette.CLAN)
	if not coming.is_empty():
		add_child(Look.button(S.t("watch.coming", [coming.size()]), func() -> void: shell.open("alarm"), Palette.DANGER))
	_said("Rest", func() -> String: return Raids.rest("raids.rest.about"), Palette.CLAN)
	_said("RaidSize", Raids.size, Palette.TEXT)
	_calls()
	var status: Dictionary = empire().status()
	if int(status["protected_until"]) > 0:
		note(S.t("watch.protected", [Clock.short(int(status["protected_until"]) - EmpireRun.now())]))
	if int(status["integrity"]) < 100:
		note(S.t("watch.integrity", [int(status["integrity"])]), Palette.RIVAL)
	var scouts: int = 0
	for m: Dictionary in shell.own_marches():
		scouts += 1 if str(m["order"]) == "scout" else 0
	note(S.t("watch.scouts", [scouts]) if scouts > 0 else S.t("watch.home"))
	add_child(Look.button(S.t("watch.send"), func() -> void: shell.go("map")))
	var spies: Array = empire().reports().filter(func(r: Dictionary) -> bool: return str(r["kind"]) == "scouted_by")
	if not spies.is_empty():
		heading(S.t("watch.spies"))
		for r: Dictionary in spies.slice(0, 3):
			note(S.t("watch.spy", [str(r["place"]), Clock.ago(int(r["at"]), EmpireRun.now())]))


## The Chorus: when it comes next, and calling it early.
func _calls() -> void:
	var i: Dictionary = empire().invasion()
	if bool(i["coming"]):
		add_child(Look.button(S.t("swarm.watch"), func() -> void: shell.open("alarm"), Palette.HIVE))
		return
	var next: Label = note("", Palette.HIVE)
	live(func() -> void:
		var left: int = int(i["next_at"]) - EmpireRun.now()
		next.text = S.t("swarm.next", [Clock.short(left)]) if left > 0 else S.t("swarm.next_now"))
	note(S.t("swarm.size", [int(i["called_supply"]), int(empire().status()["army_supply"])]), Palette.TEXT)
	if int(i["next_called_bp"]) > 10000:
		note(S.t("swarm.bigger", [(int(i["next_called_bp"]) - 10000) / 100]), Palette.RIVAL)
	var pays: Label = note(S.t("swarm.win", [_swarm_pay(i)]), Palette.CLAN)
	pays.name = "SwarmPays"
	var call: Button = Look.button(S.t("swarm.call"), func() -> void: order("call_invasion", [], S.t("news.invasion_incoming")), Palette.HIVE)
	call.name = "CallSwarm"
	call.disabled = not str(i["blocked"]).is_empty()
	add_child(call)
	if call.disabled:
		note(S.t("reason." + str(i["blocked"])), Palette.RIVAL)


static func _swarm_pay(i: Dictionary) -> String:
	var out: String = Look.words(i["reward"])
	return out if int(i["speedup_s"]) < 60 else "%s, %s" % [out, S.t("swarm.speedups", [Clock.short(int(i["speedup_s"]))])]


func _notes() -> void:
	note(S.t("note.rule"))
	for boost: Dictionary in empire().boosts():
		var id: String = boost["id"]
		var on: bool = bool(boost["active"])
		var color: Color = Palette.HEAT if id == "war_note" else Palette.ION
		var card: PanelContainer = Look.card(Color(color, 0.12), Color(color, 1.0 if on else 0.35))
		add_child(card)
		var box: VBoxContainer = Look.column(8)
		card.add_child(box)
		box.add_child(Look.label(S.t("boost." + id), 25, color))
		var strength: int = maxi(int(boost["attack_bp"]), int(boost["defense_bp"]))
		note(S.t("boost.%s.about" % id, [Look.percent(strength)]), Palette.TEXT, box)
		if on:
			progress(int(boost["ends"]), int(EmpireRun.rules()["boost_rules"]["plays_s"]), color, box)
			box.add_child(Look.button(S.t("boost.stop"), func() -> void: order("set_boost", [""]), Palette.MUTED, 60))
		elif int(boost["ready_at"]) > EmpireRun.now():
			box.add_child(Look.label(S.t("boost.tuning"), 21, color))
			progress(int(boost["ready_at"]), int(EmpireRun.rules()["boost_rules"]["switch_s"]), color, box)
		else:
			var row: HBoxContainer = Look.row(16)
			box.add_child(row)
			row.add_child(Look.price(boost["cost"], empire().resources()))
			row.add_child(Look.seconds(int(EmpireRun.rules()["boost_rules"]["switch_s"])))
			var button: Button = Look.button(S.t("boost.play"), func() -> void: order("set_boost", [id], S.t("boost.started")), color)
			button.name = "Play_" + id
			box.add_child(button)
			var why: Label = note("", Palette.RIVAL, box)
			live(func() -> void:
				for now: Dictionary in empire().boosts():
					if str(now["id"]) == id:
						_blocked(button, why, str(now["blocked"])))


func _rift() -> void:
	var rift: Dictionary = empire().rift()
	var card: PanelContainer = Look.card(Color(Palette.HIVE, 0.10), Color(Palette.HIVE, 0.6))
	add_child(card)
	var box: VBoxContainer = Look.column(10)
	card.add_child(box)
	box.add_child(Look.label(S.t("rift.level", [int(rift["level"]), S.t("stage." + str(rift["stage"]))]), 26, Palette.HIVE))
	var reward: HBoxContainer = Look.row(10)
	box.add_child(reward)
	reward.add_child(Look.label(S.t("rift.first"), 21, Palette.MUTED))
	reward.add_child(Look.price(rift["first_clear"]))
	reward.add_child(Look.label(S.t("rift.xp", [int(rift["first_clear"]["xp"])]), 21))
	var row: HBoxContainer = Look.row(8)
	box.add_child(row)
	for c: Dictionary in empire().commanders():
		row.add_child(_commander(c))
	_what_to_expect(rift, box)
	var enter: Button = Look.button(S.t("rift.open", [int(rift["level"])]), func() -> void:
		EmpireRun.rift_run = {"level": int(rift["level"]), "commander": _leader()}
		Campaign.chosen = str(rift["stage"])
		get_tree().change_scene_to_file("res://scenes/battle.tscn"), Palette.HIVE)
	enter.name = "EnterRift"
	box.add_child(enter)
	var waiting: Dictionary = rift["waiting"]
	if int(rift["best"]) > 0:
		var yields: PanelContainer = Look.card()
		add_child(yields)
		var line: HBoxContainer = Look.row(16)
		yields.add_child(line)
		note(S.t("rift.yield", [int(rift["best"]), Look.words(rift["yield_per_hour"]), Look.words(waiting) if not Look.words(waiting).is_empty() else S.t("rift.empty")]), Palette.TEXT, line)
		var collect: Button = Look.button(S.t("collect.button"), func() -> void: order("collect_rift"))
		collect.name = "CollectRift"
		collect.custom_minimum_size.x = 160
		line.add_child(collect)
	add_child(Look.button(S.t("more.stages"), func() -> void: get_tree().change_scene_to_file("res://scenes/stage_select.tscn"), Palette.MUTED, 66))


## Before going in, at a glance: how much tougher the aliens are, and what the one who leads adds. A tap spells it out.
func _what_to_expect(rift: Dictionary, box: Control) -> void:
	var id: String = _leader()
	var spec: Dictionary = empire().rift_battle(int(rift["level"]), id)["rift"]
	var strip: Button = Look.button("", func() -> void:
		_spelled_out = not _spelled_out
		rebuild(), Palette.HIVE, 134)
	strip.name = "RiftDetails"
	strip.add_theme_stylebox_override("normal", Look.box(Color(0.03, 0.05, 0.11, 0.7), 14, Color(Palette.HIVE, 0.45), 2))
	box.add_child(strip)
	var row: HBoxContainer = Look.row(4)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(row)
	row.add_child(_fact(Look.picture(Art.alien("shield_drone"), 46), "+%s%%" % AbilityText.percent(int(spec["difficulty_bp"]) - 10000), S.t("rift.fact.aliens"), Palette.RIVAL))
	if int(spec["all_towers_bp"]) > 0:
		row.add_child(_fact(Look.picture(Art.tower_base(), 46), "+%s%%" % AbilityText.percent(int(spec["all_towers_bp"])), S.t("rift.fact.towers"), Palette.CLAN))
	for tower: String in spec["tower_bonus_bp"]:
		row.add_child(_fact(Look.picture(Art.tower_head(tower), 58), "+%s%%" % AbilityText.percent(int(spec["tower_bonus_bp"][tower]) + int(spec["all_towers_bp"])), S.t("rift.fact." + tower), Palette.CLAN))
	if spec.has("ability"):
		var ability: Dictionary = spec["ability"]
		row.add_child(_fact(AbilityButton.sign_picture(ability["type"], 46), AbilityText.short(ability), S.t("rift.fact.every", [int(ability["cooldown_ms"]) / 1000]), AbilityButton.COLORS[str(ability["type"])]))
	var more: TextureRect = Look.picture(Plan.icon("up"), 26)
	more.flip_v = not _spelled_out
	row.add_child(more)
	if _spelled_out:
		_spell_out(rift, spec, box)


func _fact(picture: Control, number: String, about: String, color: Color) -> Control:
	var out: VBoxContainer = Look.column(0)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.alignment = BoxContainer.ALIGNMENT_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var frame := CenterContainer.new()  # all numbers on one line, whatever the picture's size
	frame.custom_minimum_size.y = 58
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(picture)
	out.add_child(frame)
	for line: Array in [[number, 25, color], [about, 17, Palette.MUTED]]:
		var text: Label = Look.label(line[0], line[1], line[2])
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		out.add_child(text)
	return out


## The same in words, and what the same commander would add at higher levels.
func _spell_out(rift: Dictionary, spec: Dictionary, box: Control) -> void:
	var harder: int = int(spec["difficulty_bp"]) - 10000
	note(S.t("rift.harder", [AbilityText.percent(harder)]) if harder > 0 else S.t("rift.plain"), Palette.RIVAL, box)
	var id: String = _leader()
	var most: int = int(EmpireRun.rules()["commanders"]["max_level"])
	for c: Dictionary in empire().commanders():
		if str(c["id"]) != id:
			continue
		var level: int = int(c["level"])
		var towers: Array = c["passive"]["towers"]
		note(S.t("rift.adds", [S.t("commander." + id), AbilityText.bonus(AbilityText.at_level(id, level), towers)]), Palette.TEXT, box)
		for stage: Dictionary in EmpireRun.config()["stages"]["stages"]:
			if str(stage["id"]) == str(rift["stage"]) and not towers.any(func(t: Variant) -> bool: return stage["towers"].has(t)):
				note(S.t("rift.no_tower", [AbilityText.names(towers)]), Palette.MUTED, box)
		note(AbilityText.does(spec["ability"]), AbilityButton.COLORS[str(spec["ability"]["type"])], box)
		for higher: int in ([level + 1, most] if level + 1 < most else ([most] if level < most else [])):
			var there: Dictionary = AbilityText.at_level(id, higher)
			var text: String = S.t("rift.stronger", [higher, AbilityText.bonus(there, towers)])
			if int(there["strike_x100"]) > 0:
				text += " " + S.t("rift.stronger_strike", [int(there["strike_x100"]) / 100])
			note(text, Palette.MUTED, box)
		if level >= int(c["max_level"]) and level < most:
			note(S.t("rift.capped", [int(c["max_level"])]), Palette.RIVAL, box)


## The commander picked for the next level: the first who isn't leading a march, until the player picks.
func _leader() -> String:
	var free: Array = empire().commanders().filter(func(c: Dictionary) -> bool: return str(c["busy"]).is_empty()).map(func(c: Dictionary) -> String: return str(c["id"]))
	return _picked if free.has(_picked) else ("" if free.is_empty() else str(free[0]))


func _commander(c: Dictionary) -> Control:
	var id: String = c["id"]
	var on: bool = id == _leader()
	var out: Button = Look.button("", func() -> void:
		_picked = id
		rebuild(), Palette.YOU if on else Palette.MUTED, 118)
	out.name = "Commander_" + id
	out.disabled = not str(c["busy"]).is_empty()
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column: VBoxContainer = Look.column(2)
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(column)
	for line: Array in [[S.t("commander." + id), 23, Palette.TEXT], [S.t("commander.level", [int(c["level"])]), 19, Palette.EYE],
			[S.t("commander.busy") if out.disabled else S.t("commander.strong", [S.t("class." + str(c["passive"]["class"]))]), 17, Palette.MUTED]]:
		var text: Label = Look.label(line[0], line[1], line[2])
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(text)
	return out


func _next_nexus(b: Dictionary) -> void:
	if str(b["blocked"]) == "others_first":
		_behind(int(b["level"]))
	var opens := PackedStringArray()
	var at: int = 0
	for rule: Dictionary in EmpireRun.rules()["buildings"]:
		var level: int = int(rule["unlock_nexus"])
		if level > int(b["level"]) and (at == 0 or level < at):
			at = level
	for rule: Dictionary in EmpireRun.rules()["buildings"]:
		if int(rule["unlock_nexus"]) == at:
			opens.append(S.t("building." + str(rule["id"])))
	if at > 0:
		note(S.t("nexus.opens", [at, ", ".join(opens)]), Palette.EYE)


## The buildings the Nexus waits for, each with the way there.
func _behind(level: int) -> void:
	heading(S.t("nexus.behind", [level]))
	for other: Dictionary in empire().buildings():
		if int(other["level"]) >= level or int(EmpireRun.rule_of(str(other["type"]))["cost"].get("glass", 0)) > 0:
			continue
		var id: String = other["id"]
		var go: Button = Look.button("%s · %s" % [S.t("building." + str(other["type"])), S.t("commander.level", [int(other["level"])])], func() -> void: shell.open("building", id), Palette.YOU, 60)
		go.name = "Behind_" + id
		if int(other["upgrade_ends"]) > 0:
			go.icon = Plan.icon("builder")
		add_child(go)


# --- Shared with the army sheet --------------------------------------------------------------

## Small pictures with counts.
func units_row(units: Dictionary) -> Control:
	return units_strip(units)


## A picture of a unit, or of an alien.
static func who(id: String, side: float, livery: String = Art.YOURS) -> Control:
	if S.has("unit." + id):
		return UnitPortrait.make(id, side, livery)
	return Look.picture(Art.alien(id), side)


static func units_strip(units: Dictionary, side: float = 58.0, livery: String = Art.YOURS) -> Control:
	var out := HFlowContainer.new()
	out.add_theme_constant_override("h_separation", 14)
	for unit: String in units:
		if int(units[unit]) <= 0:
			continue
		var row: HBoxContainer = Look.row(4)
		row.add_child(who(unit, side, livery))
		row.add_child(Look.label("×%d" % int(units[unit]), 22))
		out.add_child(row)
	return out


## The deep shelter under the Nexus: troops in it can't be hurt, and don't defend.
func shelter(into: Control) -> void:
	shelter_card(self, into)


static func shelter_card(panel: Control, into: Control) -> void:
	var troops: Dictionary = panel.empire().troops()
	var hidden: Dictionary = {}
	var home: Dictionary = {}
	for unit: String in troops:
		if int(troops[unit]["sheltered"]) > 0:
			hidden[unit] = int(troops[unit]["sheltered"])
		if int(troops[unit]["home"]) > 0:
			home[unit] = int(troops[unit]["home"])
	var card: PanelContainer = Look.card()
	into.add_child(card)
	var box: VBoxContainer = Look.column(10)
	card.add_child(box)
	box.add_child(Look.label(S.t("shelter.title"), 24, Palette.YOU))
	panel.note(S.t("shelter.about"), Palette.MUTED, box)
	if not hidden.is_empty():
		box.add_child(units_strip(hidden))
		var out_button: Button = Look.button(S.t("shelter.out"), func() -> void: panel.order("unshelter", [], S.t("shelter.came_out")), Palette.MUTED, 66)
		out_button.name = "Unshelter"
		box.add_child(out_button)
	var into_button: Button = Look.button(S.t("shelter.in"), func() -> void: panel.order("shelter", [fitting(panel.empire(), home)], S.t("shelter.went_in")))
	into_button.name = "Shelter"
	into_button.disabled = fitting(panel.empire(), home).is_empty()
	box.add_child(into_button)


## As many of these as the shelter still has room for, the costliest to lose first.
static func fitting(empire: RefCounted, home: Dictionary) -> Dictionary:
	var space: Dictionary = empire.shelter_room()
	var room: int = int(space["limit"]) - int(space["supply"])
	var order_of: Array = ["breacher_titan", "bulwark_mech", "aegis_walker", "ghost_infiltrator", "hornet_gunship", "trooper_squad"]
	var out: Dictionary = {}
	for unit: String in order_of:
		var each: int = maxi(1, EmpireRun.supply(unit))
		var n: int = mini(int(home.get(unit, 0)), maxi(0, room) / each)
		if n > 0:
			out[unit] = n
			room -= n * each
	return out
