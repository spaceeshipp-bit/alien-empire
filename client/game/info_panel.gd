extends ColorRect
## The card a long press opens: what a tower, or each alien of the next wave, is
## strong and weak against. It covers the screen and the battle holds while it's
## open (Hud.modal_open); a tap anywhere closes it.

signal closed

const Palette := preload("res://art/palette.gd")
const Art := preload("res://game/art.gd")
const S := preload("res://game/strings.gd")
const Matchups := preload("res://game/matchups.gd")
const UnitPortrait := preload("res://game/unit_portrait.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")

const WIDTH := 640.0
## The finger that opened it is still down, right on top of it.
const TAP_LOCK_MS := 300
const GRADES := ["strong", "neutral", "weak", "cant_hit"]
const GRADE_COLORS := {
	"strong": Palette.YOU, "neutral": Palette.TEXT, "weak": Palette.RIVAL, "cant_hit": Palette.DANGER,
}

var _box: VBoxContainer
var _open_at: int = 0


func _init() -> void:
	color = Color(0.02, 0.04, 0.08, 0.82)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_open_at = Time.get_ticks_msec() + TAP_LOCK_MS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press != null and press.pressed and Time.get_ticks_msec() >= _open_at:
		accept_event()
		closed.emit()


## A tower: its picture, what it does, and every class by how well it does.
func show_tower(config: SimConfig, id: String) -> void:
	_begin()
	_box.add_child(_title(S.t("tower." + id), Art.tower_head(id)))
	for line: String in Matchups.tower_traits(config, id):
		_box.add_child(_text(line, 22, Palette.MUTED))
	if config.tower(id).damage_x100 > 0:
		var classes: Dictionary = Matchups.by_class(config, id)
		for g: String in GRADES:
			var row := _grade_row(g, classes[g].is_empty())
			for klass: String in classes[g]:
				row.get_child(1).add_child(_chip(Art.icon(klass), S.t("class." + klass)))
			_box.add_child(row)
	_end()


## A wave's aliens ([[id, count], ...]) and the stage's towers by how well they do.
func show_wave(config: SimConfig, wave: int, aliens: Array, tower_ids: Array) -> void:
	_begin()
	_box.add_child(_title(S.t("info.wave", [wave])))
	var dense: bool = aliens.size() > 2  # four aliens must still fit a phone
	var crowded: bool = aliens.size() > 4  # and six: then only what beats each
	for entry: Array in aliens:
		var id: String = entry[0]
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 10)
		name_row.add_child(_picture(Art.alien(id), 56))
		name_row.add_child(_picture(Art.icon(config.enemy(id).enemy_class), 28))
		var title := _text("%s ×%d" % [S.t("enemy." + id), entry[1]], 28, Palette.YOU)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(title)
		_box.add_child(name_row)
		if not crowded:
			_box.add_child(_text(" · ".join(Matchups.enemy_traits(config, id)), 19 if dense else 22, Palette.MUTED))
		var towers: Dictionary = Matchups.by_tower(config, id, tower_ids)
		for g: String in GRADES:
			if towers[g].is_empty() or (dense and g == "neutral") or (crowded and g != "strong"):
				continue
			var row := _grade_row(g, false, true)
			for tower_id: String in towers[g]:
				row.get_child(1).add_child(_chip(Art.tower_head(tower_id), S.t("tower." + tower_id)))
			_box.add_child(row)
		if config.enemy(id).enemy_class == "cloaked":
			for tower_id: String in Matchups.revealers(config, tower_ids):
				_box.add_child(_text(S.t("info.revealed_by", [S.t("tower." + tower_id)]), 20, Palette.EYE))
	_end()


## A raid unit: what it does, which units it beats, and which units and towers beat it.
func show_unit(config: SimConfig, id: String, tower_ids: Array) -> void:
	_begin()
	var title: Control = _title(S.t("unit." + id))
	var picture: Control = UnitPortrait.make(id, 84)
	title.add_child(picture)
	title.move_child(picture, 0)
	_box.add_child(title)
	for line: String in Matchups.unit_traits(config, id):
		_box.add_child(_text(line, 21, Palette.MUTED))
	var beats: Dictionary = Matchups.by_unit(config, id)
	for g: String in ["strong", "weak"]:
		var row := _grade_row(g, beats[g].is_empty(), false, "info.by_unit.")
		for unit: String in beats[g]:
			row.get_child(1).add_child(_unit_chip(unit))
		_box.add_child(row)
	var units: Dictionary = Matchups.by_unit(config, id, true)
	var towers: Dictionary = Matchups.towers_against_unit(config, id, tower_ids)
	for g: String in ["strong", "weak", "cant_hit"]:
		if units[g].is_empty() and towers[g].is_empty():
			continue
		var row := _grade_row(g, false, true)
		for tower: String in towers[g]:
			row.get_child(1).add_child(_chip(Art.tower_head(tower), S.t("tower." + tower)))
		for unit: String in units[g]:
			row.get_child(1).add_child(_unit_chip(unit))
		_box.add_child(row)
	_end()


func _unit_chip(id: String) -> Control:
	var chip: Control = _chip(null, S.t("unit." + id))
	chip.get_child(0).queue_free()
	var picture: Control = UnitPortrait.make(id, 34)
	chip.add_child(picture)
	chip.move_child(picture, 0)
	return chip


func _begin() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Palette.PANEL, 0.98)
	style.border_color = Color(Palette.YOU, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	panel.add_child(_box)


func _end() -> void:
	var note := _text(S.t("info.close"), 20, Palette.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(note)
	_let_taps_through(self)


## Taps land on this panel wherever they fall.
func _let_taps_through(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_let_taps_through(child)


func _title(text: String, picture: Texture2D = null) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	if picture != null:
		row.add_child(_picture(picture, 72))
	var label := _text(text, 34, Palette.YOU)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row


## A grade's name on the left (the word carries it, not the color alone), its chips on the right.
func _grade_row(g: String, none: bool, about_tower: bool = false, words: String = "info.grade.") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := _text(S.t(("info.by_tower." if about_tower else words) + g), 21, GRADE_COLORS[g])
	label.custom_minimum_size = Vector2(132, 0)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(label)
	var chips := HFlowContainer.new()
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.add_theme_constant_override("h_separation", 16)
	row.add_child(chips)
	if none:
		chips.add_child(_text("–", 21, Palette.MUTED))
	return row


func _chip(picture: Texture2D, text: String) -> Control:
	var chip := HBoxContainer.new()
	chip.add_theme_constant_override("separation", 6)
	chip.add_child(_picture(picture, 30))
	var label := _text(text, 21, Palette.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	chip.add_child(label)
	return chip


func _picture(texture: Texture2D, side: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = Vector2(side, side)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return rect


func _text(text: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label
