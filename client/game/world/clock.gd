extends RefCounted
## Times as the player reads them: how long is left, and when that is on this phone's clock.


static func left(seconds: int) -> String:
	if seconds >= 3600:
		return "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]
	return "%d:%02d" % [seconds / 60, seconds % 60]


## The local time of day at a moment, in Unix seconds.
static func at(unix: int) -> String:
	var bias: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var t: Dictionary = Time.get_time_dict_from_unix_time(unix + bias)
	return "%02d:%02d" % [t["hour"], t["minute"]]
