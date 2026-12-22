extends "tap_player.gd"
## Plays the empire game by touch, as a new player: the app opens on the base;
## collect, upgrade, train and build there; scout and attack from the map; read
## why it went as it did; enter the Rift; be attacked; close the app and come back.
## Waits are skipped by moving the empire's clock on (EmpireRun.skip), never timed.
##
##   godot --path client --script <abs>/tools/ci/tap_empire.gd -- [--shots <folder>]
##
## Run it with its own XDG_DATA_HOME: it starts from a player with no save.

const EmpireRun := preload("res://game/empire_run.gd")
const SaveFile := preload("res://game/save_file.gd")
const Look := preload("res://game/base/look.gd")
const S := preload("res://game/strings.gd")

var _base: Node
var _shell: Control


func _run() -> void:
	_shots = _arg("--shots")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _open("Base")
	await _at_home()
	await _on_the_map()
	await _reports()
	await _rift()
	await _come_back()
	await _under_attack()
	await _developer()
	_done()


## Waits for a scene, by its root's name, and for the shell in it.
func _open(scene: String) -> void:
	var there: bool = await _until(func() -> bool: return current_scene != null and current_scene.name == scene and current_scene.is_node_ready())
	_expect(there, "%s opens" % scene)
	await _wait(0.5)
	_base = current_scene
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


func _press_node(node_name: String, inside: Node = null) -> void:
	await _until(func() -> bool: return not _shell.locked())
	var button: Button = (inside if inside != null else current_scene).find_child(node_name, true, false)
	_expect(button != null and button.is_visible_in_tree() and not button.disabled, "%s can be pressed" % node_name)
	if button != null:
		var box: ScrollContainer = _shell._scroll
		if box.is_ancestor_of(button):
			box.ensure_control_visible(button)
			await process_frame
			await process_frame
		await _tap(button.get_global_rect().get_center())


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
	EmpireRun.skip(3600)
	_shell.beat()
	_expect(int(_building("command_nexus")["level"]) == 2, "an hour later the Nexus is level 2")
	_expect(int(_empire().troops()["trooper_squad"]["home"]) > 16, "and there are more Troopers")
	await _touch(_base.colony.to_screen(_base.colony.plot_at("hospital")))
	_expect(_shell.open_name() == "plot", "an empty plot shows what could stand there")
	await _shot("plot")
	await _press_node("Build")
	_expect(not _building("hospital").is_empty(), "the Hospital is being built")
	_expect(not _shell.covered(), "and the sheet makes way for it")
	await _wait(0.8)
	await _shot("building_site")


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
	var card: Node = _shell.find_child("Unit_trooper_squad", true, false)
	await _press_node("Max", card)
	await _press_node("Train", card)
	_expect(int(_empire().troops()["trooper_squad"]["training"]) > 1, "Troopers are in training")
	await _press_node("Close")


# --- The map and what comes of it ------------------------------------------------------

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
	_expect(await _later(func() -> bool: return _reports_of("battle").size() > 0), "it fights")
	_expect(_shell.unread_reports() >= 2 and _shell._badge.visible, "the reports wait, with a badge")


func _reports_of(kind: String) -> Array:
	return _empire().reports().filter(func(r: Dictionary) -> bool: return str(r["kind"]) == kind)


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


func _rift() -> void:
	_base.colony.look_at_place(_base.colony.view_of("rift_gate").position, 0.4, true)
	await process_frame
	await _touch(_base.colony.to_screen(_base.colony.view_of("rift_gate").position))
	await _wait(0.4)
	await _shot("rift_gate")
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
	await _win_the_rift()
	await _press_node("Close")


## The level played to its end and won: what the end screen promises is in the
## stores, the commander learned from it, and the gate pays by the hour.
func _win_the_rift() -> void:
	var before: Dictionary = _empire().rift()
	var had: Dictionary = {}
	for id: String in _empire().resources():
		had[id] = _amount(id)
	var learned: int = int(_commander("harrier")["xp"])
	await _press_node("Commander_harrier")
	await _press_node("EnterRift")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Battle")
	await _wait(0.8)
	var battle: Node = current_scene
	_ui = battle._hud
	await _tap_button("Start wave 1")
	battle._autoplay = true  # the autoplay builder plays it, faster than anyone could
	while not battle._ended:
		battle._step()
	await _wait(1.0)
	_expect(battle._battle.outcome == 1, "the level is won")
	await _shot("rift_won")
	var paid: String = S.t("rift.paid", [Look.words(before["first_clear"]), int(before["first_clear"]["xp"])])
	_expect(_ui.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains(paid)), "the end screen says what it paid: " + paid)
	await _tap_button(S.t("dev.back"))
	await _open("Base")
	for id: String in had:
		_expect(_amount(id) == int(had[id]) + int(before["first_clear"].get(id, 0)), "the %s is in the stores" % id)
	_expect(int(_commander("harrier")["xp"]) - learned == int(before["first_clear"]["xp"]), "Harrier learned from it")
	_expect(int(_empire().rift()["level"]) == int(before["level"]) + 1, "the next level opens")
	_expect(_shell.open_name() == "building", "back at the gate")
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
	var troops: int = int(_empire().troops()["trooper_squad"]["home"])
	EmpireRun.save()
	EmpireRun.close()
	var saved: Dictionary = SaveFile.read(EmpireRun.SAVE)
	saved["skew"] = int(saved["skew"]) + 3 * 3600
	SaveFile.write(EmpireRun.SAVE, saved)
	change_scene_to_file(EmpireRun.BASE_SCENE)
	await process_frame
	await _open("Base")
	_expect(_shell.open_name() == "away", "coming back tells what happened")
	_expect(int(_building("command_nexus")["level"]) == level and int(_empire().troops()["trooper_squad"]["home"]) >= troops, "the colony is as it was left")
	_expect(int(_building("alloy_extractor")["waiting"]) > 150, "and three hours of alloy wait")
	await _shot("away")
	await _press_node("Close")


## A rival marches on the base. When they choose to is the rules' own business
## (client/empire/empire_tests.gd), so this one is sent.
func _under_attack() -> void:
	var rivals: Array = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	_empire()._s["protected_until"] = 0
	_empire()._depart(str(rivals[0]["id"]), "attack", _empire()._spot("home"), "home", {"trooper_squad": 60})
	_shell.beat()
	_expect(_shell.under_attack() and _base.colony.rampart.alarmed, "a rival is coming, and the wall wakes")
	_expect(_shell._alarm.visible, "the alarm shows")
	await _wait(0.4)
	if _shell.covered():
		await _press_node("Close")
	await _shot("alarm")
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


func _developer() -> void:
	await _press_node("More")
	await _press_node("Developer")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Boot")
	_ui = current_scene
	for check: String in ["Performance test", "Sim tests", "Plugin Lab"]:
		_expect(_button(check) != null, "the developer menu has " + check)
	await _shot("developer")
