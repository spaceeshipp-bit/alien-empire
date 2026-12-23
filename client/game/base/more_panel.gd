extends "res://game/base/panel.gd"
## Settings, and the way to the developer menu with the phone checks (M0).

const Thrones := preload("res://game/base/thrones.gd")
const Detail := preload("res://game/detail.gd")
const BuildInfo := preload("res://ui/build_info.gd")


func title() -> String:
	return S.t("more.title")


func build() -> void:
	if EmpireRun.trial > 0:
		_trial()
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


## The ready-made colony being tried: the way back first, then ways to get to what's worth seeing.
func _trial() -> void:
	var card: PanelContainer = Look.card(Color(Palette.EYE, 0.10), Color(Palette.EYE, 0.6))
	add_child(card)
	var box: VBoxContainer = Look.column(10)
	card.add_child(box)
	box.add_child(Look.label(S.t("trial.title", [EmpireRun.trial]), 25, Palette.EYE))
	note(S.t("trial.about"), Palette.TEXT, box)
	var back: Button = Look.button(S.t("trial.back"), func() -> void:
		EmpireRun.end_trial()
		get_tree().change_scene_to_file(EmpireRun.BASE_SCENE), Palette.EYE)
	back.name = "EndTrial"
	box.add_child(back)
	var row: HBoxContainer = Look.row(8)
	box.add_child(row)
	for skip: Array in [["trial.quarter", 900], ["dev.hour", 3600]]:
		_skip(skip[0], skip[1], row)
	var war: int = _to_war()
	if war > 0:
		_skip("trial.to_war", war, box)
		note(S.t("trial.to_war_about"), Palette.MUTED, box)


func _skip(what: String, seconds: int, into: Control) -> void:
	var out: Button = Look.button(S.t(what), func() -> void:
		var had: Dictionary = EmpireRun.army()
		var base: Control = shell
		EmpireRun.skip(seconds)
		base.close()
		base.beat()
		if what == "trial.to_war":
			EmpireRun.keep_army(had)
		base.refresh(), Palette.YOU)
	out.name = what.replace(".", "_")
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(out)


## Seconds until the lines form for the next window, or 0 while they stand.
static func _to_war() -> int:
	var soonest: int = 0
	for t: Dictionary in Thrones.all():
		if str(t["state"]) != "open":
			var wait: int = int(t["opens_at"]) - int(Thrones.rules().get("muster_s", 1800)) - EmpireRun.now()
			soonest = wait if wait > 0 and (soonest == 0 or wait < soonest) else soonest
	return soonest
