extends SceneTree
## The war for the two thrones without a player: who takes them, when, and how long they keep them.
##
##   godot --headless --path client -s "$PWD/tools/empire_wars.gd" -- [days=60] [seeds=3] [seed=1] [ours=0] [verbose=0]

const Empire := preload("res://empire/empire.gd")
const START := 1800000000
const DAY := 86400


func _init() -> void:
	var args: Dictionary = {"days": 60, "seeds": 3, "seed": 1, "ours": 0, "verbose": 0}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=")
		if parts.size() == 2 and args.has(parts[0]):
			args[parts[0]] = int(parts[1])
	for seed: int in range(int(args["seed"]), int(args["seed"]) + int(args["seeds"])):
		_watch(seed, args["days"], int(args["verbose"]) == 1, int(args["ours"]) == 1)
	quit()


## With ours, our guildmates are sent to every war, but the player does nothing else.
func _watch(seed: int, days: int, verbose: bool, ours: bool) -> void:
	var e: RefCounted = Empire.new()
	e.new_game({}, seed, START)
	var wars: int = 0
	var kept: int = 0
	var ruled: Dictionary = {}
	var since: Dictionary = {}
	print("\n== seed %d ==" % seed)
	for hour in days * 24:
		if ours:
			for throne: Dictionary in e.thrones():
				if throne["state"] in ["announced", "between", "open"] and e._s["war_pick"] == "":
					e._s["war_pick"] = throne["id"]
		for event: Dictionary in e.advance(START + (hour + 1) * 3600):
			var day: float = float(int(event["at"]) - START) / DAY
			match String(event["kind"]):
				"throne_taken":
					print("day %.1f: %s taken by %s from %s" % [day, event["throne"], event["by"], event["from"] if event["from"] != "" else "the Chorus"])
				"war_over":
					wars += 1
					var throne: Dictionary = e.thrones().filter(func(row: Dictionary) -> bool: return row["id"] == event["throne"])[0]
					kept += 1 if throne["reign"] > 0 else 0
					if verbose:
						print("   day %.1f: %s over, ruler %s, reign %d, wall %d of %d, voice %d" % [day, event["throne"], throne["ruler"], throne["reign"], throne["wall"], throne["wall_max"], throne["voice_bp"]])
				"war_closed":
					if verbose:
						print("   day %.1f: %s window %d closed, wall %d, %s" % [day, event["throne"], event["window"], event["wall"], e.thrones().filter(func(row: Dictionary) -> bool: return row["id"] == event["throne"])[0]["sides"].map(func(side: Dictionary) -> String: return "%s %d" % [side["guild"], side["damage"]])])
		for throne: Dictionary in e.thrones():
			ruled[throne["ruler"]] = int(ruled.get(throne["ruler"], 0)) + (1 if hour >= 21 * 24 else 0)
	print("guilds: %s" % [e.guilds().map(func(row: Dictionary) -> String: return "%s %d colonies, supply %d" % [row["id"], row["members"], row["supply"]])])
	print("%d wars, %d of them kept by the ruler; hours ruled from day 21 (two thrones, %d in all): %s; levels %s" % [wars, kept, 2 * (days - 21) * 24, ruled, e.guilds().map(func(row: Dictionary) -> int: return row["level"])])
