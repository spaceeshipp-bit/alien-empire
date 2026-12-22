extends "res://game/base/clock.gd"
## The empire's clock, with a countdown that ticks: an army's time shows every second.


## "3:07", or "1:02:09" from an hour on.
static func ticking(seconds: int) -> String:
	if seconds >= 3600:
		return "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]
	return "%d:%02d" % [seconds / 60, seconds % 60]
