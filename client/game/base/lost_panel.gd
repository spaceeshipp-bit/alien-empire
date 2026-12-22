extends "res://game/base/panel.gd"
## The colony saved on this phone couldn't be opened, so a new one has started.
## Says so, and why, until the player has read it.


func title() -> String:
	return S.t("lost.title")


func build() -> void:
	note(S.t("lost.save_version" if EmpireRun.lost == "save_version" else "lost.save_damaged"), Palette.TEXT)
	note(S.t("lost.new"), Palette.TEXT)
	note(S.t("lost.kept"))
	var ok: Button = Look.button(S.t("lost.ok"), func() -> void: shell.close())
	ok.name = "StartAgain"
	add_child(ok)
	EmpireRun.lost_told()
