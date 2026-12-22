extends "tap_player.gd"
## Plays the start of a stage by touch, the way a player would, and checks what
## the taps did: building, the long-press info panels, the hints, retargeting,
## speed and pause. Then it finishes the battle fast and writes its replay, for
## tools/ci/battle_check.sh to compare with the worker's.
##
##   godot --path client --script <abs>/tools/ci/tap_battle.gd -- --replay-out <path> [--shots <folder>]
##
## Run it with its own XDG_DATA_HOME: it starts from a player who has seen no hint.

const Campaign := preload("res://game/campaign.gd")
const Detail := preload("res://game/detail.gd")
const STAGE := "landfall_03"
const PAD := Vector2i(4, 3)
const SECOND_PAD := Vector2i(5, 3)

var _battle: Node


func _pad(tile: Vector2i) -> Vector2:
	return _battle._map.position + (Vector2(tile) + Vector2(0.5, 0.5)) * _battle._map.tile_px


func _run() -> void:
	_shots = _arg("--shots")
	Campaign.chosen = STAGE
	change_scene_to_file("res://scenes/battle.tscn")
	await _wait(0.8)
	_battle = current_scene
	_ui = _battle._hud
	var hud: Control = _battle._hud
	var sim: RefCounted = _battle._battle
	_expect(hud._banner_key == "pad", "the first hint points at a pad")
	await _shot("hint_pad")

	await _tap(_pad(PAD))
	await _wait(0.1)
	_expect(hud._banner_key == "card", "tapping a pad moves on to the card hint")
	await _shot("hint_card")
	var card: Button = _button("Plasma Torch")
	await _hold(card.get_global_rect().get_center(), 0.7)
	_expect(hud.modal_open(), "holding a card opens its info")
	_expect(_battle._armed.is_empty(), "holding a card doesn't pick it")
	await _shot("info_tower")
	await _wait(0.4)
	await _tap(Vector2(360, 1000))
	_expect(not hud.modal_open(), "a tap closes the info")
	await _tap_button("Plasma Torch")
	_expect(_battle._armed == "plasma_torch", "one tap picks the tower")
	await _tap_button("Plasma Torch")
	_expect(sim.towers.size() == 1, "a second tap builds it before the first wave")
	await _tap(_pad(SECOND_PAD))
	var poor: Button = _button("Railgun")
	_expect(not poor.disabled, "200 credits buy a Railgun")
	await _tap_button("Railgun")
	await _tap_button("Railgun")
	await _tap(_pad(Vector2i(2, 3)))
	poor = _button("Railgun")
	_expect(poor.disabled, "no credits are left for another")
	await _hold(poor.get_global_rect().get_center(), 0.7)
	_expect(hud.modal_open(), "a card the player can't afford explains itself too")
	hud.close_info()
	_battle._deselect()
	await _wait(0.8)
	await _tap_button("Start wave 1")
	_expect(_battle._started, "the battle starts")

	await _tap(_pad(PAD))
	var default: int = int(sim.towers[0].targeting)
	await _shot("tower_sheet")
	for turn in 5:
		await _tap_button("Aim")
		await _runs(sim)
		var rule: String = _battle._config.TARGETING[(default + turn + 1) % 4]
		var got: String = _battle._config.TARGETING[int(sim.towers[0].targeting)]
		_expect(got == rule, "tap %d: the sim's tower aims by %s" % [turn + 1, rule])
		_expect(hud._aim_button.text == hud.S.t("tower.aim", [hud.S.t("targeting.%s.short" % got)]), "and the sheet says so")
	sim.queue_command("retarget", PAD, "weakest")  # not through the sheet
	await _runs(sim)
	await process_frame
	_expect(hud._aim_button.text.contains("Weakest"), "the sheet follows the sim's own rule")

	await _tap(hud._speed_button.get_global_rect().get_center())
	_expect(_battle._clock.speed == 2 and await _runs(sim, 10), "a tap on the speed button plays at 2x")
	var from: int
	await _hold(hud._next_row.get_parent().get_global_rect().get_center(), 0.7)
	_expect(hud.modal_open(), "holding the next wave opens its info")
	from = sim.tick
	await _wait(0.5)
	_expect(sim.tick == from, "the battle holds while it's open")
	await _shot("info_wave")
	hud.close_info()
	_expect(await _runs(sim), "and goes on after")
	await _tap_button("II")
	from = sim.tick
	await _wait(0.3)
	_expect(sim.tick == from, "pause holds the battle")
	await _shot("pause")
	for word: String in ["High", "Low", "Auto"]:
		await _tap_button("Detail")
		_expect(_button("Detail").text.contains(word) and (word == "Auto" or Detail.low == (word == "Low")), "the detail button sets %s" % word)
	await _tap_button("Resume")
	_expect(await _runs(sim) and _battle._clock.speed == 2, "resume goes on at 2x")

	# On to each later hint, with the autoplay builder on, then to the end.
	_battle._deselect()
	_battle._autoplay = true
	_battle._run.replay_out = _arg("--replay-out")
	var met: Dictionary = {}
	var due: Dictionary = {}  # hint -> true once its moment came
	var aimed: int = 0
	var next_aim: int = sim.tick
	while not _battle._ended:
		_battle._step()
		if _battle._ended:
			break
		if sim.tick >= next_aim:
			next_aim += 700
			aimed += 1
			_battle._map.selected = PAD
			_battle._on_retarget()
			_battle._deselect()
		_battle._update_hud()
		var id: String = hud._banner_key
		if id.is_empty() or id == "call":  # else a more pressing hint is up
			_moments(sim, due)
		else:
			due[id] = true
		if not id.is_empty() and not met.has(id):
			met[id] = true
			await _wait(0.7)  # the banner's buttons unlock; the battle may run on
			await _shot("hint_" + id)
			if id == "hidden":
				_battle._on_wave_info()
				await _shot("info_wave_hidden")
				hud.close_info()
				await process_frame
			await _tap_button("Got it")
			_expect(hud._banner_key != id, "Got it closes the %s hint" % id)
	# Taps land on different ticks on every machine, so a battle may have no quiet
	# moment for the early call. client_tests.gd covers that hint for certain.
	for id: String in due:
		_expect(met.has(id), "the %s hint came up at its moment" % id)
	_expect(met.has("hidden"), "a stage with Lenses explains them")
	var retargets: Array = sim.command_log().filter(func(c: Dictionary) -> bool: return c["type"] == "retarget")
	_expect(retargets.size() == 6 + aimed, "%d retargets are in the command log" % retargets.size())
	_expect(sim.refused_commands == 0, "no command was refused")
	_expect(hud._banner_key.is_empty() and not hud.modal_open(), "nothing covers the end screen")
	_expect(_battle._hints.due({"hidden": true, "call": true, "pad": true, "card": true}).is_empty(), "each hint shows once")
	await _wait(0.8)
	await _shot("end")
	_done()


## Notes the hints whose moment this is, read from the sim and the stage.
func _moments(sim: RefCounted, due: Dictionary) -> void:
	var next: int = -1
	for i in sim.wave_starts.size():
		if sim.wave_starts[i] > sim.tick:
			next = i
			break
	if next < 0:
		return
	if _battle._wave_classes(next).has("cloaked"):
		due["hidden"] = true
	# The banner needs over 5 s to the next wave, and waits behind the hidden-wave hint.
	if next > 0 and _battle._field_quiet(next) and sim.wave_starts[next] - sim.tick > 100:
		due["call"] = true
