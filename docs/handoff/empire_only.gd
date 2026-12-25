extends SceneTree
var n: int = 0
var bad: int = 0
func _init() -> void:
	load("res://empire/empire_tests.gd").run(func(got: Variant, want: Variant, what: String = "") -> void:
		n += 1
		if typeof(got) != typeof(want) or got != want:
			bad += 1
			print("FAIL: %s\n   got  %s\n   want %s" % [what, str(got).left(600), str(want).left(600)]))
	print("CHECKS %d FAILED %d" % [n, bad])
	quit(1 if bad else 0)
