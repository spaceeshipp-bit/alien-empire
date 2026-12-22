extends SceneTree
## Plays the start of a stage by touch, the way a player would, and checks what
## the taps did: building, the long-press info panels, the hints, retargeting,
## speed and pause. Then it finishes the battle fast and writes its replay, for
## tools/ci/battle_check.sh to compare with the worker's.
##
##   godot --path client --script <abs>/tools/ci/tap_battle.gd -- --replay-out <path> [--shots <folder>]
##
## Run it with its own XDG_DATA_HOME: it starts from a player who has seen no hint.

const Campaign := preload("res://game/campaign.gd")
const STAGE := "landfall_03"
const PAD := Vector2i(4, 3)
const SECOND_PAD := Vector2i(5, 3)

var _failures: int = 0
var _shots: String = ""
var _battle: Node


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _arg(flag: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find(flag)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _press(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _hold(at: Vector2, seconds: float) -> void:
	_press(at, true)
	await _wait(seconds)
	_press(at, false)
	await process_frame
	await process_frame


func _tap(at: Vector2) -> void:
	await _hold(at, 0.05)


func _shot(name: String) -> void:
	if _shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name])


func _pad(tile: Vector2i) -> Vector2:
	return _battle._map.position + (Vector2(tile) + Vector2(0.5, 0.5)) * _battle._map.tile_px


## The button in the open screen whose text, or whose label, contains text.
func _button(text: String) -> Button:
	for button: Button in _battle._hud.find_children("*", "Button", true, false):
		if button.is_queued_for_deletion():
			continue
		if button.text.contains(text):
			return button
		for label: Label in button.find_children("*", "Label", true, false):
			if label.text.contains(text):
				return button
	return null


func _tap_button(text: String) -> void:
	var button: Button = _button(text)
	_expect(button != null, "there's a %s button" % text)
	if button != null:
		await _tap(button.get_global_rect().get_center())


func _run() -> void:
	_shots = _arg("--shots")
	Campaign.chosen = STAGE
	change_scene_to_file("res://scenes/battle.tscn")
	await _wait(0.8)
	_battle = current_scene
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
		await _wait(0.15)
		var rule: String = _battle._config.TARGETING[(default + turn + 1) % 4]
		var got: String = _battle._config.TARGETING[int(sim.towers[0].targeting)]
		_expect(got == rule, "tap %d: the sim's tower aims by %s" % [turn + 1, rule])
		_expect(hud._aim_button.text == hud.S.t("tower.aim", [hud.S.t("targeting.%s.short" % got)]), "and the sheet says so")
	sim.queue_command("retarget", PAD, "weakest")  # not through the sheet
	await _wait(0.15)
	_expect(hud._aim_button.text.contains("Weakest"), "the sheet follows the sim's own rule")

	await _tap(hud._speed_button.get_global_rect().get_center())
	var from: int = sim.tick
	await _wait(1.0)
	_expect(sim.tick - from >= 24, "2x runs about 40 ticks a second (%d)" % (sim.tick - from))
	await _hold(hud._next_row.get_parent().get_global_rect().get_center(), 0.7)
	_expect(hud.modal_open(), "holding the next wave opens its info")
	from = sim.tick
	await _wait(0.5)
	_expect(sim.tick == from, "the battle holds while it's open")
	await _shot("info_wave")
	hud.close_info()
	await _wait(0.2)
	_expect(sim.tick > from, "and goes on after")
	await _tap_button("II")
	from = sim.tick
	await _wait(0.3)
	_expect(sim.tick == from, "pause holds the battle")
	await _tap_button("Resume")
	await _wait(0.2)
	_expect(sim.tick > from and _battle._speed == 2, "resume goes on at 2x")

	# On to each later hint, with the autoplay builder on, then to the end.
	_battle._deselect()
	_battle._autoplay = true
	var met: Dictionary = {}
	while not _battle._ended:
		_battle._step()
		if _battle._ended:
			break
		if sim.tick % 700 == 0:
			_battle._map.selected = PAD
			_battle._on_retarget()
			_battle._deselect()
		_battle._update_hud()
		var id: String = hud._banner_key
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
		if sim.tick == 2000:
			_battle._replay_out = _arg("--replay-out")
	_expect(met.has("hidden") and met.has("call"), "the hidden-wave and early-call hints came up (%s)" % ", ".join(met.keys()))
	var retargets: Array = sim.command_log().filter(func(c: Dictionary) -> bool: return c["type"] == "retarget")
	_expect(retargets.size() > 6, "%d retargets are in the command log" % retargets.size())
	_expect(sim.refused_commands == 0, "no command was refused")
	_expect(hud._banner_key.is_empty() and not hud.modal_open(), "nothing covers the end screen")
	_expect(_battle._hints.due({"hidden": true, "call": true, "pad": true, "card": true}).is_empty(), "each hint shows once")
	await _wait(0.8)
	await _shot("end")
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL, %d problem(s)" % _failures))
	quit(0 if _failures == 0 else 1)
