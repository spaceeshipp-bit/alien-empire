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
	await _lose_to_a_swarm()
	await _lose_a_raid()
	await _breached()
	await _bad_night()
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
	await _first_swarm()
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

## The first swarm of the Chorus: the alarm says who it is, the hint how to be ready, the
## fight shows at the wall, and the report says what it paid.
func _first_swarm() -> void:
	_expect(await _later(func() -> bool: return bool(_empire().invasion()["coming"]), 30, 60), "the Chorus sets out in the first half hour")
	_shell.beat()
	await _until(func() -> bool: return not _shell.covered() and _shell._alarm.is_visible_in_tree())
	_expect(bool(_empire().invasion()["first"]) and not _shell.under_attack(), "it's the first, and no rival")
	_expect(_shell._alarm_text.text == S.t("swarm.bar"), "the alarm says it's the Chorus")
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
	_empire()._s["units"]["trooper_squad"]["home"] = 1
	if not bool(_empire().invasion()["coming"]):
		await _touch(_base.colony.to_screen(_base.colony.view_of("watchtower").position))
		await _wait(0.4)
		await _shot("swarm_call")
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


func _rift() -> void:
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
	await _lose_the_rift()
	await _win_the_rift()
	await _press_node("Close")


## All a Rift level can change: the stores, what the commander knows, the level, its best and its yield.
func _rift_worth() -> Dictionary:
	var stores: Dictionary = {}
	for id: String in _empire().resources():
		stores[id] = _amount(id)
	var gate: Dictionary = _empire().rift()
	return {"stores": stores, "xp": int(_commander("harrier")["xp"]), "level": int(gate["level"]), "stage": gate["stage"], "first": gate["first_clear"], "hourly": gate.get("hourly", {}), "waiting": gate["waiting"]}


## Played to the end with nothing built: lost, and worth nothing.
func _lose_the_rift() -> void:
	var had: Dictionary = _rift_worth()
	await _press_node("Commander_harrier")
	await _press_node("EnterRift")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Battle")
	await _wait(0.8)
	var battle: Node = current_scene
	_ui = battle._hud
	await _tap_button("Start wave 1")
	while not battle._ended:
		battle._step()
	await _wait(1.0)
	_expect(battle._battle.outcome != 1, "with no towers the level is lost")
	await _shot("rift_lost")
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


## A raid on a far stronger colony, unscouted, with the Hospital already full.
func _lose_a_raid() -> void:
	var rivals: Array = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	rivals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["level"]) > int(b["level"]))
	_empire()._s["units"]["trooper_squad"]["home"] = 40
	_empire()._s["units"]["trooper_squad"]["wounded"] = int(_empire().hospital()["beds"])
	var target: String = ""
	for site: Dictionary in rivals:
		if EmpireRun.command("send", ["attack", str(site["id"]), {"trooper_squad": 10}]) == "":
			target = str(site["id"])
			break
	_expect(not target.is_empty(), "a raid sets out")
	var raid: Callable = func() -> Array: return _reports_of("battle").filter(func(r: Dictionary) -> bool: return str(r["site"]) == target)
	_expect(await _later(func() -> bool: return not raid.call().is_empty(), 60, 400), "it gets there")
	_expect(not raid.call()[0]["won"], "and is beaten")
	_expect(await _later(func() -> bool: return not (raid.call()[0]["no_bed"] as Dictionary).is_empty(), 60, 400), "the wounded come home to a full Hospital")
	await _nav("reports")
	await _press_node("Report_" + str(raid.call()[0]["id"]))
	var died: int = int(raid.call()[0]["no_bed"]["trooper_squad"])
	_expect(_says(_shell, S.t("report.no_bed", [died])), "the report says %d died for want of a bed" % died)
	await _shot("raid_lost")
	await _press_node("GoNext")
	await _wait(0.4)
	_expect(_shell.open_name() in ["plot", "building"], "the next step is one tap away")
	await _shot("hospital_full")
	await _press_node("Close")


func _attacked_by(level: String, count: int) -> void:
	_empire()._s["protected_until"] = 0
	var rival: Dictionary = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")[0]
	_empire()._depart(str(rival["id"]), "attack", _empire()._spot("home"), "home", {level: count})


func _breached() -> void:
	_stands_at(100)
	_empire()._s["units"]["trooper_squad"]["wounded"] = 0
	_attacked_by("trooper_squad", 4000)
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


## Rivals raid when they like once the protection is gone, so what the base has
## left is set before a check that depends on it.
func _stands_at(integrity: int) -> void:
	_empire()._s["integrity"] = integrity
	_empire()._s["integrity_at"] = _empire().clock()


## Three raids while the app was closed, the last one the end of the base.
func _bad_night() -> void:
	_stands_at(60)
	for i in 3:
		_attacked_by("trooper_squad", 4000)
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


func _developer() -> void:
	await _press_node("More")
	await _press_node("Developer")
	await _until(func() -> bool: return current_scene != null and current_scene.name == "Boot")
	_ui = current_scene
	for check: String in ["Performance test", "Sim tests", "Plugin Lab"]:
		_expect(_button(check) != null, "the developer menu has " + check)
	await _shot("developer")
