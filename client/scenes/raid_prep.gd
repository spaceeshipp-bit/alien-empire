extends "res://game/hud_base.gd"
## Before a raid (M2, D-045): choose a base, see it as your scouts did, and build
## an army within the supply limit. Holding a tower or a unit shows what beats
## what. It needs no sim library, only the config.

const BattleRun := preload("res://game/battle_run.gd")
const BaseView := preload("res://game/base_view.gd")
const RaidLog := preload("res://game/raid_log.gd")
const Hints := preload("res://game/hints.gd")
const UnitPicture := preload("res://game/unit_picture.gd")
const Raid := preload("res://sim/core/raid.gd")

const SCOUT_HEIGHT := 480.0
const ROW_HEIGHT := 58.0

var _config: RefCounted
var _bundle: Dictionary = {}
var _base: Dictionary = {}
var _best: Dictionary = {}
var _army: Dictionary = {}  # unit id -> count
var _tabs: Dictionary = {}  # base id -> its button
var _scout: HBoxContainer
var _rows: Dictionary = {}  # unit id -> {"count", "less", "more"}
var _supply: Label
var _supply_bar: Control
var _attack: Button
var _hints := Hints.new()
var _open_at: int = 0  # Attack ignores a tap meant for the screen before this one


func _ready() -> void:
	var ground := ColorRect.new()
	ground.color = Palette.GROUND
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	super()
	hint_closed.connect(func(id: String, all: bool) -> void:
		_hints.finish(Hints.ALL if all else [id])
		_next_hint()
	)
	tower_info_pressed.connect(func(id: String) -> void: show_tower_info(_config, id))
	unit_info_pressed.connect(func(id: String) -> void: show_unit_info(_config, id, Array(_config.tower_ids())))
	var loaded: Dictionary = BattleRun.load_config(false)
	if not loaded["problem"].is_empty():
		_show_overlay(S.t("raid.title"), loaded["problem"], [[S.t("end.stages"), _leave]], Palette.DANGER)
		return
	_config = loaded["config"]
	_bundle = loaded["bundle"]
	_best = RaidLog.load_best()
	_build()
	banner_lift = 6 * (ROW_HEIGHT + 8) + 8  # over the scouting picture, clear of - and +
	_open_at = Time.get_ticks_msec() + END_LOCK_MS
	var bases: Array = RaidLog.bases(_bundle)
	_choose(RaidLog.chosen if not Raid.find(_bundle, "bases", RaidLog.chosen).is_empty() else String(bases[0]["id"]))
	_next_hint()


func _leave() -> void:
	get_tree().change_scene_to_file("res://scenes/stage_select.tscn")


func _build() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 16
	column.offset_right = -16
	column.offset_top = 14
	column.offset_bottom = -SHEET_HEIGHT - 8
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	move_child(column, _sheet.get_index())  # under the sheet, the toasts and every panel
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	var back := _button("‹", _leave, Palette.MUTED)
	back.custom_minimum_size = Vector2(72, 60)
	_compact(back)
	top.add_child(back)
	var title := _label(S.t("raid.title"), 36, Palette.RIVAL)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(title)
	column.add_child(top)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for base: Dictionary in RaidLog.bases(_bundle):
		var id: String = base["id"]
		var tab := _button(S.t("base." + id), _choose.bind(id), Palette.RIVAL)
		tab.custom_minimum_size = Vector2(0, 56)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 22)
		_compact(tab)
		tabs.add_child(tab)
		_tabs[id] = tab
	column.add_child(tabs)
	_scout = HBoxContainer.new()
	_scout.custom_minimum_size = Vector2(0, SCOUT_HEIGHT)
	_scout.add_theme_constant_override("separation", 14)
	column.add_child(_scout)
	for id: String in _unit_order():
		column.add_child(_unit_row(id))
	_build_footer()


## Unit types from the lightest to the heaviest.
func _unit_order() -> Array:
	var ids: Array = Array(_config.unit_ids())
	ids.sort_custom(func(a: String, b: String) -> bool:
		return _config.unit(a).supply < _config.unit(b).supply or (_config.unit(a).supply == _config.unit(b).supply and a < b))
	return ids


## A unit: picture, name and class, what it weighs, and - and + around its count.
func _unit_row(id: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.add_theme_constant_override("separation", 10)
	var about := HBoxContainer.new()
	about.name = id
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	about.add_theme_constant_override("separation", 10)
	about.mouse_filter = Control.MOUSE_FILTER_STOP
	LongPress.attach(about, func() -> void: unit_info_pressed.emit(id))
	about.add_child(UnitPicture.make(id, ROW_HEIGHT))
	about.add_child(_icon(Art.icon(_config.unit(id).unit_class), 24))
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -4)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(_label(S.t("unit." + id), 23))
	words.add_child(_label(S.t("raid.weighs", [_config.unit(id).supply]), 17, Palette.MUTED))
	about.add_child(words)
	row.add_child(about)
	var less := _button("−", _change.bind(id, -1))
	var count := _label("0", 30, Palette.EYE)
	count.custom_minimum_size = Vector2(52, 0)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var more := _button("+", _change.bind(id, 1))
	for part: Control in [less, count, more]:
		if part is Button:
			part.custom_minimum_size = Vector2(76, ROW_HEIGHT)
			(part as Button).add_theme_font_size_override("font_size", 32)
			_compact(part)
		row.add_child(part)
	less.name = id + "_less"
	more.name = id + "_more"
	_rows[id] = {"count": count, "less": less, "more": more}
	return row


func _icon(texture: Texture2D, side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(side, side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _build_footer() -> void:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	_supply = _label("", 24)
	line.add_child(_supply)
	_supply_bar = Control.new()
	_supply_bar.custom_minimum_size = Vector2(0, 14)
	_supply_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_supply_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_supply_bar.draw.connect(func() -> void:
		var whole := Rect2(Vector2.ZERO, _supply_bar.size)
		var share: float = float(RaidLog.supply_used(_config, _army)) / maxf(1.0, _config.supply_limit(int(_base["nexus_level"])))
		_supply_bar.draw_rect(whole, Color(0, 0, 0, 0.5))
		_supply_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(whole.size.x * share, whole.size.y)), Palette.YOU)
		_supply_bar.draw_rect(whole, Color(Palette.YOU, 0.6), false, 2.0)
	)
	line.add_child(_supply_bar)
	box.add_child(line)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	var recommend := _button(S.t("raid.recommended"), _recommend)
	_attack = _button(S.t("raid.attack"), _go, Palette.RIVAL)
	for button: Button in [recommend, _attack]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	box.add_child(buttons)
	_set_sheet(box)


func _choose(id: String) -> void:
	if not _base.is_empty() and _base["id"] == id:
		return
	_base = Raid.find(_bundle, "bases", id)
	RaidLog.chosen = id
	_army = (RaidLog.armies.get(id, {}) as Dictionary).duplicate()
	for other: String in _tabs:
		_tabs[other].modulate = Color.WHITE if other == id else Color(1, 1, 1, 0.45)
	for child in _scout.get_children():
		child.queue_free()
	_show_scouting()
	_refresh()


## The base as it stands, and beside it what defends it.
func _show_scouting() -> void:
	var tile: float = floorf(SCOUT_HEIGHT / float(_base["height"]))
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(float(_base["width"]) * tile, SCOUT_HEIGHT)
	frame.clip_contents = true
	var view := BaseView.new()
	frame.add_child(view)
	view.setup(_config, _base, tile)
	_scout.add_child(frame)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_theme_constant_override("separation", 6)
	_scout.add_child(facts)
	facts.add_child(_label(S.t("raid.nexus", [int(_base["nexus_level"])]), 21, Palette.RIVAL))
	var best: Dictionary = _best.get(_base["id"], {})
	var text: String = S.t("raid.best_none")
	if not best.is_empty():
		text = S.t("raid.best_breached", [int(best["seconds"]) / 60, "%02d" % (int(best["seconds"]) % 60)]) if best["breached"] \
				else S.t("raid.best_core", [best["core_left"]])
	var record := _label(text, 19, Palette.EYE)
	record.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	facts.add_child(record)
	facts.add_child(_label(S.t("raid.towers"), 19, Palette.MUTED))
	var towers: Dictionary = {}
	for t: Dictionary in _base["towers"]:
		towers[t["tower"]] = int(towers.get(t["tower"], 0)) + 1
	for id: String in towers:
		facts.add_child(_fact(_icon(Art.tower_head(id), 36), S.t("tower." + id), towers[id], func() -> void: tower_info_pressed.emit(id)))
	facts.add_child(_label(S.t("raid.garrison"), 19, Palette.MUTED))
	for g: Dictionary in _base["garrison"]:
		var id: String = g["unit"]
		facts.add_child(_fact(UnitPicture.make(id, 36, Art.RIVAL), S.t("unit." + id), int(g["count"]), func() -> void: unit_info_pressed.emit(id)))


func _fact(picture: Control, text: String, count: int, hold: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	LongPress.attach(row, hold)
	row.add_child(picture)
	row.add_child(_label("%s ×%d" % [text, count], 19))
	return row


func _change(id: String, by: int) -> void:
	if by > 0 and not RaidLog.can_add(_config, _army, id, int(_base["nexus_level"])):
		return
	_army[id] = maxi(0, int(_army.get(id, 0)) + by)
	_hints.finish(["raid_army"])
	_refresh()


## The army of the base's attack plan.
func _recommend() -> void:
	_army = {}
	for entry: Dictionary in Raid.plan_army(RaidLog.plan_for(_bundle, _base["id"]))["units"]:
		_army[entry["unit"]] = int(entry["count"])
	_hints.finish(["raid_army"])
	_refresh()


func _refresh() -> void:
	RaidLog.armies[_base["id"]] = _army.duplicate()
	var level: int = int(_base["nexus_level"])
	for id: String in _rows:
		var n: int = int(_army.get(id, 0))
		_rows[id]["count"].text = str(n)
		_rows[id]["count"].modulate.a = 1.0 if n > 0 else 0.4
		_rows[id]["less"].disabled = n <= 0
		_rows[id]["more"].disabled = not RaidLog.can_add(_config, _army, id, level)
	var used: int = RaidLog.supply_used(_config, _army)
	_supply.text = S.t("raid.supply", [used, _config.supply_limit(level)])
	_supply_bar.queue_redraw()
	_attack.disabled = used == 0
	_next_hint()


func _go() -> void:
	if Time.get_ticks_msec() >= _open_at and RaidLog.supply_used(_config, _army) > 0:
		get_tree().change_scene_to_file("res://scenes/raid.tscn")


func _next_hint() -> void:
	show_hint_banner(_hints.due({"raid_scout": true, "raid_army": true}), "")
