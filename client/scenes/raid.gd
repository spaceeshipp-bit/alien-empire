extends Node2D
## The raid screen (M2, D-045): your army against a rival's base, offline. Pick a
## unit, tap a lane, and it goes; or let auto-deploy send them. The clock starts
## with the first unit. Like the battle screen, taps become the commands a replay
## needs, and nothing drawn feeds back into the sim.
##
## User arguments, for CI and recordings: --raid <base id> attacks that base
## (default: the one scouted last, or the first), and those in
## game/battle_run.gd. Autoplay sends the base's own attack plan.

const S := preload("res://game/strings.gd")
const RaidView := preload("res://game/raid_view.gd")
const RaidHud := preload("res://game/raid_hud.gd")
const RaidLog := preload("res://game/raid_log.gd")
const BattleRun := preload("res://game/battle_run.gd")
const BattleClock := preload("res://game/battle_clock.gd")
const Hints := preload("res://game/hints.gd")
const Raid := preload("res://sim/core/raid.gd")

const BREACHED := 4  # sim/core/battle.gd's Outcome
const TICKS_PER_S := 20
## Lanes ignore taps for a moment: the Attack button was just there.
const TAP_LOCK_MS := 600
## How long the falling Core plays before the result covers it.
const FALL_S := 2.4

var _battle: RefCounted
var _config: RefCounted
var _spec_data: Dictionary = {}
var _base: Dictionary = {}
var _plan: Dictionary = {}
var _view: RaidView
var _hud: RaidHud
var _run: BattleRun
var _clock := BattleClock.new()
var _started: bool = false
var _paused: bool = false
var _ended: bool = false
var _picked: String = ""
## Units told to deploy that the sim hasn't counted yet, by type.
var _sent: Dictionary = {}
## Auto-deploy's list, still to send; it's on while _auto is true.
var _auto: bool = false
var _queue: Array = []
var _last_lane: String = ""
var _open_at: int = 0
var _hints: Hints
var _seen: Dictionary = {}  # what has happened that a hint explains


func _ready() -> void:
	_run = BattleRun.new()
	_open_at = Time.get_ticks_msec() + TAP_LOCK_MS
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = RaidHud.new()
	layer.add_child(_hud)
	_hud.pause_pressed.connect(func() -> void:
		if not _ended:
			_paused = true
			_hud.show_pause(S.t("raid.leave"))
	)
	_hud.resume_pressed.connect(func() -> void:
		_paused = false
		_hud.hide_overlay()
	)
	_hud.restart_pressed.connect(func() -> void: get_tree().reload_current_scene())
	_hud.change_army_pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/raid_prep.tscn"))
	_hud.quit_pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/raid_prep.tscn" if _paused else "res://scenes/stage_select.tscn")
	)
	_hud.speed_pressed.connect(func() -> void: _hud.set_speed(_clock.toggle_speed()))
	_hud.unit_picked.connect(_pick)
	_hud.auto_pressed.connect(_toggle_auto)
	_hud.unit_info_pressed.connect(func(id: String) -> void:
		if not _ended:
			_hud.show_unit_info(_config, id, Array(_config.tower_ids()))
	)
	_hud.hint_closed.connect(func(id: String, all: bool) -> void:
		_hints.finish(Hints.ALL if all else [id])
		_hud.show_hint_banner("", "")
	)
	if not _run.autoplay:
		_hints = Hints.new()
	var problem: String = _start()
	if not problem.is_empty():
		_ended = true
		_hud.show_problem(problem)
		printerr(problem)
		if _run.quit_at_end:
			get_tree().quit(1)


## Sets up the raid. Returns "" or what went wrong.
func _start() -> String:
	var loaded: Dictionary = BattleRun.load_config()
	if not loaded["problem"].is_empty():
		return loaded["problem"]
	_config = loaded["config"]
	var bundle: Dictionary = loaded["bundle"]
	var id: String = BattleRun.arg("--raid")
	if id.is_empty():
		id = RaidLog.chosen if not RaidLog.chosen.is_empty() else String(RaidLog.bases(bundle)[0]["id"])
	_base = Raid.find(bundle, "bases", id)
	if _base.is_empty():
		return S.t("error.setup", ["no base " + id])
	RaidLog.chosen = id
	_plan = RaidLog.plan_for(bundle, id)
	var army: Dictionary = {}
	if RaidLog.armies.has(id) and not _run.autoplay:
		army = RaidLog.spec_army(RaidLog.armies[id], int(_base["nexus_level"]))
	else:
		army = Raid.plan_army(_plan)
	# Nothing in a raid is random yet; the server issues the seed from M5.
	_spec_data = Raid.build_spec(bundle, _base, army, 1 + (Time.get_ticks_usec() % 1000000))
	var made: Dictionary = BattleRun.set_up(_config, _spec_data)
	if not made["problem"].is_empty():
		return made["problem"]
	_battle = made["battle"]
	var place: Dictionary = BattleRun.fit(get_viewport().get_visible_rect().size, float(_base["width"]), float(_base["height"]))
	_view = RaidView.new()
	_view.position = place["at"]
	add_child(_view)
	_view.setup(_battle, _config, _base, place["tile"])
	_view.lane_tapped.connect(_on_lane)
	_view.invite(true)
	_last_lane = String(_base["lanes"][0]["id"])
	# The heaviest first: they go in ahead of the rest.
	var left: Dictionary = _battle.army_left()
	var order: Array = left.keys()
	order.sort_custom(func(a: String, b: String) -> bool:
		return _config.unit(a).supply > _config.unit(b).supply or (_config.unit(a).supply == _config.unit(b).supply and a < b))
	var ordered: Dictionary = {}
	for unit: String in order:
		ordered[unit] = left[unit]
	_hud.show_army(ordered)
	_pick(order[0])
	if _run.autoplay:
		_toggle_auto()
	_update_hud()
	return ""


func _process(delta: float) -> void:
	if _ended or _paused or _battle == null or _hud.modal_open():
		return
	if _started:
		if _run.fast:
			while not _ended:
				_step()
		else:
			_view.alpha = _clock.run(delta, _step, func() -> bool: return _ended)
	_update_hud()


func _step() -> void:
	while _auto and not _queue.is_empty() and int(_queue[0]["tick"]) <= _battle.tick:
		var next: Dictionary = _queue.pop_front()
		if _left(next["unit"]) > 0:
			_send(next["unit"], next["lane"])
	_battle.advance()
	_sent.clear()
	_view.on_tick()
	_notice()
	if _battle.outcome != 0:
		_finish()


## How many of a unit are left to send, counting those already on their way to the sim.
func _left(id: String) -> int:
	return int(_battle.army_left().get(id, 0)) - int(_sent.get(id, 0))


func _send(id: String, lane: String) -> void:
	var problem: String = _battle.deploy(id, lane)
	if not problem.is_empty():
		_hud.toast(problem)
		return
	_sent[id] = int(_sent.get(id, 0)) + 1
	_last_lane = lane


func _pick(id: String) -> void:
	_picked = id
	_hud.set_picked(id)


func _on_lane(lane: int) -> void:
	if _ended or _paused or Time.get_ticks_msec() < _open_at:
		return
	if lane < 0:
		_hud.toast(S.t("raid.shared_lane") if lane == RaidView.SHARED else S.t("raid.tap_a_lane"), "lane")
		return
	if _left(_picked) <= 0:
		_hud.toast(S.t("raid.none_left", [S.t("unit." + _picked)]), "lane")
		return
	_send(_picked, String(_base["lanes"][lane]["id"]))
	_view.light_lane(lane)
	_begin()


func _begin() -> void:
	if not _started:
		_started = true
		_view.invite(false)
		if _hints != null:
			_hints.finish(["raid_deploy"])


## Auto-deploy sends what's left by the base's plan; a second press takes over by hand.
func _toggle_auto() -> void:
	if _ended or _paused:
		return
	_auto = not _auto
	_queue.clear()
	if _auto:
		var left: Dictionary = {}
		for id: String in _battle.army_left():
			left[id] = _left(id)
		_queue = RaidLog.schedule(_config, Raid.plan_commands(_plan), left, _battle.tick, _last_lane)
		if _queue.is_empty():
			_auto = false
			_hud.toast(S.t("raid.all_sent"), "lane")
		else:
			_begin()
	_hud.set_auto(_auto)


func _update_hud() -> void:
	var left: Dictionary = {}
	for id: String in _battle.army_left():
		left[id] = _left(id)
	_hud.set_army(left)
	if _auto and _queue.is_empty():
		_auto = false
		_hud.set_auto(false)
	var ticks: int = int(_spec_data["max_ms"]) * TICKS_PER_S / 1000 - _battle.tick
	_hud.set_status(ceili(float(ticks) / TICKS_PER_S), _started, _battle.garrison_waiting,
			float(_battle.core_hp_x100) / maxf(1.0, float(_battle.core_max_hp_x100)))
	if _hints != null and not _ended:
		_hud.show_hint_banner(_hints.due({
			"raid_deploy": not _started,
			"raid_ghost": _seen.has("ghost"),
			"raid_wall": _seen.has("wall"),
			"raid_garrison": _seen.has("garrison"),
		}), "")


## Things worth a word the first time they happen.
func _notice() -> void:
	if _hints == null:
		return
	var events: PackedInt64Array = _battle.events()
	for i in range(0, events.size(), 5):
		match events[i]:
			RaidView.TOWER_DISABLED:
				_seen["ghost"] = true
			RaidView.EMERGED:
				_seen["garrison"] = true
	if not _seen.has("wall"):
		var view: PackedInt64Array = _battle.unit_view()
		for i in range(12, view.size(), RaidView.STRIDE):
			if view[i] == 1:
				_seen["wall"] = true


func _finish() -> void:
	_ended = true
	_hud.show_hint_banner("", "")
	var result: Dictionary = _battle.result()
	var breached: bool = _battle.outcome == BREACHED
	var army: int = 0
	for entry: Dictionary in _spec_data["army"]["units"]:
		army += int(entry["count"])
	var lost: int = 0
	for id: String in _view.lost:
		lost += int(_view.lost[id])
	var best := {
		"breached": breached, "seconds": ceili(float(result["ticks"]) / TICKS_PER_S),
		"core_left": ceili(100.0 * float(result["core_hp_x100"]) / float(_battle.core_max_hp_x100)),
		"towers": int(result["towers_down"]), "lost": lost,
	}
	var is_best: bool = false
	if not _run.autoplay:  # a recording isn't the player's raid
		var saved: Dictionary = RaidLog.record(_base["id"], best)
		is_best = saved["best"]
		if not String(saved["problem"]).is_empty():
			_hud.toast(S.t("error.save", [saved["problem"]]))
	print("Raid %s: %s at tick %d, core %d%%, towers down %d, lost %d, hash %s" % [
		_base["id"], result["outcome"], result["ticks"], best["core_left"], result["towers_down"], lost, result["final_hash"]])
	if breached:
		_view.fall()
		if not _run.fast:
			await get_tree().create_timer(FALL_S).timeout
	_hud.show_result({
		"outcome": result["outcome"], "seconds": best["seconds"], "core_left": best["core_left"],
		"towers": best["towers"], "towers_all": (_base["towers"] as Array).size(), "garrison": int(result["garrison_lost"]),
		"lost": _view.lost, "killers": _view.killers, "army": army, "best": is_best,
	})
	_run.finish(get_tree(), _spec_data, _battle)
