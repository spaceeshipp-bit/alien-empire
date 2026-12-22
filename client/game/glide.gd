extends RefCounted
## Where everything that moves was before the last tick and is after it, so the
## screen can slide it between the two and look smooth at any frame rate.

var _before: Dictionary = {}  # id -> Vector2
var _after: Dictionary = {}


## Notes where something is after a tick. Something new starts where it stands.
func move(id: int, at: Vector2) -> void:
	_before[id] = _after.get(id, at)
	_after[id] = at


func drop(id: int) -> void:
	_before.erase(id)
	_after.erase(id)


func has(id: int) -> bool:
	return _after.has(id)


## Where it is after the last tick.
func now(id: int) -> Vector2:
	return _after[id]


## Where to draw it this far (0 to 1) into the next tick.
func at(id: int, share: float) -> Vector2:
	return (_before[id] as Vector2).lerp(_after[id], share)


## How far it went in the last tick.
func step(id: int) -> Vector2:
	return _after[id] - _before[id]
