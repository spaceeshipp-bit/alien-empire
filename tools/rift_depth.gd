extends SceneTree
## How deep the Rift goes for each commander: the highest difficulty a sensible player clears on each
## stage, as a Rift level. The player builds the stage's reference layout, and variants with more of each
## commander's towers, upgrades in turn, and uses the ability where it does the most.
##
##   godot --headless --path client -s "$PWD/tools/rift_depth.gd" -- [levels=1,5,10,15] [heroes=bastion,hark] [rally.rate_bp=4000 ...]
## Without heroes=, all fourteen, locked in the game or not.
##
## Needs the sim library of this version (sim/bin), and tools/sync_sim.py run.

const Stage := preload("res://sim/core/stage.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")
const BattleSpec := preload("res://sim/core/battle_spec.gd")
const Battle := preload("res://sim/core/battle.gd")
const Rift := preload("res://empire/rift.gd")
const Empire := preload("res://empire/empire.gd")
const MOST := 200

var _bundle: Dictionary
var _config: SimConfig = SimConfig.new()
var _e: RefCounted = Empire.new()
var _patience: int = 1


func _init() -> void:
	var levels: Array = [1, 5, 10, 15]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("levels="):
			levels = Array(arg.trim_prefix("levels=").split(",")).map(func(part: String) -> int: return int(part))
	_bundle = JSON.parse_string(FileAccess.get_file_as_string("res://data/config_bundle.json"))
	if not _config.load_bundle(_bundle):
		print("config: ", _config.errors)
		quit(1)
		return
	_e.new_game({}, 1, 1800000000)
	for row: Dictionary in _e._c["commanders"]["list"]:
		Rift.join(_e, row["id"])
	for arg in OS.get_cmdline_user_args():  # try a number: rally.rate_bp=4000
		if arg.contains("."):
			var parts: PackedStringArray = arg.split("=")
			_e._c["commanders"]["abilities"][parts[0].get_slice(".", 0)][parts[0].get_slice(".", 1)] = int(parts[1])
	var names: Array = [""] + _e._s["commanders"].keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("heroes="):
			names = [""] + Array(arg.trim_prefix("heroes=").split(","))
	for level: int in levels:
		for name: String in _e._s["commanders"]:
			_e._s["commanders"][name]["level"] = level
		print("commander level %d: nobody, %s" % [level, ", ".join(names.slice(1))])
		for stage: Dictionary in _bundle["data"]["stages"]["stages"]:
			print("  %s: %s" % [stage["id"], names.map(func(name: String) -> int: return _depth(stage, name))])
	quit()


func _depth(stage: Dictionary, commander: String) -> int:
	var best: int = 0
	for layout: Array in _layouts(stage):
		best = maxi(best, _depth_of(stage, commander, layout, best))
	return best


func _depth_of(stage: Dictionary, commander: String, layout: Array, best: int) -> int:
	for patience: int in [1, 3, 6] if commander != "" else [1]:  # how much the ability must catch before it's used
		_patience = patience
		if not _clears(stage, layout, commander, best + 1):
			continue
		var low: int = best + 1
		var high: int = MOST
		while low < high:
			var middle: int = (low + high + 1) / 2
			if _clears(stage, layout, commander, middle):
				low = middle
			else:
				high = middle - 1
		best = low
	return best


## The reference layout, and it with one to three damage towers changed into each commander's own.
func _layouts(stage: Dictionary) -> Array:
	var out: Array = [stage["reference_layout"]]
	for row: Dictionary in _e._c["commanders"]["list"]:
		for own: String in row["passive"]["towers"]:
			if not (stage["towers"] as Array).has(own):
				continue
			var layout: Array = (stage["reference_layout"] as Array).duplicate(true)
			var left: int = 3
			for i in range(layout.size() - 1, -1, -1):
				if left > 0 and layout[i]["tower"] != own and layout[i]["tower"] != "sensor_beacon":
					layout[i]["tower"] = own
					left -= 1
					out.append(layout.duplicate(true))
	return out


func _clears(stage: Dictionary, layout: Array, commander: String, level: int) -> bool:
	var spec_data: Dictionary = Stage.build_spec(stage, 1)
	spec_data["rift"] = Rift.battle(_e, level, commander)["rift"]
	var spec := BattleSpec.new()
	var battle := Battle.new()
	if not spec.parse(spec_data) or not battle.setup(_config, spec):
		push_error("%s: %s %s" % [stage["id"], spec.errors, battle.errors])
		return false
	var ability: Dictionary = spec_data["rift"].get("ability", {})
	var step: int = 0
	var levels: int = int(_bundle["data"]["towers"]["field_upgrades"]["max_level"])
	while battle.outcome == Battle.Outcome.RUNNING:
		if step < layout.size() * levels:  # one of each, then a level for each in turn
			var place: Dictionary = layout[step % layout.size()] if step < layout.size() else layout[(step - layout.size()) / (levels - 1)]
			var tile := Vector2i(int(place["tile"][0]), int(place["tile"][1]))
			var cost: int = _config.tower(place["tower"]).cost_credits * 100 if step < layout.size() else _upgrade_cost(battle, tile)
			if battle.credits_x100 >= cost:
				battle.queue_command("place" if step < layout.size() else "upgrade", tile, place["tower"] if step < layout.size() else "")
				step += 1
		if not ability.is_empty() and battle.tick >= battle.ability_ready_tick and battle.tick % 5 == 0:
			_use(battle, ability)
		battle.advance()
	return battle.outcome == Battle.Outcome.CLEARED


static func _upgrade_cost(battle: Battle, tile: Vector2i) -> int:
	for tower: Dictionary in battle.towers:
		if int(tower["col"]) == tile.x and int(tower["row"]) == tile.y:
			return tower["upgrade_cost_x100"]
	return 1 << 40


## A strike goes where it takes the most HP, a pulse where it holds the most, a rally when enough are on the field.
func _use(battle: Battle, ability: Dictionary) -> void:
	var aliens: Array = battle.aliens
	if ability["type"] == "rally":
		if aliens.size() >= _patience * 3:
			battle.queue_command("ability", Vector2i.ZERO)
		return
	var strike: bool = ability["type"] == "orbital_strike"
	var reach: int = int(ability["radius_mt"]) ** 2
	var best: int = 0
	var where := Vector2i.ZERO
	var seen: Dictionary = {}
	for center: Dictionary in aliens:
		var tile := Vector2i(int(center["x"]) / 1000, int(center["y"]) / 1000)
		if seen.has(tile):
			continue
		seen[tile] = true
		var worth: int = 0
		for alien: Dictionary in aliens:
			var dx: int = int(alien["x"]) - tile.x * 1000 - 500
			var dy: int = int(alien["y"]) - tile.y * 1000 - 500
			if dx * dx + dy * dy <= reach:
				worth += mini(int(alien["hp_x100"]) + int(alien["shield_x100"]), ability["damage_x100"]) if strike else int(alien["hp_x100"]) / 2 + int(alien["shield_x100"])
		if worth > best:
			best = worth
			where = tile
	if best >= _patience * 12000:
		battle.queue_command("ability", where)
