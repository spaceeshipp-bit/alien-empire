extends Node2D
## The battle screen (M1): one stage, played live. The sim core advances 20
## times a second; the map draws between ticks; taps become commands for the
## next tick, the same commands a replay of the battle needs (D-034).
##
## User arguments, for CI and recordings: --stage <id> plays that stage (default:
## the one picked on the stage select, or the first), and those in
## game/battle_run.gd. Autoplay builds the stage's reference layout, then upgrades.

const S := preload("res://game/strings.gd")
const MapView := preload("res://game/map_view.gd")
const Hud := preload("res://game/hud.gd")
const Palette := preload("res://art/palette.gd")
const BattleRun := preload("res://game/battle_run.gd")
const BattleClock := preload("res://game/battle_clock.gd")
const Stage := preload("res://sim/core/stage.gd")

const Campaign := preload("res://game/campaign.gd")
const EmpireRun := preload("res://game/empire_run.gd")
const Autoplay := preload("res://game/autoplay.gd")
const Hints := preload("res://game/hints.gd")
const AbilityText := preload("res://game/ability_text.gd")
const Matchups := preload("res://game/matchups.gd")
const Look := preload("res://game/base/look.gd")
const BossBar := preload("res://game/boss_bar.gd")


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
var _run: BattleRun
var _clock := BattleClock.new()
var _paused: bool = false
var _ended: bool = false
var _autoplay: bool = false
var _started: bool = false
## The tower whose card was tapped once: its range shows, and a second tap builds it.
var _armed: String = ""
var _clean_waves: int = 0
## First-play help; null while autoplay records.
var _hints: Hints
## What the open sheet can afford, so it's drawn again when that changes.
var _sheet_key: Array = []
## The boss each wave brings, by alien id ("" for none), and the bosses alive (BossBar.find).
var _wave_bosses: PackedStringArray = PackedStringArray()
var _boss: Dictionary = {}
## The commander's ability in a Rift level, as the spec has it; {} without one.
var _ability: Dictionary = {}
var _ability_id: String = ""  # what the rules call it


func _ready() -> void:
	_run = BattleRun.new()
	_autoplay = _run.autoplay
	_stage_id = Campaign.chosen
	if _stage_id.is_empty():
		_stage_id = BattleRun.arg("--stage")
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Hud.new()
	layer.add_child(_hud)
	_hud.pause_pressed.connect(_on_pause)
	_hud.resume_pressed.connect(_on_resume)
	_hud.restart_pressed.connect(func() -> void: get_tree().reload_current_scene())
	_hud.quit_pressed.connect(func() -> void:
		if EmpireRun.rift_run.is_empty():
			get_tree().change_scene_to_file("res://scenes/stage_select.tscn")
		else:  # back through the gate
			EmpireRun.rift_run = {}
			EmpireRun.open_panel = "rift_gate"
			get_tree().change_scene_to_file(EmpireRun.BASE_SCENE)
	)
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
		_hud.set_speed(_clock.toggle_speed())
	)
	_hud.call_pressed.connect(_on_call)
	_hud.ability_pressed.connect(_on_ability)
	_hud.tower_info_pressed.connect(func(tower_id: String) -> void:
		if not _ended:
			_hud.show_tower_info(_config, tower_id)
	)
	_hud.wave_info_pressed.connect(_on_wave_info)
	_hud.hint_closed.connect(_on_hint_closed)
	if not _autoplay:
		_hints = Hints.new()
	var problem: String = _start()
	if not problem.is_empty():
		_ended = true
		_hud.show_end(false, problem)
		printerr(problem)
		if _run.quit_at_end:
			get_tree().quit(1)


## Loads the config and the stage and sets up the battle. Returns "" or what went wrong.
func _start() -> String:
	var loaded: Dictionary = BattleRun.load_config()
	if not loaded["problem"].is_empty():
		return loaded["problem"]
	var bundle: Dictionary = loaded["bundle"]
	_config = loaded["config"]
	_order = Campaign.ids(bundle)
	if _stage_id.is_empty() and not _order.is_empty():
		_stage_id = _order[0]
	_stage = Stage.find(bundle, _stage_id)
	if _stage.is_empty():
		return S.t("error.setup", ["no stage " + _stage_id])
	# Waves have no jitter in M1 (D-033), so the seed changes nothing yet; the
	# server issues it from M4.
	_spec_data = Stage.build_spec(_stage, 1 + (Time.get_ticks_usec() % 1000000))
	if not EmpireRun.rift_run.is_empty():  # its real difficulty, and what the commander brings
		_spec_data["rift"] = Stage.whole(EmpireRun.current().rift_battle(int(EmpireRun.rift_run["level"]), str(EmpireRun.rift_run["commander"]))["rift"])
		_ability = _spec_data["rift"].get("ability", {})
		for one: Dictionary in EmpireRun.current().commanders():
			if str(one["id"]) == str(EmpireRun.rift_run["commander"]):
				_ability_id = one["ability"]
	var made: Dictionary = BattleRun.set_up(_config, _spec_data)
	if not made["problem"].is_empty():
		return made["problem"]
	_spec = made["spec"]
	_battle = made["battle"]
	var place: Dictionary = BattleRun.fit(get_viewport().get_visible_rect().size, float(_stage["width"]), float(_stage["height"]))
	for wave: Dictionary in _spec_data["waves"]:
		_wave_bosses.append(BossBar.in_wave(wave["groups"], _config))
	_map = MapView.new()
	_map.position = place["at"]
	add_child(_map)
	_map.setup(_battle, _config, _stage, place["tile"])
	_map.tile_tapped.connect(_on_tile)
	if not _ability.is_empty():
		_hud.add_ability(str(_ability["type"]), _ability_id)
		_map.set_ability(int(_ability["radius_mt"]), int(_ability["duration_ms"]))
		_map.aimed.connect(func(tile: Vector2i, done: bool) -> void:
			if done:
				_use_ability(tile))
		_map.ability_used.connect(func(hits: int) -> void:
			var type: String = _ability["type"]
			_hud.toast(S.t("ability.%s.done" % type if hits > 0 or type == "rally" else "ability.missed", [hits, AbilityText.called(_ability_id)]), "ability"))
	_started = _autoplay
	if not _started:
		_hud.show_start()
	_map.command_refused.connect(func(kind: String) -> void:
		match kind:
			"call_wave":
				_hud.toast(S.t("hud.no_wave"))
			"ability":
				_hud.toast(S.t("ability.wait"), "ability")
			"place", "upgrade":
				_hud.toast(S.t("build.cant_afford"))
	)
	_map.wave_called.connect(func(wave: int, bonus_x100: int) -> void:
		_hud.toast(S.t("hud.called", [wave + 1, bonus_x100 / 100]), "called")
	)
	_map.wave_done.connect(func(wave: int, clean: bool) -> void:
		if clean:
			_clean_waves += 1
			_hud.toast(S.t("hud.clean", [wave + 1, int(_spec_data["clean_wave_credits"])]), "held")
	)
	_update_hud()
	return ""


func _process(delta: float) -> void:
	if _ended or _paused or _battle == null or _hud.modal_open():
		return
	if not _started:
		_update_hud()
		return
	if _run.fast:
		while not _ended:
			_step()
		_update_hud()
		return
	_map.alpha = _clock.run(delta, _step, func() -> bool: return _ended)
	_update_hud()


func _step() -> void:
	if _autoplay:
		Autoplay.turn(_battle, _config, _map, _stage["reference_layout"])
	var credits_before: int = _battle.credits_x100
	_battle.advance()
	_map.on_tick(credits_before)
	_retargeted.clear()  # every command queued before this tick has now run
	_boss = _find_boss()
	if _battle.outcome != 0:
		_finish()


## The bosses alive now. Only looked for once a wave that brings one has started.
func _find_boss() -> Dictionary:
	for i in _wave_bosses.size():
		if not _wave_bosses[i].is_empty() and _battle.wave_starts[i] <= _battle.tick:
			return BossBar.find(_battle.alien_view(), _config)
	return {}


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
	var next_seconds: int = int(ceil(float(starts[next] - tick) * BattleClock.TICK)) if next >= 0 else -1
	_hud.set_status(wave, starts.size(), next_seconds, _battle.lives, _battle.credits_x100 / 100)
	if next >= 0:
		_hud.set_next_wave(_wave_classes(next), _uncovered(_wave_classes(next)))
		_hud.set_call(next + 1, _call_bonus_x100(starts[next] - tick) / 100, _started and not _ended and not _paused)
	else:
		_hud.set_next_wave([], [])
		_hud.set_call(-1, 0, false)
	_show_ability()
	_hud.set_boss(_boss, _wave_bosses[next] if next >= 0 else "")
	_refresh_sheet()
	if _hints != null and not _ended:
		_show_hints(next, next_seconds)


## Keeps the open sheet true: the rule the sim's tower follows now, and what the
## credits can buy. Never while a finger is down: it may be on the sheet.
func _refresh_sheet() -> void:
	if _map.selected.x < 0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var key: Array = _affordable()
	if key != _sheet_key:
		_show_sheet()
	var tower: Dictionary = _map.tower_at(_map.selected)
	if not tower.is_empty() and int(tower.damage_x100) > 0:
		_hud.set_targeting(_config.TARGETING[_targeting(tower)])


## Which tower stands on the picked pad and whether its upgrade is affordable,
## or which towers are, on an empty pad.
func _affordable() -> Array:
	var tower: Dictionary = _map.tower_at(_map.selected)
	if not tower.is_empty():
		return [int(tower.id), int(tower.level), _battle.credits_x100 >= int(tower.upgrade_cost_x100)]
	return Array(_spec.tower_ids).map(func(id: String) -> bool:
		return _battle.credits_x100 >= _config.tower(id).cost_credits * 100)


## Which hints fit this moment (game/hints.gd). next is the next wave's index, or -1.
func _show_hints(next: int, next_seconds: int) -> void:
	var classes: Array = _wave_classes(next) if next >= 0 else []
	var tower_ids: Array = Array(_spec.tower_ids)
	var picked_empty: bool = _map.selected.x >= 0 and _map.tower_at(_map.selected).is_empty()
	var id: String = _hints.due({
		"pad": not picked_empty and _map.towers().is_empty(),
		"card": picked_empty,
		"boss": next >= 0 and not _wave_bosses[next].is_empty(),
		"hidden": classes.has("cloaked") and not Matchups.revealers(_config, tower_ids).is_empty(),
		"air": classes.has("air"),
		"ability": not _ability.is_empty() and _hud.ability.ready_now() and _map.alien_count() >= 4,
		# Once up it stays until it's read or there's no wave left to call.
		"call": _started and next > 0 and (_hud.banner() == "call" or (next_seconds > 5 and _field_quiet(next))),
	})
	if id == "ability":
		_hud.show_hint_banner(id, S.t("ability.%s.how" % _ability["type"], [AbilityText.called(_ability_id)]))
		return
	var names: Array = []
	match id:
		"boss":
			names = Matchups.by_tower(_config, _wave_bosses[next], tower_ids)["strong"]
		"hidden":
			names = Matchups.revealers(_config, tower_ids)
		"air":
			names = tower_ids.filter(func(t: String) -> bool: return Matchups.covered(_config, [t], "air"))
	_hud.show_hint_banner(id, ", ".join(names.map(func(t: String) -> String: return S.t("tower." + t))))


## Everything the waves before this one planned has come, and none is left.
func _field_quiet(next: int) -> bool:
	var planned: int = 0
	for w in next:
		for group: Dictionary in _spec_data["waves"][w]["groups"]:
			planned += int(group["count"])
	# Counted, not read from battle.aliens, which builds a Dictionary for each.
	var left: int = _battle.spawned_count - _battle.kills - _battle.leaked_count
	return left == 0 and _battle.spawned_count >= planned


## all: the player wants no more hints.
func _on_hint_closed(id: String, all: bool) -> void:
	_hints.finish(Hints.ALL if all else [id])
	_hud.show_hint_banner("", "")


## The player did what a hint teaches.
func _learned(id: String) -> void:
	if _hints != null:
		_hints.finish([id])


## The next wave's aliens, each with how many come, against the towers of this stage.
func _on_wave_info() -> void:
	var starts: PackedInt64Array = _battle.wave_starts if _battle != null else PackedInt64Array()
	var next: int = -1
	for i in starts.size():
		if starts[i] > _battle.tick and (next < 0 or starts[i] < starts[next]):
			next = i
	if next < 0 or _ended:
		return
	var counts: Dictionary = {}
	for group: Dictionary in _spec_data["waves"][next]["groups"]:
		var id: String = group["enemy"]
		counts[id] = int(counts.get(id, 0)) + int(group["count"])
	_hud.show_wave_info(_config, next + 1, counts.keys().map(func(id: String) -> Array: return [id, counts[id]]),
			Array(_spec.tower_ids))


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
	_learned("call")
	# The button now names the wave after; a second tap of a double tap must not call it.
	_hud.lock_call(Hud.CALL_LOCK_MS)


func _show_ability() -> void:
	if _ability.is_empty():
		return
	var left: int = maxi(0, _battle.ability_ready_tick - _battle.tick)
	var lasts: float = clampf((_battle.rally_until - _battle.tick) / maxf(1.0, int(_ability["duration_ms"]) / 50.0), 0.0, 1.0)
	_hud.ability.show_state(_started and not _ended, left / (int(_ability["cooldown_ms"]) / 50.0), int(ceil(left * BattleClock.TICK)), lasts)


## A Rally goes off at once. The others wait for a place on the map; a second tap on the button calls that off.
func _on_ability() -> void:
	if _ended or _paused:
		return
	if _hud.ability.aiming:
		_stop_aiming()
	elif not _started:
		_hud.toast(S.t("ability.not_yet"), "ability")
	elif not _hud.ability.ready_now():
		_hud.toast(S.t("ability.wait"), "ability")
	elif AbilityText.everywhere(_ability):
		_use_ability(Vector2i(int(_stage["width"]) / 2, int(_stage["height"]) / 2) if int(_ability["radius_mt"]) > 0 else Vector2i.ZERO)
	else:
		_deselect()
		_map.aim_radius = int(_ability["radius_mt"]) * _map.k
		_hud.ability.set_aiming(true)
		_hud.toast(S.t("ability.aim"), "ability")


func _stop_aiming() -> void:
	if _hud.ability != null:
		_map.aim_radius = 0.0
		_hud.ability.set_aiming(false)


func _use_ability(tile: Vector2i) -> void:
	_stop_aiming()
	if _ended or _paused:
		return
	var problem: String = _battle.queue_command("ability", tile)
	if not problem.is_empty():
		_hud.toast(problem)
		return
	_learned("ability")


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
	var built: Array = _map.towers()
	if built.is_empty():
		return []
	var ids: Array = built.map(func(t: Dictionary) -> String: return _config.tower_ids()[int(t.type_index)])
	var out: Array = []
	for klass: String in classes:
		if not Matchups.covered(_config, ids, klass):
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
	_learned("pad")
	_show_sheet()


func _show_sheet() -> void:
	var tile: Vector2i = _map.selected
	if tile.x < 0:
		_hud.show_hint()
		return
	_sheet_key = _affordable()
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
	if t.reveals:
		classes.append("cloaked")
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
	_learned("card")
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
	_stop_aiming()
	_hud.show_pause()


func _on_resume() -> void:
	_paused = false
	_hud.hide_overlay()


## Who got through, what stops them, and what losing cost.
func _why_lost() -> PackedStringArray:
	var out := PackedStringArray()
	var worst: String = ""
	for type: String in _map.leaks_by_type:
		if worst.is_empty() or int(_map.leaks_by_type[type]) > int(_map.leaks_by_type[worst]):
			worst = type
	if not worst.is_empty():
		out.append(S.t("end.leaked", [S.t("enemy." + worst), int(_map.leaks_by_type[worst])]))
		var strong: Array = Matchups.by_tower(_config, worst, Array(_config.tower_ids()))["strong"]
		if not strong.is_empty():
			out.append(S.t("end.strong", [", ".join(strong.map(func(id: String) -> String: return S.t("tower." + id)))]))
	if not EmpireRun.rift_run.is_empty():
		out.append(S.t("rift.unpaid", [int(EmpireRun.rift_run["level"])]))
	return out


func _finish() -> void:
	_ended = true
	_stop_aiming()
	_hud.show_hint_banner("", "")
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
	if _map.strike_kills > 0:
		lines.append(S.t("end.strike", [_map.strike_kills]))
	if not won:
		lines.append_array(_why_lost())
	var next: String = Campaign.next_after(_order, _stage_id) if won and EmpireRun.rift_run.is_empty() else ""
	if won and not EmpireRun.rift_run.is_empty():
		var paid: Dictionary = EmpireRun.finish_rift(stars)
		lines.append(S.t("rift.paid", [Look.words(paid["resources"]), int(paid["xp"])]))
	_hud.show_end(won, "\n".join(lines), S.t("stage." + next) if not next.is_empty() else "",
			"" if EmpireRun.rift_run.is_empty() else S.t("dev.back"))
	print("Battle %s: %s at tick %d, lives %d, kills %d, credits %d, hash %s" % [
		_stage["id"], result["outcome"], result["ticks"], result["lives"], result["kills"],
		int(result["credits_x100"]) / 100, result["final_hash"]])
	_run.finish(get_tree(), _spec_data, _battle)
