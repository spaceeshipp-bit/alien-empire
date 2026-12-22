extends "res://game/hud_base.gd"
## The raid's interface: the clock, the garrison still inside and the Core's
## health along the top; a card for each unit type of your army and the
## auto-deploy button in the sheet. The cards stay in place and only change what
## they show, so nothing moves under a finger that is sending units.

signal unit_picked(unit_id: String)
signal auto_pressed
signal change_army_pressed

const UnitPicture := preload("res://game/unit_picture.gd")
const LOW_SECONDS := 30

var _clock_label: Label
var _garrison_label: Label
var _core_label: Label
var _core_bar: Control
var _core_share: float = 1.0
var _cards: Dictionary = {}  # unit id -> {"card", "count", "style"}
var _auto: Button
var _picked: String = ""


func _ready() -> void:
	super()
	var row: HBoxContainer = _make_bar()
	var times := VBoxContainer.new()
	times.add_theme_constant_override("separation", 0)
	times.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock_label = _label("", 30, Palette.YOU)
	_garrison_label = _label("", 20, Palette.MUTED)
	times.add_child(_clock_label)
	times.add_child(_garrison_label)
	row.add_child(times)
	row.add_child(_make_speed_button())
	var core := VBoxContainer.new()
	core.alignment = BoxContainer.ALIGNMENT_CENTER
	core.add_theme_constant_override("separation", 6)
	_core_label = _label("", 22, Palette.RIVAL)
	core.add_child(_core_label)
	_core_bar = Control.new()
	_core_bar.custom_minimum_size = Vector2(230, 16)
	_core_bar.draw.connect(_draw_core_bar)
	core.add_child(_core_bar)
	row.add_child(core)


func _draw_core_bar() -> void:
	var whole := Rect2(Vector2.ZERO, _core_bar.size)
	_core_bar.draw_rect(whole, Color(0, 0, 0, 0.6))
	_core_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(whole.size.x * _core_share, whole.size.y)), Palette.RIVAL.lerp(Palette.DANGER, 1.0 - _core_share))
	_core_bar.draw_rect(whole, Color(Palette.RIVAL, 0.9), false, 2.0)


## seconds left, whether the clock runs yet, the garrison still inside, and the Core's health.
func set_status(seconds: int, running: bool, garrison_inside: int, core_share: float) -> void:
	_clock_label.text = S.t("raid.clock", [seconds / 60, "%02d" % (seconds % 60)])
	_clock_label.add_theme_color_override("font_color", Palette.DANGER if running and seconds <= LOW_SECONDS else Palette.YOU)
	_garrison_label.text = S.t("raid.garrison_inside", [garrison_inside]) if running else S.t("raid.clock_waits")
	_core_label.text = S.t("raid.core", [ceili(core_share * 100.0)])
	if not is_equal_approx(core_share, _core_share):
		_core_share = core_share
		_core_bar.queue_redraw()


## A card for each unit type in the army: army is {unit id: count}.
func show_army(army: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_cards.clear()
	for id: String in army:
		row.add_child(_unit_card(id, 17 if army.size() <= 4 else 14))
	_auto = _button(S.t("raid.auto"), func() -> void: auto_pressed.emit(), Palette.EYE)
	_auto.custom_minimum_size = Vector2(104, 0)
	_auto.add_theme_font_size_override("font_size", 22)
	row.add_child(_auto)
	_set_sheet(row)
	set_army(army)


func _unit_card(id: String, name_size: int) -> Button:
	var card := Button.new()
	card.name = id
	card.custom_minimum_size = Vector2(0, 150)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := _panel_style(Color(Palette.PANEL_2, 0.95), 16)
	style.set_border_width_all(2)
	style.border_color = Color(Palette.YOU, 0.45)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		card.add_theme_stylebox_override(state, style)
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var hold: Node = LongPress.attach(card, func() -> void: unit_info_pressed.emit(id))
	card.pressed.connect(func() -> void:
		if not hold.swallowed():
			unit_picked.emit(id)
	)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	card.add_child(column)
	column.add_child(UnitPicture.make(id, 74))
	var name_label := _label(S.t("unit.%s.short" % id), name_size)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name_label)
	var count := _label("", 24, Palette.EYE)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(count)
	_cards[id] = {"card": card, "count": count, "style": style}
	return card


## How many of each are left to send. A type that has run out dims; it stays picked if it was.
func set_army(left: Dictionary) -> void:
	_auto.disabled = left.values().all(func(n: int) -> bool: return n <= 0)
	for id: String in _cards:
		var n: int = int(left.get(id, 0))
		(_cards[id]["count"] as Label).text = S.t("raid.count", [n])
		(_cards[id]["card"] as Button).modulate = Color.WHITE if n > 0 else Color(1, 1, 1, 0.4)


func set_picked(id: String) -> void:
	_picked = id
	for other: String in _cards:
		var style: StyleBoxFlat = _cards[other]["style"]
		style.border_color = Palette.EYE if other == id else Color(Palette.YOU, 0.45)
		style.set_border_width_all(4 if other == id else 2)


func set_auto(on: bool) -> void:
	if _auto != null:
		_auto.text = S.t("raid.auto_on") if on else S.t("raid.auto")


## result: {"outcome", "seconds", "core_left", "towers", "towers_all", "garrison",
## "lost" and "killers" as raid_view.gd counts them, "army" (all units), "best"}.
func show_result(result: Dictionary) -> void:
	var breached: bool = result["outcome"] == "breached"
	var lost: int = 0
	for id: String in result["lost"]:
		lost += int(result["lost"][id])
	var lines := PackedStringArray()
	if result["best"] and (breached or int(result["core_left"]) < 100):
		lines.append(S.t("raid.end.best"))
	lines.append(S.t("raid.end.time", [int(result["seconds"]) / 60, "%02d" % (int(result["seconds"]) % 60)]) if breached
			else S.t("raid.end.core", [result["core_left"]]))
	lines.append(S.t("raid.end.towers", [result["towers"], result["towers_all"], result["garrison"]]))
	lines.append(S.t("raid.end.lost", [lost, result["army"]]))
	_show_overlay(S.t("raid.end." + String(result["outcome"])), "\n".join(lines), [
		[S.t("raid.again"), func() -> void: restart_pressed.emit()],
		[S.t("raid.change_army"), func() -> void: change_army_pressed.emit()],
		[S.t("end.stages"), func() -> void: quit_pressed.emit()],
	], Palette.YOU if breached else Palette.DANGER, END_LOCK_MS, _losses(result) if lost > 0 else null)


func show_problem(problem: String) -> void:
	_show_overlay(S.t("raid.title"), problem, [[S.t("end.stages"), func() -> void: quit_pressed.emit()]], Palette.DANGER, END_LOCK_MS)


## What was lost, as pictures, and what did it, the worst first.
func _losses(result: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var units := HBoxContainer.new()
	units.alignment = BoxContainer.ALIGNMENT_CENTER
	units.add_theme_constant_override("separation", 14)
	for id: String in result["lost"]:
		units.add_child(UnitPicture.make(id, 56))
		units.add_child(_label("×%d" % int(result["lost"][id]), 24))
	box.add_child(units)
	var killers: Dictionary = result["killers"]
	var keys: Array = killers.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		return killers[a] > killers[b] or (killers[a] == killers[b] and a < b))
	var names: Array = keys.slice(0, 4).map(func(key: String) -> String: return S.t("raid.end.killer", [S.t(key), killers[key]]))
	var line := _label(S.t("raid.end.killers", [", ".join(names)]), 22, Palette.RIVAL)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)
	return box
