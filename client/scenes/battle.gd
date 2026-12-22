extends Node2D
## The battle screen (M1): one stage, played live. The sim core advances 20
## times a second; the map draws between ticks; taps become commands for the
## next tick, the same commands a replay of the battle needs (D-034).
##
## User arguments, for CI and recordings:
##   --stage <id>          which stage to play (default: the one picked on the
##                         stage select, or the first)
##   --autoplay            a simple builder plays: the stage's reference layout,
##                         then upgrades, whenever the credits allow
##   --fast                run the whole battle at once (no waiting on frames)
##   --replay-out <path>   write the spec with its command log and the result,
##                         for the worker to replay and compare
##   --quit-at-end         quit when the battle ends

const S := preload("res://game/strings.gd")
const MapView := preload("res://game/map_view.gd")
const Hud := preload("res://game/hud.gd")
const Palette := preload("res://art/palette.gd")
const SimLibrary := preload("res://ui/sim_library.gd")
const JsonFile := preload("res://sim/core/json_file.gd")
const Stage := preload("res://sim/core/stage.gd")

const Campaign := preload("res://game/campaign.gd")

const TICK := 1.0 / 20.0
const MAX_TICKS_PER_FRAME := 8

var _battle: RefCounted
var _config: RefCounted
var _spec: RefCounted
var _spec_data: Dictionary = {}
var _stage: Dictionary = {}
## The stage to play and every stage in order.
var _stage_id: String = ""
var _order: PackedStringArray = PackedStringArray()
## The targeting rule each tower was just told to take, by tower id, until the
## sim shows it: a second tap before the next tick cycles on from here.
var _retargeted: Dictionary = {}
var _map: MapView
var _hud: Hud
var _accumulator: float = 0.0
var _paused: bool = false
var _ended: bool = false
var _autoplay: bool = false
var _fast: bool = false
var _replay_out: String = ""
var _quit_at_end: bool = false
var _started: bool = false
var _speed: int = 1
## The tower whose card was tapped once: its range shows, and a second tap builds it.
var _armed: String = ""
var _clean_waves: int = 0


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_autoplay = args.has("--autoplay")
	_fast = args.has("--fast")
	_quit_at_end = args.has("--quit-at-end")
	var out_at: int = args.find("--replay-out")
	if out_at >= 0 and out_at + 1 < args.size():
		_replay_out = args[out_at + 1]
	_stage_id = Campaign.chosen
	var stage_at: int = args.find("--stage")
	if _stage_id.is_empty() and stage_at >= 0 and stage_at + 1 < args.size():
		_stage_id = args[stage_at + 1]
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Hud.new()
	layer.add_child(_hud)
	_hud.pause_pressed.connect(_on_pause)
	_hud.resume_pressed.connect(_on_resume)
	_hud.restart_pressed.connect(func() -> void: get_tree().reload_current_scene())
	_hud.quit_pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/stage_select.tscn"))
	_hud.next_pressed.connect(func() -> void:
		Campaign.chosen = Campaign.next_after(_order, _stage_id)
		get_tree().reload_current_scene()
	)
	_hud.build_pressed.connect(_on_build)
	_hud.upgrade_pressed.connect(_on_upgrade)
	_hud.sell_pressed.connect(_on_sell)
	_hud.retarget_pressed.connect(_on_retarget)
	_hud.sheet_closed.connect(_deselect)
	_hud.start_pressed.connect(func() -> void:
		_started = true
		_deselect()
	)
	_hud.speed_pressed.connect(func() -> void:
		_speed = 2 if _speed == 1 else 1
		_hud.set_speed(_speed)
	)
	_hud.call_pressed.connect(_on_call)
	var problem: String = _start()
	if not problem.is_empty():
		_ended = true
		_hud.show_end(false, problem)
		printerr(problem)
		if _quit_at_end:
			get_tree().quit(1)


## Loads the config and the stage and sets up the battle. Returns "" or what went wrong.
func _start() -> String:
	if not SimLibrary.loaded():
		return S.t("error.no_sim")
	var bundle_file: Dictionary = JsonFile.read_dict(Campaign.BUNDLE)
	if not bundle_file["ok"]:
		return S.t("error.setup", [bundle_file["error"]])
	var bundle: Dictionary = bundle_file["data"]
	_config = load("res://sim/core/sim_config.gd").new()
	if not _config.load_bundle(bundle):
		return S.t("error.setup", ["; ".join(_config.errors)])
	_order = Campaign.ids(bundle)
	if _stage_id.is_empty() and not _order.is_empty():
		_stage_id = _order[0]
	_stage = Stage.find(bundle, _stage_id)
	if _stage.is_empty():
		return S.t("error.setup", ["no stage " + _stage_id])
	# Waves have no jitter in M1 (D-033), so the seed changes nothing yet; the
	# server issues it from M4.
	_spec_data = Stage.build_spec(_stage, 1 + (Time.get_ticks_usec() % 1000000))
	_spec = load("res://sim/core/battle_spec.gd").new()
	if not _spec.parse(_spec_data):
		return S.t("error.setup", ["; ".join(_spec.errors)])
	_battle = load("res://sim/core/battle.gd").new()
	if not _battle.setup(_config, _spec):
		return S.t("error.setup", ["; ".join(_battle.errors)])
	var view: Vector2 = get_viewport().get_visible_rect().size
	var room := Vector2(view.x, view.y - Hud.TOP_HEIGHT - Hud.SHEET_HEIGHT)
	var tile: float = floorf(minf(room.x / float(_stage["width"]), room.y / float(_stage["height"])))
	var map_size := Vector2(float(_stage["width"]), float(_stage["height"])) * tile
	_map = MapView.new()
	_map.position = Vector2((view.x - map_size.x) / 2.0, Hud.TOP_HEIGHT + (room.y - map_size.y) / 2.0).floor()
	add_child(_map)
	_map.setup(_battle, _config, _stage, tile)
	_map.tile_tapped.connect(_on_tile)
	_started = _autoplay
	if not _started:
		_hud.show_start()
	_map.command_refused.connect(func(kind: String) -> void:
		_hud.toast(S.t("hud.no_wave") if kind == "call_wave" else S.t("build.cant_afford"))
	)
	_map.wave_called.connect(func(wave: int, bonus_x100: int) -> void:
		_hud.toast(S.t("hud.called", [wave + 1, bonus_x100 / 100]))
	)
	_map.wave_done.connect(func(wave: int, clean: bool) -> void:
		if clean:
			_clean_waves += 1
			_hud.toast(S.t("hud.clean", [wave + 1, int(_spec_data["clean_wave_credits"])]))
	)
	_update_hud()
	return ""


func _process(delta: float) -> void:
	if _ended or _paused or _battle == null:
		return
	if not _started:
		_update_hud()
		return
	if _fast:
		while not _ended:
			_step()
		_update_hud()
		return
	var tick_time: float = TICK / _speed
	_accumulator += delta
	var steps: int = 0
	while _accumulator >= tick_time and steps < MAX_TICKS_PER_FRAME and not _ended:
		_accumulator -= tick_time
		steps += 1
		_step()
	if steps == MAX_TICKS_PER_FRAME:
		_accumulator = 0.0  # a long stall: drop the backlog rather than race
	_map.alpha = clampf(_accumulator / tick_time, 0.0, 1.0)
	_update_hud()


func _step() -> void:
	if _autoplay:
		_autoplay_turn()
	var credits_before: int = _battle.credits_x100
	_battle.advance()
	_map.on_tick(credits_before)
	_retargeted.clear()  # every command queued before this tick has now run
	if _battle.outcome != 0:
		_finish()


func _update_hud() -> void:
	var tick: int = _battle.tick
	# The battle's own wave starts: calling a wave early moves every later one.
	var starts: PackedInt64Array = _battle.wave_starts
	var wave: int = 0
	var next: int = -1  # the next wave's index, or -1 when every wave has started
	for i in starts.size():
		if starts[i] <= tick:
			wave += 1
		elif next < 0 or starts[i] < starts[next]:
			next = i
	var next_seconds: int = int(ceil(float(starts[next] - tick) * TICK)) if next >= 0 else -1
	_hud.set_status(wave, starts.size(), next_seconds, _battle.lives, _battle.credits_x100 / 100)
	if next >= 0:
		_hud.set_next_wave(_wave_classes(next), _uncovered(_wave_classes(next)))
		_hud.set_call(next + 1, _call_bonus_x100(starts[next] - tick) / 100, _started and not _ended and not _paused)
	else:
		_hud.set_next_wave([], [])
		_hud.set_call(-1, 0, false)


## What calling a wave this many ticks away pays (x100), as the sim works it out (D-036).
func _call_bonus_x100(skip_ticks: int) -> int:
	return mini(skip_ticks * int(_spec_data["call_credits_per_s"]) * 100 / 20, int(_spec_data["call_credits_max"]) * 100)


func _on_call() -> void:
	if not _started or _ended or _paused or _hud.call_locked():
		return
	var waiting: bool = false
	for start: int in _battle.wave_starts:
		waiting = waiting or start > _battle.tick
	if not waiting:
		return
	var problem: String = _battle.queue_command("call_wave", Vector2i.ZERO)
	if not problem.is_empty():
		_hud.toast(problem)
		return
	# The button now names the wave after; a second tap of a double tap must not call it.
	_hud.lock_call(Hud.CALL_LOCK_MS)


## The classes in wave index (counted from 0), in order of first appearance.
func _wave_classes(index: int) -> Array:
	var classes: Array = []
	for group: Dictionary in _spec_data["waves"][index]["groups"]:
		var klass: String = _config.enemy(String(group["enemy"])).enemy_class
		if not classes.has(klass):
			classes.append(klass)
	return classes


## Which of these classes no tower on the map can hit (before anything is built, none).
func _uncovered(classes: Array) -> Array:
	var built: Array = _battle.towers
	if built.is_empty():
		return []
	var out: Array = []
	for klass: String in classes:
		var c: int = _config.CLASSES.find(klass)
		var covered: bool = false
		for t: Dictionary in built:
			var tower: RefCounted = _config.tower(_config.tower_ids()[int(t.type_index)])
			if tower.rating_bp[c] > 0 and (klass != "cloaked" or tower.unrevealed_bp > 0):
				covered = true
		if not covered:
			out.append(klass)
	return out


func _on_tile(tile: Vector2i) -> void:
	if _ended or _paused:
		return
	if not _map.is_build_tile(tile):
		_deselect()
		return
	_map.selected = tile
	_armed = ""
	_show_sheet()


func _show_sheet() -> void:
	var tile: Vector2i = _map.selected
	if tile.x < 0:
		_hud.show_hint()
		return
	var tower: Dictionary = _map.tower_at(tile)
	var credits: int = _battle.credits_x100 / 100
	if tower.is_empty():
		var cards: Array = []
		for id: String in _spec.tower_ids:
			cards.append({"id": id, "cost": _config.tower(id).cost_credits, "classes": _shown_classes(id)})
		_hud.show_build(cards, credits, _armed)
		_map.preview_range = float(_config.tower(_armed).range_mt) * _map.k if not _armed.is_empty() else 0.0
		return
	var tower_type: String = _config.tower_ids()[int(tower.type_index)]
	var upgrade: int = int(tower.upgrade_cost_x100)
	# The control shows once the sim has rules to choose from, on towers that shoot.
	var can_retarget: bool = _config.TARGETING.size() > 2 and int(tower.damage_x100) > 0
	_hud.show_tower(tower_type, int(tower.level), float(tower.damage_x100) / 100.0, float(tower.range_mt) / 1000.0,
			-1 if upgrade < 0 else int(ceil(upgrade / 100.0)), int(tower.refund_x100) / 100, credits,
			_config.TARGETING[_targeting(tower)], can_retarget)


## The rule a tower aims by, as an index into TARGETING: what the player just
## asked for, else the sim's, else (a sim that doesn't say) its type's default.
func _targeting(tower: Dictionary) -> int:
	var default: int = _config.tower(_config.tower_ids()[int(tower.type_index)]).targeting
	return int(_retargeted.get(int(tower.id), tower.get("targeting", default)))


## Cycles the selected tower to the next targeting rule. The sheet stays as it
## is, with its text changed in place, so nothing moves under the finger.
func _on_retarget() -> void:
	var tower: Dictionary = _map.tower_at(_map.selected)
	if tower.is_empty() or _ended:
		return
	var rule: int = (_targeting(tower) + 1) % _config.TARGETING.size()
	var problem: String = _battle.queue_command("retarget", _map.selected, _config.TARGETING[rule])
	if not problem.is_empty():
		_hud.toast(problem)
		return
	_retargeted[int(tower.id)] = rule
	_run_before_start()
	_hud.set_targeting(_config.TARGETING[rule])


## Before the first wave the battle stands still, so a command would wait unseen
## until Start: the tower wouldn't show and its credits wouldn't leave. One tick
## runs it now, and takes 50 ms off the countdown to wave 1.
func _run_before_start() -> void:
	if not _started and not _ended:
		_step()


## The class icons a tower's card shows: what it's strong against, and air if it can hit air.
func _shown_classes(tower_id: String) -> Array:
	var t: RefCounted = _config.tower(tower_id)
	var classes: Array = []
	for i in t.rating_bp.size():
		if t.rating_bp[i] > 10000:
			classes.append(_config.CLASSES[i])
	var air: int = _config.CLASSES.find("air")
	if t.rating_bp[air] > 0 and not classes.has("air"):
		classes.append("air")
	return classes


func _deselect() -> void:
	_armed = ""
	if _map != null:
		_map.selected = Vector2i(-1, -1)
		_map.preview_range = 0.0
	if _started or _ended:
		_hud.show_hint()
	else:
		_hud.show_start()


func _on_build(tower_id: String) -> void:
	var tile: Vector2i = _map.selected
	if tile.x < 0:
		return
	if _battle.credits_x100 < _config.tower(tower_id).cost_credits * 100:
		_hud.toast(S.t("build.cant_afford"))
		return
	if _armed != tower_id:
		# First tap: show where it would reach; a second tap builds.
		_armed = tower_id
		_show_sheet()
		return
	var problem: String = _battle.queue_command("place", tile, tower_id)
	if not problem.is_empty():
		_hud.toast(problem)
		return
	_run_before_start()
	_deselect()


func _on_upgrade() -> void:
	var tower: Dictionary = _map.tower_at(_map.selected)
	if tower.is_empty() or int(tower.upgrade_cost_x100) < 0:
		return
	if _battle.credits_x100 < int(tower.upgrade_cost_x100):
		_hud.toast(S.t("build.cant_afford"))
		return
	var problem: String = _battle.queue_command("upgrade", _map.selected)
	if not problem.is_empty():
		_hud.toast(problem)
		return
	_run_before_start()
	_deselect()


func _on_sell() -> void:
	if _map.tower_at(_map.selected).is_empty():
		return
	var problem: String = _battle.queue_command("sell", _map.selected)
	if not problem.is_empty():
		_hud.toast(problem)
		return
	_run_before_start()
	_deselect()


func _on_pause() -> void:
	if _ended:
		return
	_paused = true
	_hud.show_pause()


func _on_resume() -> void:
	_paused = false
	_hud.hide_overlay()


## A simple builder for recordings and the replay check: the stage's reference
## layout in order, then upgrades in the same order, one command a tick, only
## when the credits allow, so no command is ever refused.
func _autoplay_turn() -> void:
	var credits: int = _battle.credits_x100
	for place: Dictionary in _stage["reference_layout"]:
		var tile := Vector2i(int(place["tile"][0]), int(place["tile"][1]))
		if _map.tower_at(tile).is_empty() and not _queued_this_tick(tile):
			if credits >= _config.tower(String(place["tower"])).cost_credits * 100:
				_battle.queue_command("place", tile, String(place["tower"]))
			return
	for place: Dictionary in _stage["reference_layout"]:
		var tile := Vector2i(int(place["tile"][0]), int(place["tile"][1]))
		var tower: Dictionary = _map.tower_at(tile)
		var cost: int = int(tower.get("upgrade_cost_x100", -1))
		if cost >= 0:
			if credits >= cost and not _queued_this_tick(tile):
				_battle.queue_command("upgrade", tile)
			return


func _queued_this_tick(tile: Vector2i) -> bool:
	for c: Dictionary in _battle.command_log():
		var at: Array = c["args"].get("tile", [])
		if int(c["tick"]) >= _battle.tick and not at.is_empty() and int(at[0]) == tile.x and int(at[1]) == tile.y:
			return true
	return false


func _finish() -> void:
	_ended = true
	var result: Dictionary = _battle.result()
	# Only clearing every wave wins; running out of time with aliens left is a loss.
	var won: bool = _battle.outcome == 1
	var stars: int = Campaign.stars_for(won, _battle.lives, int(_spec_data["lives"]))
	if not _autoplay:  # a recording isn't the player's win
		var save_problem: String = Campaign.record(_stage_id, stars)
		if not save_problem.is_empty():
			_hud.toast(S.t("error.save", [save_problem]))
	var lines: PackedStringArray = PackedStringArray([S.t("end.stars", [stars]),
			S.t("end.stats", [result["kills"], result["lives"], int(result["credits_x100"]) / 100]),
			S.t("end.clean", [_clean_waves, _battle.wave_starts.size()])])
	var best_id: int = -1
	for id: int in _map.kills_by_tower:
		if best_id < 0 or int(_map.kills_by_tower[id]) > int(_map.kills_by_tower[best_id]):
			best_id = id
	if best_id >= 0 and _map.built.has(best_id):
		lines.append(S.t("end.best", [S.t("tower." + String(_map.built[best_id][0])), _map.kills_by_tower[best_id]]))
	var next: String = Campaign.next_after(_order, _stage_id) if won else ""
	_hud.show_end(won, "\n".join(lines), S.t("stage." + next) if not next.is_empty() else "")
	print("Battle %s: %s at tick %d, lives %d, kills %d, credits %d, hash %s" % [
		_stage["id"], result["outcome"], result["ticks"], result["lives"], result["kills"],
		int(result["credits_x100"]) / 100, result["final_hash"]])
	if not _replay_out.is_empty():
		var spec_with_log: Dictionary = _spec_data.duplicate(true)
		spec_with_log["commands"] = _battle.command_log()
		var file := FileAccess.open(_replay_out, FileAccess.WRITE)
		if file == null:
			printerr("can't write %s: %s" % [_replay_out, error_string(FileAccess.get_open_error())])
			if _quit_at_end:
				get_tree().quit(1)
			return
		file.store_string(JSON.stringify({"spec": spec_with_log, "result": result}, " "))
		file.close()
	if _quit_at_end:
		get_tree().quit(0)
