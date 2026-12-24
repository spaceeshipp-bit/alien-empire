extends Control
## The short moment when the veteran rank goes up, or a season ends. It takes no tap from what is under it
## and leaves by itself.

const Look := preload("res://game/base/look.gd")
const Palette := preload("res://art/palette.gd")
const Rank := preload("res://game/base/rank.gd")

const KINDS := ["rank_up", "season_over"]
const STAYS_S := 3.4
const BADGE := 190.0

var shell: Control
var kind: String = ""


func show_event(e: Dictionary) -> void:
	name = "RankMoment"
	kind = str(e["kind"])
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var metal: Color = Rank.color_of(int(e["rank"]))
	var said: Dictionary = Rank.words(e)
	var band := TextureRect.new()
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.22, 0.78, 1.0])
	var dark := Color(0.02, 0.03, 0.08)
	fade.colors = PackedColorArray([Color(dark, 0.0), Color(dark, 0.94), Color(dark, 0.94), Color(dark, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.width = 4
	texture.height = 256
	texture.fill_to = Vector2(0, 1)
	band.texture = texture
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: VBoxContainer = Look.column(14)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	add_child(box)
	var badge: Control = Rank.badge(int(e["rank"]), BADGE)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(badge)
	for one: Array in [["title", 46, metal.lightened(0.45)], ["text", 27, Palette.TEXT]]:
		var label: Label = Look.label(said[one[0]], one[1], one[2], true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(label)
	box.size = Vector2(size.x - 72.0, 0)
	box.position = Vector2(36.0, size.y * 0.24)
	band.position = Vector2(0, box.position.y - 110.0)
	band.size = Vector2(size.x, BADGE + 400.0)
	badge.pivot_offset = Vector2(BADGE, BADGE * 1.12) / 2.0
	badge.scale = Vector2.ONE * 1.7
	modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.18)
	tween.parallel().tween_property(badge, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(STAYS_S)
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func() -> void: shell.end_moment())
