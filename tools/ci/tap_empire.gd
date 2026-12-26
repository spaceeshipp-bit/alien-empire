extends "tap_player.gd"
## Plays the empire game by touch, as a new player: the app opens on the base;
## collect, upgrade, train and build there; scout and attack from the map; read
## why it went as it did; enter the Rift; be attacked; close the app and come back.
## Waits are skipped by moving the empire's clock on (EmpireRun.skip), never timed.
##
##   godot --path client --script <abs>/tools/ci/tap_empire.gd -- [--shots <folder>] [--only _developer,_thrones]
##
## Run it with its own XDG_DATA_HOME: it starts from a player with no save.

const EmpireRun := preload("res://game/empire_run.gd")
const SaveFile := preload("res://game/save_file.gd")
const AbilityText := preload("res://game/ability_text.gd")
const Advice := preload("res://game/base/advice.gd")
const Chances := preload("res://game/base/chances.gd")
const Threats := preload("res://game/base/threats.gd")
const Thrones := preload("res://game/base/thrones.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const S := preload("res://game/strings.gd")

var _base: Node
var _shell: Control
var _ended: Dictionary = {}  # the sections that ran to their last line


func _run() -> void:
	_shots = _arg("--shots")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _open("Base")
	for section: String in ["_at_home", "_look_around", "_on_the_map", "_reports", "_heroes", "_rift", "_come_back", "_under_attack", "_many_threats", "_together", "_out_there", "_lost_camp", "_others_first", "_guild_goal", "_lab", "_wreck", "_convoy", "_lose_to_a_swarm", "_lose_a_raid", "_breached", "_bad_night", "_developer", "_trials", "_thrones"]:
		if not _arg("--only").is_empty() and not _arg("--only").split(",").has(section):
			continue
		await call(section)
		_expect(_ended.has(section), "%s ran to its end" % section.trim_prefix("_"))
	_done()


## Waits for a scene, by its root's name, and for the shell in it.
func _open(scene: String) -> void:
	var there: bool = await _until(func() -> bool: return current_scene != null and current_scene.name == scene and current_scene.is_node_ready())
	_expect(there, "%s opens" % scene)
	await _wait(0.5)
	_base = current_scene
	if _base.get("colony") != null:  # the first look at the city, from afar
		_expect(await _until(func() -> bool: return not _base.colony.gliding()), "the view comes to rest")
	_ui = null
	for node: Node in current_scene.find_children("*", "Control", true, false):
		if node.has_method("open_type"):
			_shell = node as Control
	if _shell != null and is_instance_valid(_shell):
		_ui = _shell


func _empire() -> RefCounted:
	return EmpireRun.current()


## A finger on the colony, which listens to touches rather than the mouse.
func _touch(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = down
		event.position = at
		root.push_input(event, true)
		await process_frame
		await process_frame


## Taps a button by its name. News may build the sheet again at any frame, and with it
## the button, so it's looked for again after every wait.
func _press_node(node_name: String, inside: Node = null) -> void:
	await _until(func() -> bool: return current_scene != _base or not is_instance_valid(_base) or _base.get("_fight") == null)  # a swarm at the wall has the screen
	await _until(func() -> bool: return not _shell.locked())
	await process_frame  # what was just built has its place only after this
	await process_frame
	var button: Button = _find(node_name, inside)
	var box: ScrollContainer = _shell._scroll
	for i in 5:
		if button == null or not box.is_ancestor_of(button):
			break
		box.ensure_control_visible(button)
		await process_frame
		await process_frame
		var still: bool = is_instance_valid(button) and button.is_inside_tree()
		button = _find(node_name, inside)
		if still:
			break
	_expect(button != null and button.is_visible_in_tree() and not button.disabled, "%s can be pressed" % node_name)
	if button != null:
		await _tap(button.get_global_rect().get_center())


## inside: a card to look in, for a name that's on several. Null once it's gone.
func _find(node_name: String, inside: Variant) -> Button:
	if inside == null:
		return current_scene.find_child(node_name, true, false) as Button
	return (inside as Node).find_child(node_name, true, false) as Button if is_instance_valid(inside) else null


func _nav(id: String) -> void:
	await _press_node("Nav_" + id)


## Moves the empire's clock on until ok() is true.
func _later(ok: Callable, step: int = 60, most: int = 40) -> bool:
	for i in most:
		if ok.call():
			return true
		EmpireRun.skip(step)
		_shell.beat()
		await process_frame
	return ok.call()


## No army of ours is out. One coming home mid-battle would add its loot to what a Rift level pays.
func _all_home() -> bool:
	return not _empire().marches().any(func(m: Dictionary) -> bool: return str(m["owner"]) == "home")


func _amount(id: String) -> int:
	return int(_empire().resources()[id]["amount"])


func _building(type: String) -> Dictionary:
	for b: Dictionary in _empire().buildings():
		if str(b["type"]) == type:
			return b
	return {}


# --- The base ------------------------------------------------------------------------

func _at_home() -> void:
	_expect(_shell.open_name().is_empty(), "nothing covers a new colony")
	_expect(_shell._guide.visible and _shell._guide._step == "collect", "the guide starts with collecting")
	await _shot("base")
	var extractor: Node2D = _base.colony.view_of("alloy_extractor")
	var alloy: int = _amount("alloy")
	await _touch(_base.colony.to_screen(extractor.position + extractor._bubble.position))
	_expect(_amount("alloy") > alloy, "a tap on the bubble collects")
	_expect(_shell.open_name().is_empty(), "and opens nothing")
	await _nexus()
	await _barracks()
	await _first_swarm()
	EmpireRun.skip(3600)
	_shell.beat()
	_expect(int(_building("command_nexus")["level"]) == 2, "an hour later the Nexus is level 2")
	var walkers: Dictionary = _empire().troops()["aegis_walker"]
	_expect(int(walkers["home"]) + int(walkers["wounded"]) > 11, "and there are more Walkers")
	_base.colony.look_at_place(_base.colony.plot_at("hospital"), 0.5, true)
	await _touch(_base.colony.to_screen(_base.colony.plot_at("hospital")))
	_expect(_shell.open_name() == "plot", "an empty plot shows what could stand there")
	await _shot("plot")
	await _press_node("Build")
	_expect(not _building("hospital").is_empty(), "the Hospital is being built")
	_expect(not _shell.covered(), "and the sheet makes way for it")
	await _wait(0.8)
	await _shot("building_site")
	_ended["_at_home"] = true


## Drags, a pinch, a finger on a slide, and the mark at the edge for a job done out of sight.
func _look_around() -> void:
	var colony: Node2D = _base.colony
	for b: Dictionary in _empire()._s["buildings"]:  # still at it when the view is elsewhere: seen done, it gets no mark
		if str(b["type"]) == "hospital":
			b["ends"] = _empire().clock() + 1800
	var nexus: Vector2 = colony.view_of("command_nexus").position
	colony.look_at_place(nexus, 0.5, true)
	var middle: Vector2 = colony.middle
	var from: Vector2 = colony.to_screen(nexus)
	await _finger_down(0, from)
	await _finger_to(0, from, from + Vector2(-160, 120))
	await _finger_up(0, from + Vector2(-160, 120))
	_expect(colony.middle.distance_to(middle) > 100.0, "a drag moves the base")
	_expect(not _shell.covered(), "and opens nothing, though it began on the Nexus")
	colony._speed = Vector2(900, 0)  # still sliding
	await _touch(colony.to_screen(nexus))
	_expect(not _shell.covered() and colony._speed.length() < 1.0, "a finger on a sliding base stops it, and opens nothing")
	colony.look_at_place(nexus, 0.5, true)
	var zoom: float = colony.zoom
	from = colony.to_screen(nexus)
	await _finger_down(0, from + Vector2(-60, 0))
	await _finger_down(1, from + Vector2(60, 0))
	await _finger_to(1, from + Vector2(60, 0), from + Vector2(180, 0))
	_expect(colony.zoom > zoom * 1.5, "two fingers apart bring it nearer")
	await _finger_to(1, from + Vector2(180, 0), from + Vector2(20, 0))
	_expect(colony.zoom < zoom, "and together, farther")
	await _finger_up(1, from + Vector2(20, 0))
	await _finger_up(0, from + Vector2(-60, 0))
	_expect(not _shell.covered(), "and a pinch opens nothing")
	await _shot("base_far")
	var hospital: String = _building("hospital")["id"]
	colony.look_at_place(colony.view_of("rift_gate").position, 0.5, true, 0.75)
	_expect(await _later(func() -> bool: return int(_building("hospital")["upgrade_ends"]) == 0), "the Hospital is done")
	if _shell.covered():
		await _press_node("Close")
	_expect(await _until(func() -> bool: return _base.marks.showing().has(hospital)), "a mark at the edge says so")
	await _shot("edge_mark")
	await _press_node("Mark_" + hospital)
	_expect(await _until(func() -> bool: return colony.shown().has_point(colony.view_of("hospital").position)), "a tap goes there")
	_expect(await _until(func() -> bool: return not _base.marks.has(hospital)), "seen, the mark is gone")
	_expect(not _shell.covered(), "and nothing opened under the finger")
	await _all_buildings()
	_ended["_look_around"] = true


## The button to every building: what's on it, the way to one of them, and what a sealed terrace says.
func _all_buildings() -> void:
	var colony: Node2D = _base.colony
	var barracks: Dictionary = _building("barracks")
	colony.look_at_place(colony.view_of("rift_gate").position, 0.5, true, 0.75)
	await _press_node("Buildings")
	_expect(_shell.open_name() == "buildings", "one tap lists every building")
	var cards: int = _shell._panel.find_children("Building_*", "Button", true, false).size()
	_expect(cards == _empire().buildings().size(), "each has a card")
	await _shot("buildings")
	await _press_node("Building_" + str(barracks["id"]))
	_expect(_shell.open_name() == "building" and _says(_shell, S.t("building.barracks")), "a second tap opens one")
	_expect(await _until(func() -> bool: return not colony.gliding() and colony.shown().has_point(colony.view_of("barracks").position)), "and the view goes there")
	await _press_node("Close")
	var places: Array = Plan.LATER.values()
	colony.look_at_place(places[0], 0.5, true, 0.6)
	await _until(func() -> bool: return _shell._toast_left <= 0.0 and _shell._toasts.is_empty())
	await _touch(colony.to_screen(places[0]))
	_expect(not _shell.covered() and _says(_shell, S.t("base.later")), "a sealed terrace says it opens later")
	await _shot("sealed")
	colony.look_at_place(colony.view_of("command_nexus").position, 0.5, true, 0.6)


func _finger_down(index: int, at: Vector2, down: bool = true) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = down
	event.position = at
	root.push_input(event, true)
	await process_frame


func _finger_up(index: int, at: Vector2) -> void:
	await _finger_down(index, at, false)


func _finger_to(index: int, from: Vector2, to: Vector2) -> void:
	for i in 8:
		var event := InputEventScreenDrag.new()
		event.index = index
		event.position = from.lerp(to, (i + 1) / 8.0)
		event.relative = (to - from) / 8.0
		root.push_input(event, true)
		await process_frame


func _nexus() -> void:
	await _touch(_base.colony.to_screen(_base.colony.view_of("command_nexus").position))
	_expect(_shell.open_name() == "building", "a tap on the Nexus opens it")
	await _wait(0.5)
	await _shot("nexus")
	await _press_node("Upgrade")
	_expect(int(_building("command_nexus")["upgrade_ends"]) > 0, "the upgrade starts")
	await _press_node("Close")
	_expect(not _shell.covered(), "the sheet closes")


func _barracks() -> void:
	_expect(_shell._guide._step == "train", "the guide moved on to training")
	await _press_node("ShowMe")
	await _shot("barracks")
	var card: Node = _shell.find_child("Unit_aegis_walker", true, false)
	await _press_node("Max", card)
	await _press_node("Train", card)
	_expect(int(_empire().troops()["aegis_walker"]["training"]) > 1, "Walkers are in training")
	await _press_node("Close")


# --- The map and what comes of it ------------------------------------------------------

## The first swarm of the Chorus: the alarm says who it is, the hint how to be ready, the
## fight shows at the wall, and the report says what it paid.
func _first_swarm() -> void:
	_expect(await _later(func() -> bool: return bool(_empire().invasion()["coming"]), 30, 60), "the Chorus sets out in the first half hour")
	_shell.beat()
	await _until(func() -> bool: return not _shell.covered() and _shell._alarm.is_visible_in_tree())
	_expect(bool(_empire().invasion()["first"]) and not _shell.under_attack(), "it's the first, and no rival")
	_expect(_shell._alarm_text.text == S.t("threat.swarm"), "the alarm says it's the Chorus")
	_expect(_says(_shell, S.t("guide.swarm")), "a hint says to get ready")
	await _shot("swarm_alarm")
	await _press_node("ShowMe")
	await _wait(0.4)
	_expect(_shell.open_name() == "alarm" and _says(_shell, S.t("swarm.first")), "and shows how")
	_expect(_says(_shell, S.t("swarm.lose")), "it says what losing costs")
	await _shot("swarm_ready")
	await _press_node("Close")
	await _swarm_lands("swarm_fight")
	var r: Dictionary = _swarms()[0]
	_expect(r["won"], "a new base with its troops home breaks it")
	await _nav("reports")
	await _press_node("Report_" + str(r["id"]))
	_expect(_says(_shell, S.t("report.swarm.won")) and _says(_shell, S.t("report.earned", [Look.words(r["loot"])])), "the report says so, and what it paid")
	await _shot("swarm_won")
	await _press_node("Close")


func _swarm_lands(shot: String) -> void:
	var before: int = _swarms().size()
	_expect(await _later(func() -> bool: return _swarms().size() > before, 15, 200), "it lands")
	_expect(_base._fight != null, "and the fight shows at the wall")
	await _wait(3.4)
	await _shot(shot)
	_expect(await _until(func() -> bool: return _base._fight == null), "the fight ends")


## Called early, with the wall's guns and nobody home: lost, at no cost to the stores.
func _lose_to_a_swarm() -> void:
	var kept: Dictionary = {}
	for unit: String in _empire()._s["units"]:
		kept[unit] = int(_empire()._s["units"][unit]["home"])
		_empire()._s["units"][unit]["home"] = 0
	_empire()._s["units"]["aegis_walker"]["home"] = 1
	if not bool(_empire().invasion()["coming"]):
		_base.colony.look_at_place(_base.colony.view_of("watchtower").position, 0.5, true)  # the last fight left the view at the wall
		await _wait(0.2)
		await _touch(_base.colony.to_screen(_base.colony.view_of("watchtower").position))
		await _wait(0.4)
		await _shot("swarm_call")
		var i: Dictionary = _empire().invasion()
		_expect(_says(_shell, S.t("swarm.size", [int(i["called_supply"]), int(_empire().status()["army_supply"])])), "it says how big the swarm would be")
		_expect(_says(_shell, Look.words(i["reward"])), "and what breaking it pays")
		await _press_node("CallSwarm")
		await _press_node("Close")
	_expect(bool(_empire().invasion()["coming"]), "a swarm can be called")
	var had: Array = [_amount("alloy"), _amount("energy")]
	await _swarm_lands("swarm_breaks_in")
	var r: Dictionary = _swarms()[0]
	_expect(not r["won"], "one Trooper doesn't hold the wall")
	_expect([_amount("alloy"), _amount("energy")] == had, "nothing left the stores")
	await _nav("reports")
	await _press_node("Report_" + str(r["id"]))
	_expect(_says(_shell, S.t("report.swarm.cost")), "the report says what it cost")
	_expect(_shell.find_child("Revenge", true, false) == null, "there's nobody to strike back at")
	await _shot("swarm_lost")
	await _press_node("Close")
	for unit: String in kept:
		_empire()._s["units"][unit]["home"] = kept[unit]
	_ended["_lose_to_a_swarm"] = true


func _on_the_map() -> void:
	_expect(_shell._guide._step == "send_scout", "the guide moved on to scouting")
	await _press_node("ShowMe")
	await _open("World")
	await _shot("map")
	await _press_node("Order_scout")
	_expect(_shell.own_marches().size() == 1, "a scout is on its way")
	_expect(await _later(func() -> bool: return _reports_of("scout").size() > 0), "its report comes in")
	await _until(func() -> bool: return _shell._guide.visible)
	await _press_node("ShowMe")
	await _wait(0.5)
	await _press_node("Order_attack")
	await _wait(0.5)
	await _press_node("fill")
	await _shot("army")
	await _press_node("Send")
	var out: Array = _shell.own_marches().filter(func(m: Dictionary) -> bool: return str(m["order"]) == "attack")
	_expect(out.size() == 1, "the army marches")
	await _wait(0.5)
	await _shot("march")
	_only_we_reach(str(out[0]["to_site"]))
	_expect(await _later(func() -> bool: return _reports_of("battle").size() > 0), "it fights")
	_expect(_shell.unread_reports() >= 2 and _shell._badge.visible, "the reports wait, with a badge")
	_ended["_on_the_map"] = true


## Neighbors on their way to a site turn back. One who gets there first leaves nothing to fight, as the game means it.
func _only_we_reach(site: String) -> void:
	for march: Dictionary in _empire()._s["marches"].values():
		if str(march["owner"]) != "home" and str(march["to_site"]) == site and str(march["phase"]) == "out":
			_empire()._go_home(march)


func _reports_of(kind: String) -> Array:
	return _empire().reports().filter(func(r: Dictionary) -> bool: return str(r["kind"]) == kind and not bool(r.get("invasion", false)))


func _swarms() -> Array:
	return _empire().reports().filter(func(r: Dictionary) -> bool: return bool(r.get("invasion", false)))


func _reports() -> void:
	await _nav("reports")
	_expect(_shell.open_name() == "reports", "Reports opens over the map")
	await _wait(0.4)
	await _shot("reports")
	var battle: Dictionary = _reports_of("battle")[0]
	await _press_node("Report_" + str(battle["id"]))
	_expect(_shell._panel.arg == str(battle["id"]), "a tap opens the battle")
	_expect(not (battle["why"] as Array).is_empty(), "it says why")
	await _shot("battle_report")
	await _nav("base")
	await _open("Base")
	_ended["_reports"] = true


## Everything at work and nothing to spend: the base points at the Rift, once.
func _nothing_else_to_do() -> void:
	_expect(await _later(_all_home, 30, 60), "every army is home")
	var state: Dictionary = _empire()._s
	var stock: Dictionary = (state["res"] as Dictionary).duplicate(true)
	var units: Dictionary = (state["units"] as Dictionary).duplicate(true)
	for b: Dictionary in state["buildings"]:
		if b.has("held"):
			b["held"] = 0
	for id: String in state["res"]:
		state["res"][id] = 0
	for unit: String in state["units"]:
		state["units"][unit]["home"] = 0
		state["units"][unit]["wounded"] = 0
	_shell._guide.refresh()
	_expect(_shell._guide.visible and _shell._guide._step == "rift", "with everything at work, the base points at the Rift")
	await _shot("rift_next")
	await _press_node("ShowMe")
	await _wait(0.4)
	_expect(_shell.find_child("EnterRift", true, false) != null, "and the way there is one tap")
	await _press_node("Close")
	await _press_node("CloseGuide")
	_expect(not _shell._guide.visible, "told no, it stops")
	state["units"] = units
	await _a_long_wait()
	state["res"] = stock
	_shell.beat()


## In the first half hour the Rift is offered as soon as nothing can be started for a while, with the army still at home.
func _a_long_wait() -> void:
	var state: Dictionary = _empire()._s
	var started: int = state["started"]
	var rested: int = _shell._guide._rift_after
	state["started"] = _empire().clock()
	_shell._guide._rift_after = 0
	var wounded: Dictionary = {}
	for unit: String in state["units"]:
		wounded[unit] = state["units"][unit]["wounded"]
		state["units"][unit]["wounded"] = 0
	_expect(not Advice.all_waits(_shell), "the army could still go out")
	_shell._guide.refresh()
	_expect(_shell._guide.visible and _shell._guide._step == "rift" and _says(_shell._guide, S.t("guide.wait")), "a new player who has to wait is offered the Rift anyway")
	await _shot("rift_wait")
	state["res"]["alloy"] = 2000000  # in thousandths
	state["res"]["energy"] = 2000000
	_shell._guide.refresh()
	_expect(_shell._guide._step != "rift", "not when there is something to build")
	state["res"]["alloy"] = 0
	state["res"]["energy"] = 0
	state["started"] = _empire().clock() - 3600
	_shell._guide.refresh()
	_expect(_shell._guide._step != "rift", "nor after the first half hour")
	for unit: String in wounded:
		state["units"][unit]["wounded"] = wounded[unit]
	state["started"] = started
	_shell._guide._rift_after = rested


## The army's screen leads to all fourteen; eleven are locked, and a tap shows any of them.
func _heroes() -> void:
	_shell.open("army")
	await _wait(0.4)
	await _press_node("Heroes")
	await _wait(0.4)
	_expect(_shell.open_name() == "heroes", "the army's screen leads to the heroes")
	var locked: Array = _empire().heroes().filter(func(c: Dictionary) -> bool: return c["locked"])
	_expect(locked.size() == 11 and _empire().commanders().size() == 3, "three are in the colony, eleven are not")
	_expect(not _says(_shell, S.t("heroes.locked")), "the first one shown is one of yours")
	await _shot("heroes")
	await _press_node("Hero_knell")
	await _wait(0.4)
	_expect(_says(_shell, S.t("hero.knell.role")) and _says(_shell, S.t("heroes.locked")), "a locked one can be read about, and says so")
	await _shot("heroes_locked")
	await _press_node("Close")
	_ended["_heroes"] = true


func _rift() -> void:
	await _nothing_else_to_do()
	_base.colony.look_at_place(_base.colony.view_of("rift_gate").position, 0.4, true)
	await process_frame
	await _touch(_base.colony.to_screen(_base.colony.view_of("rift_gate").position))
	await _wait(0.4)
	await _shot("rift_gate")
	var had: Dictionary = _rift_worth()
	await _press_node("Commander_harrier")
	await _press_node("EnterRift")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Battle")
	await _wait(0.6)
	_ui = current_scene._hud
	_expect(str(EmpireRun.rift_run["commander"]) == "harrier" and current_scene._stage_id == str(_empire().rift()["stage"]), "the Rift's first level is played, with the commander picked")
	await _tap_button("II")
	await _tap_button(S.t("hud.quit"))
	await _open("Base")
	_expect(_shell.open_name() == "building" and EmpireRun.rift_run.is_empty(), "leaving it leads back to the gate")
	_expect(_rift_worth() == had, "leaving midway pays nothing and opens nothing")
	await _news_under_a_finger()
	for leader: String in ["harrier", "tempest", "bastion"]:
		_expect(await _later(func() -> bool: return str(_commander(leader)["busy"]).is_empty() and _all_home()), "%s is home to lead, and so is every army" % leader)
		_shell.reopen()
		await _lose_the_rift(leader)
		await _win_the_rift(leader)
	await _rift_yield()
	await _press_node("Close")
	_ended["_rift"] = true


## News between a finger going down and up builds the sheet again only once it's up: the tap counts.
func _news_under_a_finger() -> void:
	await _until(func() -> bool: return not _shell.locked())
	var button: Button = _find("Commander_tempest", null)
	var at: Vector2 = button.get_global_rect().get_center()
	_press(at, true)
	_empire()._s["healing"] = {"units": {"aegis_walker": 1}, "ends": _empire().clock() + 1}
	EmpireRun.skip(2)
	_shell.beat()
	await process_frame
	await process_frame
	_expect(is_instance_valid(button) and button.is_inside_tree(), "the sheet stands still under a finger")
	_press(at, false)
	_expect(_shell._panel._picked == "tempest", "and the tap counts")
	await process_frame
	await process_frame
	_expect(not _shell._stale, "then the news shows")


## All a Rift level can change: the stores, what the commander knows, the level, its best and its yield.
func _rift_worth() -> Dictionary:
	var stores: Dictionary = {}
	for id: String in _empire().resources():
		stores[id] = _amount(id)
	var gate: Dictionary = _empire().rift()
	return {"stores": stores, "xp": int(_commander("harrier")["xp"]), "level": int(gate["level"]), "stage": gate["stage"], "first": gate["first_clear"], "hourly": gate.get("hourly", {}), "waiting": gate["waiting"]}


## Through the gate with this commander, to the battle.
func _enter_the_rift(leader: String) -> Node:
	await _press_node("Commander_" + leader)
	await _shot("gate_%s" % leader)
	if not _shell._panel._spelled_out:
		await _press_node("RiftDetails")
	var rift: Dictionary = _empire().rift()
	var spec: Dictionary = _empire().rift_battle(int(rift["level"]), leader)["rift"]
	_expect(_says(_shell, AbilityText.does(spec["ability"], _commander(leader)["ability"])), "the gate says what %s's ability does" % leader)
	_expect(_says(_shell, S.t("rift.adds").get_slice("{0}", 1).get_slice("{", 0)) and _says(_shell, S.t("rift.stronger").get_slice("{", 0)), "and what they add, now and later")
	if int(rift["difficulty_bp"]) > 10000:
		_expect(_says(_shell, S.t("rift.harder", [AbilityText.percent(int(rift["difficulty_bp"]) - 10000)])), "and how much tougher the aliens are")
	await _shot("gate_%s_%d" % [leader, rift["level"]])
	await _press_node("EnterRift")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Battle")
	await _wait(0.8)
	var battle: Node = current_scene
	_ui = battle._hud
	_expect(int(battle._spec_data["rift"]["difficulty_bp"]) == int(rift["difficulty_bp"]), "the level is played at its own difficulty")
	return battle


## Steps the battle, faster than anyone could watch, until a crowd has come within reach of
## the towers; then uses the ability as a player does, and sees it work.
func _use_the_ability(battle: Node, leader: String, shot: String) -> void:
	var sim: RefCounted = battle._battle
	var button: Control = battle._hud.ability
	var spot: Vector2i = Vector2i.ZERO
	while not battle._ended:
		battle._step()
		spot = _crowd(battle)
		if spot.x >= 0:
			break
	_expect(spot.x >= 0, "a crowd of aliens comes")
	await _until(func() -> bool: return button.ready_now())
	await _tap(button.get_global_rect().get_center())
	if leader != "harrier":
		_expect(button.aiming and battle._map.aim_radius > 0.0, "a tap on the button aims")
		var at: Vector2 = battle._map.get_global_transform_with_canvas() * ((Vector2(_crowd(battle, 1)) + Vector2(0.5, 0.5)) * battle._map.tile_px)
		_press(at, true)
		await process_frame
		await _shot(shot + "_aim")
		_press(at, false)
	_expect(await _until(func() -> bool: return sim.ability_ready_tick > 0), "%s's ability goes off" % leader)
	await _shot(shot + "_hit")
	_expect(not button.aiming and not button.ready_now(), "and has to recharge")
	_expect(battle._map.ability_hits > 0 or leader == "harrier", "it hit %d aliens" % battle._map.ability_hits)
	var log: Array = sim.command_log().filter(func(c: Dictionary) -> bool: return str(c["type"]) == "ability")
	_expect(log.size() == 1, "it's in the replay, once")
	await _wait(0.6)
	await _shot(shot + "_after")
	await _tap(button.get_global_rect().get_center())
	_expect(sim.command_log().filter(func(c: Dictionary) -> bool: return str(c["type"]) == "ability").size() == 1 and not button.aiming, "a tap too soon does nothing")


## The tile with the most aliens around it, or (-1, -1) while fewer than least are there.
static func _crowd(battle: Node, least: int = 5) -> Vector2i:
	var best := Vector2i(-1, -1)
	var most: int = least - 1
	var all: Array = battle._map._aliens.values()
	for a: Node2D in all:
		if a.to.y < battle._map.tile_px * 3.0:
			continue
		var n: int = all.filter(func(b: Node2D) -> bool: return b.to.distance_to(a.to) < battle._map.tile_px * 1.8).size()
		if n > most:
			most = n
			best = Vector2i((a.to / battle._map.tile_px).floor())
	return best


## Played to the end with nothing built: lost, ability and all, and worth nothing.
func _lose_the_rift(leader: String) -> void:
	var had: Dictionary = _rift_worth()
	var battle: Node = await _enter_the_rift(leader)
	await _tap(battle._hud.ability.get_global_rect().get_center())
	_expect(not battle._hud.ability.aiming and battle._battle.command_log().is_empty(), "the ability waits for the first wave")
	await _tap_button("Start wave 1")
	await _use_the_ability(battle, leader, "lose_" + leader)
	while not battle._ended:
		battle._step()
	await _wait(1.0)
	_expect(battle._battle.outcome != 1, "with no towers the level is lost, whoever leads")
	await _shot("rift_lost_" + leader)
	for said: String in [S.t("rift.unpaid", [had["level"]]), S.t("end.leaked").get_slice("{", 0)]:
		_expect(_says(_ui, said), "the end screen says: " + said)
	await _tap_button(S.t("dev.back"))
	await _open("Base")
	_expect(_rift_worth() == had, "losing pays nothing and opens nothing")
	_expect(_shell.open_name() == "building", "back at the gate after a loss")


func _says(where: Node, text: String) -> bool:
	return where.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.is_visible_in_tree() and l.text.contains(text))


## The level played to its end and won: what the end screen promises is in the
## stores, the commander learned from it, and the gate pays by the hour.
func _win_the_rift(leader: String) -> void:
	var before: Dictionary = _empire().rift()
	var knew: Dictionary = _commander(leader)
	var battle: Node = await _enter_the_rift(leader)
	await _tap_button("Start wave 1")
	battle._autoplay = true  # the autoplay builder builds, faster than anyone could
	await _use_the_ability(battle, leader, "win_" + leader)
	var had: Dictionary = {}
	for id: String in _empire().resources():
		had[id] = [_amount(id), int(_empire().resources()[id]["cap"])]
	while not battle._ended:
		battle._step()
	for id: String in had:
		_expect(_amount(id) == maxi(had[id][0], mini(had[id][1], had[id][0] + int(before["first_clear"].get(id, 0)))), "the %s is in the stores: %d, was %d of %d" % [id, _amount(id), had[id][0], had[id][1]])
	await _wait(1.0)
	_expect(battle._battle.outcome == 1, "level %d is won" % int(before["level"]))
	await _shot("rift_won_" + leader)
	var paid: String = S.t("rift.paid", [Look.words(before["first_clear"]), int(before["first_clear"]["xp"])])
	_expect(_says(_ui, paid), "the end screen says what it paid: " + paid)
	await _tap_button(S.t("dev.back"))
	await _open("Base")
	var knows: Dictionary = _commander(leader)
	_expect(int(knows["level"]) > int(knew["level"]) or int(knows["xp"]) > int(knew["xp"]), "%s learned from it" % leader)
	_expect(int(_empire().rift()["level"]) == int(before["level"]) + 1, "the next level opens")
	_expect(_shell.open_name() == "building", "back at the gate")


func _rift_yield() -> void:
	EmpireRun.skip(3 * 3600)
	_shell.beat()
	_shell.reopen()
	await _wait(0.5)
	var waits: Dictionary = _empire().rift()["waiting"]
	_expect(int(waits["alloy"]) > 0, "three hours later the gate has a yield: %s" % waits)
	var alloy: int = _amount("alloy")
	var room: int = int(_empire().resources()["alloy"]["cap"]) - alloy
	await _shot("rift_yield")
	await _press_node("CollectRift")
	_expect(_amount("alloy") == alloy + mini(room, int(waits["alloy"])), "a tap brings it in")


func _commander(id: String) -> Dictionary:
	return _empire().commanders().filter(func(c: Dictionary) -> bool: return str(c["id"]) == id)[0]


## The app closed for three hours.
func _come_back() -> void:
	var level: int = int(_building("command_nexus")["level"])
	var troops: int = int(_empire().troops()["aegis_walker"]["home"])
	EmpireRun.save()
	EmpireRun.close()
	var saved: Dictionary = SaveFile.read(EmpireRun.SAVE)
	saved["skew"] = int(saved["skew"]) + 3 * 3600
	SaveFile.write(EmpireRun.SAVE, saved)
	change_scene_to_file(EmpireRun.BASE_SCENE)
	await process_frame
	await _open("Base")
	_expect(_shell.open_name() == "away", "coming back tells what happened")
	_expect(int(_building("command_nexus")["level"]) == level and int(_empire().troops()["aegis_walker"]["home"]) >= troops, "the colony is as it was left")
	_expect(int(_building("alloy_extractor")["waiting"]) > 150, "and three hours of alloy wait")
	await _shot("away")
	await _press_node("Close")
	_ended["_come_back"] = true


## A rival marches on the base. When they choose to is the rules' own business
## (client/empire/empire_tests.gd), so this one is sent.
func _under_attack() -> void:
	var rivals: Array = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	_only_our_raids()
	_empire()._depart(str(rivals[0]["id"]), "attack", _empire()._spot("home"), "home", {"aegis_walker": 40})
	_shell.beat()
	_expect(_shell.under_attack() and _base.colony.rampart.alarmed, "a rival is coming, and the wall wakes")
	_expect(_shell._alarm.visible, "the alarm shows")
	await _wait(0.4)
	if _shell.covered():
		await _press_node("Close")
	await _shot("alarm")
	_base.colony.look_at_place(_base.Plan.NEXUS, 0.5, true, 0.75)
	_expect(await _until(func() -> bool: return _base.marks.showing().has("alarm")), "a red mark points to the gate")
	await _press_node("Mark_alarm")
	_expect(await _until(func() -> bool: return _base.colony.shown().has_point(_base.Plan.GATE) and not _base.marks.showing().has("alarm")), "a tap shows the gate")
	await _shot("gate_alarm")
	await _press_node("Alarm")
	await _wait(0.4)
	await _shot("alarm_sheet")
	await _press_node("Close")
	await _press_node("Answer_shelter")
	var hidden: int = 0
	for unit: String in _empire().troops():
		hidden += int(_empire().troops()[unit]["sheltered"])
	_expect(hidden > 0, "troops go to the shelter")
	_expect(await _later(func() -> bool: return _shell.attacks().is_empty(), 60, 60), "the attack lands")
	_expect(_reports_of("battle").any(func(r: Dictionary) -> bool: return not r["attacking"]), "and there's a report of it")
	await _nav("reports")
	await _press_node("Report_" + str(_reports_of("battle")[0]["id"]))
	_expect(_shell.find_child("Revenge", true, false) != null, "with the way back at them")
	await _shot("raided")
	await _press_node("Close")
	await _nav("ranks")
	await _wait(0.4)
	await _shot("ranks")
	_expect(_shell.open_name() == "ranks", "the standings open")
	await _press_node("Close")
	_ended["_under_attack"] = true


## The bar is about this kind of threat, and takes taps.
func _alarm_is(kind: String) -> bool:
	return await _until(func() -> bool: return not _shell.threats.is_empty() and str(_shell.threats[0]["kind"]) == kind and not _shell.alarm_locked())


## A camp out, and at once: a raid on it, one on the base, and the Chorus. The bar shows the
## most pressing with its own answers, the others under it, and the sheet has them all.
func _many_threats() -> void:
	_only_our_raids()
	var e: RefCounted = _empire()
	_expect(await _later(func() -> bool: return _shell.own_marches().is_empty(), 60, 200), "nobody is out")
	e._s["units"]["aegis_walker"]["home"] = 40
	e._s["units"]["aegis_walker"]["sheltered"] = 0
	var spot: Array = e.WorldMap._near(e, e._spot("home"), 3, 7)
	_expect(EmpireRun.command("send", ["camp", spot, {"aegis_walker": 9}]) == "", "an army sets out to camp")
	var camps: Callable = func() -> Array: return _shell.own_marches().filter(func(m: Dictionary) -> bool: return str(m["order"]) == "camp" and str(m["phase"]) == "busy")
	_expect(await _later(func() -> bool: return not camps.call().is_empty(), 20, 60), "the camp stands")
	var camp: String = camps.call()[0]["to_site"]
	_expect(int(e.resources()["alloy"]["upkeep"]) > 0, "it costs upkeep")
	var rivals: Array = e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	_only_our_raids()
	var base_raid: Dictionary = e._depart(str(rivals[0]["id"]), "attack", e._spot("home"), "home", {"aegis_walker": 13})
	var camp_raid: Dictionary = e._depart(str(rivals[1]["id"]), "attack", e._spot(camp), camp, {"aegis_walker": 10})
	base_raid["arrives"] = e.clock() + 900
	camp_raid["arrives"] = e.clock() + 1500
	for m: Dictionary in [base_raid, camp_raid]:
		e._index.march(m["id"])
	var chorus: Dictionary = e._s["invasion"].duplicate(true)
	if not bool(e.invasion()["coming"]):
		e.Invasion._set_out(e, e.clock())
	_shell.beat()
	await _alarm_is("home")
	if _shell.covered():
		await _press_node("Close")
	var on: Array = _shell.threats.map(func(t: Dictionary) -> String: return str(t["kind"]))
	_expect(on.has("home") and on.has("camp") and on.has("swarm") and on[0] == "home", "all of them are in the alarm, the base first: %s" % [on])
	await _shot("many_threats")
	var id: String = str(camp_raid["id"])
	await _press_node("Threat_" + id)
	_expect(await _until(func() -> bool: return _shell.open_name() == "alarm" and _says(_shell, S.t("alarm.title_more", [Threats.all().size()]))), "a tap on one opens the list, with it on top")
	await _shot("many_threats_sheet")
	var card: Node = _shell._panel.find_child("Threat_" + id, true, false)
	await _press_node("Answer_let_go", card)
	_expect(not _shell.threats.any(func(t: Dictionary) -> bool: return str(t["id"]) == id), "let go, it leaves the bar")
	_expect(await _until(func() -> bool: return _says(_shell, S.t("threat.gone"))), "but not the list")
	await _press_node("Close")
	base_raid["arrives"] = e.clock() + 1500
	Threats.let_go.clear()
	camp_raid["arrives"] = e.clock() + 100
	for m: Dictionary in [base_raid, camp_raid]:
		e._index.march(m["id"])
	_shell.beat()
	_expect(await _alarm_is("camp"), "what lands next comes first")
	await _shot("camp_first")
	var sent: Callable = func(order: String) -> Array: return _shell.own_marches().filter(func(m: Dictionary) -> bool: return str(m["order"]) == order and str(m["phase"]) == "out")
	for order: String in ["reinforce", "ambush"]:
		camp_raid["arrives"] = e.clock() + 3000  # time enough for help from the base, and to meet it on the way
		base_raid["arrives"] = e.clock() + 9000
		for m: Dictionary in [base_raid, camp_raid]:
			e._index.march(m["id"])
		e._s["units"]["aegis_walker"]["home"] = 40
		_shell.open("alarm", id)
		await _until(func() -> bool: return _shell._panel != null and not _shell.locked())
		await _shot("answer_" + order)
		if order == "ambush":
			var odds: Array = Threats.ambush_odds(_shell.threats.filter(func(t: Dictionary) -> bool: return str(t["id"]) == id)[0])
			_expect(not odds.is_empty() and _says(_shell, str(odds[0])), "it says what the ambush is up against: %s" % [odds])
		await _press_node("Answer_" + order, _shell._panel.find_child("Threat_" + id, true, false))
		_expect(sent.call(order).size() == 1, "%s: an army sets out" % order)
		await _press_node("Close")
		if order == "reinforce":  # two marches are all it can have, and the camp is one
			EmpireRun.command("recall", [sent.call(order)[0]["id"]])
			_expect(await _later(func() -> bool: return _shell.own_marches().size() == 1, 10, 200), "the helpers are home again")
	_expect(sent.call("ambush")[0]["to_march"] == id, "the ambush is for the raid on the camp")
	var met: Callable = func() -> Array: return _reports_of("battle").filter(func(r: Dictionary) -> bool: return str(r["site_kind"]) == "march")
	_expect(await _later(func() -> bool: return not met.call().is_empty(), 60, 200), "they meet on the way")
	await _nav("reports")
	await _press_node("Report_" + str(met.call()[0]["id"]))
	_expect(met.call()[0]["won"] and _says(_shell, S.t("report.ambush.attack.won", [str(rivals[1]["name"])])), "and the report says the ambush won")
	await _shot("ambush_report")
	await _press_node("Close")
	_expect(not _shell.threats.any(func(t: Dictionary) -> bool: return str(t["id"]) == id), "the raid on the camp is over")
	_expect(EmpireRun.command("recall", [camps.call()[0]["id"]]) == "", "the camp packs up")
	base_raid["arrives"] = e.clock() + 600
	e._index.march(base_raid["id"])
	_expect(await _later(func() -> bool: return _shell.threats.is_empty(), 60, 60), "it all lands")
	_expect(await _later(_all_home, 60, 200), "everyone is home")
	e._s["invasion"] = chorus  # the Chorus can be called again, as before
	_expect(await _until(func() -> bool: return _base._fight == null), "and the fights are over")
	_ended["_many_threats"] = true


## Sets when a march lands, seconds from now.
func _lands_in(march: Dictionary, seconds: int) -> void:
	march["arrives"] = _empire().clock() + seconds
	_empire()._index.march(march["id"])


func _rivals() -> Array:
	return _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")


func _fights(kind: String, since: int) -> Array:
	return _reports_of("battle").filter(func(r: Dictionary) -> bool: return str(r["site_kind"]) == kind and int(r["at"]) >= since)


## Nobody out, nothing coming, and this many Troopers at home, all well.
func _fresh(troopers: int) -> void:
	_expect(await _later(func() -> bool: return _all_home() and _shell.threats.is_empty(), 60, 400), "nobody is out and nothing is coming")
	await _until(func() -> bool: return _base._fight == null)
	_only_our_raids()
	_stands_at(100)
	for unit: String in _empire()._s["units"]:
		for part: String in ["home", "wounded", "sheltered"]:
			_empire()._s["units"][unit][part] = 0
	_empire()._s["units"]["aegis_walker"]["home"] = troopers
	_shell.beat()
	if _shell.covered():
		await _press_node("Close")


## The Research Lab, from an empty plot to the first finished research.
func _lab() -> void:
	await _fresh(60)
	var e: RefCounted = _empire()
	for id: String in ["alloy", "energy"]:
		e._s["res"][id] = maxi(int(e._s["res"][id]), 3000000)
	await _until(func() -> bool: return _base._fight == null)
	if not e.buildings().any(func(b: Dictionary) -> bool: return str(b["type"]) == "research_lab"):
		_expect(await _later(func() -> bool: return int(e.status()["builders_busy"]) < int(e.status()["builders"]), 600, 100), "a builder is free")
		_shell.open_plot("research_lab")
		await _until(func() -> bool: return _shell.open_name() == "plot" and not _shell.locked())
		await _shot("lab_plot")
		await _press_node("Build")
	var lab: Dictionary = e._s["buildings"].values().filter(func(b: Dictionary) -> bool: return str(b["type"]) == "research_lab")[0] if e._s["buildings"] is Dictionary else e._s["buildings"].filter(func(b: Dictionary) -> bool: return str(b["type"]) == "research_lab")[0]
	_expect(await _later(func() -> bool: return int(lab["level"]) >= 1, 300, 60), "the Lab is built")
	if _shell.covered():
		await _press_node("Close")
	_shell.open_type("research_lab")
	_expect(await _until(func() -> bool: return _shell.open_name() == "building" and _says(_shell, S.t("research.needs_lab", [2]))), "a new Lab says what it needs first")
	await _shot("lab_new")
	await _press_node("Close")
	lab["level"] = 4
	for id: String in ["alloy", "energy"]:
		e._s["res"][id] = maxi(int(e._s["res"][id]), 3000000)
	_shell.beat()
	await _shot("lab_base")
	_shell.open_type("research_lab")
	await _until(func() -> bool: return _shell.open_name() == "building" and not _shell.locked())
	await _shot("lab")
	await _press_node("Research_light_weapons")
	_expect(str(e.lab()["node"]) == "light_weapons" and _says(_shell, S.t("research.going", [S.t("research.light_weapons"), 1])), "the first research is under way")
	await _shot("lab_going")
	await _press_node("Branch_economy")
	_expect(_says(_shell, S.t("research.production.about")) and _says(_shell, S.t("research.busy")), "the other branches wait for the Lab")
	_shell._toast_left = 0.0
	_shell.toast("News so long that it takes two lines, which is as much as any of it ever needs, and here it does")
	await _wait(0.2)
	await _shot("lab_economy")
	_expect(not _shell._toast.get_global_rect().intersects(_shell._title.get_global_rect()) and not _shell._toast.get_global_rect().intersects(_shell._sheet.find_child("Close", true, false).get_global_rect()), "a message covers neither the title nor the close button")
	await _press_node("Close")
	e._s["lab"]["ends"] = e.clock() + 30
	_expect(await _later(func() -> bool: return str(e.lab()["node"]).is_empty(), 20, 10), "it finishes")
	_expect(int(e.lab()["nodes"][0]["level"]) == 1, "and the bonus is in")
	_expect(await _until(func() -> bool: return _shell._toast.visible and _shell._toast_text.text == S.t("news.researched", [S.t("research.light_weapons"), 1])), "with a word about it")
	_ended["_lab"] = true


## Two rivals raid together: one is broken on its way, the other fights at the base.
func _together() -> void:
	await _fresh(60)
	var e: RefCounted = _empire()
	var since: int = e.clock()
	var two: Array = _rivals().slice(0, 2).map(func(site: Dictionary) -> String: return str(site["id"]))
	e.Rivals._raid(e, two.map(func(id: String) -> Dictionary: return {"site": e._s["sites"][id], "army": {"aegis_walker": 8}}))
	var pair: Array = _shell.attacks().map(func(m: Dictionary) -> Dictionary: return e._march(m["id"]))
	_expect(pair.size() == 2, "two armies set out")
	_lands_in(pair[0], 1800)
	_lands_in(pair[1], 1830)
	_shell.beat()
	await _alarm_is("home")
	_expect(_shell.threats.size() == 1 and _shell._alarm_text.text == S.t("threat.home.both"), "one threat of two armies: " + _shell._alarm_text.text)
	await _shot("together")
	await _press_node("Alarm")
	_expect(_says(_shell, S.t("threat.both", two.map(Threats.owner_name))), "the list names both")
	await _press_node("Close")
	await _press_node("Answer_ambush")
	_expect(await _later(func() -> bool: return not _fights("march", since).is_empty(), 30, 60), "the ambush meets the first")
	_expect(_fights("march", since)[0]["won"], "and breaks it")
	_expect(await _until(func() -> bool: return _shell.threats.size() == 1 and _shell._alarm_text.text == S.t("threat.home", [Threats.owner_name(two[1])])), "the alarm is about the other now: " + _shell._alarm_text.text)
	await _shot("together_one_left")
	_expect(await _later(func() -> bool: return not _fights("home", since).is_empty(), 60, 60), "the other lands")
	_expect(_fights("home", since).size() == 1 and _fights("home", since)[0]["won"], "alone, and is beaten")
	_ended["_together"] = true


## A gathering team is reinforced, holds, and is ambushed on its way home. Then a gate is reinforced and holds.
func _out_there() -> void:
	await _fresh(60)
	var e: RefCounted = _empire()
	var since: int = e.clock()
	var home: Array = e._spot("home")
	var rivals: Array = _rivals()
	# One another march is heading to may be taken before the team is there
	var sought: Array = e._s["marches"].values().filter(func(m: Dictionary) -> bool: return m["phase"] != "back").map(func(m: Dictionary) -> String: return str(m["to_site"]))
	var deposits: Array = e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "deposit" and not sought.has(str(site["id"])) and e.preview("gather", str(site["id"]), {"aegis_walker": 5})["blocked"] == "")
	deposits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(a["x"] - home[0], a["y"] - home[1]).length() < Vector2(b["x"] - home[0], b["y"] - home[1]).length())
	var deposit: String = deposits[0]["id"]
	_expect(EmpireRun.command("send", ["gather", deposit, {"aegis_walker": 5}]) == "", "a team goes gathering")
	var team: String = _shell.own_marches()[0]["id"]
	_expect(await _later(func() -> bool: return str(e._march(team)["phase"]) == "busy", 20, 100), "it's at work")
	e._march(team)["ends"] = e.clock() + 7200
	e._index.march(team)
	_only_our_raids()
	var raid: Dictionary = e._depart(str(rivals[0]["id"]), "attack", e._spot(deposit), deposit, {"aegis_walker": 9})
	_lands_in(raid, 3000)
	_shell.beat()
	_expect(await _alarm_is("deposit"), "a raid on the team is in the alarm")
	_expect(int(_shell.threats[0]["stake"]["loot"]["alloy"]) + int(_shell.threats[0]["stake"]["loot"]["energy"]) > 0, "with what it would take")
	await _shot("team_threatened")
	await _press_node("Answer_reinforce")
	_expect(await _later(func() -> bool: return not _fights("deposit", since).is_empty(), 60, 100), "the raid lands")
	_expect(_fights("deposit", since)[0]["won"], "with help there, the team holds")
	_expect(EmpireRun.command("recall", [team]) == "", "the team goes home")
	for m: Dictionary in _shell.own_marches():
		if str(m["id"]) != team and str(m["phase"]) != "back":
			EmpireRun.command("recall", [m["id"]])
	var load: Dictionary = e._march(team)["load"].duplicate()
	_expect(int(load.get("alloy", 0)) + int(load.get("energy", 0)) > 0, "with a load")
	_lands_in(e._march(team), 1200)
	_only_our_raids()
	e._ambush(str(rivals[1]["id"]), e._march(team), {"aegis_walker": 26}, "", {"place": e._spot(deposit), "at": e.clock() + 600})
	_shell.beat()
	_expect(await _alarm_is("march"), "a rival is after the march, and the alarm says so")
	_expect(_find("Answer_recall", _shell._answers) == null and _find("Answer_reinforce", _shell._answers) == null, "it can't be called back or reinforced any more")
	await _shot("march_hunted")
	_expect(await _later(func() -> bool: return not _fights("march", since).is_empty(), 60, 60), "they meet")
	var caught: Dictionary = _fights("march", since)[0]
	_expect(not caught["won"] and not caught["attacking"] and not (caught["loot"] as Dictionary).is_empty(), "the march loses, and most of its load")
	await _nav("reports")
	await _press_node("Report_" + str(caught["id"]))
	_expect(_says(_shell, S.t("report.ambush.defend.lost", [str(rivals[1]["name"])])) and _says(_shell, S.t("report.robbed", [Look.words(caught["loot"])])), "the report says who took what")
	await _shot("march_caught")
	await _press_node("Close")

	await _fresh(60)
	since = e.clock()
	var gate: String = e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "gate")[0]["id"]
	var hold: Dictionary = e._depart("home", "attack", e._spot(gate), gate, {"aegis_walker": 10})
	hold.merge({"order": "hold", "phase": "busy", "starts": e.clock(), "arrives": e.clock(), "ends": e.clock() + 90000}, true)
	e._index.march(hold["id"])
	e._s["sites"][gate]["units"] = {}
	raid = e._depart(str(rivals[0]["id"]), "attack", e._spot(gate), gate, {"aegis_walker": 8})
	_lands_in(raid, 40000)
	_shell.beat()
	_expect(await _alarm_is("gate"), "a raid on the gate is in the alarm")
	await _shot("gate_threatened")
	await _press_node("Answer_reinforce")
	var helpers: Callable = func(phase: String) -> bool: return _shell.own_marches().any(func(m: Dictionary) -> bool: return str(m["order"]) == "reinforce" and str(m["phase"]) == phase)
	_expect(helpers.call("out"), "help sets out")
	_expect(await _later(func() -> bool: return helpers.call("busy"), 300, 130), "and gets there first")
	_lands_in(raid, 60)
	_expect(await _later(func() -> bool: return not _fights("gate", since).is_empty(), 30, 30), "the raid lands")
	_expect(_fights("gate", since)[0]["won"], "with help there, the gate holds")
	for m: Dictionary in _shell.own_marches():
		EmpireRun.command("recall", [m["id"]])
	_ended["_out_there"] = true


## A rival takes a camp and stays. The report says so and leads to it on the map, where they're driven off.
func _lost_camp() -> void:
	await _fresh(80)
	var e: RefCounted = _empire()
	var since: int = e.clock()
	var spot: Array = e.WorldMap._near(e, e._spot("home"), 3, 7)
	_expect(EmpireRun.command("send", ["camp", spot, {"aegis_walker": 3}]) == "", "a few go camping")
	var id: String = _shell.own_marches()[0]["id"]
	_expect(await _later(func() -> bool: return str(e._march(id)["phase"]) == "busy", 20, 100), "the camp stands")
	var camp: String = e._march(id)["to_site"]
	_only_our_raids()
	var raid: Dictionary = e._depart(str(_rivals()[0]["id"]), "attack", e._spot(camp), camp, {"aegis_walker": 8})
	_lands_in(raid, 300)
	_expect(await _later(func() -> bool: return not _fights("camp", since).is_empty(), 60, 30), "the raid lands")
	var lost: Dictionary = _fights("camp", since)[0]
	_expect(not lost["won"], "the camp falls")
	await _nav("reports")
	await _press_node("Report_" + str(lost["id"]))
	_expect(_says(_shell, S.t("report.camp_taken").get_slice("{0}", 1).get_slice("{1}", 0)), "the report says they stay")
	_expect(_says(_shell, S.t("report.battle.camp_lost", [str(lost["them"]["name"])])), "and what they took")
	await _shot("camp_lost")
	await _press_node("DriveOff")
	await _open("World")
	await _until(func() -> bool: return _find("Order_attack", null) != null)
	await _shot("camp_taken_map")
	await _press_node("Order_attack")
	await _until(func() -> bool: return _find("fill", null) != null and _find("fill", null).is_visible_in_tree())
	await _press_node("fill")
	await _press_node("Send")
	_expect(await _later(func() -> bool: return _fights("camp", since).size() == 2, 30, 100), "an army goes there")
	_expect(_fights("camp", since).any(func(r: Dictionary) -> bool: return r["attacking"] and r["won"]), "and drives them off")
	await _nav("base")
	await _open("Base")
	_ended["_lost_camp"] = true


## From level 5 on the Nexus waits for the others: its sheet names them, and each is a tap away.
func _others_first() -> void:
	await _fresh(40)
	var kept: Array = _empire()._s["buildings"].duplicate(true)
	var nexus: String = ""
	var behind: String = ""
	for b: Dictionary in _empire()._s["buildings"]:
		b["ends"] = 0
		b["level"] = 5
		if str(b["type"]) == "command_nexus":
			nexus = b["id"]
		elif behind.is_empty():
			behind = b["id"]
			b["level"] = 4
	_shell.beat()
	_shell.open("building", nexus)
	_expect(await _until(func() -> bool: return _find("Behind_" + behind, null) != null), "the Nexus names who it waits for")
	_expect(_shell.find_children("Behind_*", "Button", true, false).size() == 1, "and nobody else")
	_expect(_says(_shell, S.t("reason.others_first")), "and says why")
	await _shot("others_first")
	await _press_node("Behind_" + behind)
	_expect(_shell.open_name() == "building" and _shell._panel.arg == behind, "a tap leads there")
	await _press_node("Close")
	_empire()._s["buildings"] = kept
	_shell.beat()
	_ended["_others_first"] = true


## The base at Nexus 5, where wrecks and guild goals start. Returns the buildings as they were.
func _grown_up() -> Array:
	var kept: Array = _empire()._s["buildings"].duplicate(true)
	for b: Dictionary in _empire()._s["buildings"]:
		b["ends"] = 0
		b["level"] = 5
	_empire()._s["wrecks"] = {"next_at": _empire().clock() + 900000, "waits": 0}
	_shell.beat()
	return kept


func _young_again(kept: Array) -> void:
	_empire()._s["buildings"] = kept
	Chances.dismissed.clear()
	_shell.beat()


## The guide points at the guild's goal, one is picked, the card shows whose part is whose, and picking another asks first.
func _guild_goal() -> void:
	await _fresh(40)
	var kept: Array = _grown_up()
	var e: RefCounted = _empire()
	_expect(_shell._guide.visible and _shell._guide._step == "goal", "the base points at the guild goal: " + _shell._guide._step)
	await _shot("goal_guide")
	await _press_node("ShowMe")
	await _shot("goal_pick")
	await _press_node("Pick_hunt")
	_expect(str(e.guild_goal()["id"]) == "hunt", "a goal is picked with one tap")
	e.Goals.count(e, "hunt", 3, "home")
	e.Goals.count(e, "hunt", 1, str(e.guild()[0]["id"]))
	_shell.reopen()
	_expect(_says(_shell, S.t("goal.yours", [3, 1])), "your part and the guild's")
	await _shot("goal")
	await _press_node("ChangeGoal")
	await _press_node("Pick_raid")
	_expect(str(e.guild_goal()["id"]) == "hunt" and _says(_shell, S.t("goal.sure", [S.t("goal.raid"), 4])), "another one asks first, since it loses what's done")
	await _shot("goal_sure")
	await _press_node("Pick_raid")
	_expect(str(e.guild_goal()["id"]) == "raid" and int(e.guild_goal()["done"]) == 0, "a second tap picks it")
	await _press_node("Close")
	e.Goals.start(e, e.clock())
	_shell._guide._goal_after = e.clock() + 900000
	_young_again(kept)
	_ended["_guild_goal"] = true


## A ship comes down in two pieces: one is waved off, the other taken, fought for and brought home.
func _wreck() -> void:
	await _fresh(100)
	var kept: Array = _grown_up()
	var e: RefCounted = _empire()
	var contest: int = e._c["wrecks"]["contest_bp"]
	e._c["wrecks"]["contest_bp"] = 0  # who else comes is up to this check
	e._s["wrecks"]["next_at"] = e.clock() + 30
	e._s["invasion"]["acted_at"] = e.clock()
	_expect(await _later(func() -> bool: return Chances.wrecks().size() == 2, 20, 20), "two pieces come down")
	e._s["wrecks"]["next_at"] = e.clock() + 900000
	var hull: String = ""
	var core: String = ""
	for site: Dictionary in Chances.wrecks():
		e._s["sites"][site["id"]]["units"] = {"swarmer": 3}
		if site["piece"] == "hull":
			hull = site["id"]
		else:
			core = site["id"]
	_shell.beat()
	_expect(_shell._chances.visible and _shell._chances.get_child_count() == 2 and not _shell._alarm.is_visible_in_tree(), "both are on the base, and it's no alarm")
	await _shot("wreck_down")
	await _press_node("Skip_" + core)
	_expect(await _until(func() -> bool: return _shell._chances.get_child_count() == 1), "one tap and one is gone")
	await _press_node("Chance_" + hull)
	var card: Callable = func() -> Node: return _shell._panel.find_child("Card_" + hull, true, false)
	_expect(_find("Go", card.call()).disabled and _says(_shell, S.t("reason.not_open")), "nobody can go before it opens")
	_expect(_shell._panel.find_child("Card_" + core, true, false) != null, "the one waved off is still in the list")
	await _shot("wreck_waits")
	await _press_node("Close")
	_expect(await _later(func() -> bool: return Chances.clock(Chances.open()[0]).ends_with("left"), 60, 40), "it opens")
	var rival: String = _rivals()[0]["id"]
	_only_our_raids()
	var after: Dictionary = e._depart(rival, "attack", e._spot(hull), hull, {"aegis_walker": 5})
	_lands_in(after, 3600)
	_shell.beat()
	_shell._guide.refresh()
	_expect(str(_shell._guide._free_chance().get("id", "")) == hull, "it's what a free army could do next, and the one waved off isn't")
	await _press_node("Chance_" + hull)
	_expect(_says(_shell, S.t("chance.after", [Threats.owner_name(rival)])), "it says who else is after it")
	var trip: Dictionary = Chances.trip(Chances.open()[0])
	_expect(int(trip["pays"]["alloy"]) > 0 and int(trip["pays"]["alloy"]) < int(Chances.open()[0]["pays"]["alloy"]), "and what going now would bring: %s" % [trip["pays"]])
	_expect(_says(_shell, S.t("chance.away").get_slice("{0}", 0)), "and how long it takes")
	await _shot("wreck_open")
	await _press_node("Go", card.call())
	_expect(_shell.own_marches().size() == 1, "an army sets out")
	await _press_node("Close")
	_expect(await _later(func() -> bool: return Chances.all().any(func(c: Dictionary) -> bool: return c["by"] == "home"), 30, 60), "and takes it")
	_shell.beat()
	_expect(await _alarm_is("wreck"), "the rival after it is in the alarm now")
	await _shot("wreck_threatened")
	_expect(await _later(func() -> bool: return _shell.threats.is_empty(), 60, 80), "they land")
	_expect(_reports_of("battle")[0]["won"] and str(_reports_of("battle")[0]["site_kind"]) == "wreck", "and are beaten")
	await _press_node("Chance_" + hull)
	await _shot("wreck_held")
	var had: int = _amount("energy")
	await _press_node("Bring", card.call())
	await _press_node("Close")
	_expect(await _later(_all_home, 60, 60), "the army comes home")
	_expect(_amount("energy") > had, "with what it stripped")
	for id: String in [hull, core]:
		e._s["sites"].erase(id)
	e._index.rebuild(e._s)
	e._c["wrecks"]["contest_bp"] = contest
	_young_again(kept)
	_ended["_wreck"] = true


## A scout finds a rival's team at work: the report says what it has and when it leaves. On its way home it's a chance, and is ambushed.
func _convoy() -> void:
	await _fresh(60)
	var e: RefCounted = _empire()
	var since: int = e.clock()
	var home: Array = e._spot("home")
	var deposits: Array = e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "deposit" and str(site["owner"]).is_empty() and int(site["respawns"]) == 0 and int(site["amount"]) >= 1000)  # one nearly mined out gives a load nobody would want
	deposits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(a["x"] - home[0], a["y"] - home[1]).length() < Vector2(b["x"] - home[0], b["y"] - home[1]).length())
	var deposit: String = deposits[0]["id"]
	var rival: String = ""
	for site: Dictionary in _rivals():
		if rival.is_empty() and int(site["level"]) >= e.nexus():
			rival = site["id"]
	var team: Dictionary = e._depart(rival, "gather", e._spot(deposit), deposit, {"aegis_walker": 6})
	team["arrives"] = e.clock()
	e._start_gathering(team, e.clock())
	team["ends"] = e.clock() + 7200
	e._index.march(team["id"])
	_expect(EmpireRun.command("send", ["scout", deposit, {}]) == "", "a scout goes to look")
	var seen: Callable = func() -> Array: return _reports_of("scout").filter(func(r: Dictionary) -> bool: return str(r["site"]) == deposit and int(r["at"]) >= since)
	_expect(await _later(func() -> bool: return not seen.call().is_empty(), 20, 60), "it reports")
	await _nav("reports")
	await _press_node("Report_" + str(seen.call()[0]["id"]))
	_expect(_says(_shell, S.t("report.working", [Threats.owner_name(rival)])) and _says(_shell, S.t("report.meet").get_slice("{0}", 0)), "who works there, and that they can be met on the way home")
	await _shot("convoy_scouted")
	await _press_node("Close")
	_expect(str(team["phase"]) == "busy" and str(team["to_site"]) == deposit, "they're still at it")
	team["starts"] = int(team["starts"]) - 1200  # as if they had come sooner: in a skip, others could send them home first
	e._leave(team)
	_expect(e._sum(team["load"]) >= 10 and e._army_known(team), "they carry a load worth taking, and our scouts know them (%s)" % [team["load"]])
	_lands_in(team, 3000)
	_shell.beat()
	await _until(func() -> bool: return _shell._chances.visible and _shell._chances.get_child_count() == 1)
	await _press_node("Chance_" + str(team["id"]))
	_expect(_says(_shell, S.t("chance.belongs", [Threats.owner_name(rival)])), "their march is a chance now")
	await _shot("convoy")
	_expect(_says(_shell, S.t("chance.odds").get_slice("{0}", 0)), "and it says what the odds are before you go")
	await _press_node("Go")
	await _press_node("Close")
	_expect(await _later(func() -> bool: return not _fights("march", since).is_empty(), 30, 100), "the ambush meets them")
	var met: Dictionary = _fights("march", since)[0]
	_expect(met["won"] and not (met["loot"] as Dictionary).is_empty(), "and takes its share")
	_expect(await _later(_all_home, 60, 60), "and brings it home")
	_ended["_convoy"] = true


## A raid on a far stronger colony, unscouted, with the Hospital already full.
func _lose_a_raid() -> void:
	var rivals: Array = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	rivals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["level"]) > int(b["level"]))
	_only_our_raids()
	_empire()._s["units"]["aegis_walker"]["home"] = 26
	_empire()._s["units"]["aegis_walker"]["wounded"] = int(_empire().hospital()["beds"])
	var target: String = ""
	for site: Dictionary in rivals:
		if EmpireRun.command("send", ["attack", str(site["id"]), {"aegis_walker": 10}]) == "":
			target = str(site["id"])
			break
	_expect(not target.is_empty(), "a raid sets out")
	var raid: Callable = func() -> Array: return _reports_of("battle").filter(func(r: Dictionary) -> bool: return str(r["site"]) == target)
	_expect(await _later(func() -> bool: return not raid.call().is_empty(), 60, 400), "it gets there")
	_expect(not raid.call()[0]["won"], "and is beaten")
	_expect(await _later(func() -> bool: return not (raid.call()[0]["no_bed"] as Dictionary).is_empty(), 60, 400), "the wounded come home to a full Hospital")
	await _nav("reports")
	await _press_node("Report_" + str(raid.call()[0]["id"]))
	var died: int = int(raid.call()[0]["no_bed"]["aegis_walker"])
	_expect(_says(_shell, S.t("report.no_bed", [died])), "the report says %d died for want of a bed" % died)
	await _shot("raid_lost")
	await _press_node("GoNext")
	await _wait(0.4)
	_expect(_shell.open_name() in ["plot", "building"], "the next step is one tap away")
	await _shot("hospital_full")
	await _press_node("Close")
	_ended["_lose_a_raid"] = true


func _attacked_by(level: String, count: int) -> void:
	_only_our_raids()
	var rival: Dictionary = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")[0]
	_empire()._depart(str(rival["id"]), "attack", _empire()._spot("home"), "home", {level: count})


func _breached() -> void:
	_stands_at(100)
	_empire()._s["units"]["aegis_walker"]["wounded"] = 0
	_attacked_by("aegis_walker", 2700)
	_shell.beat()
	_expect(await _later(func() -> bool: return _shell.attacks().is_empty(), 60, 120), "a huge army lands")
	var r: Dictionary = _reports_of("battle")[0]
	_expect(not r["attacking"] and not r["won"] and str(r["breach"]) == "total", "the base falls")
	await _nav("reports")
	await _press_node("Report_" + str(r["id"]))
	_expect(_says(_shell, S.t("report.integrity", [int(r["integrity"])])), "it says what's left of the base")
	_expect(_shell.find_child("NextStep", true, false) != null, "and what to do next")
	await _shot("breached")
	await _press_node("GoNext")
	await _wait(0.4)
	await _press_node("Close")
	_ended["_breached"] = true


## Protection off, for a raid the test sends itself. The computer's own rivals are at their
## daily limit, and the Chorus's next swarm is days away unless one is called, so nothing
## else lands on the base, tops the alarm or changes what the checks look at.
func _only_our_raids() -> void:
	var e: RefCounted = _empire()
	e._s["fell_at"] = 0  # the rest after a fall is over and the player was back since, or the armies a check sends would turn back
	e._s["fell_away"] = 0
	e._s["protected_until"] = 0
	e._s["raids"] = []
	for i in 50:
		for on: String in ["home", ""]:
			e._s["raids"].append({"at": e.clock(), "by": "", "on": on})
	if int(e._s["invasion"]["arrives"]) == 0:
		e._s["invasion"]["next_at"] = maxi(int(e._s["invasion"]["next_at"]), e.clock() + 3 * 86400)


## Rivals raid when they like once the protection is gone, so what the base has
## left is set before a check that depends on it.
func _stands_at(integrity: int) -> void:
	_empire()._s["integrity"] = integrity
	_empire()._s["integrity_at"] = _empire().clock()


## Three raids while the app was closed on a worn base: the first is its end, and the others turn back.
func _bad_night() -> void:
	_stands_at(30)
	for i in 3:
		_attacked_by("aegis_walker", 2700)
	EmpireRun.save()
	EmpireRun.close()
	var saved: Dictionary = SaveFile.read(EmpireRun.SAVE)
	saved["skew"] = int(saved["skew"]) + 8 * 3600
	SaveFile.write(EmpireRun.SAVE, saved)
	change_scene_to_file(EmpireRun.BASE_SCENE)
	await process_frame
	await _open("Base")
	_expect(_shell.open_name() == "away" and _shell.find_child("Losses", true, false) != null, "the bad news comes first")
	await _shot("bad_night")
	_expect(_says(_shell, S.t("report.overrun").get_slice("{0}", 1)), "it says the base was overrun and has moved")
	_expect(_shell.find_child("NextStep", true, false) != null, "with what to do about it")
	await _press_node("Worst")
	_expect(_shell.open_name() == "reports", "and the worst raid's report a tap away")
	await _shot("bad_night_report")
	await _press_node("Close")
	_ended["_bad_night"] = true


func _developer() -> void:
	await _press_node("More")
	await _press_node("Developer")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Boot")
	_ui = current_scene
	for check: String in ["Performance test", "Sim tests", "Plugin Lab"]:
		_expect(_button(check) != null, "the developer menu has " + check)
	await _shot("developer")
	_ended["_developer"] = true


## A ready-made colony from the developer menu, and back: the player's own is as it was.
func _trials() -> void:
	await _tap_button(S.t("dev.back"))
	await _open("Base")
	var own: Array = [_empire().nexus(), _amount("glass"), _empire()._s["started"], _empire().reports().size()]
	await _try(7)
	_expect(EmpireRun.trial == 7 and _empire().nexus() > int(own[0]), "day 7 is a bigger colony")
	await _shot("trial")
	await _press_node("More")
	await _shot("trial_settings")
	await _press_node("EndTrial")
	await _open("Base")
	_expect(EmpireRun.trial == 0 and [_empire().nexus(), _amount("glass"), _empire()._s["started"], _empire().reports().size()] == own, "the way back leads to your own colony, as you left it")
	_ended["_trials"] = true


func _try(day: int) -> void:
	await _press_node("More")
	await _press_node("Developer")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Boot")
	_ui = current_scene
	await _tap_button(S.t("dev.try", [day]))
	await _open("Base")


func _war() -> Dictionary:
	return _empire()._s["wars"]["war_voice"]


func _moment(kind: String) -> bool:
	return _shell._moment != null and _shell._moment.kind == kind


## Day 21: a war is announced, a gate is taken, a siege is lost, the throne is won and lost again.
func _thrones() -> void:
	await _try(21)
	_expect(await _later(func() -> bool: return _shell._moment != null, 20, 30), "the war is announced")
	_expect(_moment("war_announced"), "as a big moment")
	await _until(func() -> bool: return _shell._moment != null and not _shell._moment.locked() and _shell._moment.modulate.a == 1.0)
	await _shot("war_announced")
	await _press_node("MomentThrone")
	_expect(_shell.open_name() == "thrones" and _shell._panel.arg == "war_voice", "it leads to the throne")
	_expect(_shell._panel.find_child("ThroneStep", true, false) != null and str(Thrones.step(Thrones.of("war_voice"))["key"]) == "gate", "the next step is a gate")
	await _shot("throne_announced")
	await _press_node("Tab_ward_voice")
	_expect(_shell._panel.arg == "ward_voice", "the other throne is one tap away")
	await _shot("throne_ward")
	await _press_node("Tab_war_voice")
	await _press_node("PickWar_war_voice")
	_expect(bool(Thrones.of("war_voice")["picked"]), "the guild fights for it")
	var opened: int = Thrones.of("ward_voice")["opens_at"]
	await _press_node("HourOn")
	_expect(int(Thrones.of("ward_voice")["opens_at"]) % 86400 == (opened / 3600 + 1) % 24 * 3600, "the hour moves for the war that isn't announced")
	await _shot("throne_choice")
	await _press_node("ThroneGo")
	await _open("World")
	_shell.show_site("ward_voice")
	_expect(await _until(func() -> bool: return _shell.open_name() == "thrones" and _shell._panel.arg == "ward_voice"), "a citadel on the map leads to its throne")
	await _shot("throne_from_map")
	await _press_node("Close")
	await _nav("base")
	await _open("Base")
	_expect(_shell._chances.visible and _shell._chances.find_child("War_war_voice", true, false) != null, "the base shows the war")
	await _shot("war_strip")
	await _take_a_gate()
	await _press_node("War_war_voice")
	_expect(str(Thrones.step(Thrones.of("war_voice"))["key"]) == "pay_rams", "with a gate, rams come next")
	var war: Dictionary = Thrones.of("war_voice")  # the colony may have paid for some already
	await _press_node("ThroneGo")
	_expect(int(Thrones.of("war_voice")["points"]) > int(war["points"]) and int(Thrones.of("war_voice")["work"]["steps"]) == int(war["work"]["steps"]) + 1, "paid, and it counts")
	await _press_node("Close")
	await _lose_a_siege()
	await _win_the_throne()
	await _lose_the_throne()
	await _press_node("More")
	await _press_node("EndTrial")
	await _open("Base")
	_expect(EmpireRun.trial == 0, "and back to your own colony")
	_ended["_thrones"] = true


## The nearest of its gates, with next to nobody left on it.
func _take_a_gate() -> void:
	var e: RefCounted = _empire()
	_calm_world()
	_expect(await _later(_all_home, 60, 200), "every army is home")
	var gate: String = Thrones.of("war_voice")["gates"][0]
	e._s["sites"][gate]["units"] = {"swarmer": 1}
	_expect(EmpireRun.command("send", ["attack", gate, Threats.relief("attack", gate)["army"]]).is_empty(), "an army sets out for a gate")
	for m: Dictionary in e._s["marches"].values():
		if str(m["owner"]) == "home":
			_lands_in(m, 60)
		elif str(m["to_site"]) == gate and str(m["phase"]) != "back":
			e._leave(m)  # a rival may be on its way there as well
	_expect(await _later(func() -> bool: return Thrones.gates(Thrones.of("war_voice")).any(func(g: Dictionary) -> bool: return g["yours"]), 30, 30), "and holds it")
	var holder: Dictionary = e._holder(gate)
	holder["army"] = {"aegis_walker": 40}  # enough that no rival takes it back before the siege
	holder["ends"] = int(holder["ends"]) + 3 * 86400  # a garrison goes home after a day, and this check lays siege on two
	e._index.march(holder["id"])
	e._s["units"]["aegis_walker"]["home"] += 26
	_shell.beat()


## Nobody raids and no computer's guild fights: what happens is up to this check.
func _calm_world() -> void:
	_only_our_raids()
	for id: String in ["war_voice", "ward_voice"]:
		_empire()._s["wars"][id]["fighting"] = []


## Straight to where the lines form, from the settings.
func _to_the_lines() -> void:
	await _press_node("More")
	await _press_node("trial_to_war")
	_calm_world()
	await _until(func() -> bool: return not _shell.covered())
	_expect(int(_empire()._s["units"]["aegis_walker"]["home"]) > 0, "the army is still there for the war")


func _join() -> void:
	await _press_node("Throne_war_voice" if _shell.open_name() == "guild" else "War_war_voice")
	_expect(str(Thrones.step(Thrones.of("war_voice"))["key"]) == "siege", "the lines can be joined: %s" % Thrones.step(Thrones.of("war_voice")))
	await _press_node("ThroneGo")
	var mine: Dictionary = Thrones.yours(Thrones.of("war_voice"))
	_expect(not mine.is_empty() and str(mine["order"]) == "siege", "an army sets out for the lines")
	for m: Dictionary in _empire()._s["marches"].values():
		if not mine.is_empty() and str(m["id"]) == str(mine["id"]):
			_lands_in(m, 600)


## With everybody hurt, the throne leads to the Hospital.
func _nobody_fit() -> void:
	var squad: Dictionary = _empire()._s["units"]["aegis_walker"]
	var before: Dictionary = _empire()._s["units"].duplicate(true)
	for unit: String in before:
		_empire()._s["units"][unit]["home"] = 0
	squad["wounded"] = 5
	await _press_node("War_war_voice")
	_expect(_says(_shell, S.t("throne.step.heal", [5])), "nobody is fit to fight, and it says so")
	await _shot("throne_nobody")
	await _press_node("ThroneGo")
	_expect(await _until(func() -> bool: return _shell.open_name() == "building"), "and leads to the Hospital")
	for unit: String in before:
		_empire()._s["units"][unit].merge(before[unit], true)
	await _press_node("Close")


func _lose_a_siege() -> void:
	await _to_the_lines()
	await _nobody_fit()
	await _join()
	await _shot("throne_siege_out")
	await _press_node("Close")
	_expect(await _later(func() -> bool: return not (Thrones.of("war_voice")["last"] as Dictionary).is_empty(), 60, 80), "the window opens, and a round is fought")
	var last: Dictionary = Thrones.of("war_voice")["last"]
	_expect(not last["won"] and Advice.count(last["lost"]) + Advice.count(last["wounded"]) > 0, "the Chorus throws the line back")
	await _press_node("War_war_voice")
	_expect(_says(_shell, S.t("throne.last.thrown")), "it says how the round went")
	await _shot("throne_open")
	await _press_node("Close")
	_expect(await _later(func() -> bool: return str(_war()["state"]) == "between", 300, 60), "the window closes")
	await _nav("reports")
	await _press_node("Report_" + str(_reports_of("battle")[0]["id"]))
	_expect(_says(_shell, S.t("report.siege", [Thrones.title("war_voice")])), "with a report of the siege")
	await _shot("siege_report")
	await _press_node("Close")


func _win_the_throne() -> void:
	_expect(await _later(func() -> bool: return Thrones.yours(Thrones.of("war_voice")).is_empty() and not _empire().marches().any(func(m: Dictionary) -> bool: return str(m["owner"]) == "home" and str(m["order"]) != "hold"), 60, 100), "the army comes home, and the garrison stays at the gate")
	_empire()._s["units"]["aegis_walker"]["home"] += 26
	_war()["units"] = {}
	_war()["units_max"] = {}
	_war()["wall"] = 60
	await _to_the_lines()
	await _join()
	await _press_node("Close")
	_expect(await _later(func() -> bool: return _shell._moment != null, 60, 80), "the wall falls")
	_expect(_moment("throne_taken") and str(_war()["ruler"]) == "ours", "to us")
	await _until(func() -> bool: return _shell._moment != null and not _shell._moment.locked() and _shell._moment.modulate.a == 1.0)
	await _shot("throne_won")
	await _press_node("MomentClose")
	_expect(await _until(func() -> bool: return _moment("war_over") and not _shell._moment.locked() and _shell._moment.modulate.a == 1.0), "then the war is over")
	await _shot("war_over")
	await _press_node("MomentReport")
	_expect(_says(_shell, S.t("report.war.won", [Thrones.title("war_voice")])), "and there's a report")
	await _shot("war_report")
	await _press_node("SeeThrone")
	_expect(_says(_shell, S.t("throne.ours")), "the throne says who rules")
	await _shot("throne_ours")
	await _press_node("Close")
	await _nav("guild")
	await _shot("guild_thrones")
	await _press_node("Close")


## The next war, soon: a rival guild comes for it, and nobody stands in its way.
func _lose_the_throne() -> void:
	var e: RefCounted = _empire()
	var war: Dictionary = _war()
	var now: int = e.clock()
	war["opens_at"] = now + 7200
	war["closes_at"] = now + 18000
	war["next_at"] = now + 30
	_expect(await _later(func() -> bool: return _shell._moment != null, 20, 10), "the next war is announced")
	await _press_moment("MomentThrone")
	_expect(str(Thrones.step(Thrones.of("war_voice"))["key"]) in ["garrison", "garrisoned", "mend"], "now it's ours to hold")
	await _shot("throne_defend")
	await _press_node("Close")
	_calm_world()
	for m: Dictionary in e._s["marches"].values():
		if str(m["to_site"]) == "war_voice" and str(m["phase"]) != "back":
			e._leave(m)
	_expect(await _later(func() -> bool: return e.clock() >= int(war["opens_at"]) - 600, 60, 130), "the window is near")
	_calm_world()
	war["wall"] = 5
	var guild: String = e.guilds().filter(func(g: Dictionary) -> bool: return str(g["id"]) != "ours")[0]["id"]
	var members: Array = e.Guilds.members(e)[guild]
	var gate: String = Thrones.of("war_voice")["gates"][1]
	var hold: Dictionary = e._depart(members[0], "attack", e._spot(gate), gate, {"aegis_walker": 400})  # so late that no other guild can take it back
	e._s["sites"][gate]["units"] = {}
	_lands_in(hold, 30)
	_expect(await _later(func() -> bool: return str(e._holder(gate).get("owner", "")) == str(members[0]), 20, 20), "a rival takes a gate")
	var siege: Dictionary = e._depart(members[1], "siege", e._spot("war_voice"), "war_voice", {"aegis_walker": 400})
	_lands_in(siege, 60)
	_expect(await _later(func() -> bool: return _shell._moment != null, 120, 100), "they break the wall")
	_expect(_moment("throne_taken") and str(war["ruler"]) == guild, "and the throne is theirs")
	await _until(func() -> bool: return _shell._moment != null and not _shell._moment.locked() and _shell._moment.modulate.a == 1.0)
	await _shot("throne_lost")
	await _press_moment("MomentClose")
	await _press_moment("MomentClose")
	_expect(_shell._moment == null and not _shell.covered(), "and back on the base")


func _press_moment(button: String) -> void:
	await _until(func() -> bool: return _shell._moment != null and not _shell._moment.locked())
	await _press_node(button)
