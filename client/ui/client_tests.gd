extends RefCounted
## Desktop CI only: the client's own rules, checked without playing a battle.
## Saves go to a scratch file, never the player's.

const Campaign := preload("res://game/campaign.gd")
const Hud := preload("res://game/hud.gd")
const JsonFile := preload("res://sim/core/json_file.gd")
const Hints := preload("res://game/hints.gd")
const Matchups := preload("res://game/matchups.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")
const S := preload("res://game/strings.gd")
const SAVE := "user://campaign_test.json"
const HINT_SAVE := "user://hints_test.json"


## Runs every check with host as the parent for screens. Returns what failed.
static func run(host: Node) -> PackedStringArray:
	var failures := PackedStringArray()
	var expect := func(got: Variant, wanted: Variant, what: String) -> void:
		if got != wanted:
			failures.append("%s: got %s, expected %s" % [what, got, wanted])

	_remove_save()
	var order := PackedStringArray(["a", "b", "c"])
	expect.call(Campaign.load_stars(SAVE), {}, "no save")
	expect.call(Campaign.unlocked(order, "a", {}), true, "the first stage is open")
	expect.call(Campaign.unlocked(order, "b", {}), false, "the second starts locked")
	expect.call(Campaign.unlocked(order, "b", {"a": 1}), true, "one star opens the next")
	expect.call(Campaign.unlocked(order, "c", {"a": 3}), false, "but not the one after")
	expect.call(Campaign.unlocked(order, "nowhere", {"a": 3}), false, "an unknown stage stays locked")
	expect.call(Campaign.next_after(order, "a"), "b", "next stage")
	expect.call(Campaign.next_after(order, "c"), "", "none after the last")
	expect.call([Campaign.stars_for(true, 18, 20), Campaign.stars_for(true, 17, 20), Campaign.stars_for(true, 10, 20),
			Campaign.stars_for(true, 9, 20), Campaign.stars_for(false, 20, 20)], [3, 2, 2, 1, 0], "stars for lives kept")
	expect.call(Campaign.record("a", 0, SAVE), "", "a loss records nothing")
	expect.call(FileAccess.file_exists(SAVE), false, "a loss writes no save")
	expect.call(Campaign.record("a", 2, SAVE), "", "saving")
	expect.call(Campaign.record("a", 1, SAVE), "", "saving fewer stars")
	expect.call(Campaign.record("b", 3, SAVE), "", "saving over an old save")
	expect.call(Campaign.load_stars(SAVE), {"a": 2, "b": 3}, "the best stars stay")
	for damaged: String in ["{\"stars\"", "[]", "{\"stars\": 3}"]:
		var file := FileAccess.open(SAVE, FileAccess.WRITE)
		file.store_string(damaged)
		file.close()
		expect.call(Campaign.load_stars(SAVE), {}, "the damaged save %s" % damaged)
	_remove_save()

	var bundle: Dictionary = JsonFile.read_dict(Campaign.BUNDLE)["data"]
	var select: Control = (load("res://scenes/stage_select.tscn") as PackedScene).instantiate()
	host.add_child(select)
	for id: String in Campaign.ids(bundle):
		expect.call(select.find_child(id, true, false) is Button, true, "a card for %s" % id)
	select.queue_free()

	# Hints: the most pressing first, each once, and "No more hints" ends them all.
	var hints := Hints.new(HINT_SAVE)
	expect.call(hints.due({"call": true, "pad": true}), "pad", "the first hint due")
	hints.finish(["pad"])
	expect.call(Hints.new(HINT_SAVE).due({"call": true, "pad": true}), "call", "a seen hint stays seen after a restart")
	hints.finish(Hints.ALL)
	expect.call(Hints.new(HINT_SAVE).due({"call": true, "air": true, "hidden": true}), "", "no more hints")
	_remove_save()
	for id: String in Hints.ALL:
		expect.call(S.has("hint." + id), true, "text for the %s hint" % id)

	# The info panel says what the config says, for every tower and alien.
	var config := SimConfig.new()
	expect.call(config.load_bundle(bundle), true, "the bundle loads")
	var counters: Dictionary = bundle["data"]["counters"]["counters"]
	for id: String in counters:
		var classes: Dictionary = Matchups.by_class(config, id)
		for klass: String in counters[id]:
			expect.call((classes[counters[id][klass]["rating"]] as Array).has(klass), true, "%s against %s" % [id, klass])
	for enemy: String in config.enemy_ids():
		var towers: Dictionary = Matchups.by_tower(config, enemy, Array(config.tower_ids()))
		for g: String in towers:
			for id: String in towers[g]:
				expect.call(counters[id][config.enemy(enemy).enemy_class]["rating"], g, "%s against %s" % [enemy, id])
			for prefix: String in ["info.grade.", "info.by_tower."]:
				expect.call(S.has(prefix + g), true, "text for " + prefix + g)
	expect.call(Matchups.covered(config, ["pulse_turret"], "cloaked"), false, "a Pulse Turret alone can't see cloaked aliens")
	expect.call(Matchups.covered(config, ["sensor_beacon"], "cloaked"), false, "a Sensor Beacon alone can't hurt them")
	expect.call(Matchups.covered(config, ["pulse_turret", "sensor_beacon"], "cloaked"), true, "together they can")
	expect.call(Matchups.covered(config, ["plasma_torch"], "air"), false, "a Plasma Torch can't hit flyers")

	# The tower sheet with its targeting control keeps to the height the map leaves it.
	var hud := Hud.new()
	host.add_child(hud)
	hud.show_tower("plasma_torch", 4, 15.2, 2.53, 270, 1105, 500, "first", true)
	expect.call(hud._sheet.get_combined_minimum_size().y <= Hud.SHEET_HEIGHT, true, "the tower sheet fits")
	var before: String = hud._aim_button.text
	hud.set_targeting("strongest")
	expect.call(hud._aim_button.text != before, true, "the targeting button names the new rule")
	hud.show_tower("pulse_turret", 1, 10.0, 3.0, 80, 70, 500, "first")
	expect.call(hud._aim_button == null, true, "no targeting control unless asked")
	hud.show_hint()
	hud.set_targeting("first")  # the sheet is gone: must do nothing
	hud.free()
	return failures


static func _remove_save() -> void:
	for path: String in [SAVE, SAVE + ".new", HINT_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
