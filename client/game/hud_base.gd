extends Control
## What every battle screen's interface shares, in PvE (game/hud.gd) and raids
## (game/raid_hud.gd): the look of its buttons and labels, the top bar's pause and
## speed, the bottom sheet, toasts, first-play hints, the info panel, and the
## pause and end screens. It only shows what its controller hands it and reports
## taps as signals.

signal pause_pressed
signal speed_pressed
signal resume_pressed
signal restart_pressed
signal quit_pressed
## A long press on something that stands for a tower, or for a raid unit.
signal tower_info_pressed(tower_id: String)
signal unit_info_pressed(unit_id: String)
## The hint banner was dismissed; all when the player wants no more of them.
signal hint_closed(id: String, all: bool)

const Palette := preload("res://art/palette.gd")
const Art := preload("res://game/art.gd")
const S := preload("res://game/strings.gd")
const LongPress := preload("res://game/long_press.gd")
const InfoPanel := preload("res://game/info_panel.gd")
const Detail := preload("res://game/detail.gd")

const TOP_HEIGHT := 92.0
const SHEET_HEIGHT := 178.0
## How long the end screen's buttons stay off: it opens by itself, under whatever
## the player was tapping.
const END_LOCK_MS := 600
const TOAST_SECONDS := 1.6
## The hint banner sits just above the sheet, over the Core, where there are no pads.
const BANNER_HEIGHT := 112.0

var _sheet: PanelContainer
var _sheet_body: Control
var _toast: Label
var _toast_t: float = 0.0
## Toasts wait their turn instead of replacing one another.
var _toast_queue: Array = []  # [text, topic]
var _toast_topic: String = ""
var _overlay: Control
var _info: InfoPanel
var _banner: PanelContainer
var _banner_key: String = ""
var _speed_button: Button
## How much higher than just above the sheet the hint banner sits.
var banner_lift: float = 0.0
## Room it leaves at the right for a button that is there.
var banner_right: float = 12.0


func _ready() -> void:
	# Under a CanvasLayer the anchors alone leave this control 0 x 0 (seen on
	# Godot 4.7.2), so it takes the viewport's size itself and follows it.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	get_viewport().size_changed.connect(_fit)
	_sheet = PanelContainer.new()
	_sheet.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_sheet.custom_minimum_size = Vector2(0, SHEET_HEIGHT)
	_sheet.offset_top = -SHEET_HEIGHT
	var style := _panel_style(Color(Palette.PANEL, 0.96), 0)
	style.border_color = Color(Palette.YOU, 0.35)
	style.border_width_top = 2
	_sheet.add_theme_stylebox_override("panel", style)
	add_child(_sheet)
	_toast = _label("", 26)
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position = Vector2(-300, -SHEET_HEIGHT - 70)
	_toast.size = Vector2(600, 40)
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)


func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t / 0.3, 0.0, 1.0)
	elif not _toast_queue.is_empty():
		var next: Array = _toast_queue.pop_front()
		_toast.text = next[0]
		_toast_topic = next[1]
		_toast_t = TOAST_SECONDS


## The bar across the top, with its pause button. Returns the row to put the rest in.
func _make_bar() -> HBoxContainer:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, TOP_HEIGHT)
	bar.add_theme_stylebox_override("panel", _panel_style(Color(Palette.GROUND, 0.92)))
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	bar.add_child(row)
	var pause := _button("II", func() -> void: pause_pressed.emit())
	pause.custom_minimum_size = Vector2(72, 64)
	row.add_child(pause)
	return row


func _make_speed_button() -> Button:
	_speed_button = _button(S.t("hud.speed", [1]), func() -> void: speed_pressed.emit())
	_speed_button.custom_minimum_size = Vector2(72, 64)
	return _speed_button


func set_speed(speed: int) -> void:
	_speed_button.text = S.t("hud.speed", [speed])


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _panel_style(color: Color, radius: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


func _label(text: String, size: int, color: Color = Palette.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, on_press: Callable, accent: Color = Palette.YOU) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 72)
	button.add_theme_font_size_override("font_size", 26)
	var normal := _panel_style(Color(accent, 0.18), 14)
	normal.border_color = Color(accent, 0.8)
	normal.border_width_left = 2
	normal.border_width_right = 2
	normal.border_width_top = 2
	normal.border_width_bottom = 2
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(accent, 0.4)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(Palette.PANEL, 0.6)
	disabled.border_color = Color(Palette.MUTED, 0.3)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", Palette.TEXT)
	button.add_theme_color_override("font_disabled_color", Color(Palette.MUTED, 0.6))
	button.pressed.connect(on_press)
	return button


## Less padding, so a button can be 48 px tall and the tower sheet keeps to SHEET_HEIGHT.
func _compact(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		button.add_theme_stylebox_override(state, style)


func _set_sheet(body: Control) -> void:
	if _sheet_body != null:
		_sheet_body.queue_free()
	_sheet_body = body
	_sheet.add_child(body)


## Shows a short message. One already showing finishes first; a repeat of a
## message that's showing or waiting is dropped, and at most three wait. Messages
## with the same topic are news about one thing: a newer one takes the older
## one's place, so when the battle runs ahead the player reads what's true now.
func toast(text: String, topic: String = "") -> void:
	if _toast_t <= 0.0 or (not topic.is_empty() and topic == _toast_topic):
		_toast.text = text
		_toast_topic = topic
		_toast_t = TOAST_SECONDS
		return
	if text == _toast.text:
		return
	for waiting: Array in _toast_queue:
		if waiting[0] == text or (not topic.is_empty() and waiting[1] == topic):
			waiting[0] = text
			return
	if _toast_queue.size() < 3:
		_toast_queue.append([text, topic])


## True while a panel is open that the battle waits for.
func modal_open() -> bool:
	return _info != null


func show_tower_info(config: RefCounted, tower_id: String) -> void:
	_open_info().show_tower(config, tower_id)


func show_unit_info(config: RefCounted, unit_id: String, tower_ids: Array) -> void:
	_open_info().show_unit(config, unit_id, tower_ids)


func _open_info() -> InfoPanel:
	close_info()
	_info = InfoPanel.new()
	_info.closed.connect(close_info)
	add_child(_info)
	return _info


func close_info() -> void:
	if _info != null:
		_info.queue_free()
		_info = null


## The hint showing, or "".
func banner() -> String:
	return _banner_key


## A one-time hint above the sheet ("" hides it). The battle runs on behind it.
func show_hint_banner(id: String, detail: String) -> void:
	if id == _banner_key:
		return
	_banner_key = id
	if _banner != null:
		_banner.queue_free()
		_banner = null
	_toast.offset_top = -SHEET_HEIGHT - 70 - (0.0 if id.is_empty() else BANNER_HEIGHT)
	_toast.offset_bottom = _toast.offset_top + 40
	if id.is_empty():
		return
	_banner = PanelContainer.new()
	var style := _panel_style(Color(Palette.PANEL_2, 0.97), 14)
	style.border_color = Color(Palette.EYE, 0.8)
	style.set_border_width_all(2)
	_banner.add_theme_stylebox_override("panel", style)
	add_child(_banner)
	move_child(_banner, _toast.get_index())  # under the toasts and every panel
	_banner.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_banner.offset_left = 12
	_banner.offset_right = -banner_right
	_banner.offset_top = -SHEET_HEIGHT - BANNER_HEIGHT - 4 - banner_lift
	_banner.offset_bottom = -SHEET_HEIGHT - 4 - banner_lift
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_banner.add_child(row)
	var text := _label(S.t("hint." + id, [detail]), 21 if banner_right < 20.0 else 18)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(buttons)
	var done := _button(S.t("hint.done"), func() -> void: hint_closed.emit(id, false), Palette.EYE)
	var skip := _button(S.t("hint.skip"), func() -> void: hint_closed.emit(id, true), Palette.MUTED)
	for button: Button in [done, skip]:
		button.custom_minimum_size = Vector2(150, 42)
		button.add_theme_font_size_override("font_size", 20)
		_compact(button)
		buttons.add_child(button)
	_lock_buttons([done, skip], END_LOCK_MS)


## quit_text names where leaving goes, if not the stages.
func show_pause(quit_text: String = "") -> void:
	var column: VBoxContainer = _show_overlay(S.t("hud.pause"), "", [
		[S.t("hud.resume"), func() -> void: resume_pressed.emit()],
		[S.t("hud.restart"), func() -> void: restart_pressed.emit()],
		[quit_text if not quit_text.is_empty() else S.t("hud.quit"), func() -> void: quit_pressed.emit()],
	], Palette.YOU)
	Detail.start()
	var detail: Button = _button("", func() -> void: pass, Palette.MUTED)
	detail.name = "detail"
	var note := _label(S.t("detail.note"), 20, Palette.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tell := func() -> void:
		var key: String = ["detail.auto", "detail.high", "detail.low"][Detail.mode]
		detail.text = S.t("detail.auto_low" if Detail.mode == Detail.Mode.AUTO and Detail.low else key)
	detail.pressed.connect(func() -> void:
		Detail.set_mode((Detail.mode + 1) % Detail.Mode.size() as Detail.Mode)
		tell.call()
	)
	tell.call()
	column.add_child(detail)
	column.add_child(note)


func hide_overlay() -> void:
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null


## With lock_ms, the buttons turn on only after that long. extra shows between the
## detail and the buttons. Returns the column it all stands in.
func _show_overlay(title: String, detail: String, actions: Array, accent: Color, lock_ms: int = 0, extra: Control = null) -> VBoxContainer:
	hide_overlay()
	close_info()
	_overlay = ColorRect.new()
	(_overlay as ColorRect).color = Color(0.02, 0.04, 0.08, 0.82)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(600, 0)
	column.add_theme_constant_override("separation", 18)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.add_child(column)
	_overlay.add_child(center)
	var heading := _label(title, 40, accent)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(heading)
	if not detail.is_empty():
		var info := _label(detail, 22, Palette.MUTED)
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(info)
	if extra != null:
		column.add_child(extra)
	var buttons: Array = []
	for action: Array in actions:
		var button := _button(action[0], action[1], accent)
		column.add_child(button)
		buttons.append(button)
	if lock_ms > 0:
		_lock_buttons(buttons, lock_ms)
	return column


## Keeps buttons that just appeared off for ms milliseconds, so a tap meant for
## what was there before can't press them. They may be gone by the time it ends.
func _lock_buttons(buttons: Array, ms: int) -> void:
	for button: Button in buttons:
		button.disabled = true
	await get_tree().create_timer(ms / 1000.0).timeout
	for button: Variant in buttons:
		if is_instance_valid(button):
			button.disabled = false
