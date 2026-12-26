extends RefCounted
## Desktop CI only: the client's own rules, checked without playing a battle.
## Saves go to a scratch file, never the player's.

const Campaign := preload("res://game/campaign.gd")
const Hud := preload("res://game/hud.gd")
const JsonFile := preload("res://sim/core/json_file.gd")
const RaidLog := preload("res://game/raid_log.gd")
const Raid := preload("res://sim/core/raid.gd")
const MapView := preload("res://game/map_view.gd")
const Hints := preload("res://game/hints.gd")
const Detail := preload("res://game/detail.gd")
const ColonyView := preload("res://game/base/colony_view.gd")
const BossBar := preload("res://game/boss_bar.gd")
const Matchups := preload("res://game/matchups.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")
const S := preload("res://game/strings.gd")
const WorldView := preload("res://game/world/world_view.gd")
const WorldHud := preload("res://game/world/world_hud.gd")
const HeroPortrait := preload("res://game/hero_portrait.gd")
const AbilityText := preload("res://game/ability_text.gd")
const WorldArt := preload("res://game/world/world_art.gd")
const EmpireRun := preload("res://game/empire_run.gd")
const Lens := preload("res://game/region/lens.gd")
const LandPlan := preload("res://game/region/land_plan.gd")
const LandForm := preload("res://game/region/land_form.gd")
const RegionView := preload("res://game/region/region_view.gd")
const Roads := preload("res://empire/roads.gd")
const Columns := preload("res://game/region/columns.gd")
const BattleShow := preload("res://game/world/battle_show.gd")
const MarchLines := preload("res://game/world/march_lines.gd")
const Empire := preload("res://empire/empire.gd")
const Enemies := preload("res://game/base/enemies.gd")
const Clock := preload("res://game/base/clock.gd")
const Garrison := preload("res://game/base/garrison.gd")
const Rank := preload("res://game/base/rank.gd")
const Shell := preload("res://game/base/shell.gd")
const ColonyGround := preload("res://game/base/colony_ground.gd")
const BuildingView := preload("res://game/base/building_view.gd")
const Dress := preload("res://game/base/dress.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const Guide := preload("res://game/base/guide.gd")
const Reports := preload("res://game/base/reports_panel.gd")
const AbilityButton := preload("res://game/ability_button.gd")
const EMPIRE_SAVE := "user://empire_base_test.json"
const SAVE := "user://campaign_test.json"
const HINT_SAVE := "user://hints_test.json"
const RAID_SAVE := "user://raids_test.json"


## Stands in for the sim, so a test can put one alien and one tower where it wants them.
class FakeBattle:
	extends RefCounted
	var tick: int = 0
	var rally_until: int = 0
	var credits_x100: int = 0
	var aliens: Array = []
	var towers: Array = []
	var happened := PackedInt64Array()  # this tick's events

	func alien_view() -> PackedInt64Array:
		var out := PackedInt64Array()
		for a: Dictionary in aliens:
			out.append_array(PackedInt64Array([a.id, a.type_index, a.class_index, 0, a.x, a.y, a.get("hp", 100), 100, 0, 0]))
		return out

	func status_view() -> PackedInt64Array:
		var out := PackedInt64Array()
		for a: Dictionary in aliens:
			out.append_array(PackedInt64Array([a.id, a.get("slow_bp", 0), int(a.get("revealed", false)), int(a.get("marked", false))]))
		return out

	func events() -> PackedInt64Array:
		return happened

	func command_log() -> Array:
		return []


## The world the tests play in. Another one on every run, and named in every failure.
static var _seed: int = 0


## A new empire in the world of this run.
static func _new_world() -> RefCounted:
	var empire: RefCounted = EmpireRun.current()
	if empire != null:
		empire.new_game(EmpireRun.config(), _seed, EmpireRun.now())
	return empire


## tools/map_sweep.gd: the checks of the map alone, in one world after another.
static func map_checks(host: Node, world_seed: int) -> PackedStringArray:
	var failures := PackedStringArray()
	_seed = world_seed
	await _the_region(host, func(got: Variant, wanted: Variant, what: String) -> void:
		if got != wanted:
			failures.append("%s: got %s, expected %s (world seed %d)" % [what, got, wanted, _seed]))
	return failures


## Runs every check with host as the parent for screens. Returns what failed.
static func run(host: Node) -> PackedStringArray:
	var failures := PackedStringArray()
	_seed = randi_range(1, 1000000)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--world-seed="):
			_seed = int(arg.get_slice("=", 1))
	print("Client tests: world seed %d (the same again: --world-seed=%d)" % [_seed, _seed])
	var expect := func(got: Variant, wanted: Variant, what: String) -> void:
		if got != wanted:
			failures.append("%s: got %s, expected %s (world seed %d)" % [what, got, wanted, _seed])

	preload("res://empire/empire_tests.gd").run(expect)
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
	expect.call(hints.seen(Hints.NO_MORE), true, "nor any added later")
	_remove_save()
	# A more important hint must not take the place of the one being read: the
	# player's "Got it" would dismiss a hint they never saw.
	var reading := Hints.new(HINT_SAVE)
	expect.call(reading.due({"raid_garrison": true}), "raid_garrison", "the only hint due shows")
	expect.call(reading.due({"raid_garrison": true, "raid_wall": true}), "raid_garrison", "and stays while another comes due")
	reading.finish(["raid_garrison"])
	expect.call(reading.due({"raid_garrison": true, "raid_wall": true}), "raid_wall", "which shows next")
	expect.call(reading.due({"raid_ghost": true}), "raid_ghost", "a hint whose moment passed makes way")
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
	_toasts(host, expect)
	_statuses(host, bundle, expect)
	_a_lost_battle(host, expect)
	_raids(host, bundle, expect)
	_a_unit_at_a_wall(host, expect)
	_a_boss(host, bundle, expect)
	_a_quiet_moment(host, expect)
	_low_detail(expect)
	_the_pause_menu(host, expect)
	_an_ability_tapped_twice(host, expect)
	_the_base(host, expect)
	await _veterans_on_screen(host, expect)
	await _enemies_and_garrisons(host, expect)
	_the_base_at_war(host, expect)
	_what_holds_raids_back(host, expect)
	_the_thrones(expect)
	await _a_crowded_wave(host, config, expect)
	_a_cathedral(host, bundle, expect)
	_the_sector_map(host, bundle, expect)
	_choosing_an_army(host, bundle, expect)
	_a_fight_replayed(host, expect)
	await _the_region(host, expect)
	_a_far_bigger_world(expect)
	_many_threats_at_once(host, expect)
	await _orders_on_the_map(host, expect)
	await _a_camp_in_the_way(host, expect)
	await _heroes(host, bundle, expect)
	return failures


## Every hero in the rules has a portrait and words, and the map's picker takes one, nobody, or changes nothing.
static func _heroes(host: Node, bundle: Dictionary, expect: Callable) -> void:
	var rules: Dictionary = bundle["data"]["empire"]["commanders"]
	expect.call(HeroPortrait.ORDER, rules["list"].map(func(row: Dictionary) -> String: return row["id"]), "a portrait for every hero, in the rules' order")
	var cells: Dictionary = {}
	for row: Dictionary in rules["list"]:
		var id: String = row["id"]
		var spec: Dictionary = AbilityText.of(id, 1)
		cells[HeroPortrait.cell(id)] = true
		for key: String in ["commander.%s", "hero.%s.role", "hero.%s.about", "hero.%s.skill", "hero.%s.does"]:
			expect.call(S.has(key % id), true, "words for " + key % id)
		expect.call(S.has("ability.%s.name" % row["ability"]) and not AbilityText.does(spec, row["ability"]).contains("{"), true, "%s's ability is put in words" % id)
		expect.call(AbilityText.everywhere(spec), spec["type"] == "rally" or row["ability"] == "lockdown", "%s's ability is aimed, or it reaches everyone" % id)
	expect.call(cells.size(), rules["list"].size(), "each has a cell of their own")
	expect.call(S.t("heroes.title"), S.t("word.heroes").capitalize(), "the word for heroes stands in one place")
	expect.call(S.t("reason.commander_busy").contains("{") or not S.t("reason.commander_busy").contains(S.t("word.hero")), false, "and the texts take it from there")

	var hud := WorldHud.new()
	host.add_child(hud)
	var free: Array = ["bastion", "harrier"].map(func(id: String) -> Dictionary: return {"id": id, "level": 3, "busy": "", "passive": {}})
	hud.config = SimConfig.new()
	hud.config.load_bundle(bundle)
	hud.show_army("attack", "", {"trooper_squad": 9}, {}, free)
	for step: Array in [["Commander_harrier", "harrier"], ["Beside", "harrier"], ["Commander_nobody", ""], ["Commander_bastion", "bastion"]]:
		(hud.find_child("leader", true, false) as Button).pressed.emit()
		(hud._picker.find_child(step[0], true, false) as Button).pressed.emit()
		expect.call([hud.commander, hud._picker], [step[1], null], "a tap on %s" % step[0])
	(hud.find_child("leader", true, false) as Button).pressed.emit()
	hud.close_card()
	expect.call(hud._picker, null, "the picker goes with its card")
	hud.free()


## A tap that comes too early mustn't swallow the next one; a double tap on a ready ability is one tap.
static func _an_ability_tapped_twice(host: Node, expect: Callable) -> void:
	var button := AbilityButton.new()
	host.add_child(button)
	button.setup("emp_pulse")
	var taps: Array[bool] = []
	button.pressed.connect(func() -> void: taps.append(button.ready_now()))
	var tap := func() -> void:
		for down: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			event.position = button.size / 2.0
			button._gui_input(event)
	tap.call()
	button.show_state(true, 0.0, 0, 0.0)
	tap.call()
	expect.call(taps, [false, true], "an early tap, then one that counts")
	tap.call()
	expect.call(taps.size(), 2, "a double tap is one tap")
	button.free()


## Building an army, auto-deploy's order, the best results, and the text raids need.
static func _raids(host: Node, bundle: Dictionary, expect: Callable) -> void:
	var config := SimConfig.new()
	config.load_bundle(bundle)
	expect.call(RaidLog.can_add(config, {}, "breacher_titan", 3), true, "a first Breacher fits")
	expect.call(RaidLog.can_add(config, {"breacher_titan": 1}, "breacher_titan", 30), false, "a second never does")
	var full := {"trooper_squad": config.supply_limit(3) / config.unit("trooper_squad").supply}
	expect.call(RaidLog.can_add(config, full, "trooper_squad", 3), false, "the supply limit holds")
	expect.call(RaidLog.can_add(config, full, "trooper_squad", 4), true, "and grows with the Nexus")
	for base: Dictionary in RaidLog.bases(bundle):
		var plan: Dictionary = RaidLog.plan_for(bundle, base["id"])
		var army: Dictionary = {}
		for entry: Dictionary in Raid.plan_army(plan)["units"]:
			army[entry["unit"]] = int(entry["count"])
		var commands: Array = Raid.plan_commands(plan)
		var sent: Array = RaidLog.schedule(config, commands, army, 0, "")
		expect.call(sent.map(func(d: Dictionary) -> Array: return [d["tick"], d["unit"], d["lane"]]),
				commands.map(func(c: Dictionary) -> Array: return [c["tick"], c["args"]["unit"], c["args"]["lane"]]),
				"auto-deploy plays the plan of %s" % base["id"])
		expect.call(S.has("base." + String(base["id"])), true, "a name for %s" % base["id"])
	var forks: Array = Raid.plan_commands(RaidLog.plan_for(bundle, "twin_forks"))
	var odd: Array = RaidLog.schedule(config, forks, {"aegis_walker": 1, "hornet_gunship": 2}, 100, "east")
	expect.call(odd.map(func(d: Dictionary) -> Array: return [d["tick"], d["unit"], d["lane"]]),
			[[100, "aegis_walker", "west"], [120, "hornet_gunship", "west"], [140, "hornet_gunship", "west"]],
			"what the plan has goes at once, and the rest follows it")
	expect.call(RaidLog.schedule(config, [], {"trooper_squad": 1}, 7, "east"), [{"tick": 7, "unit": "trooper_squad", "lane": "east"}],
			"without a plan, the last lane used")
	var slow := {"breached": true, "seconds": 100, "core_left": 0, "towers": 5, "lost": 6}
	var quick := {"breached": true, "seconds": 90, "core_left": 0, "towers": 4, "lost": 8}
	var near := {"breached": false, "seconds": 180, "core_left": 3, "towers": 9, "lost": 2}
	expect.call(RaidLog.record("a", near, RAID_SAVE), {"best": true, "problem": ""}, "a first result is the best")
	expect.call(RaidLog.record("a", slow, RAID_SAVE)["best"], true, "a breach beats none")
	expect.call(RaidLog.record("a", near, RAID_SAVE)["best"], false, "and stays")
	expect.call(RaidLog.record("a", quick, RAID_SAVE)["best"], true, "a quicker one beats it")
	expect.call(RaidLog.load_best(RAID_SAVE), {"a": quick}, "and is saved")
	for id: String in config.unit_ids():
		for key: String in ["unit." + id, "unit.%s.short" % id]:
			expect.call(S.has(key), true, "text for " + key)
	for outcome: String in ["breached", "repelled", "timed_out"]:
		expect.call(S.has("raid.end." + outcome), true, "text for a raid that's " + outcome)
	var versus: Dictionary = bundle["data"]["raids"]["versus"]
	for id: String in config.unit_ids():
		var beats: Dictionary = Matchups.by_unit(config, id)
		var fears: Dictionary = Matchups.by_unit(config, id, true)
		for other: String in config.unit_ids():
			var mine: String = config.unit(id).unit_class
			var theirs: String = config.unit(other).unit_class
			expect.call((beats[versus[mine][theirs]] as Array).has(other), true, "%s against %s" % [id, other])
			expect.call((fears[versus[theirs][mine]] as Array).has(other), true, "%s facing %s" % [id, other])
	var prep: Control = (load("res://scenes/raid_prep.tscn") as PackedScene).instantiate()
	host.add_child(prep)
	expect.call(prep._attack.disabled, true, "no attack without an army")
	prep._recommend()
	expect.call(prep._attack.disabled, false, "the recommended army can attack")
	prep.queue_free()
	RaidLog.armies.clear()
	RaidLog.chosen = ""
	_remove_save()


## The wall hint comes up when a wall holds a unit. The raid played by touch can't
## promise that moment, so this one steps the raid itself, on fixed ticks.
static func _a_unit_at_a_wall(host: Node, expect: Callable) -> void:
	RaidLog.chosen = "twin_forks"
	var raid: Node = (load("res://scenes/raid.tscn") as PackedScene).instantiate()
	host.add_child(raid)
	raid.set_process(false)
	raid._hints = Hints.new("user://test_wall_hint.json")
	raid._hints.finish(["raid_deploy", "raid_ghost", "raid_garrison"])
	# An opening known to reach the wall: tick -> unit and lane.
	var opening := {0: ["breacher_titan", "west"], 24: ["ghost_infiltrator", "east"], 37: ["bulwark_mech", "east"]}
	while not raid._seen.has("wall") and not raid._ended and raid._battle.tick < 600:
		if opening.has(raid._battle.tick):
			raid._send(opening[raid._battle.tick][0], opening[raid._battle.tick][1])
		raid._step()
	raid._started = true
	raid._update_hud()
	expect.call(raid._seen.has("wall"), true, "a wall holds a unit")
	expect.call(raid._hud.banner(), "raid_wall", "and its hint shows")
	raid.queue_free()
	RaidLog.chosen = ""
	DirAccess.remove_absolute("user://test_wall_hint.json")


## The boss's notice, hint and health bar, in the first stage that has one. Played
## by the stage's own builder on fixed ticks, up to the first boss's end.
static func _a_boss(host: Node, bundle: Dictionary, expect: Callable) -> void:
	var config := SimConfig.new()
	config.load_bundle(bundle)
	var none := PackedInt64Array([1, 0, 0, 0, 0, 0, 5, 10, 0, 0])
	var type: int = config.enemy("hive_carrier").index
	var titan: int = SimConfig.CLASSES.find("titan")
	var two := PackedInt64Array([2, type, titan, 0, 0, 0, 5, 10, 0, 4, 3, type, titan, 0, 0, 0, 10, 10, 4, 4])
	expect.call(BossBar.find(none, config), {}, "no boss among Chimes")
	expect.call(BossBar.find(none + two, config), {"id": "hive_carrier", "count": 2, "health": 0.5, "shield": 0.0}, "the boss furthest along")
	var stage: Dictionary = {}
	var brings: int = -1
	for s: Dictionary in Campaign.stages(bundle):
		for i in s["waves"].size():
			if brings < 0 and not BossBar.in_wave(s["waves"][i]["groups"], config).is_empty():
				stage = s
				brings = i
	expect.call(brings > 0, true, "a stage has a boss after its first wave")
	if brings <= 0:
		return
	var chosen: String = Campaign.chosen
	Campaign.chosen = stage["id"]
	var battle: Node = (load("res://scenes/battle.tscn") as PackedScene).instantiate()
	host.add_child(battle)
	battle.set_process(false)
	battle._hints = Hints.new(HINT_SAVE)
	battle._hints.finish(["pad", "card", "hidden", "air", "call"])
	battle._autoplay = true
	battle._started = true
	var bar: Control = battle._hud._boss_bar
	var sim: RefCounted = battle._battle
	var until := func(over: Callable) -> void:
		while not battle._ended and not over.call():
			battle._step()
		battle._update_hud()
	battle._update_hud()
	expect.call([bar.visible, battle._hud.banner()], [false, ""], "nothing about a boss at the start")
	until.call(func() -> bool: return sim.tick >= sim.wave_starts[brings - 1])
	expect.call([bar.visible, bar._alive, bar._name.text], [true, false, S.t("boss.next", [S.t("enemy.hive_carrier")])], "the notice, a wave ahead")
	expect.call(battle._hud.banner(), "boss", "and the hint")
	expect.call(battle._hud._banner.find_children("*", "Label", true, false)[0].text.contains(S.t("tower.railgun")), true, "which names the Railgun")
	battle._on_hint_closed("boss", false)
	until.call(func() -> bool: return not battle._boss.is_empty())
	expect.call([bar._alive, bar._name.text, bar._count.text], [true, S.t("enemy.hive_carrier"), "100%"], "its name and full health")
	expect.call(battle._hud.banner(), "", "the hint shows once")
	until.call(func() -> bool: return battle._boss.is_empty() or battle._boss["health"] < 0.5)
	expect.call(bar._alive and bar._health < 0.5, true, "the bar follows its health")
	until.call(func() -> bool: return battle._boss.is_empty())
	expect.call(bar.visible, false, "and goes when it does")
	battle.free()
	Campaign.chosen = chosen
	_remove_save()


## The early-call hint. The battle played by touch can't promise a quiet moment, so
## this one makes one: a first wave with every alien already gone.
static func _a_quiet_moment(host: Node, expect: Callable) -> void:
	var chosen: String = Campaign.chosen
	Campaign.chosen = "landfall_01"
	var battle: Node = (load("res://scenes/battle.tscn") as PackedScene).instantiate()
	host.add_child(battle)
	battle.set_process(false)
	battle._hints = Hints.new(HINT_SAVE)
	battle._autoplay = true
	battle._started = true
	while battle._hud.banner() != "call" and battle._battle.tick < battle._battle.wave_starts[1] and not battle._ended:
		battle._step()
		battle._update_hud()
	expect.call(battle._hud.banner(), "call", "the call hint, once the first wave is gone")
	battle.free()
	Campaign.chosen = chosen
	_remove_save()


## The detail button goes round the three settings, in the frame both screens share.
static func _the_pause_menu(host: Node, expect: Callable) -> void:
	var was: Detail.Mode = Detail.mode
	var saved: Variant = FileAccess.get_file_as_string(Detail.SAVE) if FileAccess.file_exists(Detail.SAVE) else null
	Detail.set_mode(Detail.Mode.AUTO)
	var hud := Hud.new()
	host.add_child(hud)
	hud.show_pause()
	var button: Button = hud._overlay.find_child("detail", true, false)
	var seen: Array = [button.text]
	for i in 3:
		button.pressed.emit()
		seen.append(button.text)
	expect.call(seen, ["detail.auto", "detail.high", "detail.low", "detail.auto"].map(func(k: String) -> String: return S.t(k)), "Auto, High, Low, and round")
	hud.free()
	Detail.set_mode(was)
	if saved == null:
		DirAccess.remove_absolute(Detail.SAVE)
	else:
		FileAccess.open(Detail.SAVE, FileAccess.WRITE).store_string(saved)


## The info for a wave with all six kinds of alien still fits a phone's screen.
## Last, because it waits for a frame: that's when containers lay out.
static func _a_crowded_wave(host: Node, config: SimConfig, expect: Callable) -> void:
	var hud := Hud.new()
	host.add_child(hud)
	hud.show_wave_info(config, 12, Array(config.enemy_ids()).map(func(id: String) -> Array: return [id, 9]), Array(config.tower_ids()))
	for i in 3:
		await host.get_tree().process_frame
	var tall: float = hud._info._box.size.y
	expect.call(tall > 400.0 and tall < 1180.0, true, "the info for a wave of all six aliens fits (%d px)" % tall)
	hud.free()


## Low detail comes on when frames stay slow, not for a stall or a bad moment.
static func _low_detail(expect: Callable) -> void:
	var was: Detail.Mode = Detail.mode
	var saved: Variant = FileAccess.get_file_as_string(Detail.SAVE) if FileAccess.file_exists(Detail.SAVE) else null
	Detail.set_mode(Detail.Mode.AUTO)
	for i in 600:
		Detail.count(16.7)
	Detail.count(900.0)
	for i in 90:
		Detail.count(33.3)
	for i in 120:
		Detail.count(16.7)
	expect.call(Detail.low, false, "full detail through a stall and three slow seconds")
	for i in 130:
		Detail.count(33.3)
	expect.call(Detail.low, true, "low detail once frames stay slow")
	Detail.set_mode(Detail.Mode.HIGH)
	expect.call(Detail.low, false, "the player's choice wins")
	Detail.set_mode(was)
	if saved == null:
		DirAccess.remove_absolute(Detail.SAVE)
	else:
		FileAccess.open(Detail.SAVE, FileAccess.WRITE).store_string(saved)


## A Cathedral breaks a step at a time, and the Chimes it lets go don't stay on one spot.
static func _a_cathedral(host: Node, bundle: Dictionary, expect: Callable) -> void:
	var config := SimConfig.new()
	config.load_bundle(bundle)
	var battle := FakeBattle.new()
	var map := MapView.new()
	host.add_child(map)
	map.setup(battle, config, Campaign.stages(bundle)[0], 60.0)
	var titan := {"id": 1, "type_index": config.enemy("hive_carrier").index, "class_index": SimConfig.CLASSES.find("titan"), "x": 4500, "y": 0}
	battle.aliens = [titan]
	var wear: Array = []
	for hp: int in [100, 74, 49, 10]:
		titan.hp = hp
		titan.y += 500
		map.on_tick(0)
		wear.append(map._aliens[1]._titan.wear)
	expect.call(wear, [0, 1, 2, 3], "it breaks as its health falls")
	expect.call(map._aliens[1].rise(), false, "it has risen by the time it is on the map")
	battle.aliens = range(2, 8).map(func(id: int) -> Dictionary:
		return {"id": id, "type_index": config.enemy("swarmer").index, "class_index": SimConfig.CLASSES.find("swarm"), "x": 4500, "y": titan.y})
	battle.happened = PackedInt64Array([MapView.KILL, 1, 1, 4500, titan.y])
	map.on_tick(0)
	expect.call(map.alien_count(), 6, "it's gone, and six Chimes are there")
	var places: Dictionary = {}
	for alien: Node2D in map._aliens.values():
		alien.animate(0.0, 2.0)
		alien.animate(0.0, 2.0)
		places[alien.stray().snapped(Vector2.ONE)] = true
	expect.call(places.size(), 6, "each in a place of its own")
	map.free()


## News about waves replaces older news instead of queueing up behind the battle.
static func _toasts(host: Node, expect: Callable) -> void:
	var hud := Hud.new()
	host.add_child(hud)
	hud.toast("wave 1 held", "wave")
	hud.toast("wave 2 called", "call")
	hud.toast("wave 3 called", "call")
	hud.toast("wave 2 held", "wave")
	expect.call(hud._toast.text, "wave 2 held", "a newer wave's news replaces the one showing")
	hud.toast("not enough credits")
	hud.toast("not enough credits")
	expect.call(hud._toast_queue.map(func(t: Array) -> String: return t[0]), ["wave 3 called", "not enough credits"], "one of each waits")
	hud.free()


## Slows, reveals and marks show where the alien is, and go when the sim says so.
static func _statuses(host: Node, bundle: Dictionary, expect: Callable) -> void:
	var long: Dictionary = bundle.duplicate(true)
	long["data"]["status_effects"]["reveal"]["linger_ms"] = 6000  # longer than any effect today
	var config := SimConfig.new()
	expect.call(config.load_bundle(long), true, "the long reveal loads")
	var stage: Dictionary = Campaign.stages(bundle)[0]
	var battle := FakeBattle.new()
	var map := MapView.new()
	host.add_child(map)
	map.setup(battle, config, stage, 60.0)
	var beacon: int = config.tower("sensor_beacon").index
	battle.towers = [{"id": 1, "type_index": beacon, "level": 1, "col": 4, "row": 1, "range_mt": 3000}]
	var step := func() -> void:
		battle.tick += 1
		map.on_tick(0)
	for i in 2:
		step.call()
	# It spawns on a tick that reads the statuses, already revealed.
	var alien := {"id": 1, "type_index": config.enemy("phaser").index, "class_index": SimConfig.CLASSES.find("cloaked"),
			"x": 4500, "y": 2000, "slow_bp": 0, "revealed": true, "marked": true}
	battle.aliens = [alien]
	step.call()
	var fx: Node2D = map._fx
	expect.call(fx._count, 1, "one ring for the reveal")
	expect.call(Vector2(fx._bits[fx.X], fx._bits[fx.Y]).distance_to(Vector2(270, 120)) < 1.0, true, "and it's where the alien is")
	battle.towers = []
	alien.marked = false
	for i in config.reveal_ticks:
		step.call()
	alien.revealed = false
	for i in 4:
		step.call()
	expect.call(map._aliens[1]._revealed, false, "a reveal ends on screen when it ends in the sim, long after the beacon went")
	# In a crowd too, a reveal shows on the tick it happens.
	battle.towers = [{"id": 2, "type_index": beacon, "level": 1, "col": 4, "row": 1, "range_mt": 3000}]
	battle.aliens = range(10, 290).map(func(id: int) -> Dictionary: return alien.merged({"id": id}, true))
	for i in 3:
		step.call()
	battle.aliens[200].revealed = true
	step.call()
	expect.call(map._aliens[210]._revealed, true, "a reveal in a crowd of 280 shows at once")
	battle.aliens[200].revealed = false
	step.call()
	expect.call(map._aliens[210]._revealed, false, "and ends at once")
	map.free()


## The end screen isn't covered by a hint, and the top bar shows the final lives.
static func _a_lost_battle(host: Node, expect: Callable) -> void:
	var chosen: String = Campaign.chosen
	Campaign.chosen = "landfall_02"
	var battle: Node = (load("res://scenes/battle.tscn") as PackedScene).instantiate()
	host.add_child(battle)
	battle._hints = Hints.new(HINT_SAVE)
	battle._started = true
	var ticks: int = 0
	while not battle._ended and ticks < 10000:
		battle._process(0.05)
		ticks += 1
	expect.call(battle._battle.lives, 0, "nobody defends, so the colony falls")
	expect.call(battle._hud._lives_label.text, "0", "the top bar says so")
	expect.call(battle._hud.banner(), "", "no hint over the end screen")
	battle.free()
	Campaign.chosen = chosen
	_remove_save()


static func _remove_save() -> void:
	for path: String in [SAVE, SAVE + ".new", HINT_SAVE, RAID_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## The map finds what's under a finger, knows whose army is whose, and sees an attack coming.
static func _the_sector_map(host: Node, bundle: Dictionary, expect: Callable) -> void:
	var site := func(id: String, kind: String, x: int, y: int) -> Dictionary:
		return {"id": id, "kind": kind, "x": x, "y": y, "level": 5, "owner": id, "name": id, "known": {}}
	var march := func(id: String, owner_id: String, order: String, from: Array, to: Array, to_site: String) -> Dictionary:
		return {"id": id, "owner": owner_id, "order": order, "from": from, "to": to, "from_site": owner_id, "to_site": to_site,
			"departs": 100, "arrives": 200, "army": {}, "phase": "out"}
	var config := SimConfig.new()
	config.load_bundle(bundle)
	var view := WorldView.new()
	host.add_child(view)
	view.setup(config, {"width": 40, "height": 40, "sites": [
		site.call("home", "home", 20, 20), site.call("r", "rival", 22, 20), site.call("g", "guild", 20, 17)]})
	view.show_marches([march.call("out", "home", "attack", [20, 20], [22, 20], "r"), march.call("help", "g", "reinforce", [20, 17], [20, 20], "home"),
		march.call("raid", "r", "attack", [22, 24], [20, 20], "home"), march.call("else", "r", "attack", [22, 20], [20, 17], "g")], 150)
	expect.call(view.center, Vector2(2050, 2050), "the map opens on your base")
	expect.call(view.incoming, ["raid"], "only the attack on you is an alarm")
	expect.call(view.whose_march(view.find_march("help")), WorldArt.GUILD, "a guildmate's army")
	expect.call(view.where(view.find_march("raid"), 150.0), Vector2(2150, 2250), "halfway there")
	var taps: Array = []
	view.site_tapped.connect(func(id: String) -> void: taps.append(id))
	view.march_tapped.connect(func(id: Variant) -> void: taps.append(id))
	view.ground_tapped.connect(func(tile: Vector2i) -> void: taps.append(tile))
	for spot: Vector2 in [Vector2(2250, 2050), Vector2(2150, 2050), Vector2(1850, 2250)]:
		view.pick_at(view.to_screen(spot))
	expect.call(taps, ["r", "out", Vector2i(18, 22)], "a site, an army on its way and bare ground")
	var ore: Dictionary = site.call("d", "deposit", 21, 25)
	expect.call([WorldArt.whose_site(ore.merged({"owner": ""}, true), view.owners), WorldArt.whose_site(ore.merged({"owner": "r"}, true), view.owners)],
			[WorldArt.NOBODY, WorldArt.RIVAL], "a deposit is free until someone digs there")
	var around := Vector2(100, 300)
	var fixed: Vector2 = view.to_map(around)
	view.set_zoom(0.01, around)
	expect.call(view.zoom, WorldView.ZOOM_MIN, "zooming out stops")
	expect.call(view.to_map(around).distance_to(fixed) < 0.1, true, "zooming keeps what's under the fingers there")
	expect.call(MarchLines.clip(Vector2(-10, 5), Vector2(30, 5), Rect2(0, 0, 10, 10)), PackedVector2Array([Vector2(0, 5), Vector2(10, 5)]), "a line cut to the screen")
	expect.call(MarchLines.clip(Vector2(-10, 50), Vector2(30, 50), Rect2(0, 0, 10, 10)).size(), 0, "a line off the screen")
	view.free()


## The army picker keeps to the supply limit and to who's at home, and remembers the last army.
static func _choosing_an_army(host: Node, bundle: Dictionary, expect: Callable) -> void:
	var config := SimConfig.new()
	config.load_bundle(bundle)
	var hud := WorldHud.new()
	hud.config = config
	host.add_child(hud)
	var troopers: int = config.unit("trooper_squad").supply
	var limit: int = troopers * 5
	hud.army_changed.connect(func(army: Dictionary) -> void:
		hud.show_preview({"seconds": 60, "supply": RaidLog.supply_used(config, army), "supply_limit": limit, "carry": 0, "blocked": ""}, 0, "")
	)
	hud.show_army("attack", "", {"trooper_squad": 9}, {"trooper_squad": 3, "bulwark_mech": 2})
	hud.army_changed.emit({})
	var go: Button = hud.find_child("Send", true, false)
	expect.call(go.disabled, true, "nobody chosen, nobody sent")
	(hud.find_child("last_army", true, false) as Button).pressed.emit()
	expect.call(hud.army, {"trooper_squad": 3}, "the last army, without who isn't there")
	expect.call(go.disabled, false, "ready to go")
	(hud.find_child("fill", true, false) as Button).pressed.emit()
	expect.call(hud.army, {"trooper_squad": 5}, "filled to the limit")
	expect.call((hud.find_child("trooper_squad_more", true, false) as Button).disabled, true, "no more fit")
	(hud.find_child("trooper_squad_less", true, false) as Button).button_down.emit()
	expect.call(hud.army, {"trooper_squad": 4}, "one fewer")
	var facing: Dictionary = Matchups.by_army(config, {"trooper_squad": 1})
	expect.call(facing["strong"].any(func(klass: String) -> bool: return facing["weak"].has(klass)), false, "a class is never both")
	expect.call(facing["strong"].is_empty() or facing["weak"].is_empty(), false, "one kind of unit beats some and loses to some")
	hud.free()


## The map's lens can be turned around and agrees with the 3D camera. On the real world, neighboring chunks of
## land fit, everything stands on ground, and every way the rules lead an army is drawn on ground.
static func _the_region(host: Node, expect: Callable) -> void:
	var lens := Lens.new()
	lens.eye = Vector2(5000, 9000)
	for zoom: float in [0.3, 0.5, 1.1]:
		lens.set_zoom(zoom)
		var off: float = 0.0
		for at: Vector2 in [Vector2(360, 800), Vector2(30, 420), Vector2(700, 1150)]:
			off = maxf(off, lens.to_screen(lens.to_land(at)).distance_to(at))
		expect.call(off < 0.5, true, "the lens and back, at zoom %s" % zoom)
		expect.call(lens.nearness(Vector2(0, 5000)) < 1.0 and lens.nearness(Vector2(0, 9300)) > 1.0, true, "far land is smaller")
		var camera := Camera3D.new()
		lens.aim(camera, Vector2(720, 1280))
		var spot := Vector2(5300, 8600)
		var seen: Vector3 = camera.transform.affine_inverse() * Vector3(spot.x, 0, spot.y)
		var drawn: Vector2 = lens.middle + Vector2(seen.x, -seen.y) * lens.horizon / -seen.z
		expect.call(drawn.distance_to(lens.to_screen(spot)) < 0.5, true, "the 3D camera sees the same, at zoom %s" % zoom)
		camera.free()
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.reset()
	var empire: RefCounted = _new_world()
	var world: Dictionary = empire.world()
	world["regions"] = EmpireRun.rules()["map"]["regions"]
	var view := RegionView.new()
	host.add_child(view)
	view.setup(null, world)
	var form: RefCounted = LandForm.new()
	var known: Dictionary = {}
	const N := 16 + LandForm.BACK + 2
	var apart: float = 0.0
	for at: Vector2i in [Vector2i(14, 24), Vector2i(15, 25), Vector2i(7, 15), Vector2i(12, 14), Vector2i(4, 9), Vector2i(20, 22)]:
		var here: Dictionary = _fields(form, view, at, known)
		var below: Dictionary = _fields(form, view, at + Vector2i(0, 1), known)
		var right: Dictionary = _fields(form, view, at + Vector2i(1, 0), known)
		for i in 17:
			for key: String in ["rim", "mesa", "crown", "peak"]:
				var a: int = LandForm.BACK + i
				apart = maxf(apart, absf(here[key][(LandForm.BACK + 16) * N + a] - below[key][LandForm.BACK * N + a]))
				apart = maxf(apart, absf(here[key][a * N + LandForm.BACK + 16] - right[key][a * N + LandForm.BACK]))
	expect.call(apart < 0.5, true, "neighboring chunks fit (%.1f units apart)" % apart)
	var sunk: Array = []
	var climbed: Array = []
	var detours: int = 0
	var fallen: Array = []
	for i in (world["sites"] as Array).size():
		var site: Dictionary = world["sites"][i]
		if _ground(form, view, view.spot_of(site["id"]), known, "rim") < 20.0 or _ground(form, view, view.spot_of(site["id"]), known, "mesa") > 0.0:
			sunk.append(site["id"])
		var from: Dictionary = world["sites"][(i * 31 + 7) % world["sites"].size()]
		if i % 4 != 0 or from == site:
			continue
		var points := PackedVector2Array()
		for p: Array in Roads.way(empire, [from["x"], from["y"]], [site["x"], site["y"]], []).get("path", []):
			points.append(view.land.plan.spot(Vector2(float(p[0]), float(p[1])) / 1000.0))
		if points.is_empty():
			continue
		points[0] = view.spot_of(from["id"])  # as drawn: nests and packs stand beside a brink, not on it
		points[-1] = view.spot_of(site["id"])
		var straight: PackedVector2Array = view.land.plan.way(points)
		var way: PackedVector2Array = view._detour.around(straight)
		var climbs: int = 0
		for spot: Vector2 in way.slice(3, -3):
			climbs = climbs + 1 if _ground(form, view, spot, known, "mesa") > 60.0 else 0
			if climbs == 3:
				climbed.append([from["id"], site["id"], spot])
				break
		detours += 1 if way != straight else 0
		var over: int = 0
		for spot: Vector2 in way:  # about 40 units apart; a corner may be cut, an abyss never crossed
			over = over + 1 if _ground(form, view, spot, known, "rim") < -45.0 else 0
			if over == 3:
				fallen.append([from["id"], site["id"], spot, "straight on" if straight.has(spot) else "on a detour"])
				break
	expect.call(sunk, [], "everything stands on open ground")
	expect.call(fallen, [], "no army is drawn over an abyss")
	expect.call(climbed.size() * 3 <= detours, true, "armies go around high rock but where it closes a narrow pass: %d detours, but %s" % [detours, climbed])
	# To and from your base they always do
	climbed = []
	for site: Dictionary in world["sites"]:
		var there: Vector2 = view.spot_of(site["id"])
		if site["id"] == "home" or there.distance_to(view.spot_of("home")) > 2600.0 or view.land.plan.crosses(there, view.spot_of("home")):
			continue
		var way: PackedVector2Array = view._detour.around(view.land.roads.between(PackedVector2Array([view.spot_of("home"), there]), view.Places.walls(view.places.sites["home"]), 0.0))
		if Array(way).any(func(spot: Vector2) -> bool: return _ground(form, view, spot, known, "mesa") > 40.0):
			climbed.append(site["id"])
	expect.call(climbed.size() <= 1, true, "nor over rock near your base: %s" % [climbed])
	_roads_that_wind(form, view, known, expect)
	var nests: Array = view.sites.keys().filter(func(id: String) -> bool: return view.sites[id]["kind"] == "nest")
	var brink: Array = nests.filter(func(id: String) -> bool: return view.land.plan.edge_near(view.spot_of(id), 300.0)[1] < 120.0)
	var strayed: Array = nests.filter(func(id: String) -> bool: return view.spot_of(id).distance_to(view.land.plan.spot(Vector2(view.sites[id]["x"], view.sites[id]["y"]))) > view.OFF_EDGE * 1.5)
	expect.call([brink.size() * 20 <= nests.size(), strayed], [true, []], "nests are drawn off the brink but for a few in tight corners, and near where the rules have them (%s)" % [brink])
	# What a finger picks, in the new look
	var taps: Array = []
	view.site_tapped.connect(func(id: String) -> void: taps.append(id))
	view.march_tapped.connect(func(id: Variant) -> void: taps.append(id))
	view.ground_tapped.connect(func(tile: Vector2i) -> void: taps.append(tile))
	var home: Dictionary = view.sites[view.home_id]
	var near: Dictionary = {}
	for site: Dictionary in world["sites"]:
		if site["kind"] == "rival" and (near.is_empty() or view.spot_of(site["id"]).distance_to(view.spot_of("home")) < view.spot_of(near["id"]).distance_to(view.spot_of("home"))):
			near = site
	view.show_marches([{"id": "raid", "owner": near["id"], "order": "attack", "phase": "out", "from": [near["x"], near["y"]], "to": [home["x"], home["y"]], "to_site": "home", "departs": 100, "arrives": 200, "army": {}},
		{"id": "swarm", "owner": "chorus", "order": "attack", "phase": "out", "from": [int(home["x"]) + 9, home["y"]], "to": [home["x"], home["y"]], "to_site": "home", "departs": 0, "arrives": 400, "army": {}},
		{"id": "mine", "owner": "home", "order": "scout", "phase": "out", "from": [home["x"], home["y"]], "to": [int(home["x"]) + 12, home["y"]], "to_site": "", "departs": 0, "arrives": 400, "army": {}},
		{"id": "ambush", "owner": near["id"], "order": "ambush", "phase": "out", "from": [near["x"], near["y"]], "to": [int(home["x"]) + 12, home["y"]], "to_site": "", "to_march": "mine", "departs": 0, "arrives": 380, "army": {}}], 150)
	expect.call(view.incoming, ["raid", "swarm", "ambush"], "a raid and a swarm on their way to you, and an ambush on your scout")
	var raiding: Dictionary = view._armies["raid"]
	expect.call(view.where(view.find_march("raid"), 150.0).distance_to(view.Columns.along(raiding["path"], raiding["far"], raiding["far"][-1] / 2.0)[0]) < 1.0, true, "halfway there")
	for spot: Vector2 in [view.spot_of(near["id"]), view._armies["raid"]["at"], view.spot_of("home")]:
		view.look_at_land(spot, 0.9)
		await host.get_tree().process_frame
		view.pick_at(view.to_screen(spot))
	expect.call(taps, [near["id"], "raid", "home"], "a rival, an army on its way and your base")
	# Pictures of places never cover each other, from close up to far out
	var over: Array = []
	for zoom: float in [1.1, 0.7, 0.52, 0.42, 0.3]:
		for at: String in ["home", near["id"], "war_voice"]:
			view.look_at_land(view.spot_of(at), zoom)
			await host.get_tree().process_frame
			var boxes: Array = []
			for i in view.places.shown.size():
				if view.places.shown[i]["kind"] != "citadel":
					var box: Rect2 = view.places.box(view.places.shown[i])
					box = box.grow(box.size.x * -0.005)
					for k in boxes.size():
						if (boxes[k] as Rect2).intersects(box):
							over.append([zoom, view.places.shown[i]["id"], view.places.shown[k]["id"], box, boxes[k]])
					boxes.append(box)
	expect.call(over, [], "no two places cover each other")
	# Roads and armies go through a gate: what stands closer to the middle is hidden by the rim
	var raid: Dictionary = view._armies["raid"]
	var wide: float = view.Places.walls(view.places.sites["home"])
	expect.call([raid["path"][-1], raid["inside"][1]], [view.spot_of("home"), wide], "a raid ends in the middle of your base")
	expect.call(view.land.forts.GATES.any(func(gate: float) -> bool:
		return (raid["path"][-2] as Vector2).distance_to(view.spot_of("home") + Vector2.from_angle(deg_to_rad(gate)) * wide * view.land.forts.OUTSIDE) < 1.0), true, "and comes in through a gate")
	expect.call([1, 4, 9, 15, 30].map(view.land.forts.stage), [0, 1, 2, 3, 3], "bases grow in stages")
	# The first look: the canyon close ahead and both thrones on the horizon
	view.look_at_land(view.spot_of("home"), RegionView.START)
	await host.get_tree().process_frame
	var torn: PackedVector3Array = view.land.plan.lines(Rect2(view.spot_of("home") + Vector2(-700, -1700), Vector2(1400, 1300)))
	expect.call(torn.is_empty(), false, "torn land right before your base")
	for id: String in ["war_voice", "ward_voice"]:
		expect.call(host.get_viewport().get_visible_rect().encloses(view.places.on_horizon[id]), true, "%s stands whole on the horizon, at %s" % [id, view.places.on_horizon[id]])
	_a_throne_fought_for(view, empire, expect)
	view.look_at_land(view.spot_of("home"), 0.42)
	for i in 3:
		await host.get_tree().process_frame
	var covered: Array = []
	var signs: Array = view.marks._taken.filter(func(box: Rect2) -> bool: return is_equal_approx(box.size.y, view.marks.TALL))  # not the ground kept clear at your base
	for i in signs.size():
		for k in i:
			if (signs[i] as Rect2).intersects(signs[k]):
				covered.append([signs[i], signs[k]])
	expect.call(signs.size() > 5, true, "signs over the places")
	expect.call(covered, [], "no sign covers another")
	await _a_fallen_ship(host, view, empire, expect)
	view.free()
	EmpireRun.close(EMPIRE_SAVE)


## A base with the rare look is a ship in the land, whoever owns it, and everything else about it stays as it was.
static func _a_fallen_ship(host: Node, view: Node, empire: RefCounted, expect: Callable) -> void:
	var Places: GDScript = view.Places
	var map: Dictionary = empire.world()
	var by: Dictionary = {}
	for site: Dictionary in map["sites"]:
		site.erase("look")
		if site["kind"] in ["home", "rival", "guild", "nest"] and not by.has(site["kind"]):
			by[site["kind"]] = site
	view.show_sites(map)
	var plain: Dictionary = {}
	for kind: String in by:
		plain[kind] = Places.width(view.places.sites[by[kind]["id"]])
	expect.call(by.keys().map(func(kind: String) -> String: return view.places.body(view.places.sites[by[kind]["id"]])), by.keys(), "without a word from the rules a base is a crater")
	for look: String in ["fallen_ship", "crater"]:
		for kind: String in by:
			by[kind]["look"] = look
		view.show_sites(map)
		for kind: String in by:
			var site: Dictionary = view.places.sites[by[kind]["id"]]
			var ship: bool = look == "fallen_ship" and kind != "nest"
			expect.call([view.places.body(site) in view.places.Forts.SHIPS, Places.width(site) > plain[kind], Places.walls(site) > plain[kind]], [ship, ship, ship], "%s as %s" % [kind, look])
		if look == "crater":
			continue
		view.look_at_land(view.spot_of("home"), 0.42)
		for i in 3:
			await host.get_tree().process_frame
		var drawn: Dictionary = view.land.forts._many
		expect.call(view.land.forts.SHIPS.keys().all(func(way: String) -> bool: return drawn.has(way)), true, "the models are loaded with the first ship in sight")
		var fight: Vector2 = view.places.beside_ship(view.places.sites["home"])
		var apart: float = fight.distance_to(view.spot_of("home")) / Places.width(view.places.sites["home"])
		expect.call(apart > 0.6 and apart < 0.9, true, "a fight for it shows on the cleared ground beside it, not on the hull")
	# Its furrow keeps off the canyons where one of the two ways to lie allows it, and both ways are seen
	var forts: Node = view.land.forts
	var ways: Dictionary = {}
	for site: Dictionary in map["sites"]:
		if site["kind"] not in ["rival", "guild"]:
			continue
		var at: Vector2 = view.spot_of(site["id"])
		var way: String = forts.lie(at, 598.0, hash(site["id"]))
		ways[way] = int(ways.get(way, 0)) + 1
		var room: Array = forts.SHIPS.keys().map(func(other: String) -> float: return forts._free(at, 598.0, other))
		if forts._free(at, 598.0, way) < minf(60.0, room.max()):
			expect.call(way, "the other way", "the furrow of %s runs into a canyon" % site["id"])
	expect.call(ways.size() == 2 and ways.values().min() * 5 > ways.values().max(), true, "two ships seldom look the same: %s" % ways)
	# The card shows it, in its owner's light
	var scene: Node = load("res://scenes/world.tscn").instantiate()
	host.add_child(scene)
	for whose: String in ["rival", "home"]:
		for look: String in ["fallen_ship", "crater"]:
			by[whose]["look"] = look
			scene._hud.show_site(by[whose], "yours" if whose == "home" else "rival", 3, [], {}, "", EmpireRun.now())
			var picture: Node = scene._hud._card.find_child("Ship", true, false)
			expect.call(picture != null, look == "fallen_ship", "%s's card as %s" % [whose, look])
			if picture != null:
				expect.call(picture.material != null, whose == "rival", "a rival's burns orange, yours blue")
	scene.free()


## Roads bend but never kink, run into each other at a slant, cross no abyss, and are the same for everyone.
static func _roads_that_wind(form: RefCounted, view: Node, known: Dictionary, expect: Callable) -> void:
	var RoadNet: GDScript = view.RoadNet
	var home: Vector2 = view.spot_of("home")
	var again: RefCounted = RoadNet.new(view.land.plan, view._roadside, view._nests)
	var all: Array = []
	var same: bool = true
	for block: Vector2i in RoadNet.blocks(Rect2(home, Vector2.ZERO).grow(4000.0)):
		same = same and view.land.roads.roads_of(block) == again.roads_of(block)
		all.append_array(again.roads_of(block))
	expect.call(all.size() > 8 and same, true, "%d roads near your base, the same ones each time" % all.size())
	var kinks: Array = []
	var square: Array = []
	var fallen: Array = []
	var merges: int = 0
	var under: Array = []
	var met: int = 0
	for one: Array in all:
		var road: PackedVector2Array = one[0]
		for nest: Vector2 in view._nests(Rect2(home, Vector2.ZERO).grow(9000.0)):
			var near: float = INF
			for p: Vector2 in road:
				near = minf(near, p.distance_to(nest))
			met += 1 if near < 260.0 else 0
			if near < 110.0:
				under.append([nest, near])
		var over: int = 0
		for i in range(1, road.size() - 1):
			if absf((road[i] - road[i - 1]).angle_to(road[i + 1] - road[i])) > 1.0 and road[i].distance_to(road[i - 1]) > 24.0 and road[i].distance_to(road[i + 1]) > 24.0:
				kinks.append(road[i])
			over = over + 1 if _ground(form, view, road[i], known, "rim") < -45.0 else 0
			if over == 3:
				fallen.append(road[i])
		if one[2] != RoadNet.End.MERGE:
			continue
		var way: Vector2 = road[-1] - road[-2]
		for other: Array in all:
			for i in other[0].size() - 1:
				if other[0] != road and Geometry2D.get_closest_point_to_segment(road[-1], other[0][i], other[0][i + 1]).distance_to(road[-1]) < 1.0:
					merges += 1
					if absf(way.normalized().dot(((other[0][i + 1] as Vector2) - other[0][i]).normalized())) < 0.75 and other[2] != RoadNet.End.MERGE:
						square.append([road[-1], way])
	expect.call([kinks, fallen, square], [[], [], []], "no kinks, nothing over an abyss, nothing square into another road")
	expect.call(under.size() * 8 <= met, true, "roads pass beside nests, not under them: %s of %d" % [under, met])
	expect.call(merges > 0, true, "and some do run into another (%d)" % merges)


## What the map says and shows of a war: how much of the wall is gone, who rules, and who stands before it.
static func _a_throne_fought_for(view: Node, empire: RefCounted, expect: Callable) -> void:
	var row: Dictionary = empire.thrones()[0]
	expect.call(row["state"], "sealed", "no war yet")
	view.show_thrones([row], 0)
	expect.call([view.marks.notes, view.places.sites["war_voice"]["time"]], [[], "Sealed"], "and the map says so")
	row.merge({"state": "open", "wall": 5000, "wall_max": 10000, "ruler": "g2", "ruler_name": "Cold Meridian", "next_round": 500,
		"sides": [{"guild": "ours", "name": "Vanguard", "supply": 200}, {"guild": "g1", "name": "Order of Glass", "supply": 0}]}, true)
	view.show_thrones([row], 440)
	expect.call(view.places.sites["war_voice"]["time"], "Wall 50%  Next round 1:00", "the wall and the next round")
	expect.call(view.marks.notes.map(func(note: Array) -> String: return note[1]), ["Ruled by Cold Meridian", "Vanguard  200"], "the ruler, and only the lines where someone stands")
	var War: GDScript = view.war.get_script()
	expect.call(range(War.PIECES).filter(func(k: int) -> bool: return War._is_broken(row, k)).size(), War.PIECES / 2, "half the wall lies broken")


static func _fields(form: RefCounted, view: Node, at: Vector2i, known: Dictionary) -> Dictionary:
	if not known.has(at):
		known[at] = form.fields(at, 16, view.land.around(at, 16))
	return known[at]


## How far inside an outline ("rim", "mesa") a spot is, to the nearest corner of the land's cells.
static func _ground(form: RefCounted, view: Node, spot: Vector2, known: Dictionary, outline: String) -> float:
	var at := Vector2i((spot / LandPlan.PIECE).floor())
	var cell := Vector2i(((spot - Vector2(at) * LandPlan.PIECE) / 64.0).round())
	return _fields(form, view, at, known)[outline][(LandForm.BACK + cell.y) * (16 + LandForm.BACK + 2) + LandForm.BACK + cell.x]


## Arrows to many threats on one side stand beside each other, and end somewhere even without room.
## The rest after a break-in, the smaller armies of the first days and the end of an absence's raids are said
## where the player looks, with the time left, and only while they apply.
static func _what_holds_raids_back(host: Node, expect: Callable) -> void:
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.reset()
	var e: RefCounted = _new_world()
	var shell := Shell.new()
	host.add_child(shell)
	var tower: String = ""
	for b: Dictionary in e.buildings():
		tower = str(b["id"]) if str(b["type"]) == "watchtower" else tower
	if tower.is_empty():  # not built yet in a new colony
		tower = "watch"
		e._s["buildings"].append((e._s["buildings"][0] as Dictionary).merged({"id": tower, "type": "watchtower", "level": 1, "slot": 0, "ends": 0}, true))
	var said: Callable = func(id: String) -> String:
		var line: Label = shell._panel.find_child(id, true, false)
		return line.text if line != null and line.visible else ""
	var strip: Callable = func() -> bool: return shell._chances.find_child("Repairs", true, false) != null
	var hour: int = 3600
	var rest: int = int(EmpireRun.rules()["fairness"]["fell_rest_s"])
	e._s["protected_until"] = 0

	# A young base, then a grown one.
	shell.open("building", tower)
	expect.call([str(said.call("RaidSize")).contains("84%"), said.call("Rest")], [true, ""], "a young base is told how big raids are, and nothing of a rest")
	e._s["started"] -= 5 * 86400
	shell.reopen()
	expect.call(str(said.call("RaidSize")).contains("%d%%" % (int(e.status()["raiders_bp"]) / 100)) and int(e.status()["raiders_bp"]) > 8400, true, "days later they are bigger, and it says so")
	e._s["started"] -= 6 * 86400
	shell._panel.tick()
	expect.call(said.call("RaidSize"), "", "and nothing once they come at full size, even on the open sheet")
	shell.close()

	# Rivals broke in: a line on the base, the Watchtower, and no alarm for an army that will turn back.
	shell.refresh()
	expect.call(strip.call(), false, "no rest without a break-in")
	e._s["fell_at"] = e.clock() - hour * 3 / 2  # half an hour off the hour, so that no second passing changes what is said
	var rival: String = str(e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")[0]["id"])
	e._depart(rival, "attack", e._spot("home"), "home", {"aegis_walker": 60})
	var march: Dictionary = e._s["marches"].values().back()
	march["arrives"] = e.clock() + hour
	shell.refresh()
	expect.call([strip.call(), shell.under_attack(), shell._alarm.is_visible_in_tree(), shell.attacks().size()], [true, false, false, 0], "the base says no rival raids it, and an army that turns back is no alarm")
	shell.open("building", tower)
	expect.call(str(said.call("Rest")).contains(" %dh " % ((rest - hour * 3 / 2) / hour)), true, "the Watchtower says for how long")
	shell.open("alarm")
	expect.call([shell._panel.title(), shell._panel.find_child("Answer_shelter", true, false) == null], [S.t("raids.turning.title"), true], "the list says it turns back, with nothing to answer")
	shell.close()
	march["arrives"] = int(e.status()["repairs_until"]) + 60
	shell.refresh()
	expect.call([shell.under_attack(), strip.call()], [true, false], "one that lands after the rest is an alarm, and takes the line's place")
	march["phase"] = "back"
	shell.refresh()
	expect.call(strip.call(), true, "the line is back when it's gone")
	Shell.Raids.wave_off()
	shell.refresh()
	expect.call(strip.call(), false, "and one tap waves it off")
	Shell.Raids.dismissed = 0

	# Back after an absence: what was lost at the base and out there, and what ended it.
	var lost: Callable = func(id: String, at: int, kind: String, won: bool) -> Dictionary:
		return {"id": id, "kind": "battle", "at": at, "attacking": false, "won": won, "site": "home" if kind == "home" else "c1", "site_kind": kind, "place": "", "level": 5, "overrun": false, "integrity": 60, "loot": {"alloy": 500}, "loot_waiting": {},
			"them": {"name": "Ashfall", "site": rival, "level": 5}, "sides": {"you": {}, "them": {}}, "why": [], "strength": {"you": 90, "them": 100}, "honors": 0, "ranks": {}, "no_bed": {}, "speedup_s": 0, "revenge": false, "scouted": false, "invasion": false, "read": 0}
	var kept: Array = e._s["reports"]
	EmpireRun.away_seconds = 8 * hour
	e._s["reports"] = [lost.call("t1", e.clock() - 3 * hour, "camp", false)]
	shell.open("away")
	expect.call([_shows(shell, S.t("away.lost_out")), _shows(shell, S.t("away.raided")), said.call("Ended")], [true, false, ""], "a camp lost is not the base broken into")
	e._s["fell_at"] = e.clock() - hour * 5 / 2
	e._s["reports"].append(lost.call("t2", e._s["fell_at"], "home", false))
	shell.reopen()
	expect.call([_shows(shell, S.t("away.raided")), said.call("Ended"), str(said.call("Rest")).contains(" %dh " % ((rest - hour * 5 / 2) / hour))], [true, S.t("raids.ended"), true], "one break-in ended the raids, and how long the base still rests")
	e._s["fell_at"] = e.clock() - 7 * hour
	e._s["reports"][1]["at"] = e._s["fell_at"]
	shell.reopen()
	expect.call(said.call("Rest"), S.t("raids.again"), "a rest that is over promises nothing")

	# The report of the break-in itself, and of an older one.
	e._s["started"] += 11 * 86400
	shell.open("reports", "t2")
	expect.call([said.call("Rest"), str(said.call("RaidSize")).contains("84%")], ["", true], "an old report says nothing of a rest, and how big raids are still")
	e._s["fell_at"] = e.clock() - hour
	e._s["reports"][1]["at"] = e._s["fell_at"]
	shell.reopen()
	expect.call(said.call("Rest").is_empty(), false, "the report of the break-in does")
	e._s["reports"][1]["won"] = true
	shell.reopen()
	expect.call(said.call("Rest"), "", "but not one that was held")
	e._s["reports"] = kept
	shell.queue_free()
	EmpireRun.reset()
	EmpireRun.close()


static func _shows(under: Node, text: String) -> bool:
	return under.find_children("*", "Label", true, false).any(func(line: Label) -> bool: return line.text == text)


static func _many_threats_at_once(host: Node, expect: Callable) -> void:
	var hud := WorldHud.new()
	host.add_child(hud)
	hud.size = Vector2(720, 1280)
	for count: int in [3, 40]:
		var spots: Array = []
		for i in count:
			spots.append([Vector2.ZERO, Vector2(5000, 600 + i), Color.RED, "danger", ""])
		hud.point_to(spots)
		expect.call(hud._places.size(), count, "%d arrows" % count)
		expect.call(count > 3 or hud._places[0].distance_to(hud._places[1]) > 50.0 and hud._places[1].distance_to(hud._places[2]) > 50.0 and hud._places[0].distance_to(hud._places[2]) > 50.0, true, "a few arrows don't cover each other")
	var below := Vector2(hud.size.x / 2.0 + 4.0, hud.size.y + 600.0)
	hud.point_to([[Vector2.ZERO, below, Color.WHITE, "home", ""], [Vector2.ZERO, below, Color.WHITE, "home", ""]])
	expect.call([hud._places.size(), is_equal_approx(hud._places[0].y, hud._places[1].y)], [2, true], "two arrows the same way stand side by side, not over what you look at")
	hud.free()


## The online world: 600 by 600 tiles and 3,000 bases on the same land. What it keeps is what's near the screen.
static func _a_far_bigger_world(expect: Callable) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 6
	var map: Dictionary = {"width": 600, "height": 600, "land_radius": 290, "canyons": [{"x": 300, "y": 300, "radius": 200}, {"x": 200, "y": 300, "radius": 55}, {"x": 400, "y": 300, "radius": 55}],
		"bridges": [{"x": 300, "y": 500, "owner": ""}, {"x": 200, "y": 245, "owner": ""}], "sites": [{"id": "home", "kind": "home", "x": 300, "y": 540, "level": 1, "owner": "home", "name": ""}]}
	for i in 3000:
		var at: Vector2 = Vector2(300, 300) + Vector2.from_angle(luck.randf() * TAU) * 285.0 * sqrt(luck.randf())
		map["sites"].append({"id": "r%d" % i, "kind": "rival", "x": int(at.x), "y": int(at.y), "level": 5, "owner": "r%d" % i, "name": "x"})
	var view := RegionView.new()
	view.setup(null, map)
	view.land.lens.eye = view.spot_of("home")
	view.land.lens.set_zoom(0.42)
	var near: Dictionary = view.land.around(Vector2i((view.spot_of("home") / LandPlan.PIECE).floor()), 32)
	expect.call((near["lines"] as PackedVector3Array).size() < 200 and (near["busy"] as PackedVector3Array).size() < 1500, true, "a chunk hears only of what's near it")
	expect.call(view.land.roads._blocks.size() < 20 and view.land.plan._chasms.size() < 160, true, "only roads and chasms near the screen are worked out (%d, %d)" % [view.land.roads._blocks.size(), view.land.plan._chasms.size()])
	view.places.see(Rect2(0, 0, 720, 1280))
	expect.call(view.places.shown.size() < 150, true, "and only places in sight are drawn (%d)" % view.places.shown.size())
	view.free()



## The replay ends on the report's numbers and never shows a fallen kind still standing.
static func _a_fight_replayed(host: Node, expect: Callable) -> void:
	var sides: Dictionary = {"you": {"trooper_squad": {"sent": 20, "lost": 7}, "bulwark_mech": {"sent": 1, "lost": 0}},
		"them": {"swarmer": {"sent": 30, "lost": 30}, "hive_carrier": {"sent": 1, "lost": 1}}}
	expect.call(Columns.machines({"trooper_squad": 60, "bulwark_mech": 30, "breacher_titan": 1}, 6, false), [2, 1, 1, 0, 0, 0], "a machine for each kind that marches, the heaviest first")
	expect.call(Columns.machines({"trooper_squad": 16, "breacher_titan": 15}, 5, false, {"trooper_squad": 8, "breacher_titan": 1}), [2, 0, 0, 0, 0], "never more of a kind than there are")
	var walker: int = Columns.ROWS["aegis_walker"]
	expect.call([Columns.frame_of(walker, 0.0), Columns.frame_of(walker, Columns.STEP * Columns.SIZES[walker] * 1.51), Columns.walks], [0, Columns.FRAMES / 2, true], "the walker takes steps, and they follow the ground")
	var scout: int = Columns.ROWS["scout"]
	expect.call([Columns.frame_of(scout, 0.0), Columns.frame_of(scout, Columns.LEAP * Columns.SIZES[scout] * 1.51)], [0, Columns.FRAMES / 2], "so does the scout as it runs")
	expect.call(Columns.sheet().get_size(), Vector2(Columns.CELL * Columns.TURNS * 2, Columns.CELL * (Columns.WALK_ROW + Columns.FRAMES)), "the picture has the walker's steps and the scout's beside them")
	expect.call([Columns.machines({}, 4, false), Columns.machines({"trooper_squad": 9}, 4, true)], [[0], [0, 6, 0, 6]], "carriers for an army nobody has seen, and haulers with whoever gathers")
	expect.call(BattleShow.pictures_of(sides["you"]), {"trooper_squad": 6, "bulwark_mech": 1}, "pictures by numbers, one at least")
	var show := BattleShow.new()
	host.add_child(show)
	show.play({"id": "r1", "attacking": true, "won": true, "sides": sides}, Vector2.RIGHT, WorldArt.CHORUS, ["trooper_squad", "bulwark_mech"])
	expect.call([show.left("you"), show.left("them")], [21, 31], "everyone is there at first")
	var counts: Array = []
	for i in 42:
		show.advance(0.1)
		counts.append(show.left("them"))
	var falling: Array = counts.duplicate()
	falling.sort()
	falling.reverse()
	expect.call(counts, falling, "the count only goes down")
	show.advance(0.1)
	expect.call([show.left("you"), show.left("them"), show.fighting()], [14, 0, false], "it ends on the report")
	expect.call([BattleShow._standing(show._sides[0]).size(), BattleShow._standing(show._sides[1]).size()], [5, 0], "who's left standing")
	show.free()


## From a tap to an army on the road and back, on the real rules.
static func _orders_on_the_map(host: Node, expect: Callable) -> void:
	EmpireRun.close("user://empire_test.json")
	EmpireRun.reset()
	var empire: RefCounted = _new_world()
	expect.call(EmpireRun.problem, "", "the empire starts")
	if empire == null:
		return
	var scene: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	scene.last_army_path = "user://last_army_test.json"
	host.add_child(scene)
	var mine := func() -> Array:
		return empire.marches().filter(func(m: Dictionary) -> bool: return m["owner"] == scene._view.home_id)
	# The nearest free spot to camp on.
	var home: Dictionary = scene._view.sites[scene._view.home_id]
	var tile := Vector2i(int(home["x"]), int(home["y"]))
	for step: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 1)]:
		if empire.preview("camp", [tile.x + step.x, tile.y + step.y], {"aegis_walker": 1})["blocked"] == "":
			tile += step
			break
	scene.open_ground(tile)
	scene.choose_army("camp")
	(scene.find_child("aegis_walker_more", true, false) as Button).button_down.emit()
	(scene.find_child("aegis_walker_more", true, false) as Button).button_up.emit()
	var alone: Array = scene._risks({})
	expect.call(alone.any(func(risk: Array) -> bool: return risk[0].contains("base")), true, "what stays at home is said before they leave")
	(scene.find_child("Send", true, false) as Button).pressed.emit()
	expect.call(mine.call().size(), 1, "the army left")
	expect.call(scene._hud.card_open(), false, "and the card with it")
	expect.call(scene._read_last_army(), {"aegis_walker": 1}, "the last army is kept")
	EmpireRun.skip(int(mine.call()[0]["arrives"]) - EmpireRun.now())
	EmpireRun.tick()
	scene._refresh()
	var camps: Array = scene._view.sites.values().filter(func(site: Dictionary) -> bool: return site["kind"] == "camp" and site["owner"] == scene._view.home_id)
	expect.call(camps.size(), 1, "the camp stands")
	if camps.size() == 1:
		expect.call(scene._view.site_owner(camps[0]["id"]), WorldArt.YOURS, "and it's yours")
		scene.open_site(camps[0]["id"])
		(scene.find_child("recall", true, false) as Button).pressed.emit()
		expect.call(mine.call()[0]["phase"], "back", "called back to base")
	await host.get_tree().process_frame
	scene.free()
	DirAccess.remove_absolute("user://last_army_test.json")
	EmpireRun.reset()
	EmpireRun.close()


## A camp on a bridge that sends a march the long way round is said on the army screen: whose it is and what it costs.
static func _a_camp_in_the_way(host: Node, expect: Callable) -> void:
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.reset()
	var e: RefCounted = _new_world()
	for b: Dictionary in e._s["buildings"]:  # a beginner's marches are so short that a detour takes no longer
		if str(b["type"]) == "command_nexus":
			b["level"] = 6
	var rival: String = str(e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")[0]["id"])
	var guild: String = str(e.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "guild")[0]["id"])
	# Bare ground whose short way leads over one bridge, with a longer way open when that is held.
	var from: Array = e._spot("home")
	var bridges: Array = e.Roads.net(e)["bridges"]
	var goal: Array = []
	var held: int = -1
	var lengths: Array = []
	for i in bridges.size():
		var x: int = bridges[i]["x"]
		var y: int = bridges[i]["y"]
		for step: Vector2i in [Vector2i(0, -5), Vector2i(5, 0), Vector2i(0, 5), Vector2i(-5, 0)]:
			var to: Array = [x + step.x, y + step.y]
			if goal.is_empty() and e._site_at([x, y]) == "" and e.preview("camp", to, {"aegis_walker": 1})["blocked"] == "":
				lengths = [e.Roads.way(e, from, to, [])["length"], e.Roads.way(e, from, to, [i]).get("length", 0)]
				if int(lengths[1]) > int(lengths[0]) + 500:
					goal = to
					held = i
	expect.call(goal.is_empty(), false, "a place with a bridge on the way")
	if goal.is_empty():
		return
	var scene: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	scene.last_army_path = "user://last_army_test.json"
	host.add_child(scene)
	var ask := func(order: String) -> Button:
		scene.close()
		scene._refresh()
		scene.open_ground(Vector2i(int(goal[0]), int(goal[1])))
		scene.choose_army(order)
		scene._hud.set_army({"aegis_walker": 1})
		return scene._hud._detour
	expect.call(ask.call("camp").visible, false, "an open way says nothing")
	var spot: Array = [bridges[held]["x"], bridges[held]["y"]]
	e._s["sites"]["camp_there"] = {"kind": "camp", "x": spot[0], "y": spot[1], "level": 5, "owner": rival, "name": "", "known": {}}
	e._index.site("camp_there")
	var line: Button = ask.call("camp")
	var longer: int = e._travel_s("home", "camp", from, goal, {"aegis_walker": 1}, lengths[1]) - e._travel_s("home", "camp", from, goal, {"aegis_walker": 1}, lengths[0])
	expect.call([line.visible, line.text], [true, S.t("world.detour", [e._site(rival)["name"], maxi(1, roundi(longer / 60.0))])], "who is in the way, and how much longer it takes")
	var looked: Array = scene._detour._key
	scene._refresh()
	scene._hud.set_army({"aegis_walker": 2})
	expect.call(is_same(looked, scene._detour._key), true, "the ways are looked for once, not every second")
	expect.call(scene._detour.find(e, "scout", goal, {}, 60), {}, "nothing stops a scout")
	expect.call(scene._detour.find(e, "attack", "camp_there", {"aegis_walker": 1}, e.preview("attack", "camp_there", {"aegis_walker": 1})["seconds"]), {}, "the camp isn't in the way to itself")
	expect.call(scene._view.paths.bars.size(), 1, "and the bridge is barred on the map")
	line.pressed.emit()
	expect.call([scene._site, scene._order], ["camp_there", ""], "a tap goes to the camp")
	e._s["sites"]["camp_there"]["owner"] = guild
	expect.call(ask.call("camp").visible, false, "a guildmate's camp lets you pass")
	expect.call(scene._view.paths.bars.size(), 0, "and no barrier stands there")
	await host.get_tree().process_frame
	scene.free()
	EmpireRun.reset()
	EmpireRun.close()


## Who becomes an enemy is said before the attack, on their card and on the map; a gate says when its garrison leaves.
static func _enemies_and_garrisons(host: Node, expect: Callable) -> void:
	EmpireRun.close(EMPIRE_SAVE)
	Garrison.dismissed.clear()
	EmpireRun.reset()
	var empire: RefCounted = _new_world()
	for b: Dictionary in empire._s["buildings"]:
		if str(b["type"]) == "command_nexus":
			b["level"] = 6
	empire._s["units"]["bulwark_mech"]["home"] = 60
	empire._s["protected_until"] = 0
	var id: String = str(empire.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")[0]["id"])
	var rival: Dictionary = empire._site(id)
	rival["level"] = 6
	rival["protected_until"] = 0
	var words := func(root: Node) -> String:
		return "\n".join(root.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return not l.is_queued_for_deletion()).map(func(l: Label) -> String: return l.text))
	var scene: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	scene.last_army_path = "user://last_army_test.json"
	host.add_child(scene)
	var supply: int = EmpireRun.rules()["rivals"]["sworn_supply"]
	var hits: int = EmpireRun.rules()["rivals"]["sworn_hits"]
	for hit in hits + 1:
		scene._refresh()
		scene.open_site(id)
		expect.call(scene._hud.find_child("Enemy", true, false) != null, hit > 0, "the card of a rival attacked %d times" % hit)
		expect.call(scene._view.places.sites[id]["foe"], 0 if hit == 0 else 2 if hit >= hits else 1, "and its mark on the map")
		scene.choose_army("attack")
		scene._hud.set_army({"bulwark_mech": 6})
		var said: String = words.call(scene._hud)
		var warned: String = Enemies.warning(empire.preview("attack", id, {"bulwark_mech": 6})["makes_enemy"])[0]
		expect.call(said.contains(warned), true, "said before attack %d" % (hit + 1))
		expect.call(warned.contains(S.t("enemy.sworn_now", [rival["name"], supply])), hit == hits - 1, "the one that makes it sworn says so")
		empire._resent(id, "home", empire.clock())
	scene._refresh()
	scene.open_site(id)
	expect.call(words.call(scene._hud._card).contains("bring %d more supply" % (supply + 1)), true, "the card counts what the extra attack added")

	# After a break-in, an army that will turn back is no alarm on the map and holds nothing up; one that lands after the rest is.
	empire._s["fell_at"] = empire.clock()
	empire._depart(id, "attack", empire._spot("home"), "home", {"aegis_walker": 60})
	var raid: Dictionary = empire._s["marches"].values().back()
	var attacked := func() -> bool: return empire._attack_on_home().get("id", "") == raid["id"]
	for turns: bool in [true, false]:
		raid["arrives"] = int(empire.status()["repairs_until"]) + (-600 if turns else 600)
		scene._refresh()
		scene.open_march(raid["id"])
		var told: String = words.call(scene._hud._card)
		expect.call([scene._view.incoming.has(raid["id"]), told.contains(S.t("raids.turns")), told.contains(S.t("world.march.at_you")), attacked.call()], [not turns, turns, not turns, not turns], "an army that turns back on the map: %s" % turns)
	empire._s["marches"].erase(raid["id"])
	empire._index.march(raid["id"])
	empire._s["fell_at"] = 0
	scene.close()

	# A gate of ours: in a war it stays, else it is said an hour before the end
	var gate: String = empire.Wars.gates(empire, "war_voice")[0]
	empire._site(gate)["units"] = {}
	empire._depart("home", "attack", empire._spot(gate), gate, {"aegis_walker": 1}, "", {"arrives": empire.clock() + 1})
	EmpireRun.skip(3)
	EmpireRun.tick()
	var march: Dictionary = empire._holder(gate)
	expect.call(march.get("owner", ""), "home", "a gate of ours")
	var war: Dictionary = empire.Wars.of(empire, "war_voice")
	var was: Dictionary = war.duplicate(true)
	war["state"] = "announced"
	scene._refresh()
	scene.open_site(gate)
	expect.call(words.call(scene._hud).contains(S.t("garrison.war", [Clock.at(int(march["ends"]), EmpireRun.now())])), true, "in a war it stays")
	war["state"] = was["state"]
	scene.open_site(gate)
	expect.call(words.call(scene._hud).contains(Garrison.words(gate, int(march["ends"]))) and not Garrison.in_war(gate), true, "else it says when it goes")
	expect.call(Garrison.leaving(), [], "no alert a day ahead")
	scene.close()
	march["ends"] = EmpireRun.now() + 1800
	scene._refresh()
	expect.call(str(scene._view.places.sites[gate].get("time", "")).is_empty(), false, "the map counts its last hour")
	scene.free()
	DirAccess.remove_absolute("user://last_army_test.json")
	var shell := Shell.new()
	shell.current = "base"
	host.add_child(shell)
	shell._tell([{"kind": "gate_ending", "site": gate, "name": "", "march": march["id"], "ends": march["ends"]}])
	expect.call(shell._toast_text.text.contains(S.t("garrison.gate")), true, "the last hour is news")
	shell.refresh()
	var strip: Button = shell.find_child("Leaving_" + gate, true, false)
	expect.call(strip != null and strip.is_visible_in_tree(), true, "and an alert")
	if strip != null:
		expect.call(words.call(strip).contains(S.t("garrison.then")), true, "that says what follows")
		(shell.find_child("Skip_" + gate, true, false) as Button).pressed.emit()
		await host.get_tree().process_frame
		expect.call(Garrison.leaving(), [], "gone with one tap")
	shell.queue_free()
	EmpireRun.reset()
	EmpireRun.close()


## The veteran rank where the player needs it: the army screen, the rival's card, before the attack leaves,
## the reports, the moment it goes up and what happened while away. The words agree with the rules.
static func _veterans_on_screen(host: Node, expect: Callable) -> void:
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.reset()
	var empire: RefCounted = _new_world()
	var shell := Shell.new()
	host.add_child(shell)
	var words := func(root: Node) -> String:
		return "\n".join(root.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return not l.is_queued_for_deletion()).map(func(l: Label) -> String: return l.text))
	shell.open("army")
	expect.call(words.call(shell._panel.get_node("Veterans")).contains(S.t("rank.closed", [5])), true, "a young colony is told when ranks open")
	for b: Dictionary in empire._s["buildings"]:
		if str(b["type"]) == "command_nexus":
			b["level"] = 6
	empire._s["units"]["bulwark_mech"]["home"] = 60
	empire._s["veteran"].merge({"rank": 4, "honors": 100}, true)
	shell.open("army")
	var card: Node = shell._panel.get_node("Veterans")
	for line: String in [S.t("rank.title", [4]), S.t("rank.gives", ["8"]), S.t("rank.progress", [100, 180, 5]), S.t("rank.next_win", [50])]:
		expect.call(words.call(card).contains(line), true, "the army screen says: " + line)
	expect.call(absf((card.find_child("RankBar", true, false) as ProgressBar).value - 100.0 / 180.0) < 0.02, true, "and the bar shows it")
	(card.find_child("HowRanksWork", true, false) as Button).pressed.emit()
	expect.call(words.call(shell._panel.get_node("Veterans")).contains(S.t("rank.rule.worthy", [70, 3])), true, "what earns honors, on a tap")

	# The map: the rival's card, then the army about to leave
	var id: String = str(empire.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")[0]["id"])
	var rival: Dictionary = empire._site(id)
	rival["level"] = 6
	rival["units"] = {"aegis_walker": 14}
	empire._s["veteran"]["since"] = EmpireRun.now() - 14 * 86400
	empire._s["protected_until"] = 0
	rival["protected_until"] = 0
	var scene: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	scene.last_army_path = "user://last_army_test.json"
	host.add_child(scene)
	var theirs: int = empire.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["id"]) == id)[0]["rank"]
	expect.call(theirs > 0, true, "rivals have ranks by the second week")
	var against: String = Rank.against(4, theirs)[0]
	scene.open_site(id)
	expect.call(words.call(scene._hud).contains(against), true, "the rival's card compares the ranks")
	scene.choose_army("attack")
	scene._hud.set_army({"bulwark_mech": 6})
	expect.call(words.call(scene._hud).contains(against) and words.call(scene._hud).contains(S.t("rank.no.unseen")), true, "before an attack: the ranks, and that honors need a scout")
	rival["known"] = empire._sight(id)
	scene._refresh()
	var stake := func(army: Dictionary) -> String:
		scene._hud.set_army(army)
		return Rank.stake(empire.preview("attack", id, army), 6)[0]
	expect.call(stake.call({"bulwark_mech": 6}), S.t("rank.stake", [50, 15]), "a worthy rival: what it pays and costs")
	expect.call(words.call(scene._hud).contains(S.t("rank.stake", [50, 15])), true, "on the card")
	var least: int = ceili(empire.supply_limit(6) * 0.2)
	expect.call(stake.call({"aegis_walker": 1}), S.t("rank.no.army", [least]), "too few to count")
	expect.call(Rank.stake(empire.preview("attack", id, {"bulwark_mech": 6}), 2)[0], S.t("rank.no.low", [3]), "too small a colony")
	empire._s["veteran"].merge({"honors": 4, "floor": 4}, true)
	expect.call(stake.call({"bulwark_mech": 6}), S.t("rank.stake", [50, 4]), "never more than it can take")
	empire._s["veteran"].merge({"honors": 170, "floor": 0}, true)
	scene.free()
	DirAccess.remove_absolute("user://last_army_test.json")

	# The fight, its report and the moment
	var known: Dictionary = empire._sight(id)
	rival["units"] = {"aegis_walker": 1}
	expect.call(empire.send("attack", id, {"bulwark_mech": 6}), "", "off to war")
	EmpireRun.skip(int(empire.marches().filter(func(m: Dictionary) -> bool: return m["owner"] == "home")[0]["arrives"]) - EmpireRun.now())
	EmpireRun.tick()
	var fought: Array = empire.reports().filter(func(r: Dictionary) -> bool: return str(r["kind"]) == "battle" and r["attacking"])
	expect.call(fought.is_empty(), false, "the attack leaves a report")
	for change: int in [50, -15, 0]:
		var r: Dictionary = fought[0].duplicate(true)
		r["id"] = "r_test"
		r["honors"] = change
		r["ranks"] = {"you": 4, "them": 7}
		empire._s["reports"].push_front(r)
		shell.open("reports", "r_test")
		empire._s["reports"].pop_front()
		var said: String = words.call(shell._panel)
		expect.call(said.contains(Rank.against(4, 7, true)[0]), true, "the report says whose rank helped")
		expect.call(said.contains(S.t("rank.unpaid") if change == 0 else Rank.earned(change)), true, "and what it did to the honors: %d" % change)
		expect.call(shell._panel.find_child("Honors", true, false) != null, change != 0, "a card only for honors that moved")
	known["rank"] = 7
	empire._s["reports"].push_front({"id": "s_test", "kind": "scout", "at": EmpireRun.now(), "site": id, "site_kind": "rival", "place": "There", "known": known})
	shell.open("reports", "s_test")
	expect.call(words.call(shell._panel).contains(Rank.against(int(empire.veteran()["rank"]), 7)[0]), true, "a scout's report compares the ranks")
	empire._s["reports"].pop_front()
	shell.close()
	while shell._moment != null:
		shell.end_moment()
	shell._moments.clear()
	shell._tell([{"kind": "rank_up", "rank": 5, "bonus_bp": 1000}, {"kind": "rank_up", "rank": 6, "bonus_bp": 1200}])
	shell._next_moment()
	expect.call([shell._moment != null, shell._moments.size()], [true, 0], "two ranks at once are one moment")
	if shell._moment != null:
		expect.call(words.call(shell._moment).contains(S.t("rank.up", [6])), true, "with the rank it ended on")
		expect.call(shell._moment.mouse_filter, Control.MOUSE_FILTER_IGNORE, "and it takes no taps")
		shell.end_moment()
	shell._toasts.clear()
	shell._tell([{"kind": "rank_lost", "rank": 5}])
	await host.get_tree().process_frame
	expect.call(shell._toasts.has(S.t("rank.down", [5])) or shell._toast_text.text == S.t("rank.down", [5]), true, "a lost rank is said")
	var gone: Array = EmpireRun.away_events
	EmpireRun.away_events = [{"kind": "rank_up", "rank": 5, "bonus_bp": 1000}, {"kind": "season_over", "from": 5, "rank": 2}]
	shell.open("away")
	expect.call(words.call(shell._panel).contains(S.t("rank.up", [5])) and words.call(shell._panel).contains(S.t("rank.season_over.text", [5, 2])), true, "and both are told after time away")
	EmpireRun.away_events = gone
	for text: String in [words.call(shell), Rank.words({"kind": "rank_lost", "rank": 0})["title"]]:
		expect.call(text.contains("{") or text.contains("rank."), false, "no words missing")
	shell.queue_free()
	EmpireRun.reset()
	EmpireRun.close()


## Who walks and flies over the painted base stays off the names, all of them shown, on the opening zoom.
static func _names_stay_clear(host: Node, expect: Callable) -> void:
	var names: Dictionary = {}
	for type: String in Plan.TYPES:
		for at: Vector2 in Plan.spots(type):
			var view := BuildingView.new()
			host.add_child(view)
			view.show_building({"id": "n", "type": type, "level": 15})
			var wide: float = ThemeDB.fallback_font.get_string_size(view._tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, BuildingView.NAME_TEXT).x / 0.6
			names[Rect2(at + Vector2(-wide / 2.0, view._tag.position.y), Vector2(wide, 32.0 / 0.6))] = type
			view.queue_free()
	var kit: Dictionary = (load("res://art/base/kit.gd") as GDScript).get_script_constant_map()["CELLS"]
	for id: String in ["pulse_turret", "plasma_torch", "railgun", "ion_disruptor", "flak_battery", "sensor_beacon"]:
		expect.call(kit.has(id), true, "the painted wall has a picture of %s" % id)
	var life: Node2D = (load("res://game/base/life.gd") as GDScript).new()
	var crossed: Dictionary = {}
	for step in 700:
		for t: Array in life.walking(step * 0.5) + life.flying(step * 0.5):
			var cell: Rect2 = kit[t[1]]
			var size := Vector2(t[2], float(t[2]) * cell.size.y / cell.size.x)
			var body := Rect2(t[0] - Vector2(size.x / 2.0, size.y), size)
			for name: Rect2 in names:
				if name.intersects(body):
					crossed["%s over %s near %s" % [t[1], names[name], (t[0] as Vector2).snapped(Vector2(50, 50))]] = true
	life.free()
	expect.call(crossed.keys(), [], "nobody stands on a building's name")


## The ground holds every lot with space around it, and painted pictures drop into a building's slots.
static func _the_ground(host: Node, expect: Callable) -> void:
	var ground := ColonyGround.new()
	host.add_child(ground)
	var lots: Array = []  # [what, where, half its width]
	for type: String in Plan.SPOTS:
		for at: Vector2 in Plan.SPOTS[type]:
			lots.append([type, at, Dress.half(type)])
	for later: String in Plan.LATER:
		lots.append([later, Plan.LATER[later], Dress.half(later)])
	expect.call([Plan.TYPES.size(), Plan.TYPES.all(func(type: String) -> bool: return ResourceLoader.exists("res://art/buildings/%s_15.webp" % type) and Dress.PAINTED.has(type) and S.t("building." + type) != "building." + type)], [Plan.SPOTS.size() + Plan.LATER.size(), true], "every building with a place has a picture, a color and a name")
	expect.call([Look.percent(975, 2), Look.percent(1000, 2), Look.percent(50, 2), Look.percent(1000), Look.percent(150)], ["9.75", "10", "0.5", "10", "1.5"], "percents without needless zeros")
	var opens: Array = Plan.OPENS["west"] + Plan.OPENS["east"]
	expect.call(opens.reduce(func(all: Array, one: Array) -> Array: return all + one, []).all(func(type: String) -> bool: return Plan.LATER.has(type)), true, "only what stands on a side's terrace opens it")
	expect.call([Plan.shut("east", []), Plan.shut("east", [{"type": "simulation_dome"}, {"type": "barracks"}])], [Vector4(1, 1, 1, 1), Vector4(1, 1, 0, 1)], "a terrace lies dark until a building stands there")
	for i in lots.size():
		var on: int = ground.terrace_at(lots[i][1])
		for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			expect.call([on >= 0, ground.terrace_at(lots[i][1] + way * lots[i][2] * 0.8)], [true, on], "%s stands on one terrace" % lots[i][0])
		for j in i:
			var apart: Vector2 = ((lots[i][1] - lots[j][1]) as Vector2).abs()
			expect.call(maxf(apart.x, apart.y) >= lots[i][2] + lots[j][2] + 40.0, true, "open ground between %s and %s" % [lots[i][0], lots[j][0]])
	for b: Array in Plan.BRIDGES:
		expect.call([ground.terrace_at(b[0]) >= 0, ground.terrace_at(b[1]) >= 0, ground.terrace_at(b[0]) != ground.terrace_at(b[1])], [true, true, true], "a bridge joins two terraces: %s" % str(b))
	expect.call(ground.walls().size() >= 4, true, "the wall follows the edges")
	ground.queue_free()
	Plan.swapped = {"ground_nexus": ImageTexture.create_from_image(Image.create_empty(32, 32, false, Image.FORMAT_RGBA8))}
	var painted := ColonyGround.new()
	host.add_child(painted)
	expect.call(painted.get_children().any(func(n: Node) -> bool: return n is Sprite2D and (n as Sprite2D).texture == Plan.swapped["ground_nexus"]), true, "a terrace can have painted ground")
	painted.queue_free()
	var tall := ImageTexture.create_from_image(Image.create_empty(64, 128, false, Image.FORMAT_RGBA8))
	var strip := ImageTexture.create_from_image(Image.create_empty(256, 128, false, Image.FORMAT_RGBA8))
	Plan.swapped = {"warehouse_1": tall, "warehouse_1_light": tall, "warehouse_1_anim": strip}
	var view := BuildingView.new()
	host.add_child(view)
	view.show_building({"id": "w", "type": "warehouse", "level": 1})
	view.show_stock({"alloy": 1.0})
	expect.call([view._body.texture == tall, view._light.visible, view._anim.hframes, view._shadow.visible, view._extras.get_child_count()], [true, true, 4, false, 0], "painted pictures fill the slots; the stand-in's shadow and parts go")
	expect.call(view.top() < Dress.top("warehouse", 0) - 60.0, true, "a taller picture grows upward")
	Plan.swapped = {}
	view.queue_free()


## Every building has a place, the texts cover the rules, and every panel opens on the real empire.
## The energy falls stand behind everything on the base, follow the Reactors' levels, and stand still in low detail.
static func _the_falls(host: Node, expect: Callable) -> void:
	var was: bool = Detail.low
	Detail.hold(false)
	var colony := ColonyView.new()
	host.add_child(colony)
	colony.show_buildings([], {"barracks": {"blocked": ""}, "war_room": {"blocked": "needs"}})
	expect.call([colony._plots.keys(), colony.views.size()], [["barracks", "war_room"], 0], "the base shows only what the rules offer, though every picture is there")
	colony.show_buildings([{"id": "w", "type": "war_room", "level": 10}], {})
	expect.call([colony._plots.size(), colony.views["w"].position], [0, Plan.LATER["war_room"]], "a building of the sides stands on its foundation")
	(colony.views["w"] as Node).free()
	colony.views.erase("w")
	var falls: Node2D = colony.find_child("Falls", true, false)
	expect.call(falls != null, true, "the painted base has its falls")
	if falls == null:
		colony.queue_free()
		Detail.release()
		return
	expect.call(falls.get_parent() == colony.get_child(0) and falls.z_index == 0, true, "they are part of the ground, under buildings, walls and names")
	var how: ShaderMaterial = falls.material
	var seen: Array = []
	for level: int in [0, 1, 5, 10]:
		falls.show_power([{"type": "fusion_reactor", "level": level}, {"type": "fusion_reactor", "level": level}, {"type": "fusion_reactor", "level": level}, {"type": "barracks", "level": 9}])
		seen.append(how.get_shader_parameter("power"))
	expect.call(seen[0] == 0.0 and seen[0] < seen[1] and seen[1] < seen[2] and seen[2] < seen[3] and seen[3] == 1.0, true, "brighter with the Reactors' levels, and no other building's: %s" % [seen])
	expect.call(how.get_shader_parameter("moves"), true, "they fall")
	Detail.hold(true)
	falls.show_power([])
	expect.call(how.get_shader_parameter("moves"), false, "and stand still in low detail")
	var sheet := Rect2(Vector2.ZERO, load("res://art/base/falls.webp").get_size())
	for id: String in falls.At.AT:
		expect.call(sheet.encloses(falls.At.AT[id][1]), true, "%s is on the sheet" % id)
	Detail.release()
	Detail.low = was
	colony.queue_free()


static func _the_base(host: Node, expect: Callable) -> void:
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.reset()
	var empire: RefCounted = _new_world()
	expect.call(EmpireRun.problem, "", "the empire starts")
	for reason: String in Empire.REASONS:
		expect.call(S.has("reason." + reason), true, "words for the refusal " + reason)
	for why: String in Empire.WHYS:
		expect.call(S.has("why." + why), true, "words for the reason " + why)
	for what: Dictionary in empire.buildable():
		var type: String = what["type"]
		expect.call(S.has("building." + type) and S.has("building.%s.about" % type), true, "words for " + type)
		expect.call(Plan.SPOTS.has(type) and (Plan.SPOTS[type] as Array).size() >= int(what["max"]), true, "room for every " + type)
	_the_ground(host, expect)
	_the_falls(host, expect)
	_names_stay_clear(host, expect)
	EmpireRun.close(EMPIRE_SAVE)
	expect.call(EmpireRun.current().buildings(), empire.buildings(), "the base comes back from the save")
	expect.call(Guide.step(), "collect", "the guide starts with collecting")
	EmpireRun.skip(600)
	EmpireRun.tick()
	for step: Array in [["collect", [""]], ["upgrade", ["command_nexus"]], ["train", ["aegis_walker", 2]]]:
		var args: Array = step[1]
		for b: Dictionary in EmpireRun.current().buildings():
			if (step[0] == "collect" and str(b["type"]) == "alloy_extractor") or str(b["type"]) == str(args[0]):
				args = [b["id"]]
		expect.call(EmpireRun.command(step[0], args), "", "the guide's step works: " + str(step[0]))
	expect.call(Guide.step(), "send_scout", "and it moves on by itself")
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.current()
	expect.call(Guide.step(), "send_scout", "also after a restart")
	for broken: Array in [["{\"at\"", "save_damaged"], [JSON.stringify({"at": 1, "empire": {"version": 1}, "did": ["collect"]}), "save_version"]]:
		var file := FileAccess.open(EMPIRE_SAVE, FileAccess.WRITE)
		file.store_string(broken[0])
		file.close()
		EmpireRun.close(EMPIRE_SAVE)
		expect.call([EmpireRun.current() != null, EmpireRun.lost, Guide.step()], [true, broken[1], "collect"], "a new colony, and why: " + str(broken[1]))
		expect.call(FileAccess.get_file_as_string(EMPIRE_SAVE + ".old"), broken[0], "the old save is kept")
		EmpireRun.close(EMPIRE_SAVE)
		EmpireRun.current()
		expect.call(EmpireRun.lost, broken[1], "still to be told after a restart")
		EmpireRun.lost_told()
		EmpireRun.close(EMPIRE_SAVE)
		EmpireRun.current()
		expect.call(EmpireRun.lost, "", "told once")
	EmpireRun.mark_done("guide_closed")
	expect.call(Guide.step(), "", "closed, it stays closed")
	var shell := Shell.new()
	host.add_child(shell)
	for sheet: String in ["army", "reports", "guild", "ranks", "more", "alarm", "away", "lost"]:
		shell.open(sheet)
		expect.call(shell.open_name() == sheet and shell._panel.get_child_count() > 0, true, "the %s sheet opens" % sheet)
	for b: Dictionary in EmpireRun.current().buildings():
		shell.open("building", str(b["id"]))
		expect.call(shell._panel.get_child_count() > 1, true, "%s has something to do" % b["type"])
	for what: Dictionary in EmpireRun.current().buildable():
		shell.open("plot", str(what["type"]))
		expect.call(shell._panel.get_child_count() > 0, true, "the plot of %s opens" % what["type"])
	shell.toast("A word")
	shell._place_toast()
	expect.call(shell._toast.get_global_rect().intersects(shell._sheet.get_global_rect()), false, "a message never covers the open sheet")
	shell.open("thrones", "war_voice")
	shell._sheet.position.y = Shell.TOP
	shell._show_toast("A word")
	shell._place_toast()
	expect.call(shell._toast.position.y + shell._toast.size.y <= Shell.TOP + 6.0, true, "nor the title of one that takes the whole height")
	for text: Label in shell.find_children("*", "Label", true, false):
		if text.get_theme_font_size("font_size") < Shell.Look.MIN_TEXT:
			expect.call(text.text, "", "text at least %d px" % Shell.Look.MIN_TEXT)
	shell.close()
	expect.call(shell.covered(), false, "and closing leaves the base clear")
	shell.queue_free()
	EmpireRun.reset()
	EmpireRun.close()


## A rival comes: the alarm offers only answers that work, and
## the report counts what it cost.
## Marches as the alarm lists them: two who go together are one threat, what lands soon is first,
## the rest by what's at stake, and letting two go lets both go.
static func _threats(expect: Callable, Threats: GDScript) -> void:
	var now: int = EmpireRun.now()
	var row: Callable = func(id: String, more: Dictionary) -> Dictionary:
		var out: Dictionary = {"id": id, "owner": "r1", "order": "attack", "phase": "out", "hostile": true, "to_site": "", "departs": now, "arrives": now + 900, "army": {}, "army_known": false, "load": {}}
		out.merge(more, true)
		return out
	var mine: Dictionary = {"owner": EmpireRun.HOME, "hostile": false, "phase": "busy", "army": {"aegis_walker": 1}}
	var rows: Array = [
		row.call("own_camp", mine.merged({"order": "camp", "to_site": "c1"})),
		row.call("own_team", mine.merged({"order": "gather", "to_site": "d1", "load": {}})),
		row.call("helpers", mine.merged({"order": "reinforce", "to_site": "d1"})),
		row.call("own_way", mine.merged({"order": "attack", "phase": "back"}, true)),
		row.call("a1", {"to_site": "c1", "arrives": now + 60}),
		row.call("b2", {"to_site": "d1", "with": "b1", "owner": "r2", "arrives": now + 930}),
		row.call("b1", {"to_site": "d1", "with": "b2", "at_stake": {"alloy": 9000000}}),
		row.call("m1", {"order": "ambush", "to_march": "own_way"})]
	var all: Array = Threats.of(rows).filter(func(t: Dictionary) -> bool: return t["kind"] != "swarm")
	expect.call(all.map(func(t: Dictionary) -> Array: return [t["id"], t["kind"], t["by"].size(), t["mine"]["id"]]),
			[["a1", "camp", 1, "own_camp"], ["b1", "deposit", 2, "own_team"], ["m1", "march", 1, "own_way"]], "threats, joined and in order")
	if all.size() == 3:
		var offered: Array = Threats.answers(all[2]).map(func(a: Dictionary) -> String: return a["id"])
		expect.call([offered.has("recall"), offered.has("reinforce"), offered.has("let_go")], [false, false, true], "a march on its way home can't be recalled or reinforced")
		Threats.answer("let_go", all[1])
		expect.call([Threats.let_go.has("b1"), Threats.let_go.has("b2")], [true, true], "letting two go lets both go")
	Threats.let_go.clear()


## The ready-made colonies load in this version, leave the player's own alone, and every step of a war has its words.
static func _the_thrones(expect: Callable) -> void:
	var Thrones: GDScript = load("res://game/base/thrones.gd")
	var Moment: GDScript = load("res://game/base/throne_moment.gd")
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.reset()
	_new_world()
	EmpireRun.save()
	var own: Array = [EmpireRun._path, EmpireRun.current().nexus(), EmpireRun.current()._s["started"]]
	for day: int in EmpireRun.TRIALS:
		var works: bool = EmpireRun.try_day(day)
		expect.call(works, true, "day %d loads (else run tools/empire_trials.gd again)" % day)
		if not works:
			continue
		var e: RefCounted = EmpireRun.current()
		expect.call(e.nexus() >= mini(day - 1, 9), true, "day %d is as far as its days" % day)
		expect.call(absi(e.clock() - EmpireRun.now()) < 60, true, "day %d is now" % day)
		var ready: int = 0
		for unit: String in e.troops():
			ready += int(e.troops()[unit]["home"]) * EmpireRun.supply(unit)
		expect.call(ready * 10 >= int(e.status()["army_limit"]) * 8, true, "day %d has an army fit to fight: %d supply" % [day, ready])
	var base: Dictionary = Thrones.of("war_voice")
	for state: String in ["sealed", "quiet", "announced", "open", "between"]:
		for ruler: String in ["", "g1", "ours"]:
			for blocked: String in ["", "not_open", "no_gate", "rules_one"]:
				var t: Dictionary = base.duplicate(true)
				t.merge({"state": state, "ruler": ruler, "ruler_name": "Them", "blocked": blocked, "window": 1}, true)
				var step: Dictionary = Thrones.step(t)
				expect.call(S.has("throne.step." + str(step["key"])) and not str(step["text"]).contains("{"), true, "the step for %s, %s, %s has words: %s" % [state, ruler, blocked, step["text"]])
				expect.call(str(step["do"]).is_empty(), str(step["button"]).is_empty(), "%s: a button only for something to do" % step["key"])
				for line: String in [Thrones.clock(t), Thrones.ruler(t)]:
					expect.call(line.contains("{") or line.begins_with("throne."), false, "words for %s, %s: %s" % [state, ruler, line])
	for e: Dictionary in [
			{"kind": "war_announced", "throne": "war_voice", "opens_at": EmpireRun.now() + 86400, "ruler": "", "name": ""},
			{"kind": "throne_taken", "throne": "war_voice", "by": "ours", "name": "", "from": ""}, {"kind": "throne_taken", "throne": "war_voice", "by": "g1", "name": "Them", "from": "ours"},
			{"kind": "throne_taken", "throne": "war_voice", "by": "g1", "name": "Them", "from": ""},
			{"kind": "war_over", "throne": "war_voice", "ruler": "g1", "name": "Them", "points": 50, "reward": {"glass": 6}, "speedup_s": 600}, {"kind": "war_over", "throne": "war_voice", "ruler": "", "name": "", "points": 0, "reward": {}, "speedup_s": 0}]:
		var said: Dictionary = Moment.words(e)
		expect.call(said.values().any(func(text: String) -> bool: return text.contains("{") or text.begins_with("moment.")), false, "a big moment has its words: %s" % said)
	EmpireRun.end_trial()
	EmpireRun.close(own[0])
	expect.call([EmpireRun._path, EmpireRun.current().nexus(), EmpireRun.current()._s["started"], EmpireRun.trial], own + [0], "the player's own colony is as it was")
	EmpireRun.reset()
	EmpireRun.close()


static func _the_base_at_war(host: Node, expect: Callable) -> void:
	EmpireRun.close(EMPIRE_SAVE)
	EmpireRun.reset()
	var empire: RefCounted = _new_world()
	var shell := Shell.new()
	host.add_child(shell)
	expect.call([shell._alarm.is_visible_in_tree(), shell.under_attack()], [false, false], "no alarm in peace")
	var rival: Dictionary = empire.world()["sites"].filter(func(site: Dictionary) -> bool: return str(site["kind"]) == "rival")[0]
	empire._s["protected_until"] = 0
	empire._depart(str(rival["id"]), "attack", empire._spot("home"), "home", {"aegis_walker": 60})
	expect.call(shell.under_attack(), true, "a rival is on its way")
	shell.refresh()
	expect.call(shell._answers.visible, true, "the answers show with the alarm")
	_threats(expect, Shell.Threats)
	var threat: Dictionary = shell.threats[0]
	for a: Dictionary in Shell.Threats.answers(threat):
		var button: Button = shell._answers.get_node("Answer_" + str(a["id"]))
		expect.call(button.disabled, not str(a["blocked"]).is_empty(), "%s is offered only when it works" % a["id"])
	if not (shell._answers.get_node("Answer_shelter") as Button).disabled:
		shell._alarm_ms = -1000
		shell.answer("shelter", threat["id"])
		expect.call(Shell.Threats._to_shelter(empire).is_empty(), true, "sheltering takes everyone who fits")
	for i in 400:
		if not shell.under_attack():
			break
		EmpireRun.skip(30)
		EmpireRun.tick()
	var hits: Array = empire.reports().filter(func(r: Dictionary) -> bool: return str(r["kind"]) == "battle" and not r["attacking"])
	expect.call(hits.is_empty(), false, "the raid leaves a report")
	if not hits.is_empty():
		shell.open("reports", str(hits[0]["id"]))
		expect.call(shell._panel.find_child("Revenge", true, false) is Button, true, "with a way to strike back")
		expect.call(Reports.headline(hits[0]).contains(str(hits[0]["them"]["name"])), true, "and it names who did it")
	shell.queue_free()
	EmpireRun.reset()
	EmpireRun.close()
