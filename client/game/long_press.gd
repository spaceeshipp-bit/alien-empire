extends Node
## Tells a long press on a control from a tap, for a finger or a mouse. It works
## on a disabled button too, so a tower the player can't afford yet still
## explains itself. Add one with attach(); a button's own `pressed` handler asks
## swallowed() first, because lifting the finger after a long press isn't a tap.

const HOLD_S := 0.45
const SLIP_PX := 24.0

var _action: Callable
var _held: float = -1.0  # seconds held so far, or -1 when nothing is
var _from: Vector2 = Vector2.ZERO
var _fired: bool = false


static func attach(control: Control, action: Callable) -> Node:
	var watcher: Node = new()
	watcher._action = action
	control.gui_input.connect(watcher._on_input)
	control.add_child(watcher)
	return watcher


## True when the press now ending already counted as a long one.
func swallowed() -> bool:
	return _fired


func _on_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_held = 0.0 if button.pressed else -1.0
		if button.pressed:
			_fired = false
			_from = button.position
	elif event is InputEventMouseMotion and _held >= 0.0 and _from.distance_to(event.position) > SLIP_PX:
		_held = -1.0


func _process(delta: float) -> void:
	if _held < 0.0:
		return
	_held += delta
	if _held >= HOLD_S:
		_held = -1.0
		_fired = true
		Input.vibrate_handheld(20)
		_action.call()
