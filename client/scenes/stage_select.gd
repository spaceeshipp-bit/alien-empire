extends Control
## The stages, one card each: its aliens, what's new in it, the best stars, and
## a lock until the stage before it is cleared. Tapping a card plays it.

const Ui := preload("res://ui/ui_kit.gd")
const S := preload("res://game/strings.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const EmpireRun := preload("res://game/empire_run.gd")
const Campaign := preload("res://game/campaign.gd")
const RaidLog := preload("res://game/raid_log.gd")
const UnitPicture := preload("res://game/unit_picture.gd")
const JsonFile := preload("res://sim/core/json_file.gd")

## Cards ignore taps for a moment, so a double tap on Play can't also pick a stage.
const TAP_LOCK_MS := 600

var _open_at: int = 0


func _ready() -> void:
	_open_at = Time.get_ticks_msec() + TAP_LOCK_MS
	EmpireRun.rift_run = {}
	var column: VBoxContainer = Ui.screen(self, S.t("stages.title"))
	var bundle: Dictionary = JsonFile.read_dict(Campaign.BUNDLE)
	if bundle["ok"]:
		var stages: Array = Campaign.stages(bundle["data"])
		var order: PackedStringArray = Campaign.ids(bundle["data"])
		var stars: Dictionary = Campaign.load_stars()
		var total: int = 0
		for id: String in order:
			total += int(stars.get(id, 0))
		column.add_child(Ui.label(S.t("stages.stars", [total, order.size() * Campaign.MAX_STARS]), 24, Palette.EYE))
		for i in stages.size():
			column.add_child(_card(stages, i, order, stars))
		column.add_child(_raid_card(bundle["data"]))
	else:
		column.add_child(Ui.label(S.t("error.setup", [bundle["error"]]), 24, Ui.RED))
	column.add_child(Ui.button(S.t("stages.back"), func() -> void:
		get_tree().change_scene_to_file(EmpireRun.BASE_SCENE)
	))


func _card(stages: Array, index: int, order: PackedStringArray, stars: Dictionary) -> Control:
	var stage: Dictionary = stages[index]
	var id: String = stage["id"]
	var open: bool = Campaign.unlocked(order, id, stars)
	var card := Button.new()
	card.name = id
	card.disabled = not open
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		card.add_theme_stylebox_override(state, _style(state, open))
	card.pressed.connect(func() -> void:
		if Time.get_ticks_msec() < _open_at:
			return
		Campaign.chosen = id
		get_tree().change_scene_to_file("res://scenes/battle.tscn")
	)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	var top := HBoxContainer.new()
	var title: Label = Ui.label("%d · %s" % [index + 1, S.t("stage." + id)], 32, Palette.YOU if open else Ui.MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_stars(int(stars.get(id, 0)), open))
	box.add_child(top)
	if open:
		box.add_child(Ui.label(S.t("stage.%s.hint" % id), 22, Ui.TEXT))
	else:
		box.add_child(Ui.label(S.t("stages.locked", [S.t("stage." + order[index - 1])]), 22, Ui.MUTED))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	for enemy: String in Campaign.aliens(stage):
		var picture := TextureRect.new()
		picture.texture = Art.alien(enemy)
		picture.custom_minimum_size = Vector2(52, 52)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.modulate = Color.WHITE if open else Color(1, 1, 1, 0.35)
		row.add_child(picture)
	var facts: PackedStringArray = PackedStringArray([S.t("stages.waves", [(stage["waves"] as Array).size()])])
	if index > 0:
		var debuts: Dictionary = Campaign.debuts(stages, index)
		var names: PackedStringArray = PackedStringArray()
		for enemy: String in debuts["aliens"]:
			names.append(S.t("enemy." + enemy))
		for tower: String in debuts["towers"]:
			names.append(S.t("tower." + tower))
		if not names.is_empty():
			facts.append(S.t("stages.new", [", ".join(names)]))
	var info: Label = Ui.label(" · ".join(facts), 20, Ui.MUTED)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(info)
	box.add_child(row)
	# A Button isn't a container: it takes its height from the content here, again
	# whenever the text wraps differently.
	var fit := func() -> void:
		if is_instance_valid(card) and is_instance_valid(margin):
			card.custom_minimum_size.y = margin.get_combined_minimum_size().y
	margin.minimum_size_changed.connect(fit)
	fit.call_deferred()
	_ignore_mouse(margin)
	return card


## The way to the raids, in a rival's amber, with how many bases have fallen.
func _raid_card(bundle: Dictionary) -> Control:
	var bases: Array = RaidLog.bases(bundle)
	var best: Dictionary = RaidLog.load_best()
	var breached: int = bases.filter(func(b: Dictionary) -> bool: return best.get(b["id"], {}).get("breached", false)).size()
	var card := Button.new()
	card.name = "raids"
	card.custom_minimum_size = Vector2(0, 132)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var style: StyleBox = _style(state, true)
		if style is StyleBoxFlat:
			style.border_color = Color(Palette.RIVAL, 0.8)
		card.add_theme_stylebox_override(state, style)
	card.pressed.connect(func() -> void:
		if Time.get_ticks_msec() >= _open_at:
			get_tree().change_scene_to_file("res://scenes/raid_prep.tscn")
	)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 24
	row.offset_right = -24
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(Ui.label(S.t("raid.title"), 32, Palette.RIVAL))
	words.add_child(Ui.label(S.t("raid.card", [breached, bases.size()]), 22, Ui.TEXT))
	row.add_child(words)
	row.add_child(UnitPicture.make("breacher_titan", 96))
	_ignore_mouse(row)
	return card


## Everything on a card lets the tap through to it.
func _ignore_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control:
			_ignore_mouse(child)


func _style(state: String, open: bool) -> StyleBox:
	if state == "focus":
		return StyleBoxEmpty.new()
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(18)
	style.set_border_width_all(2)
	style.bg_color = Color(Palette.PANEL_2, 0.95) if open else Color(Palette.PANEL, 0.6)
	style.border_color = Color(Palette.YOU, 0.55) if open else Color(Palette.MUTED, 0.25)
	if state == "pressed":
		style.bg_color = Color(Palette.YOU, 0.25)
	return style


## Three stars, filled for the ones earned: a shape as well as a color.
func _stars(earned: int, open: bool) -> Control:
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(120, 40)
	icon.draw.connect(func() -> void:
		for i in Campaign.MAX_STARS:
			var center := Vector2(20 + i * 40, 20)
			var points := PackedVector2Array()
			for p in 10:
				points.append(center + Vector2.from_angle(TAU * p / 10.0 - PI / 2.0) * (17.0 if p % 2 == 0 else 7.5))
			if i < earned:
				icon.draw_colored_polygon(points, Palette.EYE)
			points.append(points[0])
			icon.draw_polyline(points, Palette.EYE if i < earned else Color(Palette.MUTED, 0.7 if open else 0.3), 2.0, true)
	)
	return icon
