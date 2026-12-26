extends "tap_player.gd"
## The heroes' screens: three of them as in every colony, then all fourteen, which this run alone unlocks. Pictures to look at.
##
##   godot --path client --script <abs>/tools/ci/shot_heroes.gd -- --shots <folder>
##
## Run it with its own XDG_DATA_HOME: it starts from a player with no save.

const EmpireRun := preload("res://game/empire_run.gd")

var _shell: Control


func _run() -> void:
	_shots = _arg("--shots")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _shell_of("Base")
	EmpireRun.mark_done("guide_closed")
	EmpireRun.mark_done("saw_city")
	var e: RefCounted = EmpireRun.current()
	for building: Dictionary in e._s["buildings"]:
		building["level"] = 8
	for unit: String in ["aegis_walker", "bulwark_mech"]:
		e._s["units"][unit]["home"] = 40
	e._s["commanders"]["bastion"] = {"level": 7, "xp": 300}
	await _screens(e, "three")

	for one: Dictionary in e.heroes():
		e.Rift.join(e, one["id"])
	e._s["commanders"]["cairn"]["level"] = 15
	_expect(e.commanders().size() == 14, "all fourteen, for the pictures")
	await _screens(e, "all")
	for who: String in ["lockdown", "all_together"]:  # the battle's button with a long name
		var leader: String = e.heroes().filter(func(one: Dictionary) -> bool: return one["ability"] == who)[0]["id"]
		_shell.open_type("rift_gate")
		await _wait(0.6)
		(_shell.find_child("Commander_" + leader, true, false) as Button).pressed.emit()
		await _wait(0.3)
		(_shell.find_child("EnterRift", true, false) as Button).pressed.emit()
		await _until(func() -> bool: return current_scene != null and current_scene.name == "Battle")
		await _wait(1.0)
		await _shot("battle_" + leader)
		await _use(leader)
		EmpireRun.rift_run = {}
		change_scene_to_file(EmpireRun.BASE_SCENE)
		await _shell_of("Base")
	_done()


## Both go off at a tap: one holds every alien on the map, the other is a boost for the towers.
func _use(leader: String) -> void:
	var battle: Node = current_scene
	battle._hud.start_pressed.emit()
	_expect(await _until(func() -> bool: return battle._hud.ability.ready_now() and battle._battle.aliens.size() > 2, 60.0), "aliens are on the map")
	battle._on_ability()
	_expect(not battle._hud.ability.aiming, "%s's ability needs no aim" % leader)
	_expect(await _until(func() -> bool: return battle._battle.ability_ready_tick > battle._battle.tick, 5.0), "and goes off")
	await _wait(0.3)
	await _shot("battle_%s_used" % leader)


func _shell_of(scene: String) -> void:
	await _until(func() -> bool: return current_scene != null and current_scene.name == scene and current_scene.is_node_ready())
	await _wait(0.8)
	for node: Node in current_scene.find_children("*", "Control", true, false):
		if node.has_method("open_type"):
			_shell = node as Control
	_ui = _shell


func _screens(e: RefCounted, what: String) -> void:
	_shell.open("army")
	await _wait(0.6)
	await _shot(what + "_army")
	(_shell.find_child("Heroes", true, false) as Button).pressed.emit()
	await _wait(0.6)
	_expect(_shell.open_name() == "heroes", "the army's screen leads to the heroes")
	await _shot(what + "_heroes")
	for who: String in ["knell", "tally", "keystone", "harrier"]:
		(_shell.find_child("Hero_" + who, true, false) as Button).pressed.emit()
		await _wait(0.4)
		await _shot("%s_heroes_%s" % [what, who])
	_shell.open_type("rift_gate")
	await _wait(0.6)
	await _shot(what + "_gate")
	change_scene_to_file(EmpireRun.WORLD_SCENE)
	await _shell_of("World")
	var target: String = ""
	for site: Dictionary in e.world()["sites"]:
		if site["kind"] == "nest" and target.is_empty():
			target = site["id"]
	current_scene.open_site(target)
	current_scene.choose_army("attack")
	await _wait(0.8)
	var hud: Control = current_scene._hud
	hud.set_army({"aegis_walker": 10})
	await _wait(0.4)
	await _shot(what + "_march")
	(hud.find_child("leader", true, false) as Button).pressed.emit()
	await _wait(0.4)
	await _shot(what + "_picker")
	(hud.find_child("Commander_tempest", true, false) as Button).pressed.emit()
	await _wait(0.4)
	_expect(hud.commander == "tempest" and hud._picker == null, "the one who was picked leads")
	await _shot(what + "_march_led")
	change_scene_to_file(EmpireRun.BASE_SCENE)
	await _shell_of("Base")
