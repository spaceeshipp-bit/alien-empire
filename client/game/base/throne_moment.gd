extends Control
## The big moments of a war, over everything: announced, a throne taken, over. It stays until it's answered.

const EmpireRun := preload("res://game/empire_run.gd")
const Thrones := preload("res://game/base/thrones.gd")
const Look := preload("res://game/base/look.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

const KINDS := ["war_announced", "throne_taken", "war_over"]
const LOCK_MS := 600

var shell: Control
var kind: String = ""
var _shown_ms: int = 0


## {"title", "text", "more"} for an event, for the moment itself and for what happened while away.
static func words(e: Dictionary) -> Dictionary:
	var throne: String = Thrones.title(str(e["throne"]))
	var t: Dictionary = Thrones.of(str(e["throne"]))
	match str(e["kind"]):
		"war_announced":
			return {"title": S.t("moment.announced", [throne]), "text": S.t("moment.announced.text", [Clock.short(int(e["opens_at"]) - EmpireRun.now()), Clock.at(int(e["opens_at"]), EmpireRun.now())]), "more": S.t("moment.announced.more", [", ".join(Thrones.voice_lines(t))]) if not t.is_empty() else ""}
		"throne_taken":
			if str(e["by"]) == Thrones.OURS:
				return {"title": S.t("moment.won", [throne]), "text": S.t("moment.won.text"), "more": S.t("moment.won.more", [", ".join(Thrones.voice_lines(t))]) if not t.is_empty() else ""}
			if str(e["from"]) == Thrones.OURS:
				return {"title": S.t("moment.lost", [throne]), "text": S.t("moment.lost.text", [str(e["name"])]), "more": S.t("moment.lost.more")}
			return {"title": S.t("moment.taken", [str(e["name"]), throne]), "text": S.t("moment.taken.text"), "more": ""}
	var ruler: String = str(e["ruler"])
	var name_text: String = str(e.get("name", t.get("ruler_name", "")))
	var paid: String = Thrones.spoils_words(e.get("reward", {}), int(e.get("speedup_s", 0)))
	return {"title": S.t("moment.over", [throne]), "text": S.t("moment.over." + ("ours" if ruler == Thrones.OURS else "chorus" if ruler.is_empty() else "theirs"), [name_text]),
		"more": S.t("moment.over.paid", [int(e["points"]), paid]) if not paid.is_empty() else S.t("moment.over.short", [int(e["points"])]) if int(e["points"]) > 0 else S.t("moment.over.none")}


func show_event(e: Dictionary) -> void:
	name = "Moment"
	kind = str(e["kind"])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_shown_ms = Time.get_ticks_msec()
	var id: String = str(e["throne"])
	var color: Color = Thrones.COLORS[id]
	var dark := ColorRect.new()
	dark.color = Color(0.02, 0.03, 0.08)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	var scene: Control = Thrones.scene(id, size.y * 0.62, dark.color)
	scene.set_anchors_preset(Control.PRESET_TOP_WIDE)
	scene.offset_bottom = size.y * 0.62
	add_child(scene)
	var said: Dictionary = words(e)
	var box: VBoxContainer = Look.column(16)
	box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = 36
	box.offset_right = -36
	box.offset_bottom = -60
	box.offset_top = -60
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(box)
	for line: Array in [["title", 50, Color.WHITE], ["text", 27, Palette.TEXT], ["more", 25, Palette.CLAN if str(e.get("by", e.get("ruler", ""))) == Thrones.OURS else color]]:
		if str(said[line[0]]).is_empty():
			continue
		var label: Label = Look.label(said[line[0]], line[1], line[2], true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(label)
	var report: String = str(e.get("report", ""))
	if not report.is_empty():
		_button(box, "MomentReport", S.t("moment.report"), color, func() -> void: shell.open("reports", report))
	_button(box, "MomentThrone", S.t("moment.see"), color if report.is_empty() else Palette.MUTED, func() -> void: shell.open("thrones", id))
	_button(box, "MomentClose", S.t("moment.close"), Palette.MUTED, func() -> void: pass)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.35)


func _button(box: Control, id: String, text: String, color: Color, then: Callable) -> void:
	var out: Button = Look.button(text, func() -> void:
		if locked():
			return
		shell.end_moment()
		then.call(), color)
	out.name = id
	box.add_child(out)


## Just up: a tap meant for what was there before doesn't answer it.
func locked() -> bool:
	return Time.get_ticks_msec() - _shown_ms < LOCK_MS
