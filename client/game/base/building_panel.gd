extends "res://game/base/panel.gd"
## One building: what it does, its upgrade, and its own controls. arg: its id.

const Stepper := preload("res://game/base/stepper.gd")
const LongPress := preload("res://game/long_press.gd")

var _counts: Dictionary = {}  # unit id -> how many the player set


func title() -> String:
	var b: Dictionary = building()
	return "" if b.is_empty() else S.t("building.title", [S.t("building." + str(b["type"])), int(b["level"])])


func building() -> Dictionary:
	for b: Dictionary in empire().buildings():
		if str(b["id"]) == arg:
			return b
	return {}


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
	add_child(head)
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
		"resonance_chamber":
			_notes(b)
			_upgrade(b)
		"rift_gate":
			_rift()
			_upgrade(b)
		"command_nexus":
			_upgrade(b)
			_next_nexus(b)
			shelter(self)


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
	var picture: Control = UnitPicture.make(unit, 92)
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
	var reason: String = str(t["blocked"])
	if not reason.is_empty():
		note(S.t("reason." + reason), Palette.RIVAL, box)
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
		return
	var row: HBoxContainer = Look.row(16)
	box.add_child(row)
	row.add_child(Look.price(h["heal_cost"], empire().resources()))
	row.add_child(Look.seconds(int(h["heal_s"])))
	var button: Button = Look.button(S.t("heal.button"), func() -> void: order("heal", [], S.t("heal.started")), Palette.CLAN)
	button.name = "Heal"
	box.add_child(button)
	var why: Label = note("", Palette.RIVAL, box)
	live(func() -> void: _blocked(button, why, str(empire().hospital()["blocked"])))


func _watch() -> void:
	var coming: Array = shell.attacks()
	if coming.is_empty():
		note(S.t("watch.quiet"), Palette.CLAN)
	else:
		add_child(Look.button(S.t("watch.coming", [coming.size()]), func() -> void: shell.open("alarm"), Palette.DANGER))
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


func _notes(b: Dictionary) -> void:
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
		var rule: Dictionary = {}
		for r: Dictionary in EmpireRun.rules()["boosts"]:
			if str(r["id"]) == id:
				rule = r
		var strength: int = maxi(int(rule["attack_bp"]), int(rule["defense_bp"])) + int(EmpireRun.rules()["boost_rules"]["per_level_bp"]) * (int(b["level"]) - 1)
		note(S.t("boost.%s.about" % id, [strength / 100.0]), Palette.TEXT, box)
		if on:
			progress(int(boost["ends"]), int(EmpireRun.rules()["boost_rules"]["plays_s"]), color, box)
			box.add_child(Look.button(S.t("boost.stop"), func() -> void: order("set_boost", [""]), Palette.MUTED, 60))
		elif int(boost["ready_at"]) > EmpireRun.now():
			box.add_child(Look.label(S.t("boost.tuning"), 21, color))
			progress(int(boost["ready_at"]), int(EmpireRun.rules()["boost_rules"]["switch_s"]), color, box)
		else:
			var row: HBoxContainer = Look.row(16)
			box.add_child(row)
			row.add_child(Look.price({"glass": int(rule["glass"])}, empire().resources()))
			row.add_child(Look.seconds(int(EmpireRun.rules()["boost_rules"]["switch_s"])))
			var button: Button = Look.button(S.t("boost.play"), func() -> void: order("set_boost", [id], S.t("boost.started")), color)
			button.name = "Play_" + id
			box.add_child(button)


func _rift() -> void:
	add_child(Look.button(S.t("rift.open"), func() -> void: get_tree().change_scene_to_file("res://scenes/stage_select.tscn"), Palette.HIVE))


func _next_nexus(b: Dictionary) -> void:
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


# --- Shared with the army sheet --------------------------------------------------------------

## Small pictures with counts.
func units_row(units: Dictionary) -> Control:
	return units_strip(units)


static func units_strip(units: Dictionary, side: float = 58.0) -> Control:
	var out := HFlowContainer.new()
	out.add_theme_constant_override("h_separation", 14)
	for unit: String in units:
		if int(units[unit]) <= 0:
			continue
		var row: HBoxContainer = Look.row(4)
		row.add_child(UnitPicture.make(unit, side))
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
