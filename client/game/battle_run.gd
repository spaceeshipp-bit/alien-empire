extends RefCounted
## What a battle screen needs around the battle itself, in PvE and raids: the
## user arguments CI and recordings start it with, the config, the size the map is
## drawn at, and the replay file.
##
##   --autoplay            a simple player plays
##   --fast                run the whole battle at once (no waiting on frames)
##   --replay-out <path>   write the spec with its command log and the result,
##                         for the worker to replay and compare
##   --quit-at-end         quit when the battle ends

const S := preload("res://game/strings.gd")
const SimLibrary := preload("res://ui/sim_library.gd")
const JsonFile := preload("res://sim/core/json_file.gd")
const Campaign := preload("res://game/campaign.gd")
const HudBase := preload("res://game/hud_base.gd")

var autoplay: bool = false
var fast: bool = false
var quit_at_end: bool = false
var replay_out: String = ""


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	autoplay = args.has("--autoplay")
	fast = args.has("--fast")
	quit_at_end = args.has("--quit-at-end")
	replay_out = arg("--replay-out")


## The value after a user argument, or "".
static func arg(flag: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find(flag)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""


## {"bundle", "config", "problem"}: the shipped bundle and a SimConfig of it, or
## what went wrong. sim_needed is false for a screen that only shows the config.
static func load_config(sim_needed: bool = true) -> Dictionary:
	if sim_needed and not SimLibrary.loaded():
		return {"problem": S.t("error.no_sim")}
	var file: Dictionary = JsonFile.read_dict(Campaign.BUNDLE)
	if not file["ok"]:
		return {"problem": S.t("error.setup", [file["error"]])}
	var config: RefCounted = load("res://sim/core/sim_config.gd").new()
	if not config.load_bundle(file["data"]):
		return {"problem": S.t("error.setup", ["; ".join(config.errors)])}
	return {"bundle": file["data"], "config": config, "problem": ""}


## {"battle", "spec", "problem"}: a battle ready to run, or what went wrong.
static func set_up(config: RefCounted, spec_data: Dictionary) -> Dictionary:
	var spec: RefCounted = load("res://sim/core/battle_spec.gd").new()
	if not spec.parse(spec_data):
		return {"problem": S.t("error.setup", ["; ".join(spec.errors)])}
	var battle: RefCounted = load("res://sim/core/battle.gd").new()
	if not battle.setup(config, spec):
		return {"problem": S.t("error.setup", ["; ".join(battle.errors)])}
	return {"battle": battle, "spec": spec, "problem": ""}


## The largest whole tile a map of columns by rows fits at between the top bar and
## the sheet, and where its corner goes: {"tile", "at"}.
static func fit(view: Vector2, columns: float, rows: float) -> Dictionary:
	var room := Vector2(view.x, view.y - HudBase.TOP_HEIGHT - HudBase.SHEET_HEIGHT)
	var tile: float = floorf(minf(room.x / columns, room.y / rows))
	var size := Vector2(columns, rows) * tile
	return {"tile": tile, "at": Vector2((view.x - size.x) / 2.0, HudBase.TOP_HEIGHT + (room.y - size.y) / 2.0).floor()}


## Writes the replay if one was asked for, and quits if told to. Call it when the battle has ended.
func finish(tree: SceneTree, spec_data: Dictionary, battle: RefCounted) -> void:
	var failed: bool = false
	if not replay_out.is_empty():
		var with_log: Dictionary = spec_data.duplicate(true)
		with_log["commands"] = battle.command_log()
		var file := FileAccess.open(replay_out, FileAccess.WRITE)
		if file == null:
			printerr("can't write %s: %s" % [replay_out, error_string(FileAccess.get_open_error())])
			failed = true
		else:
			file.store_string(JSON.stringify({"spec": with_log, "result": battle.result()}, " "))
			file.close()
	if quit_at_end:
		tree.quit(1 if failed else 0)
