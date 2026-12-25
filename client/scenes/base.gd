extends Control
## The player's base, where the app opens: the colony from above
## (game/base/colony_view.gd) inside the empire's frame (game/base/shell.gd). A tap
## on a building opens its panel; a tap on the bubble over it collects.

const Research := preload("res://game/base/research.gd")
const EmpireRun := preload("res://game/empire_run.gd")
const Shell := preload("res://game/base/shell.gd")
const ColonyView := preload("res://game/base/colony_view.gd")
const BuildingView := preload("res://game/base/building_view.gd")
const EdgeMarks := preload("res://game/base/edge_marks.gd")
const Swarm := preload("res://game/base/swarm.gd")
const Plan := preload("res://game/base/plan.gd")
const Look := preload("res://game/base/look.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")
const Ui := preload("res://ui/ui_kit.gd")
const Detail := preload("res://game/detail.gd")

const NEWS_ROW := 112.0  # short news and the button to every building are here above the navigation: a mark would be under them
## Away longer than this, and the base says what happened meanwhile.
const AWAY_S := 300
## A bubble turns loud when the store is this full.
## An invasion settled longer ago than this is only told.
const FRESH_S := 20
const NEARLY_FULL := 0.75

var colony: ColonyView
var shell: Shell
var marks: EdgeMarks

var _redraw_in: float = 0.0
var _fight: Node = null  # the invasion being shown at the wall


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--run-tests-and-quit"):
		get_tree().change_scene_to_file.call_deferred("res://scenes/boot.tscn")
		return
	Detail.start()
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # touches are for the colony
	if EmpireRun.current() == null:
		_say_problem()
		return
	var sky := ColorRect.new()
	sky.color = Color(0.05, 0.03, 0.13)
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	colony = ColonyView.new()
	add_child(colony)
	colony.picked.connect(func(view: BuildingView) -> void: _open_building(view))
	colony.bubble.connect(_on_bubble)
	colony.plot.connect(_open_plot)
	colony.sealed.connect(func() -> void: shell.toast(S.t("base.later")))
	var layer := CanvasLayer.new()
	add_child(layer)
	marks = EdgeMarks.new()  # under the sheets
	marks.go.connect(_go_to_mark)
	layer.add_child(marks)
	shell = Shell.new()
	shell.current = "base"
	layer.add_child(shell)
	shell.acted.connect(redraw)
	shell.news.connect(_on_news)
	shell.show_building.connect(show_one)
	shell.show_plot.connect(_open_plot)
	get_viewport().size_changed.connect(_fit)
	_fit()
	redraw()
	colony.look_at_place(Plan.NEXUS, 0.5, true)
	_mark_done(EmpireRun.away_events if not EmpireRun.away_told else [])
	_open_first()


## No empire: say why, and leave the way to the phone checks open.
func _say_problem() -> void:
	var column: VBoxContainer = Ui.screen(self, S.t("base.problem"))
	column.add_child(Ui.label(EmpireRun.problem, 24, Ui.RED))
	column.add_child(Ui.button(S.t("more.developer"), func() -> void: get_tree().change_scene_to_file("res://scenes/boot.tscn")))


## What the player came for: something the map asked to open, or what they missed.
func _open_first() -> void:
	var wanted: String = EmpireRun.open_panel
	EmpireRun.open_panel = ""
	if colony.view_of(wanted) != null:  # a building's type
		wanted = colony.view_of(wanted).id
	if wanted.begins_with("plot:"):
		shell.open_plot(wanted.trim_prefix("plot:"))
	elif Shell.PANELS.has(wanted):
		shell.open(wanted)
	elif colony.views.has(wanted):
		_show(colony.views[wanted])
		shell.open("building", wanted)
	elif not EmpireRun.lost.is_empty():
		shell.open("lost")
	elif EmpireRun.away_seconds >= AWAY_S and not EmpireRun.away_told:
		shell.open("away")
	elif not EmpireRun.did.has("saw_city") and not Detail.low:
		EmpireRun.mark_done("saw_city")
		colony.look_from_afar()
	EmpireRun.away_told = true


func _fit() -> void:
	colony.set_area(shell.area())


func _process(delta: float) -> void:
	if colony == null:
		return
	_redraw_in -= delta
	if _redraw_in <= 0.0:
		redraw()
	marks.visible = not shell.covered() and _fight == null
	if marks.visible:
		var free: Rect2 = shell.area()
		var top: float = shell.busy_top()
		marks.follow(colony, Rect2(free.position.x, top, free.size.x, shell.size.y - shell.low() - NEWS_ROW - top), delta, shell.holds())


func _unhandled_input(event: InputEvent) -> void:
	if colony == null or shell.covered():
		return
	if event is InputEventScreenTouch and event.pressed and not shell.area().has_point(event.position):
		return
	colony.touch(event)


## Shows the empire's state. Runs every second, so it only sets what changed.
func redraw() -> void:
	_redraw_in = 1.0
	var empire: RefCounted = EmpireRun.current()
	var buildings: Array = empire.buildings()
	var offers: Dictionary = {}
	for o: Dictionary in empire.buildable():
		offers[o["type"]] = o
	colony.show_buildings(buildings, offers)
	var status: Dictionary = empire.status()
	var have: Dictionary = empire.resources()
	var full: Dictionary = {}
	for id: String in have:
		full[id] = float(have[id]["amount"]) / maxf(1.0, float(have[id]["cap"]))
	colony.rampart.show_towers(status["towers"])
	colony.rampart.alarm(shell.under_attack() or shell.swarm_nears() or _fight != null, Palette.DANGER if shell.under_attack() else Palette.HIVE)
	if shell.under_attack() or shell.swarm_nears():
		if not marks.has("alarm"):
			marks.add({"id": "alarm", "at": Plan.GATE, "icon": "alert", "color": Palette.DANGER, "stays": true})
	else:
		marks.remove("alarm")
	var note: String = ""
	for boost: Dictionary in empire.boosts():
		if bool(boost["active"]):
			note = boost["id"]
	var idle: bool = int(status["builders_busy"]) < int(status["builders"])
	var now: int = EmpireRun.now()
	for view: BuildingView in colony.views.values():
		view.show_time(now)
		view.show_stock(full)
		view.show_note(note)
		_show_bubble(view, idle)


func _show_bubble(view: BuildingView, builder_idle: bool) -> void:
	var b: Dictionary = view.data
	if Plan.PRODUCES.has(view.type) and int(b["waiting"]) > 0:
		var share: float = float(b["waiting"]) / maxf(1.0, float(b["waiting_cap"]))
		if share > 0.04:
			view.show_bubble(Plan.PRODUCES[view.type], share >= NEARLY_FULL)
			return
	if view.type == "hospital" and str(EmpireRun.current().hospital()["blocked"]).is_empty():
		view.show_bubble("army", true)
	elif view.type == "watchtower" and (not shell.attacks().is_empty() or shell.swarm_nears()):
		view.show_bubble("alert", true)
	elif view.type == "research_lab" and Research.idle(EmpireRun.current()):
		view.show_bubble("lab")
	elif view.type == "rift_gate" and _rift_waiting() > 0:
		view.show_bubble("alloy", _rift_waiting() >= NEARLY_FULL * _rift_most())
	elif builder_idle and not view.upgrading() and str(b["blocked"]).is_empty():
		view.show_bubble("up")
	else:
		view.show_bubble("")


## What the Rift Gate has collected, all resources together.
func _rift_waiting() -> int:
	return _sum(EmpireRun.current().rift()["waiting"])


func _rift_most() -> int:
	var rift: Dictionary = EmpireRun.current().rift()
	return maxi(1, _sum(rift["yield_per_hour"]) * int(rift["waiting_hours_max"]))


static func _sum(amounts: Dictionary) -> int:
	var out: int = 0
	for id: String in amounts:
		out += int(amounts[id])
	return out


func _on_bubble(view: BuildingView) -> void:
	if view.type == "rift_gate" and _rift_waiting() > 0:
		if shell.send("collect_rift"):
			colony.flash(view, Palette.HIVE)
		return
	if Plan.PRODUCES.has(view.type) and int(view.data["waiting"]) > 0:
		_collect(view)
	elif view.type == "watchtower" and (not shell.attacks().is_empty() or shell.swarm_nears()):
		shell.open("alarm")
	else:
		_open_building(view)


func _open_building(view: BuildingView) -> void:
	_show(view)
	shell.open("building", view.id)


## One tap collects from every building of the kind.
func _collect(view: BuildingView) -> void:
	var resource: String = Plan.PRODUCES[view.type]
	var before: int = int(EmpireRun.current().resources()[resource]["amount"])
	for other: BuildingView in colony.views.values():
		if other.type != view.type or int(other.data["waiting"]) <= 0:
			continue
		var refused: String = EmpireRun.command("collect", [other.id])
		if not refused.is_empty():
			shell.refuse(refused)
			break
		colony.flash(other, Look.RESOURCE_COLORS[resource])
		_fly_up(other, resource)
	var gained: int = int(EmpireRun.current().resources()[resource]["amount"]) - before
	if gained > 0:
		shell.toast("+%s %s" % [Clock.number(gained), S.t("resource." + resource)])
	shell.changed()


## Icons fly from the building to the bar at the top.
func _fly_up(view: BuildingView, resource: String) -> void:
	if Detail.low:
		return
	var to := Vector2(60.0 + Look.RESOURCES.find(resource) * 190.0, 44.0)
	for i in 5:
		var icon := Sprite2D.new()
		icon.texture = Plan.icon(resource)
		icon.scale = Vector2.ONE * 0.5
		icon.position = colony.to_screen(view.position + Vector2(randf_range(-30, 30), view.top() + randf_range(-20, 20)))
		shell.add_child(icon)
		var tween: Tween = icon.create_tween()
		tween.tween_interval(i * 0.05)
		tween.tween_property(icon, "position", to, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(icon.queue_free)


## The fight at the wall, then how it went. Under an open sheet there's nothing to see: only the news.
func _show_fight(report: Dictionary) -> void:
	if shell.covered() or _fight != null or EmpireRun.now() - int(report["at"]) > FRESH_S:
		shell.tell_swarm(report)
		return
	shell.quiet = true  # the guide would cover it
	_fight = colony.show_fight(report)
	_fight.over.connect(func() -> void:
		_fight = null
		shell.quiet = false
		shell.tell_swarm(report)
		redraw())


func _on_news(events: Array) -> void:
	redraw()
	_mark_done(events)
	for e: Dictionary in events:
		var report: Dictionary = Swarm.report_of(e)
		if not report.is_empty():
			_show_fight(report)
		if str(e["kind"]) == "built":
			for view: BuildingView in colony.views.values():
				if view.type == str(e.get("type", "")) and view.level == int(e.get("level", 0)):
					colony.flash(view, Palette.HEAT)


## A mark for every job these events say is done, on the building it was done in.
func _mark_done(events: Array) -> void:
	for e: Dictionary in events:
		var view: BuildingView = null
		var icon: String = "up"
		match str(e["kind"]):
			"built":
				view = colony.views.get(str(e["building"]))
			"trained":
				view = colony.view_of(_trained_in(e["unit"]))
				icon = "army"
			"healed":
				view = colony.view_of("hospital")
				icon = "army"
			"researched":
				view = colony.view_of("research_lab")
				icon = "lab"
		if view != null:
			marks.add({"id": view.id, "at": view.position, "icon": icon, "color": Palette.HEAT})


static func _trained_in(unit: String) -> String:
	for u: Dictionary in EmpireRun.rules()["units"]:
		if str(u["id"]) == unit:
			return u["building"]
	return ""


func _go_to_mark(mark: Dictionary) -> void:
	colony.look_closely(mark["at"], 0.5)


## what: a building's type or its id.
func show_one(what: String) -> void:
	_show(colony.views[what] if colony.views.has(what) else colony.view_of(what))


func _open_plot(type: String) -> void:
	colony.look_closely(colony.plot_at(type), 0.2)
	shell.open("plot", type)


## Glides to a building, high enough that its sheet doesn't cover it.
func _show(view: BuildingView) -> void:
	if view != null:
		colony.look_closely(view.position, 0.2)
