extends Control
## A raid unit as a still picture, for cards and panels: its legs under its body,
## cyan for yours or amber for a rival's.

const Art := preload("res://game/art.gd")
const LEGS := ["aegis_walker", "bulwark_mech"]

var _unit: String = ""


static func make(unit_id: String, side_px: float, side: String = Art.YOURS) -> Control:
	var picture: Control = new()
	picture._unit = unit_id
	picture.custom_minimum_size = Vector2(side_px, side_px)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.material = Art.livery(side)
	return picture


func _draw() -> void:
	var side: float = minf(size.x, size.y)
	var rect := Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))
	if _unit in LEGS:
		draw_texture_rect(Art.unit_part(_unit + "_legs"), rect, false)
	draw_texture_rect(Art.unit(_unit), rect, false)
