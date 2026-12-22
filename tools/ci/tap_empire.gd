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
const AbilityText := preload("res://game/ability_text.gd")
const Threats := preload("res://game/base/threats.gd")
const Look := preload("res://game/base/look.gd")
const S := preload("res://game/strings.gd")

var _base: Node
var _shell: Control
var _ended: Dictionary = {}  # the sections that ran to their last line


func _run() -> void:
	_shots = _arg("--shots")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _open("Base")
	for section: String in ["_at_home", "_on_the_map", "_reports", "_rift", "_come_back", "_under_attack", "_many_threats", "_lose_to_a_swarm", "_lose_a_raid", "_breached", "_bad_night", "_developer"]:
		await call(section)
		_expect(_ended.has(section), "%s ran to its end" % section.trim_prefix("_"))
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


## Taps a button by its name. News may build the sheet again at any frame, and with it
## the button, so it's looked for again after every wait.
func _press_node(node_name: String, inside: Node = null) -> void:
	await _until(func() -> bool: return not _shell.locked())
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
	_expect(int(_empire().troops()["trooper_squad"]["home"]) > 16, "and there are more Troopers")
	await _touch(_base.colony.to_screen(_base.colony.plot_at("hospital")))
	_expect(_shell.open_name() == "plot", "an empty plot shows what could stand there")
	await _shot("plot")
	await _press_node("Build")
	_expect(not _building("hospital").is_empty(), "the Hospital is being built")
	_expect(not _shell.covered(), "and the sheet makes way for it")
	await _wait(0.8)
	await _shot("building_site")
	_ended["_at_home"] = true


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
	_empire()._s["units"]["trooper_squad"]["home"] = 1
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
	_expect(await _later(func() -> bool: return _reports_of("battle").size() > 0), "it fights")
	_expect(_shell.unread_reports() >= 2 and _shell._badge.visible, "the reports wait, with a badge")
	_ended["_on_the_map"] = true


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
	state["res"] = stock
	state["units"] = units
	_shell.beat()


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
	_empire()._s["healing"] = {"units": {"trooper_squad": 1}, "ends": _empire().clock() + 1}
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
	_expect(_says(_shell, AbilityText.does(spec["ability"])), "the gate says what %s's ability does" % leader)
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
	_ended["_come_back"] = true


## A rival marches on the base. When they choose to is the rules' own business
## (client/empire/empire_tests.gd), so this one is sent.
func _under_attack() -> void:
	var rivals: Array = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	_only_our_raids()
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
	e._s["units"]["trooper_squad"]["home"] = 60
	e._s["units"]["trooper_squad"]["sheltered"] = 0
	var spot: Array = e.WorldMap._near(e, e._spot("home"), 3, 7)
	_expect(EmpireRun.command("send", ["camp", spot, {"trooper_squad": 14}]) == "", "an army sets out to camp")
	var camps: Callable = func() -> Array: return _shell.own_marches().filter(func(m: Dictionary) -> bool: return str(m["order"]) == "camp" and str(m["phase"]) == "busy")
	_expect(await _later(func() -> bool: return not camps.call().is_empty(), 20, 60), "the camp stands")
	var camp: String = camps.call()[0]["to_site"]
	_expect(int(e.resources()["alloy"]["upkeep"]) > 0, "it costs upkeep")
	var rivals: Array = e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	_only_our_raids()
	var base_raid: Dictionary = e._depart(str(rivals[0]["id"]), "attack", e._spot("home"), "home", {"trooper_squad": 20})
	var camp_raid: Dictionary = e._depart(str(rivals[1]["id"]), "attack", e._spot(camp), camp, {"trooper_squad": 10})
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
		e._s["units"]["trooper_squad"]["home"] = 60
		_shell.open("alarm", id)
		await _until(func() -> bool: return _shell._panel != null and not _shell.locked())
		await _shot("answer_" + order)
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


## A raid on a far stronger colony, unscouted, with the Hospital already full.
func _lose_a_raid() -> void:
	var rivals: Array = _empire().world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")
	rivals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["level"]) > int(b["level"]))
	_only_our_raids()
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
	_ended["_lose_a_raid"] = true


func _attacked_by(level: String, count: int) -> void:
	_only_our_raids()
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
	_ended["_breached"] = true


## Protection off, for a raid the test sends itself. The computer's own rivals are at their
## daily limit, so nothing else lands on the base or changes what the checks look at.
func _only_our_raids() -> void:
	var e: RefCounted = _empire()
	e._s["protected_until"] = 0
	e._s["raids"] = []
	for i in 50:
		for on: String in ["home", ""]:
			e._s["raids"].append({"at": e.clock(), "by": "", "on": on})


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
