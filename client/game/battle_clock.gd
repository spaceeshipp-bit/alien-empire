extends RefCounted
## Turns frame time into sim ticks: 20 a second, twice that at 2x. The controller
## calls run() each frame it isn't holding the battle; between ticks, the views
## draw at the returned share of the way through the tick.

const TICK := 1.0 / 20.0
const MAX_TICKS_PER_FRAME := 8

var speed: int = 1
var _owed: float = 0.0


func toggle_speed() -> int:
	speed = 2 if speed == 1 else 1
	return speed


## Calls step for each tick this frame owes, until over() is true. Returns how far
## through the next tick the screen is, 0 to 1.
func run(delta: float, step: Callable, over: Callable) -> float:
	var tick_time: float = TICK / speed
	_owed += delta
	var steps: int = 0
	while _owed >= tick_time and steps < MAX_TICKS_PER_FRAME and not over.call():
		_owed -= tick_time
		steps += 1
		step.call()
	if steps == MAX_TICKS_PER_FRAME:
		_owed = 0.0  # a long stall: drop the backlog rather than race
	return clampf(_owed / tick_time, 0.0, 1.0)
