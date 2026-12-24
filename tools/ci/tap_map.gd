extends "tap_empire.gd"
## Gives every order of the map by touch: scout, attack, gather, camp, reinforce, hold and ambush, then
## recalls and lets them come home. Each place is found, tapped and answered as a player would.
##
##   godot --path client --script <abs>/tools/ci/tap_map.gd -- [--shots <folder>] [--old-map]
##
## Run it with its own XDG_DATA_HOME: it starts from a player with no save.


func _run() -> void:
	_shots = _arg("--shots")
	if OS.get_cmdline_user_args().has("--old-map"):
		load("res://scenes/world.gd").set("old_look", true)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _open("Base")
	EmpireRun.mark_done("guide_closed")
	for unit: String in _empire()._s["units"]:
		_empire()._s["units"][unit]["home"] = 0 if unit != "trooper_squad" else 9
	for building: Dictionary in _empire()._s["buildings"]:
		if building["type"] in ["command_nexus", "watchtower", "relay_hall"]:
			building["level"] = 3
	change_scene_to_file("res://scenes/world.tscn")
	await _open("World")
	for one: Array in [["scout", "rival"], ["attack", "monster"], ["gather", "deposit"], ["reinforce", "guild"], ["camp", ""], ["attack", "gate"]]:
		_empire()._s["units"]["trooper_squad"]["home"] = 9  # whatever the last fight cost
		await _order(one[0], one[1])
	await _ambush()
	_done()


func _mine() -> Array:
	return _empire().marches().filter(func(march: Dictionary) -> bool: return march["owner"] == "home")


## A raid on its way to the base is tapped and met before it gets there.
func _ambush() -> void:
	var world: Node = current_scene
	var view: Node = world._view
	var home: Vector2 = view.spot_of(view.home_id)
	var e: RefCounted = _empire()
	e._s["units"]["trooper_squad"]["home"] = 12
	e._s["protected_until"] = 0
	var rivals: Array = view.sites.keys().filter(func(id: String) -> bool: return view.sites[id]["kind"] == "rival" and view.spot_of(id).distance_to(home) > 2200.0)
	rivals.sort_custom(func(a: String, b: String) -> bool: return view.spot_of(a).distance_to(home) < view.spot_of(b).distance_to(home))
	e.Rivals._send(e, e._s["sites"][rivals[0]], "attack", "home", {"trooper_squad": 2})
	EmpireRun.skip(20)
	_shell.beat()
	world._refresh()
	var raid: Array = e.marches().filter(func(march: Dictionary) -> bool: return march["hostile"] and march["to_site"] == "home")
	_expect(raid.size() == 1 and view.incoming.has(raid[0]["id"]), "a raid is coming")
	if raid.is_empty():
		return
	view.go_to(view.where(raid[0], EmpireRun.now()))
	await _wait(1.6)
	_touch(view.to_screen(view.where(raid[0], Time.get_unix_time_from_system() + EmpireRun.skew)))
	await _wait(0.6)
	await _shot("card_raid")
	await _press_node("Order_ambush")
	await _wait(0.4)
	await _press_node("fill")
	await _press_node("Send")
	_expect(_mine().size() == 1 and _mine()[0]["order"] == "ambush", "an ambush is sent by touch")
	await _wait(1.6)
	await _shot("way_ambush")
	var told: int = _reports_of("battle").size()
	_expect(await _later(func() -> bool: return _reports_of("battle").size() > told, 10, 200), "they meet on the way")


func _order(order: String, kind: String) -> void:
	var what: String = "%s %s" % [order, kind]
	var world: Node = current_scene
	var view: Node = world._view
	var home: Vector2 = view.spot_of(view.home_id)
	if order == "attack" and kind == "gate":  # its guards are more than a new player beats
		for id: String in view.sites:
			if view.sites[id]["kind"] == "gate" :
				var guards: Dictionary = _empire()._s["sites"][id]["units"]
				for unit: String in guards.keys().slice(1):
					guards.erase(unit)
				guards[guards.keys()[0]] = 1
				_empire()._s["sites"][id]["power_bp"] = 1000
	var at: Vector2 = view.spot_at(Vector2i(int(view.sites[view.home_id]["x"]) + 2, int(view.sites[view.home_id]["y"])))
	if not kind.is_empty():
		var ids: Array = view.sites.keys().filter(func(id: String) -> bool: return view.sites[id]["kind"] == kind and _empire().preview(order, id, {}).get("blocked", "") in ["", "empty_army"])
		if order == "gather":  # a rival on its way there may take it first, and then there's nothing to send for
			var sought: Array = _empire()._s["marches"].values().filter(func(m: Dictionary) -> bool: return m["phase"] != "back").map(func(m: Dictionary) -> Variant: return m["to_site"])
			ids = ids.filter(func(id: String) -> bool: return not sought.has(id))
		ids.sort_custom(func(a: String, b: String) -> bool: return view.spot_of(a).distance_to(home) < view.spot_of(b).distance_to(home))
		_expect(not ids.is_empty(), "there is a %s to %s" % [kind, order])
		if ids.is_empty():
			print("     refused: ", view.sites.keys().filter(func(id: String) -> bool: return view.sites[id]["kind"] == kind).map(func(id: String) -> String: return _empire().preview(order, id, {}).get("blocked", "")).slice(0, 12))
			return
		at = view.spot_of(ids[0])
	else:
		for ring in range(2, 9):  # an open tile
			var tile := Vector2i(int(view.sites[view.home_id]["x"]) + ring, int(view.sites[view.home_id]["y"]) + 1)
			at = view.spot_at(tile)
			if _empire().preview("camp", [tile.x, tile.y], {}).get("blocked", "") in ["", "empty_army"] and view.sites.values().all(func(site: Dictionary) -> bool: return view.spot_of(site["id"]).distance_to(at) > 250.0):
				break
	var told: int = _reports_of("scout" if order == "scout" else "battle").size()
	view.go_to(at)
	await _wait(1.6)
	_touch(view.to_screen(at))
	await _wait(0.6)
	await _shot("card_" + order + "_" + kind)
	await _press_node("Order_" + order)
	if order != "scout":
		await _wait(0.4)
		await _press_node("fill")
		await _press_node("Send")
	await _wait(0.4)
	var out: Array = _mine()
	_expect(out.size() == 1 and out[0]["order"] == order, "%s: sent by touch" % what)
	if out.size() != 1:
		world.close()
		return
	var id: Variant = out[0]["id"]
	EmpireRun.skip(maxi(1, (int(out[0]["arrives"]) - EmpireRun.now()) / 2))
	_shell.beat()
	await _wait(1.4)
	# Not "nearer than home": with a rival camped on the near bridge the way round can lead further off first
	var march: Dictionary = view.find_march(id)
	var spots: Array = [march["departs"], EmpireRun.now(), march["arrives"]].map(func(clock: int) -> Vector2: return view.where(march, float(clock))) if not march.is_empty() else [at, at, at]
	_expect(spots[0].distance_to(home) < 400.0 and spots[2].distance_to(at) < 400.0 and spots[1].distance_to(spots[0]) > 40.0 and spots[1].distance_to(spots[2]) > 40.0, "%s: it's on its way" % what)
	await _shot("way_" + order + "_" + kind)
	if order in ["scout", "attack"]:
		_expect(await _later(func() -> bool: return _reports_of("scout" if order == "scout" else "battle").size() > told), "%s: a report comes in" % what)
	if kind == "gate":
		var held: Array = _mine().filter(func(march: Dictionary) -> bool: return march["order"] == "hold")
		_expect(held.size() == 1, "the gate is held")
		if held.is_empty():
			return
		id = held[0]["id"]
	if order in ["gather", "camp", "reinforce"] or kind == "gate":
		if kind != "gate":
			_expect(await _later(func() -> bool: return not _mine().is_empty() and _mine()[0]["phase"] == "busy"), "%s: it arrives and stays" % what)
		await _wait(5.0)  # what was played there is over
		view.go_to(at)
		await _wait(1.6)
		if order == "reinforce":  # the base's own card opens there; the army is in the list at the side
			world.open_march(id)
		else:
			_touch(view.to_screen(at))
		await _wait(0.6)
		await _shot("stay_" + order + "_" + kind)
		await _press_node("recall")
		await _wait(0.5)
		_expect(not _mine().is_empty() and _mine()[0]["phase"] == "back", "%s: recalled by touch" % what)
	world.close()
	_expect(await _later(func() -> bool: return _mine().is_empty()), "%s: home again" % what)
