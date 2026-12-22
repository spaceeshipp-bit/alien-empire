extends SceneTree
## What the scripts that play by touch share (tap_battle.gd, tap_raid.gd): fingers,
## looking for buttons, screenshots, and counting what went wrong. _ui is the
## interface on screen, where buttons are looked for.

## A script error stops the function it's in and nothing else, so a run could skip
## half its checks and still pass: every one counts as a failure.
class Errors:
	extends Logger
	var count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1


var _errors := Errors.new()
var _failures: int = 0
var _shots: String = ""
var _ui: Control


func _initialize() -> void:
	OS.add_logger(_errors)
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


## Waits until ok() is true, however slow the machine, and says whether it came true.
func _until(ok: Callable, seconds: float = 20.0) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not ok.call() and Time.get_ticks_msec() < end:
		await process_frame
	return ok.call()


## The battle runs at least this many ticks from here.
func _runs(sim: RefCounted, ticks: int = 2) -> bool:
	var from: int = sim.tick
	return await _until(func() -> bool: return sim.tick >= from + ticks)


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


## The button in the open screen whose text, or whose label, contains text.
func _button(text: String) -> Button:
	for button: Button in _ui.find_children("*", "Button", true, false):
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


## Prints the verdict and quits with it.
func _done() -> void:
	_expect(_errors.count == 0, "no script errors (%d)" % _errors.count)
	print("RESULT: %s" % ("PASS" if _failures == 0 else "FAIL, %d problem(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	pass
