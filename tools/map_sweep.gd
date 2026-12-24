extends SceneTree
## Runs the client tests' checks of the map in many worlds, to find the rare one where something is drawn wrong.
##
##   godot --headless --path client -s "$PWD/tools/map_sweep.gd" -- [from=1] [count=100]


func _init() -> void:
	_sweep.call_deferred()


func _sweep() -> void:
	var args: Dictionary = {"from": 1, "count": 100}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=")
		if args.has(parts[0]):
			args[parts[0]] = int(parts[1])
	var tests: GDScript = load("res://ui/client_tests.gd")
	var bad: Array = []
	for frame in 3:  # until the window has its size
		await process_frame
	for world: int in range(args["from"], args["from"] + args["count"]):
		var failures: PackedStringArray = await tests.map_checks(root, world)
		print("world %d: %s" % [world, "ok" if failures.is_empty() else "FAIL"])
		for failure: String in failures:
			print("  " + failure)
		if not failures.is_empty():
			bad.append(world)
	print("RESULT: %s, %d of %d worlds failed %s" % ["PASS" if bad.is_empty() else "FAIL", bad.size(), args["count"], bad if not bad.is_empty() else ""])
	quit(0 if bad.is_empty() else 1)
