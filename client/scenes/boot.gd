extends Control
## The developer menu, behind the base's settings: M0's checks for a phone, and shortcuts for testing. Started with the user argument
## --run-tests-and-quit (desktop CI), it runs the sim tests, checks that the
## Plugin Lab builds, runs the client's own tests, prints the report and exits with 0 only if all passed.
## Nothing here needs the sim library (SimLibrary), so the Plugin Lab opens
## even on a phone where it failed to load.

const Ui := preload("res://ui/ui_kit.gd")
const SimLibrary := preload("res://ui/sim_library.gd")
const BuildInfo := preload("res://ui/build_info.gd")
const EmpireRun := preload("res://game/empire_run.gd")
const Strings := preload("res://game/strings.gd")


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--run-tests-and-quit"):
		var sim_ok: bool = _run_sim_tests()
		var lab_ok: bool = _plugin_lab_builds()
		var client_ok: bool = await _client_tests()
		get_tree().quit(0 if sim_ok and lab_ok and client_ok else 1)
		return
	var column: VBoxContainer = Ui.screen(self, Strings.t("more.developer"))
	column.add_child(Ui.label("M2 test build · %s · %s · Godot %s" % [
		BuildInfo.label(), SimLibrary.label(), Engine.get_version_info()["string"],
	], 22, Ui.MUTED))
	column.add_child(Ui.button(Strings.t("dev.back"), func() -> void:
		get_tree().change_scene_to_file(EmpireRun.BASE_SCENE)
	))
	column.add_child(Ui.button("Performance test", func() -> void:
		get_tree().change_scene_to_file("res://scenes/perf.tscn")
	))
	var looks: Array = [["Map", "res://scenes/world.gd", EmpireRun.WORLD_SCENE], ["Base", "res://game/base/plan.gd", EmpireRun.BASE_SCENE]]
	for place: Array in looks:  # the old look stays until a phone has proved the new one
		var row := HBoxContainer.new()
		for old: bool in [false, true]:
			var button: Button = Ui.button("%s, %s look" % [place[0], "old" if old else "new"], func() -> void:
				(load(place[1]) as GDScript).set("old_look", old)
				get_tree().change_scene_to_file(place[2])
			)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)
		column.add_child(row)
	column.add_child(Ui.button("Sim tests", func() -> void:
		get_tree().change_scene_to_file("res://scenes/sim_tests.tscn")
	))
	column.add_child(Ui.button("Plugin Lab", func() -> void:
		get_tree().change_scene_to_file("res://scenes/plugin_lab.tscn")
	))
	column.add_child(Ui.label(
		"Sim tests replay fixed battles and compare their hashes with the ones recorded on desktop. "
		+ "Plugin Lab tries billing, ads, push, sign-in and Play Integrity on this phone.",
		22, Ui.MUTED))
	for day: int in EmpireRun.TRIALS:
		var start: Button = Ui.button(Strings.t("dev.try", [day]), func() -> void:
			if EmpireRun.try_day(day):
				get_tree().change_scene_to_file(EmpireRun.BASE_SCENE))
		start.name = "Try_%d" % day
		column.add_child(start)
	column.add_child(Ui.label(Strings.t("dev.try_about"), 22, Ui.MUTED))
	if EmpireRun.trial > 0:
		column.add_child(Ui.button(Strings.t("trial.back"), func() -> void:
			EmpireRun.end_trial()
			get_tree().change_scene_to_file(EmpireRun.BASE_SCENE)))
	for skip: Array in [["dev.hour", 3600], ["dev.day", 86400]]:
		column.add_child(Ui.button(Strings.t(skip[0]), func() -> void:
			EmpireRun.skip(skip[1])
			EmpireRun.tick()
			get_tree().change_scene_to_file(EmpireRun.BASE_SCENE)
		))
	var reset: Button = Ui.button(Strings.t("dev.reset"), func() -> void: pass)
	reset.pressed.connect(func() -> void:  # asks once more, on the button itself
		if reset.text == Strings.t("dev.reset"):
			reset.text = Strings.t("dev.reset_sure")
			return
		EmpireRun.reset()
		get_tree().change_scene_to_file(EmpireRun.BASE_SCENE)
	)
	if EmpireRun.trial == 0:  # a trial has nothing to start over
		column.add_child(reset)


## Desktop CI only: the sim's unit tests and golden battles, printed as a report.
func _run_sim_tests() -> bool:
	if not SimLibrary.loaded():
		printerr(SimLibrary.NOT_LOADED)
		print("RESULT: FAIL")
		return false
	var report_script: Variant = SimLibrary.report_script()
	if report_script == null:
		printerr(SimLibrary.not_compiled_message())
		print("RESULT: FAIL")
		return false
	var report: Dictionary = report_script.run()
	print(report_script.as_text(report))
	return report["ok"]


## Desktop CI only: the stage save and unlocks, the stage select and the tower sheet.
func _client_tests() -> bool:
	var script: GDScript = load("res://ui/client_tests.gd")
	if script == null or not script.can_instantiate():
		printerr("client tests: res://ui/client_tests.gd or something it uses doesn't compile")
		return false
	var errors: Logger = preload("res://ui/script_errors.gd").new()
	OS.add_logger(errors)
	var failures: PackedStringArray = await script.run(self)
	OS.remove_logger(errors)
	if errors.get("count") > 0:
		failures.append("%d script errors: what came after each was skipped" % errors.get("count"))
	for failure: String in failures:
		printerr("client tests: " + failure)
	print("Client tests: %s" % ("PASS" if failures.is_empty() else "FAIL, %d problem(s)" % failures.size()))
	return failures.is_empty()


## Desktop CI only: the Plugin Lab and every check in it must compile and build
## its card, so a script error in a check fails CI instead of the phone run.
func _plugin_lab_builds() -> bool:
	var lab_script: GDScript = load("res://scenes/plugin_lab.gd")
	if lab_script == null or not lab_script.can_instantiate():
		printerr("Plugin Lab: res://scenes/plugin_lab.gd or one of its checks doesn't compile")
		return false
	var lab: Node = (load("res://scenes/plugin_lab.tscn") as PackedScene).instantiate()
	add_child(lab)
	var checks: int = 0
	for child in lab.get_children():
		if child.has_method("availability"):
			checks += 1
	lab.queue_free()
	var expected: int = lab_script.get_script_constant_map()["CHECKS"].size()
	print("Plugin Lab: %d of %d checks built" % [checks, expected])
	return checks == expected
