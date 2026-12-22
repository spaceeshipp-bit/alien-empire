extends RefCounted
## How much the battle draws. Low detail drops what only decorates: most
## splinters and sparks, the drifting mist, the lane sparks, plain glows and
## cast shadows. Everything that tells the player something stays.
##
## On AUTO it starts at full detail and drops to low for good (until the app
## restarts) once frames have been slow for several seconds. The player can also
## pin it: set_mode() saves the choice on this phone. fx_layer.gd, which every
## battle has, reports each frame's time.

enum Mode { AUTO, HIGH, LOW }

const SAVE := "user://detail.json"
## A frame over this misses 60 fps by a clear margin.
const SLOW_MS := 21.0
## Drop after this many seconds in a row in which at least half the frames were slow.
const BAD_SECONDS := 4
## Longer than this is a stall (loading, a phone call), not a slow phone.
const STALL_MS := 250.0

## What to draw now. Read it, don't set it: drawing code checks this every frame.
static var low: bool = false
static var mode: Mode = Mode.AUTO
static var _loaded: bool = false
static var _held: bool = false  # the performance screen has taken over
static var _tripped: bool = false
static var _frame: int = -1
static var _time: float = 0.0
static var _frames: int = 0
static var _slow: int = 0
static var _bad: int = 0


## Reads the saved choice, once.
static func start() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(SAVE, FileAccess.READ)
	if file != null:
		var data: Variant = JSON.parse_string(file.get_as_text())
		if typeof(data) == TYPE_DICTIONARY:
			mode = clampi(int(data.get("mode", Mode.AUTO)), Mode.AUTO, Mode.LOW) as Mode
	_apply()


## The player's choice: AUTO, HIGH or LOW. Saved, and takes effect at once.
static func set_mode(new_mode: Mode) -> void:
	_loaded = true
	mode = new_mode
	_tripped = false
	_reset()
	_apply()
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"mode": mode}))


## The performance screen measures both: it holds one, then lets go.
static func hold(low_now: bool) -> void:
	_held = true
	low = low_now


static func release() -> void:
	_held = false
	_reset()
	_apply()


## Called once a frame with its length in seconds. Returns true on the frame it drops to low.
static func watch(delta: float) -> bool:
	start()
	var frame: int = Engine.get_process_frames()
	if _held or low or mode != Mode.AUTO or frame == _frame:
		return false
	_frame = frame
	return count(delta * 1000.0)


## The rule itself, a frame at a time (tests call this).
static func count(ms: float) -> bool:
	if ms > STALL_MS:
		_reset()
		return false
	_time += ms
	_frames += 1
	if ms > SLOW_MS:
		_slow += 1
	if _time < 1000.0:
		return false
	_bad = _bad + 1 if _slow * 2 >= _frames else 0
	_time = 0.0
	_frames = 0
	_slow = 0
	if _bad < BAD_SECONDS:
		return false
	_tripped = true
	_apply()
	return true


static func _reset() -> void:
	_time = 0.0
	_frames = 0
	_slow = 0
	_bad = 0


static func _apply() -> void:
	if not _held:
		low = mode == Mode.LOW or (mode == Mode.AUTO and _tripped)
