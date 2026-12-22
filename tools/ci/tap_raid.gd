extends "tap_player.gd"
## Raids a base by touch, the way a player would, and checks what the taps did:
## finding the raids, scouting, building an army, the info panels, deploying on a
## lane, auto-deploy, the hints, speed and pause, and the result. The replay it
## writes is for tools/ci/battle_check.sh to compare with the worker's.
##
##   godot --path client --script <abs>/tools/ci/tap_raid.gd -- --replay-out <path> [--shots <folder>]
##
## Run it with its own XDG_DATA_HOME: it starts from a player who has seen no hint.

const RaidLog := preload("res://game/raid_log.gd")
const BASE := "twin_forks"

## At 2x, the ticks it takes to show and dismiss every hint that can wait in line.
const HINT_TICKS := 240

var _raid: Node


func _run() -> void:
	_shots = _arg("--shots")
	change_scene_to_file("res://scenes/stage_select.tscn")
	await _wait(0.9)
	_ui = current_scene
	await _tap((_ui.find_child("raids", true, false) as Control).get_global_rect().get_center())
	await _wait(0.8)
	_ui = current_scene
	_expect(_ui.name == "RaidPrep", "the Raids card opens the scouting screen")
	await _scout()
	await _attack()


func _scout() -> void:
	var prep: Control = _ui
	_expect(prep._base["id"] == BASE, "the first base is scouted")
	_expect(prep.banner() == "raid_scout", "the first hint is about scouting")
	await _shot("scout")
	await _tap_button("Got it")
	_expect(prep.banner() == "raid_army", "the next is about the army")
	await _tap_button("Attack")
	_expect(current_scene == prep, "there's no attack without an army")
	var row: Control = prep.find_child("ghost_infiltrator", true, false)
	await _hold(row.get_global_rect().get_center(), 0.7)
	_expect(prep.modal_open(), "holding a unit opens its info")
	await _shot("info_unit")
	await _wait(0.4)
	await _tap(Vector2(360, 1000))
	_expect(not prep.modal_open(), "a tap closes it")
	var more: Control = prep.find_child("breacher_titan_more", true, false)
	await _tap(more.get_global_rect().get_center())
	await _tap(more.get_global_rect().get_center())
	_expect(int(prep._army.get("breacher_titan", 0)) == 1, "at most one Breacher joins")
	_expect(prep.banner().is_empty(), "building an army ends its hint")
	await _tap_button("Three Gates")
	_expect(prep._base["id"] == "three_gates" and prep._army.is_empty(), "another base has an army of its own")
	await _shot("scout_gates")
	await _tap_button("Twin Forks")
	_expect(int(prep._army.get("breacher_titan", 0)) == 1, "and the first one kept its army")
	await _tap_button("Recommended")
	_expect(RaidLog.supply_used(prep._config, prep._army) == prep._config.supply_limit(3), "Recommended fills the supply")
	await _shot("army")
	await _tap_button("Attack")
	await _wait(0.8)


func _attack() -> void:
	_raid = current_scene
	_expect(_raid.name == "Raid", "Attack opens the raid")
	_ui = _raid._hud
	var hud: Control = _ui
	var sim: RefCounted = _raid._battle
	var view: Node2D = _raid._view
	var tile: float = view._base.tile_px
	_expect(hud.banner() == "raid_deploy", "a hint says how to deploy")
	_expect(sim.tick == 0, "the clock waits for the first unit")
	await _shot("raid_start")
	await _hold((hud._cards["aegis_walker"]["card"] as Control).get_global_rect().get_center(), 0.7)
	_expect(hud.modal_open() and _raid._picked != "aegis_walker", "holding a card explains the unit without picking it")
	hud.close_info()
	await process_frame
	await _tap(view.position + Vector2(4.5, 13.2) * tile)
	_expect(sim.tick == 0, "a tap where the lanes meet sends nothing")
	await _tap((hud._cards["breacher_titan"]["card"] as Control).get_global_rect().get_center())
	_expect(_raid._picked == "breacher_titan", "a tap on a card picks the unit")
	await _tap(view.position + Vector2(0.5, 2.0) * tile)
	await _until(func() -> bool: return sim.spawned_count == 1)
	_expect(sim.spawned_count == 1 and sim.tick > 0, "a tap on a lane sends it, and the clock runs")
	_expect(int(sim.army_left()["breacher_titan"]) == 0, "it left the army")
	await _tap(view.position + Vector2(0.5, 2.0) * tile)
	await _runs(sim)
	_expect(sim.spawned_count == 1, "a second tap can't send one that isn't there")
	# A Ghost and a Bulwark down the other lane, to meet a tower and a wall on their own.
	for unit: String in ["ghost_infiltrator", "bulwark_mech"]:
		await _tap((hud._cards[unit]["card"] as Control).get_global_rect().get_center())
		await _tap(view.position + Vector2(8.5, 2.0) * tile)
		await _runs(sim)
	_expect(sim.spawned_count == 3 and sim.command_log()[-1]["args"]["lane"] == "east", "each goes down the lane tapped")
	await _tap(hud._speed_button.get_global_rect().get_center())
	_expect(_raid._clock.speed == 2 and await _runs(sim, 10), "a tap on the speed button plays at 2x")
	await _tap_button("II")
	var from: int = sim.tick
	await _wait(0.3)
	_expect(sim.tick == from, "pause holds the raid")
	_expect(_button("Detail") != null, "the pause menu has the detail button here too")
	await _shot("pause")
	await _tap_button("Resume")
	await _tap_button("Auto")
	_expect(_raid._auto, "Auto takes over")
	await _tap_button("By hand")
	_expect(not _raid._auto, "and hands back")
	await _tap_button("Auto")
	var met: Dictionary = {}
	var due: Dictionary = {}  # hint -> the tick its moment was first seen, read from the sim
	var busy: int = 0
	while not _raid._ended:
		await _wait(0.1)
		_moments(sim, view.STRIDE, due)
		var id: String = hud.banner()
		if not id.is_empty() and not met.has(id):
			met[id] = true
			await _wait(0.7)
			await _shot("hint_" + id)
			await _tap_button("Got it")
		var fighting: int = sim.unit_view().size() / view.STRIDE
		if fighting >= 8 and fighting > busy:
			busy = fighting
			await _shot("raid_busy")
	# Taps land on different ticks on every machine, so which moments come up varies:
	# in some raids no wall holds anyone. client_tests.gd covers the wall hint for certain.
	for id: String in due:
		if sim.tick - int(due[id]) >= HINT_TICKS:
			_expect(met.has(id), "%s came up: its moment was tick %d" % [id, due[id]])
	for id: String in met:
		_expect(due.has(id), "%s came up only because it happened" % id)
	_expect(met.has("raid_garrison"), "the garrison came out, and its hint with it")
	_expect(int(sim.army_left().values().reduce(func(a: int, b: int) -> int: return a + b)) == 0, "auto-deploy sent everyone")
	_expect(sim.refused_commands == 0, "no command was refused")
	await _wait(1.0)
	await _shot("ending")
	await _wait(2.5)
	await _shot("result")
	_expect(hud.banner().is_empty() and _button("Raid again") != null, "the result shows, with nothing over it")
	var lost: int = 0
	for unit: String in view.lost:
		lost += int(view.lost[unit])
	_expect(lost == sim.kills, "every loss is accounted for (%d)" % lost)
	var killers: int = 0
	for key: String in view.killers:
		_expect(hud.S.has(key), "%s has a name" % key)
		killers += int(view.killers[key])
	_expect(killers == lost, "and has a killer")
	_expect(RaidLog.load_best().has(BASE), "the best result is saved")
	await _tap_button("Change army")
	await _wait(0.4)
	_ui = current_scene
	_expect(_ui.name == "RaidPrep" and not _ui._army.is_empty(), "Change army goes back with the same army")
	await _shot("scout_again")
	_done()


## Notes the first tick at which each thing a raid hint explains was going on.
func _moments(sim: RefCounted, stride: int, due: Dictionary) -> void:
	var now: Array = []
	var units: PackedInt64Array = sim.unit_view()
	for i in range(0, units.size(), stride):
		if units[i + 1] == 1:
			now.append("raid_garrison")
		if units[i + 12] == 1:
			now.append("raid_wall")
	for tower: Dictionary in sim.towers:
		if tower["disabled"]:
			now.append("raid_ghost")
	for id: String in now:
		if not due.has(id):
			due[id] = sim.tick
