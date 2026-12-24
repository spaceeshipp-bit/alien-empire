extends VBoxContainer
## The body of a sheet the shell opens. A panel builds itself from the empire's
## state in build(), and is built again when something happened; in between, only
## what it registered with live() changes, so a button never moves from under a finger.

const EmpireRun := preload("res://game/empire_run.gd")
const Look := preload("res://game/base/look.gd")
const Clock := preload("res://game/base/clock.gd")
const Plan := preload("res://game/base/plan.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")
const UnitPortrait := preload("res://game/unit_portrait.gd")

var shell: Control  # game/base/shell.gd
var arg: String = ""

var _live: Array = []


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)


func title() -> String:
	return ""


## Whether it takes the whole height instead of leaving a strip of what is behind.
func tall() -> bool:
	return false


## Adds the panel's content. Overridden.
func build() -> void:
	pass


func rebuild() -> void:
	_live.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	build()
	tick()


## Calls update once a second while the panel is open.
func live(update: Callable) -> void:
	_live.append(update)


func tick() -> void:
	for update: Callable in _live:
		update.call()


func empire() -> RefCounted:
	return EmpireRun.current()


## Sends a command and says why if it was refused. Returns whether it went through.
func order(what: String, args: Array = [], done: String = "") -> bool:
	return shell.send(what, args, done)


func heading(text: String) -> void:
	add_child(Look.label(text, 24, Palette.YOU))


func note(text: String, color: Color = Palette.MUTED, into: Control = null) -> Label:
	var out: Label = Look.label(text, 20, color, true)
	(into if into != null else self).add_child(out)
	return out


## A note that keeps saying what words() does, and goes when that is "".
func _said(id: String, words: Callable, color: Color, into: Control = null) -> void:
	if str(words.call()).is_empty():
		return
	var line: Label = note("", color, into)
	line.name = id
	live(func() -> void:
		line.text = words.call()
		line.visible = not line.text.is_empty())


## Speed-ups won in fights, spent on work that is running. Shown only when there are any.
func hurry(what: String, id: String, ends: int, into: Control) -> void:
	var held: int = int(empire().speedups()["seconds"])
	if held <= 0:
		return
	var use: int = clampi(ends - EmpireRun.now(), 1, held)
	var button: Button = Look.button(S.t("speed.button", [Clock.short(use), Clock.short(held)]), func() -> void:
		order("speed_up", [what, id, maxi(1, ends - EmpireRun.now())], S.t("speed.done")), Palette.EYE)
	button.name = "SpeedUp"
	into.add_child(button)


## A line with a progress bar: "3m 20s left, done at 14:05".
func progress(ends: int, whole: int, color: Color = Palette.HEAT, into: Control = null) -> void:
	var box: VBoxContainer = Look.column(6)
	var text: Label = Look.label("", 21, Palette.TEXT)
	var bar: ProgressBar = Look.bar(color)
	box.add_child(text)
	box.add_child(bar)
	(into if into != null else self).add_child(box)
	live(func() -> void:
		var now: int = EmpireRun.now()
		text.text = Clock.left(ends, now)
		bar.value = clampf(1.0 - float(ends - now) / maxf(1.0, whole), 0.0, 1.0))
