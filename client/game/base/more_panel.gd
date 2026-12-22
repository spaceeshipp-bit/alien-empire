extends "res://game/base/panel.gd"
## Settings, and the way to the developer menu with the phone checks (M0).

const Detail := preload("res://game/detail.gd")
const BuildInfo := preload("res://ui/build_info.gd")


func title() -> String:
	return S.t("more.title")


func build() -> void:
	Detail.start()
	var key: String = ["detail.auto", "detail.high", "detail.low"][Detail.mode]
	add_child(Look.button(S.t("detail.auto_low" if Detail.mode == Detail.Mode.AUTO and Detail.low else key), func() -> void:
		Detail.set_mode((Detail.mode + 1) % Detail.Mode.size() as Detail.Mode)
		rebuild()))
	note(S.t("detail.note"))
	add_child(Look.button(S.t("more.guide"), func() -> void:
		EmpireRun.restart_guide()
		shell.close()
		shell.refresh()))
	add_child(Look.button(S.t("more.stages"), func() -> void: get_tree().change_scene_to_file("res://scenes/stage_select.tscn"), Palette.HIVE))
	var developer: Button = Look.button(S.t("more.developer"), func() -> void: get_tree().change_scene_to_file("res://scenes/boot.tscn"), Palette.MUTED)
	developer.name = "Developer"
	add_child(developer)
	note(S.t("more.developer_hint"))
	note(BuildInfo.label())
