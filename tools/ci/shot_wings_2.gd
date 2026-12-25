extends "tap_player.gd"
## The panels of the Deep Shelter, the Salvage Yard and the Veil Spire in their main states,
## with their buttons pressed, on a grown colony with the wings opened for this run only.
##
##   godot --path client --script <abs>/tools/ci/shot_wings_2.gd -- --shots <folder>
##
## Run it with its own XDG_DATA_HOME: it starts from a player with no save.
## It needs the rules of those three (client/empire/shelter.gd, salvage.gd, veil.gd).

const EmpireRun := preload("res://game/empire_run.gd")
const HOUR := 3600

var _shell: Control


func _run() -> void:
	_shots = _arg("--shots")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Base" and current_scene.is_node_ready())
	for node: Node in current_scene.find_children("*", "Control", true, false):
		if node.has_method("open_type"):
			_shell = node as Control
	_ui = _shell
	EmpireRun.mark_done("guide_closed")
	EmpireRun.mark_done("saw_city")
	var e: RefCounted = EmpireRun.current()
	for building: Dictionary in e._s["buildings"]:
		building["level"] = 12
	for id: String in e.RESOURCES:
		e._s["res"][id] = 60000 * HOUR
	for row: Dictionary in e._c["wings"]["list"]:
		row["open"] = true
	e.Wings.configure(e)
	e.Wings.restore(e)
	e._s["units"]["trooper_squad"]["home"] = 40
	e._s["units"]["aegis_walker"]["home"] = 10
	var ids: Dictionary = {}
	for building: Dictionary in e.buildings():
		ids[building["type"]] = building["id"]

	await _see(ids["deep_shelter"], "shelter_1_hide")
	await _push("Shelter")
	await _until(func() -> bool: return int(e.shelter_room()["supply"]) > 0)
	_expect(int(e.shelter_room()["supply"]) > 0, "troops go into the shelter")
	await _push("Set_sally")
	await _until(func() -> bool: return e.shelter_room()["stance_next"] == "sally")
	_expect(e.shelter_room()["stance_next"] == "sally", "the stance changes")
	await _see(ids["deep_shelter"], "shelter_2_changing")
	await _push("Set_hide")
	_expect(e.shelter_room()["stance_next"] == "", "and can be taken back")
	e.set_shelter_stance("sally")
	EmpireRun.skip(700)
	EmpireRun.tick()
	e._building(ids["deep_shelter"])["level"] = 8
	await _see(ids["deep_shelter"], "shelter_3_sally_behind")

	await _see(ids["salvage_yard"], "salvage_1_empty")
	e.Salvage._mine(e).merge({"debris": 6400, "chorus": 2100, "next_at": e.clock() + 600, "field": [
		{"x": 41, "y": 77, "debris": 5200, "chorus": 5200, "ends": e.clock() + 1500, "taker": "", "taken_at": 0},
		{"x": 60, "y": 12, "debris": 900, "chorus": 0, "ends": e.clock() + 1700, "taker": "x", "taken_at": e.clock() + 400}]}, true)
	e._s["ship"]["parts"] = {"hull": 4, "core": 7}
	await _see(ids["salvage_yard"], "salvage_2_full")
	await _push("Make_glass")
	_expect(e.salvage()["output"] == "glass", "the Yard makes glass")
	await _see(ids["salvage_yard"], "salvage_3_glass")

	await _see(ids["veil_spire"], "veil_1_ready")
	await _push("Raise_strong")
	_expect(e.veil()["kind"] == "strong", "the veil goes up")
	await _see(ids["veil_spire"], "veil_2_up")
	await _push("Drop")
	_expect(e.veil()["kind"] == "", "and comes down")
	await _see(ids["veil_spire"], "veil_3_resting")

	var rival: String = ""
	for site: Dictionary in e.world()["sites"]:
		if str(site["kind"]) == "rival" and rival.is_empty():
			rival = site["id"]
	e._site(rival)["level"] = 11
	e._site(rival)["known"] = e._sight(rival)
	var known: Dictionary = e._site(rival)["known"].duplicate(true)
	known.merge({"veiled": true, "salvage": {"level": 11, "debris": 2300}}, true)
	e._s["reports"].push_front({"id": "wing_shot", "kind": "scout", "at": e.clock(), "site": rival, "site_kind": "rival", "place": e._site(rival)["name"], "level": 11, "known": known, "also": []})
	_shell.open("reports", "wing_shot")
	await _wait(0.6)
	await _shot("report_scout")
	_done()


## Taps the button of that name in the open sheet, scrolled into view first. The sheet is built anew after an order.
func _push(name_: String) -> void:
	var find: Callable = func() -> Control: return _shell.find_child(name_, true, false) as Control
	var there: bool = await _until(func() -> bool: return find.call() != null and (find.call() as Control).is_visible_in_tree() and not _shell.locked())
	_expect(there and not (find.call() as BaseButton).disabled, "%s can be pressed" % name_)
	if not there:
		return
	var up: Node = find.call()
	while up != null and not up is ScrollContainer:
		up = up.get_parent()
	if up != null:
		(up as ScrollContainer).ensure_control_visible(find.call())
	await process_frame
	await process_frame
	await _tap((find.call() as Control).get_global_rect().get_center())
	await process_frame
	await process_frame


func _see(id: String, name: String) -> void:
	_shell.close()
	await _until(func() -> bool: return _shell.open_name().is_empty())
	_shell.open("building", id)
	await _until(func() -> bool: return _shell.open_name() == "building" and not _shell.locked())
	_expect(_shell.open_name() == "building", "%s opens" % name)
	await _wait(0.6)
	await _shot(name)
