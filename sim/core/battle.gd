extends RefCounted
## One deterministic battle: aliens spawn from the waves and walk their lanes,
## field towers bought with credits shoot them, slow them, reveal and mark them,
## and leaks cost lives (D-034, D-036, D-041).
##
## The battle runs in the C++ sim core (sim/native/src/core/battle.cpp), which
## the phone and the server's worker both load; see docs/DECISIONS.md D-026.
## This script checks that a loaded config and spec fit together, resolves the
## config lookups the core needs (counter ratings, shield multipliers) and hands
## everything over as plain values.
##
## Usage:
##   var battle := Battle.new()
##   if battle.setup(config, spec):
##       var result := battle.run()
## A raid (D-045) is the same class with a raid spec (sim/core/raid.gd builds
## one): battle.deploy("trooper_squad", "west") sends units, and unit_view(),
## walls, core_hp_x100 and army_left() show the fight.
## or, live: battle.queue_command("place", Vector2i(2, 3), "pulse_turret"),
## then battle.advance() once per tick.

const SimConfig := preload("res://sim/core/sim_config.gd")
const BattleSpec := preload("res://sim/core/battle_spec.gd")

## A checkpoint hash is recorded every 100 ticks (5 seconds), so a golden-test
## mismatch can be traced to the first stretch of the battle that diverged.
const CHECKPOINT_TICKS: int = 100
## Spawn keys pack the spawn tick above a 20-bit spawn sequence number.
const SEQ_MASK: int = (1 << 20) - 1
const COMMAND_KINDS := {"place": 1, "upgrade": 2, "sell": 3, "call_wave": 4, "retarget": 5, "deploy": 6, "ability": 7}

## BREACHED: the raid's Core fell, and the attacker won. REPELLED, or a raid that
## times out: the defender held.
enum Outcome { RUNNING, CLEARED, TIMED_OUT, LOST, BREACHED, REPELLED }
## What happened in the last tick (get_events), as in sim/native/src/core/battle.h.
enum Event { SHOT = 1, KILL = 2, LEAK = 3, PLACED = 4, UPGRADED = 5, SOLD = 6, REFUSED = 7, WAVE_DONE = 8, CALLED = 9,
	RETARGETED = 10, UNIT_SHOT = 11, TOWER_HIT = 12, WALL_HIT = 13, CORE_HIT = 14, DEPLOYED = 15, EMERGED = 16,
	FELL = 17, TOWER_DOWN = 18, WALL_DOWN = 19, TOWER_DISABLED = 20, ABILITY_USED = 21 }
## Values per unit in unit_view().
const UNIT_VIEW_STRIDE: int = 14
## Values per alien in status_view().
const STATUS_VIEW_STRIDE: int = 4

var tick: int:
	get:
		return _native.get_tick()
var outcome: int:
	get:
		return _native.get_outcome()
## Live aliens in ascending id order, one Dictionary each: id, type_index,
## lane_index, class_index, air, distance_mt, move_accum, hp_x100, max_hp_x100,
## shield_x100, max_shield_x100, kill_credits_x100, x, y, slow_bp (the share of
## its speed it loses on its next move), and, for the tick that just ran,
## revealed (always false for an alien that isn't cloaked) and marked.
var aliens: Array:
	get:
		return _native.get_aliens()
## Towers in ascending id order, one Dictionary each: id, type_index, level,
## col, row, x, y, charge, target_id, damage_x100, range_mt, spent_x100,
## refund_x100, upgrade_cost_x100 (-1 at the top level), targeting (its rule now,
## an index into SimConfig.TARGETING). In a raid also hp_x100, max_hp_x100, down
## (it fell, and stays in the list) and disabled (a Ghost turned it off).
var towers: Array:
	get:
		return _native.get_towers()
var spawned_count: int:
	get:
		return _native.get_spawned_count()
var leaked_count: int:
	get:
		return _native.get_leaked_count()
var leaked_lives: int:
	get:
		return _native.get_leaked_lives()
var lives: int:
	get:
		return _native.get_lives()
var credits_x100: int:
	get:
		return _native.get_credits_x100()
var kills: int:
	get:
		return _native.get_kills()
var refused_commands: int:
	get:
		return _native.get_refused_commands()
## Rift levels: the tick the commander's ability is ready again (0: it's ready), and the tick until which the towers rally.
var ability_ready_tick: int:
	get:
		return _native.get_ability_ready_tick()
var rally_until: int:
	get:
		return _native.get_rally_until()
## Each wave's start tick now: calling a wave early moves every later one.
var wave_starts: PackedInt64Array:
	get:
		return _native.get_wave_starts()
## Raids: the Core's HP, x100, now and at the start.
var core_hp_x100: int:
	get:
		return _native.get_core_hp_x100()
var core_max_hp_x100: int:
	get:
		return _spec.core_hp_x100 if _spec != null else 0
## Raids: the walls in the base's order, one Dictionary each: lane_index, at_mt,
## x, y, hp_x100, max_hp_x100, down.
var walls: Array:
	get:
		return _native.get_walls()
## Raids: garrison units killed, and those still inside the Core. Attackers killed are kills.
var garrison_lost: int:
	get:
		return _native.get_garrison_lost()
var garrison_waiting: int:
	get:
		return _native.get_garrison_waiting()
var checkpoints: PackedStringArray:
	get:
		return _native.get_checkpoints()
## Alien updates so far, for speed measurements. Not part of the battle state.
var entity_updates: int:
	get:
		return _native.get_entity_updates()
var errors: PackedStringArray = PackedStringArray()

var _native := SimNativeBattle.new()
var _config: SimConfig
var _spec: BattleSpec


## Prepares the battle. Returns false and fills errors if the spec doesn't fit
## the config (an unknown alien or tower, an air alien on a lane without an air
## route, or an ability this sim version doesn't run).
func setup(config: SimConfig, spec: BattleSpec) -> bool:
	# A fresh core battle each time, so a failed setup leaves an empty battle.
	_native = SimNativeBattle.new()
	_config = config
	_spec = spec
	errors = PackedStringArray()
	if spec.is_raid:
		_check_raid(config, spec)
	if spec.total_spawns > SEQ_MASK:
		errors.append("too many spawns: %d" % spec.total_spawns)
	for gi in spec.groups.size():
		var g: BattleSpec.Group = spec.groups[gi]
		var enemy_type: SimConfig.EnemyType = config.enemy(g.enemy_id)
		if enemy_type == null:
			errors.append("group %d: unknown enemy %s" % [gi, g.enemy_id])
		elif enemy_type.air and spec.air_paths[g.lane_index] == null:
			errors.append("group %d: air enemy %s needs an air route on lane %s" % [gi, g.enemy_id, spec.lane_ids[g.lane_index]])
		elif not enemy_type.supported:
			errors.append("group %d: %s has an ability this sim version doesn't run" % [gi, g.enemy_id])
	for id in spec.tower_ids:
		var tower_type: SimConfig.TowerType = config.tower(id)
		if tower_type == null:
			errors.append("unknown tower %s" % id)
		elif not tower_type.supported:
			errors.append("tower %s has an ability this sim version doesn't run (%s)" % [id, ", ".join(tower_type.abilities)])
	if spec.rift != null:
		for id: String in spec.rift.tower_bonus_bp:
			if config.tower(id) == null:
				errors.append("rift: unknown tower %s" % id)
	if not errors.is_empty():
		return false
	if not _native.setup(_config_data(config), _spec_data(config, spec)):
		errors = _native.get_errors()
		return false
	return true


## Queues a player command for the next tick to run (or a later tick). kind is
## place, upgrade, sell, call_wave (its tile is ignored), retarget or ability (the
## commander's, centered on the tile, which a rally ignores). what is the
## tower id for place and the targeting rule (one of SimConfig.TARGETING) for
## retarget; the other kinds ignore it. Returns "" or why it was refused. The
## battle's state can still refuse it when it applies: not enough credits, a tile
## that's taken or empty, the top level, no wave left to call.
func queue_command(kind: String, tile: Vector2i, what: String = "", at_tick: int = -1) -> String:
	if not COMMAND_KINDS.has(kind) or kind == "deploy":
		return "unknown command %s" % kind  # deploy() deploys
	if kind == "call_wave" or (kind == "ability" and _spec != null and _spec.rift != null and _spec.rift.ability == "rally"):
		tile = Vector2i.ZERO
	var tower_index: int = -1
	var rule: int = -1
	if kind == "place":
		var tower_type: SimConfig.TowerType = _config.tower(what) if _config != null else null
		if tower_type == null:
			return "unknown tower %s" % what
		tower_index = tower_type.index
	elif kind == "retarget":
		rule = SimConfig.TARGETING.find(what)
		if rule < 0:
			return "unknown targeting rule %s" % what
	return _native.queue_command({
		"tick": tick if at_tick < 0 else at_tick, "kind": COMMAND_KINDS[kind], "tower_index": tower_index,
		"col": tile.x, "row": tile.y, "rule": rule, "unit_index": -1, "lane_index": -1,
	})


## Raids: queues one unit of the army to deploy at the entrance of a lane, on
## the next tick to run or a later one. Returns "" or why it was refused. The
## battle can still refuse it when it applies: no unit of that type is left.
func deploy(unit_id: String, lane_id: String, at_tick: int = -1) -> String:
	var unit_type: SimConfig.UnitType = _config.unit(unit_id) if _config != null else null
	if unit_type == null:
		return "unknown unit %s" % unit_id
	return _native.queue_command({
		"tick": tick if at_tick < 0 else at_tick, "kind": COMMAND_KINDS["deploy"], "tower_index": -1, "col": 0, "row": 0,
		"rule": -1, "unit_index": unit_type.index, "lane_index": _spec.lane_ids.find(lane_id),
	})


## Raids: how many units of each type the attacker can still deploy, by unit id.
func army_left() -> Dictionary:
	var out := {}
	var left: PackedInt64Array = _native.get_army_left()
	var ids: PackedStringArray = _config.unit_ids() if _config != null else PackedStringArray()
	for i in left.size():
		if _spec.army.has(ids[i]):
			out[ids[i]] = left[i]
	return out


## Raids: every unit on the field for drawing, UNIT_VIEW_STRIDE values each, the
## attackers and then the garrison, each in id order: id, side (0 attacker, 1
## garrison), type_index (into SimConfig.unit_ids()), class_index, air, x, y,
## hp_x100, max_hp_x100, shield_x100, max_shield_x100, slow_bp, held (1 while a
## wall holds it) and target_kind (0 none, 1 unit, 2 tower, 3 wall, 4 Core).
func unit_view() -> PackedInt64Array:
	return _native.get_unit_view()


## The commands so far, in the spec's JSON form: what a replay of this battle needs.
func command_log() -> Array:
	var out: Array = []
	var names: PackedStringArray = _config.tower_ids()
	for c: Dictionary in _native.get_commands():
		var kind: String = COMMAND_KINDS.find_key(c.kind)
		var args := {"tile": [c.col, c.row]} if kind != "call_wave" and not (kind == "ability" and _spec.rift.ability == "rally") else {}
		if kind == "deploy":
			args = {"unit": _config.unit_ids()[c.unit_index], "lane": _spec.lane_ids[c.lane_index]}
		elif kind == "place":
			args["tower"] = names[c.tower_index]
		elif kind == "retarget":
			args["rule"] = SimConfig.TARGETING[c.rule]
		out.append({"tick": c.tick, "type": kind, "args": args})
	return out


## Live aliens for drawing: SimNative.ALIEN_VIEW_STRIDE values each, in id
## order: id, type_index, class_index, air, x, y, hp_x100, max_hp_x100,
## shield_x100, max_shield_x100.
func alien_view() -> PackedInt64Array:
	return _native.get_alien_view()


## The effects on the live aliens for drawing, STATUS_VIEW_STRIDE values each, in
## the same order as alien_view(): id, slow_bp, revealed and marked (1 or 0). The
## same as in `aliens`, without a Dictionary for each, so it can be read every tick.
func status_view() -> PackedInt64Array:
	return _native.get_status_view()


## The last tick's events, 5 values each: kind (Event), a, b, x, y.
func events() -> PackedInt64Array:
	return _native.get_events()


## Runs one 50 ms tick.
func advance() -> void:
	_native.advance()


## Runs to the end and returns the result record.
func run() -> Dictionary:
	return _native.run()


## battle_id, sim_version, config_version, config_hash, outcome ("running",
## "cleared", "timed_out", "lost", or in a raid "breached" or "repelled"), ticks, spawned, leaked, leaked_lives,
## lives, credits_x100, kills, refused, final_hash, checkpoints and
## entity_updates. A raid adds attacker_won, core_hp_x100, garrison_lost,
## towers_down and attackers_left (alive or never deployed); its lives, credits
## and leaks mean nothing.
func result() -> Dictionary:
	return _native.result()


## SHA-256 of everything that can affect the rest of the battle.
func state_hash() -> String:
	return _native.state_hash()


func _config_data(config: SimConfig) -> Dictionary:
	var enemies: Array = []
	for id in config.enemy_ids():
		var e: SimConfig.EnemyType = config.enemy(id)
		enemies.append({
			"hp_x100": e.hp_x100, "armor": e.armor, "shield_x100": e.shield_x100,
			"speed_mtps": e.speed_mtps, "air": e.air, "leak_lives": e.leak_lives,
			"class_index": e.class_index, "kill_credits_x100": e.kill_credits_x100,
			"release_index": config.enemy(e.release_id).index if not e.release_id.is_empty() else -1,
			"release_count": e.release_count, "supported": e.supported,
		})
	var towers_data: Array = []
	for id in config.tower_ids():
		var t: SimConfig.TowerType = config.tower(id)
		towers_data.append({
			"cost_credits": t.cost_credits, "damage_x100": t.damage_x100, "shots_per_s_x100": t.shots_per_s_x100,
			"range_mt": t.range_mt, "splash_mt": t.splash_mt, "shield_mult_bp": t.shield_mult_bp,
			"pierce_bp": t.armor_pierce_bp, "rating_bp": t.rating_bp, "unrevealed_bp": t.unrevealed_bp,
			"supported": t.supported, "targeting": t.targeting, "slow_bp": t.slow_bp, "slow_ticks": t.slow_ticks,
			"reveals": t.reveals, "marks": t.marks,
		})
	var out := {
		"config_hash": config.config_hash, "config_version": config.config_version, "enemies": enemies,
		"towers": towers_data, "upgrades": config.upgrades, "armor_constant": config.armor_constant,
		"max_reduction_bp": config.max_reduction_bp, "min_damage_x100": config.min_damage_x100,
		"regen_per_second_x100": config.regen_per_second_x100, "regen_delay_ticks": config.regen_delay_ticks,
		"retarget_ticks": config.retarget_ticks, "slow_max_bp": config.slow_max_bp,
		"reveal_ticks": config.reveal_ticks, "mark_bp": config.mark_bp,
	}
	if config.has_raids:
		out["raid"] = config.raid_rules
		out["units"] = _units_data(config)
	return out


func _units_data(config: SimConfig) -> Array:
	var units: Array = []
	for id in config.unit_ids():
		var u: SimConfig.UnitType = config.unit(id)
		units.append({
			"hp_x100": u.hp_x100, "armor": u.armor, "shield_x100": u.shield_x100, "speed_mtps": u.speed_mtps, "air": u.air,
			"class_index": u.class_index, "supply": u.supply, "max_count": u.max_per_army, "damage_x100": u.damage_x100,
			"attacks_per_s_x100": u.attacks_per_s_x100, "range_mt": u.range_mt, "structure_bp": u.structure_bp,
			"siege": u.siege, "aura_radius_mt": u.aura_radius_mt, "aura_shield_x100": u.aura_shield_x100,
			"disable_reach_mt": u.disable_reach_mt, "disable_ticks": u.disable_ticks,
		})
	return units


## What a raid spec needs from this config. The core checks the rest.
func _check_raid(config: SimConfig, spec: BattleSpec) -> void:
	if not config.has_raids:
		errors.append("this config has no raids")
		return
	if spec.max_ticks > config.raid_max_ticks:
		errors.append("longer than a raid's %d ticks" % config.raid_max_ticks)
	for t: BattleSpec.BaseTower in spec.base_towers:
		if config.tower(t.tower_id) == null:
			errors.append("base: unknown tower %s" % t.tower_id)
	for id in spec.garrison:
		if config.unit(id) == null:
			errors.append("garrison: unknown unit %s" % id)
	for id: String in spec.army:
		if config.unit(id) == null:
			errors.append("army: unknown unit %s" % id)


func _raid_data(config: SimConfig, spec: BattleSpec) -> Dictionary:
	var base_towers: Array = []
	for t: BattleSpec.BaseTower in spec.base_towers:
		base_towers.append({"tower_index": config.tower(t.tower_id).index, "col": t.tile.x, "row": t.tile.y,
			"level": t.level, "targeting": t.targeting})
	var wall_data := PackedInt64Array()
	for w: BattleSpec.Wall in spec.walls:
		wall_data.append(w.lane_index)
		wall_data.append(w.at_mt)
	var waiting := PackedInt64Array()
	for id in spec.garrison:
		waiting.append(config.unit(id).index)
	var army := PackedInt64Array()
	for id in config.unit_ids():
		army.append(spec.army.get(id, 0))
	return {
		"core_col": spec.core.x, "core_row": spec.core.y, "core_hp_x100": spec.core_hp_x100, "towers": base_towers,
		"walls": wall_data, "garrison": waiting, "army": army, "supply_limit": config.supply_limit(spec.attacker_nexus_level),
	}


func _spec_data(config: SimConfig, spec: BattleSpec) -> Dictionary:
	var lanes: Array = []
	for i in spec.lane_ids.size():
		var ground = spec.ground_paths[i]
		var air = spec.air_paths[i]
		lanes.append({
			"ground_x": ground.xs, "ground_y": ground.ys,
			"air_x": air.xs if air != null else PackedInt64Array(),
			"air_y": air.ys if air != null else PackedInt64Array(),
		})
	var groups: Array = []
	for g: BattleSpec.Group in spec.groups:
		groups.append({
			"enemy_index": config.enemy(g.enemy_id).index, "lane_index": g.lane_index, "count": g.count,
			"first_tick": g.first_tick, "interval_ticks": g.interval_ticks, "jitter_ticks": g.jitter_ticks,
			"hp_bp": g.hp_bp, "credits_bp": g.credits_bp, "wave_index": g.wave_index,
		})
	var tower_set := PackedInt64Array()
	for id in spec.tower_ids:
		tower_set.append(config.tower(id).index)
	var tiles := PackedInt64Array()
	for tile: Vector2i in spec.build_tiles:
		tiles.append(tile.x)
		tiles.append(tile.y)
	var commands: Array = []
	for c: BattleSpec.Command in spec.commands:
		commands.append({
			"tick": c.tick, "kind": COMMAND_KINDS[c.kind],
			"tower_index": config.tower(c.tower_id).index if c.kind == "place" else -1,
			"col": c.col if c.kind != "call_wave" else 0, "row": c.row if c.kind != "call_wave" else 0, "rule": c.rule,
			"unit_index": config.unit(c.unit_id).index if c.kind == "deploy" else -1, "lane_index": c.lane_index,
		})
	var out := {
		"battle_id": spec.battle_id, "seed": spec.battle_seed, "max_ticks": spec.max_ticks,
		"lives": spec.lives if not spec.is_raid else 1, "credits": spec.credits, "tower_set": tower_set, "build_tiles": tiles,
		"wave_starts": spec.wave_starts, "call_credits_per_s": spec.call_credits_per_s,
		"call_credits_max": spec.call_credits_max, "clean_wave_credits": spec.clean_wave_credits,
		"lanes": lanes, "groups": groups, "commands": commands,
	}
	if spec.is_raid:
		out["raid"] = _raid_data(config, spec)
	if spec.rift != null:
		out["rift"] = _rift_data(config, spec.rift)
	return out


func _rift_data(config: SimConfig, rift: BattleSpec.Rift) -> Dictionary:
	var shares := PackedInt64Array()
	for id in config.tower_ids():
		shares.append(10000 + rift.all_towers_bp + int(rift.tower_bonus_bp.get(id, 0)))
	return {
		"difficulty_bp": rift.difficulty_bp, "tower_bp": shares, "ability_kind": BattleSpec.ABILITIES.get(rift.ability, 0),
		"cooldown_ticks": rift.cooldown_ticks, "radius_mt": rift.radius_mt, "damage_x100": rift.damage_x100,
		"duration_ticks": rift.duration_ticks, "rate_bp": rift.rate_bp,
	}
