extends RefCounted
## Times as a player reads them: how long is left, and when it ends on their own clock.

const S := preload("res://game/strings.gd")


## The two biggest parts: "2d 4h", "1h 05m", "4m 10s", "9s".
static func short(seconds: int) -> String:
	var s: int = maxi(0, seconds)
	if s >= 86400:
		return "%dd %dh" % [s / 86400, s % 86400 / 3600]
	if s >= 3600:
		return "%dh %02dm" % [s / 3600, s % 3600 / 60]
	if s >= 60:
		return "%dm %02ds" % [s / 60, s % 60]
	return "%ds" % s


## The phone's local time at that moment: "14:05", with the day if it isn't within a day.
static func at(unix: int, now: int) -> String:
	var zone: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(unix + zone)
	var time: String = "%02d:%02d" % [d["hour"], d["minute"]]
	if absi(unix - now) < 86400:
		return time
	return "%s %d, %s" % [S.t("month.%d" % d["month"]), d["day"], time]


## "3m 20s left · ends 14:05"
static func left(ends: int, now: int) -> String:
	return S.t("time.left", [short(ends - now), at(ends, now)])


## "5m ago"
static func ago(unix: int, now: int) -> String:
	return S.t("time.now") if now - unix < 60 else S.t("time.ago", [short((now - unix) / 60 * 60).split(" ")[0]])


## 1234567 as "1.2M", 45000 as "45K", 1234 as "1,234".
static func number(n: int) -> String:
	if absi(n) >= 1000000:
		return "%.1fM" % (n / 1000000.0)
	if absi(n) >= 100000:
		return "%dK" % (n / 1000)
	if absi(n) >= 1000:
		return "%d,%03d" % [n / 1000, absi(n) % 1000]
	return str(n)
