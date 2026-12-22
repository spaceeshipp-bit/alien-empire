extends RefCounted
## A battle's inputs besides the config: seed, map lanes, waves and the command
## log (config/schema/battle.schema.json), or for a raid the base, the army and
## its deploy commands (config/schema/raid.schema.json). Parsing re-checks every type and
## range, because the server will feed the sim worker specs built from player
## input.

const DataReader := preload("res://sim/core/data_reader.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")
const LanePath := preload("res://sim/core/lane_path.gd")

const MAX_SEED: int = 9007199254740991
## 1,000 tiles: far beyond any map, small enough that squared distances can't overflow.
const MAX_COORD_MT: int = 1000000
const MAX_BATTLE_MS: int = 3600000
const MAX_GROUP_COUNT: int = 500
const MAX_SPAWNS: int = 100000
const MAX_STAT: int = 1000000000
const MAX_SCALE_BP: int = 1000000
const MAX_TILE: int = 999
const MAX_BUILD_TILES: int = 4096
const MAX_TOWERS_ALLOWED: int = 64
const MAX_COMMANDS: int = 100000
## Command types this sim version understands (D-034, D-036, D-041).
const KNOWN_COMMANDS := ["place", "upgrade", "sell", "call_wave", "retarget", "ability"]
## A commander's abilities, by their number in the core (D-054).
const ABILITIES := {"orbital_strike": 1, "emp_pulse": 2, "rally": 3}
const MAX_BONUS_BP: int = 90000
const MAX_WALLS: int = 1000
const MAX_NEXUS_LEVEL: int = 100


class Group:
	extends RefCounted
	var enemy_id: String = ""
	var lane_index: int = 0
	var count: int = 0
	var first_tick: int = 0
	var interval_ticks: int = 0
	var jitter_ticks: int = 0
	## The wave's scaling of HP and kill credits.
	var hp_bp: int = 10000
	var credits_bp: int = 10000
	## Which wave it belongs to, counted from 0.
	var wave_index: int = 0


class Command:
	extends RefCounted
	var tick: int = 0
	## One of KNOWN_COMMANDS.
	var kind: String = ""
	## The tower to place; "" for the other kinds.
	var tower_id: String = ""
	var col: int = 0
	var row: int = 0
	## The targeting rule a retarget sets, an index into SimConfig.TARGETING; -1 for the other kinds.
	var rule: int = -1
	## The unit a deploy sends and its lane; "" and -1 for the other kinds.
	var unit_id: String = ""
	var lane_index: int = -1


## A Rift level: its difficulty and what the commander brings (D-054).
class Rift:
	extends RefCounted
	var difficulty_bp: int = 10000
	## Added to every tower's damage, and to one type's by tower id.
	var all_towers_bp: int = 0
	var tower_bonus_bp: Dictionary = {}
	## A key of ABILITIES, or "" for none.
	var ability: String = ""
	var cooldown_ticks: int = 1
	var radius_mt: int = 0
	var damage_x100: int = 0
	var duration_ticks: int = 0
	var rate_bp: int = 0


class BaseTower:
	extends RefCounted
	var tower_id: String = ""
	var tile := Vector2i.ZERO
	var level: int = 1
	## An index into SimConfig.TARGETING.
	var targeting: int = 0


class Wall:
	extends RefCounted
	var lane_index: int = 0
	var at_mt: int = 0


var battle_id: String = ""
var mode: String = ""
var battle_seed: int = 0
var max_ticks: int = 0
var lives: int = 0
var credits: int = 0
## Bonuses (D-036): for calling a wave early, per second skipped and at most;
## and for a wave that dies with no leak.
var call_credits_per_s: int = 0
var call_credits_max: int = 0
var clean_wave_credits: int = 0
## Tower ids the player may build in this battle.
var tower_ids: PackedStringArray = PackedStringArray()
## Build tiles, as Vector2i(column, row).
var build_tiles: Array[Vector2i] = []
## The start tick of each wave.
var wave_starts: PackedInt64Array = PackedInt64Array()
var lane_ids: PackedStringArray = PackedStringArray()
var ground_paths: Array[LanePath] = []
## One entry per lane: a LanePath, or null when the lane has no air route.
var air_paths: Array = []
var groups: Array[Group] = []
var commands: Array[Command] = []
var total_spawns: int = 0
## Set for a Rift level, or null.
var rift: Rift = null
## Raids only (mode "raid", D-045).
var is_raid: bool = false
var core := Vector2i.ZERO
var core_hp_x100: int = 0
var base_towers: Array[BaseTower] = []
var walls: Array[Wall] = []
## Unit ids, in the order they leave the Core.
var garrison: PackedStringArray = PackedStringArray()
var attacker_nexus_level: int = 0
var army: Dictionary = {}  # unit id -> count
var errors: PackedStringArray = PackedStringArray()


## Reads a parsed battle spec. Returns false and fills errors if anything is wrong.
func parse(spec: Dictionary) -> bool:
	var r := DataReader.new()
	battle_id = r.get_string(spec, "battle_id", "spec")
	mode = r.get_string(spec, "mode", "spec")
	is_raid = mode == "raid"
	if mode != "pve" and not is_raid:
		r.fail("spec.mode", "expected pve or raid")
	battle_seed = r.get_int(spec, "seed", "spec", 0, MAX_SEED)
	max_ticks = r.get_ticks(spec, "max_ms", "spec", 50, MAX_BATTLE_MS)
	rift = null
	if spec.has("rift") and is_raid:
		r.fail("spec.rift", "a raid has none")
	if is_raid:
		tower_ids = PackedStringArray()
		build_tiles = []
		wave_starts = PackedInt64Array()
		groups = []
		total_spawns = 0
		_parse_raid(r, spec)
		errors = r.errors
		return errors.is_empty()
	lives = r.get_int(spec, "lives", "spec", 1, MAX_STAT)
	credits = r.get_int(spec, "credits", "spec", 0, MAX_STAT)
	call_credits_per_s = r.get_int(spec, "call_credits_per_s", "spec", 0, MAX_STAT)
	call_credits_max = r.get_int(spec, "call_credits_max", "spec", 0, MAX_STAT)
	clean_wave_credits = r.get_int(spec, "clean_wave_credits", "spec", 0, MAX_STAT)
	_parse_towers(r, r.get_array(spec, "towers", "spec"))
	_parse_map(r, r.get_dict(spec, "map", "spec"))
	_parse_waves(r, r.get_array(spec, "waves", "spec"))
	if spec.has("rift"):
		_parse_rift(r, r.get_dict(spec, "rift", "spec"))
	_parse_commands(r, r.get_array(spec, "commands", "spec"))
	errors = r.errors
	return errors.is_empty()


func has_build_tile(tile: Vector2i) -> bool:
	return build_tiles.has(tile)


func _parse_towers(r: DataReader, list: Array) -> void:
	tower_ids = PackedStringArray()
	if list.size() > MAX_TOWERS_ALLOWED:
		r.fail("spec.towers", "more than %d towers" % MAX_TOWERS_ALLOWED)
	for i in list.size():
		if typeof(list[i]) != TYPE_STRING:
			r.fail("spec.towers[%d]" % i, "expected a tower id")
			continue
		if tower_ids.has(list[i]):
			r.fail("spec.towers[%d]" % i, "tower %s is listed twice" % list[i])
		tower_ids.append(list[i])


func _parse_tile(r: DataReader, value: Variant, path: String) -> Vector2i:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2:
		r.fail(path, "expected [column, row]")
		return Vector2i(-1, -1)
	var pair: Array = value
	var col: int = r.to_int(pair[0], path + "[0]")
	var row: int = r.to_int(pair[1], path + "[1]")
	if col < 0 or col > MAX_TILE or row < 0 or row > MAX_TILE:
		r.fail(path, "tiles must be within 0..%d" % MAX_TILE)
	return Vector2i(col, row)


func _parse_map(r: DataReader, map_data: Dictionary) -> void:
	build_tiles = []
	var tiles: Array = r.get_array(map_data, "build_tiles", "spec.map")
	if tiles.size() > MAX_BUILD_TILES:
		r.fail("spec.map.build_tiles", "more than %d build tiles" % MAX_BUILD_TILES)
	for i in tiles.size():
		var tile: Vector2i = _parse_tile(r, tiles[i], "spec.map.build_tiles[%d]" % i)
		if build_tiles.has(tile):
			r.fail("spec.map.build_tiles[%d]" % i, "tile %s is listed twice" % tile)
		build_tiles.append(tile)
	_parse_lanes(r, map_data, "spec.map")


func _parse_lanes(r: DataReader, holder: Dictionary, where: String) -> void:
	lane_ids = PackedStringArray()
	ground_paths = []
	air_paths = []
	var lanes: Array = r.get_array(holder, "lanes", where)
	if lanes.is_empty():
		r.fail(where + ".lanes", "needs at least one lane")
	for i in lanes.size():
		var path: String = "%s.lanes[%d]" % [where, i]
		var lane: Dictionary = r.item_dict(lanes, i, where + ".lanes")
		var id: String = r.get_string(lane, "id", path)
		if lane_ids.has(id):
			r.fail(path + ".id", "duplicate lane id %s" % id)
		lane_ids.append(id)
		ground_paths.append(_parse_path(r, r.get_array(lane, "ground", path), path + ".ground"))
		if lane.has("air"):
			air_paths.append(_parse_path(r, r.get_array(lane, "air", path), path + ".air"))
		else:
			air_paths.append(null)


func _parse_path(r: DataReader, points: Array, path: String) -> LanePath:
	var px := PackedInt64Array()
	var py := PackedInt64Array()
	for i in points.size():
		var where: String = "%s[%d]" % [path, i]
		var point: Variant = points[i]
		if typeof(point) != TYPE_ARRAY or (point as Array).size() != 2:
			r.fail(where, "expected [x, y]")
			continue
		var pair: Array = point
		var x: int = r.to_int(pair[0], where + "[0]")
		var y: int = r.to_int(pair[1], where + "[1]")
		if x < 0 or x > MAX_COORD_MT or y < 0 or y > MAX_COORD_MT:
			r.fail(where, "coordinates must be within 0..%d" % MAX_COORD_MT)
			return LanePath.new()  # never built: the spec is refused
		px.append(x)
		py.append(y)
	var lane_path := LanePath.new()
	var problem: String = lane_path.build(px, py)
	if not problem.is_empty():
		r.fail(path, problem)
	return lane_path


func _parse_waves(r: DataReader, waves: Array) -> void:
	groups = []
	wave_starts = PackedInt64Array()
	total_spawns = 0
	for w in waves.size():
		var wave_path: String = "spec.waves[%d]" % w
		var wave: Dictionary = r.item_dict(waves, w, "spec.waves")
		var start_tick: int = r.get_ticks(wave, "start_ms", wave_path, 0, MAX_BATTLE_MS)
		var hp_bp: int = r.get_int(wave, "hp_bp", wave_path, 1, MAX_SCALE_BP)
		var credits_bp: int = r.get_int(wave, "credits_bp", wave_path, 0, MAX_SCALE_BP)
		wave_starts.append(start_tick)
		var list: Array = r.get_array(wave, "groups", wave_path)
		if list.is_empty():
			r.fail(wave_path + ".groups", "needs at least one group")
		for g in list.size():
			var path: String = "%s.groups[%d]" % [wave_path, g]
			var d: Dictionary = r.item_dict(list, g, wave_path + ".groups")
			var group := Group.new()
			group.enemy_id = r.get_string(d, "enemy", path)
			var lane_id: String = r.get_string(d, "lane", path)
			group.lane_index = lane_ids.find(lane_id)
			if group.lane_index < 0:
				r.fail(path + ".lane", "unknown lane %s" % lane_id)
				group.lane_index = 0
			group.count = r.get_int(d, "count", path, 1, MAX_GROUP_COUNT)
			group.first_tick = start_tick + r.get_ticks(d, "offset_ms", path, 0, MAX_BATTLE_MS)
			group.interval_ticks = r.get_ticks(d, "interval_ms", path, 0, MAX_BATTLE_MS)
			group.jitter_ticks = r.get_ticks(d, "jitter_ms", path, 0, MAX_BATTLE_MS)
			group.hp_bp = hp_bp
			group.credits_bp = credits_bp
			group.wave_index = w
			total_spawns += group.count
			groups.append(group)
	if total_spawns > MAX_SPAWNS:
		r.fail("spec.waves", "%d spawns is over the limit of %d" % [total_spawns, MAX_SPAWNS])


func _parse_rift(r: DataReader, d: Dictionary) -> void:
	rift = Rift.new()
	rift.difficulty_bp = r.get_int(d, "difficulty_bp", "spec.rift", 1, MAX_SCALE_BP)
	rift.all_towers_bp = r.get_int(d, "all_towers_bp", "spec.rift", 0, MAX_BONUS_BP / 2)
	var bonuses: Dictionary = r.get_dict(d, "tower_bonus_bp", "spec.rift")
	for id: Variant in bonuses:
		rift.tower_bonus_bp[String(id)] = r.get_int(bonuses, String(id), "spec.rift.tower_bonus_bp", 0, MAX_BONUS_BP / 2)
	if not d.has("ability"):
		return
	var a: Dictionary = r.get_dict(d, "ability", "spec.rift")
	var path: String = "spec.rift.ability"
	rift.ability = r.get_string(a, "type", path)
	if not ABILITIES.has(rift.ability):
		r.fail(path + ".type", "expected one of %s" % ", ".join(ABILITIES.keys()))
		rift.ability = ""
	rift.cooldown_ticks = r.get_ticks(a, "cooldown_ms", path, 50, MAX_BATTLE_MS)
	rift.radius_mt = r.get_int(a, "radius_mt", path, 0, MAX_STAT)
	rift.damage_x100 = r.get_int(a, "damage_x100", path, 0, MAX_STAT)
	rift.duration_ticks = r.get_ticks(a, "duration_ms", path, 0, MAX_BATTLE_MS)
	rift.rate_bp = r.get_int(a, "rate_bp", path, 0, SimConfig.MAX_MULT_BP)


func _parse_commands(r: DataReader, list: Array) -> void:
	commands = []
	var previous_tick: int = 0
	if list.size() > MAX_COMMANDS:
		r.fail("spec.commands", "more than %d commands" % MAX_COMMANDS)
	for i in list.size():
		var path: String = "spec.commands[%d]" % i
		var d: Dictionary = r.item_dict(list, i, "spec.commands")
		var command := Command.new()
		command.tick = r.get_int(d, "tick", path, 0, maxi(0, max_ticks - 1))
		command.kind = r.get_string(d, "type", path)
		var args: Dictionary = r.get_dict(d, "args", path)
		if command.tick < previous_tick:
			r.fail(path + ".tick", "commands must be in tick order")
		previous_tick = command.tick
		if not KNOWN_COMMANDS.has(command.kind):
			r.fail(path + ".type", "unknown command type %s" % command.kind)
			continue
		if command.kind == "call_wave":
			if not args.is_empty():
				r.fail(path + ".args", "call_wave takes no arguments")
			commands.append(command)
			continue
		if command.kind == "ability":
			_parse_ability(r, args, command, path + ".args")
			commands.append(command)
			continue
		var allowed: Array = {"place": ["tower", "tile"], "retarget": ["tile", "rule"]}.get(command.kind, ["tile"])
		for key in args.keys():
			if not allowed.has(key):
				r.fail(path + ".args", "unexpected field %s" % key)
		var tile: Vector2i = _parse_tile(r, args.get("tile"), path + ".args.tile")
		command.col = tile.x
		command.row = tile.y
		if not build_tiles.has(tile):
			r.fail(path + ".args.tile", "%s isn't a build tile" % tile)
		if command.kind == "place":
			command.tower_id = r.get_string(args, "tower", path + ".args")
			if not tower_ids.has(command.tower_id):
				r.fail(path + ".args.tower", "tower %s isn't allowed in this battle" % command.tower_id)
		elif command.kind == "retarget":
			command.rule = SimConfig.TARGETING.find(r.get_string(args, "rule", path + ".args"))
			if command.rule < 0:
				r.fail(path + ".args.rule", "expected one of %s" % ", ".join(SimConfig.TARGETING))
		commands.append(command)


## A strike or a pulse names the tile it's centered on, any tile of the map; a rally names nothing.
func _parse_ability(r: DataReader, args: Dictionary, command: Command, path: String) -> void:
	if rift == null or rift.ability.is_empty():
		r.fail(path, "this battle has no ability")
		return
	var aimed: bool = rift.ability != "rally"
	for key: Variant in args:
		if not aimed or key != "tile":
			r.fail(path, "unexpected field %s" % key)
	if aimed:
		var tile: Vector2i = _parse_tile(r, args.get("tile"), path + ".tile")
		command.col = tile.x
		command.row = tile.y


func _parse_raid(r: DataReader, spec: Dictionary) -> void:
	var base: Dictionary = r.get_dict(spec, "base", "spec")
	core = _parse_tile(r, base.get("core"), "spec.base.core")
	core_hp_x100 = r.get_int(base, "core_hp_x100", "spec.base", 1, MAX_STAT)
	_parse_lanes(r, base, "spec.base")
	for i in air_paths.size():
		if air_paths[i] == null:
			r.fail("spec.base.lanes[%d].air" % i, "a raid's lane needs an air route")
	base_towers = []
	var tiles: Array[Vector2i] = []
	var towers: Array = r.get_array(base, "towers", "spec.base")
	if towers.size() > MAX_BUILD_TILES:
		r.fail("spec.base.towers", "more than %d towers" % MAX_BUILD_TILES)
	for i in towers.size():
		var path: String = "spec.base.towers[%d]" % i
		var d: Dictionary = r.item_dict(towers, i, "spec.base.towers")
		var tower := BaseTower.new()
		tower.tower_id = r.get_string(d, "tower", path)
		tower.tile = _parse_tile(r, d.get("tile"), path + ".tile")
		tower.level = r.get_int(d, "level", path, 1, SimConfig.MAX_LEVEL)
		tower.targeting = SimConfig.TARGETING.find(r.get_string(d, "targeting", path))
		if tower.targeting < 0:
			r.fail(path + ".targeting", "expected one of %s" % ", ".join(SimConfig.TARGETING))
		if tiles.has(tower.tile):
			r.fail(path + ".tile", "two towers on tile %s" % tower.tile)
		tiles.append(tower.tile)
		base_towers.append(tower)
	walls = []
	var wall_list: Array = r.get_array(base, "walls", "spec.base")
	if wall_list.size() > MAX_WALLS:
		r.fail("spec.base.walls", "more than %d walls" % MAX_WALLS)
	for i in wall_list.size():
		var path: String = "spec.base.walls[%d]" % i
		var d: Dictionary = r.item_dict(wall_list, i, "spec.base.walls")
		var wall := Wall.new()
		wall.lane_index = lane_ids.find(r.get_string(d, "lane", path))
		wall.at_mt = r.get_int(d, "at_mt", path, 1, MAX_STAT)
		if wall.lane_index < 0:
			r.fail(path + ".lane", "unknown lane")
		walls.append(wall)
	garrison = PackedStringArray()
	var troops: Array = r.get_array(base, "garrison", "spec.base")
	for i in troops.size():
		var path: String = "spec.base.garrison[%d]" % i
		var d: Dictionary = r.item_dict(troops, i, "spec.base.garrison")
		var unit_id: String = r.get_string(d, "unit", path)
		for _n in r.get_int(d, "count", path, 1, SimConfig.MAX_UNITS):
			garrison.append(unit_id)
		if garrison.size() > SimConfig.MAX_UNITS:
			r.fail("spec.base.garrison", "more than %d units" % SimConfig.MAX_UNITS)
			break
	var army_part: Dictionary = r.get_dict(spec, "army", "spec")
	attacker_nexus_level = r.get_int(army_part, "nexus_level", "spec.army", 0, MAX_NEXUS_LEVEL)
	army = {}
	var units: Array = r.get_array(army_part, "units", "spec.army")
	if units.is_empty():
		r.fail("spec.army.units", "needs at least one unit")
	for i in units.size():
		var path: String = "spec.army.units[%d]" % i
		var d: Dictionary = r.item_dict(units, i, "spec.army.units")
		var unit_id: String = r.get_string(d, "unit", path)
		if army.has(unit_id):
			r.fail(path + ".unit", "%s is listed twice" % unit_id)
		army[unit_id] = r.get_int(d, "count", path, 1, SimConfig.MAX_UNITS)
	_parse_deploys(r, r.get_array(spec, "commands", "spec"))


func _parse_deploys(r: DataReader, list: Array) -> void:
	commands = []
	var previous_tick: int = 0
	if list.size() > MAX_COMMANDS:
		r.fail("spec.commands", "more than %d commands" % MAX_COMMANDS)
	for i in list.size():
		var path: String = "spec.commands[%d]" % i
		var d: Dictionary = r.item_dict(list, i, "spec.commands")
		var command := Command.new()
		command.tick = r.get_int(d, "tick", path, 0, maxi(0, max_ticks - 1))
		command.kind = r.get_string(d, "type", path)
		if command.tick < previous_tick:
			r.fail(path + ".tick", "commands must be in tick order")
		previous_tick = command.tick
		if command.kind != "deploy":
			r.fail(path + ".type", "a raid takes only deploy commands, not %s" % command.kind)
			continue
		var args: Dictionary = r.get_dict(d, "args", path)
		for key in args.keys():
			if key != "unit" and key != "lane":
				r.fail(path + ".args", "unexpected field %s" % key)
		command.unit_id = r.get_string(args, "unit", path + ".args")
		command.lane_index = lane_ids.find(r.get_string(args, "lane", path + ".args"))
		if not army.has(command.unit_id):
			r.fail(path + ".args.unit", "%s isn't in the army" % command.unit_id)
		if command.lane_index < 0:
			r.fail(path + ".args.lane", "unknown lane")
		commands.append(command)
