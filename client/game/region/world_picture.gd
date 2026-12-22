extends Node2D
## The whole world from orbit: one small picture, with only what matters from up here marked on it.

const Land := preload("res://game/region/land.gd")
const Marks := preload("res://game/region/marks.gd")
const S := preload("res://game/strings.gd")

const SIZE := 860.0
## name, where (share of the picture), color
const POINTS: Array = [
	["world.war_voice", Vector2(0.337, 0.500), Color(1.0, 0.42, 0.32)], ["world.ward_voice", Vector2(0.665, 0.498), Color(0.70, 0.88, 1.0)],
	["region.pale_waste", Vector2(0.27, 0.23), Color(0.85, 0.87, 0.92)], ["region.maze", Vector2(0.17, 0.52), Color(0.85, 0.87, 0.92)], ["region.glasswood", Vector2(0.24, 0.76), Color(0.85, 0.87, 0.92)],
	["region.wound", Vector2(0.55, 0.86), Color(0.85, 0.87, 0.92)], ["region.ash_plains", Vector2(0.86, 0.60), Color(0.85, 0.87, 0.92)], ["region.crater_fields", Vector2(0.74, 0.76), Color(0.85, 0.87, 0.92)]]
const GATES: Array = [Vector2(0.277, 0.447), Vector2(0.557, 0.457), Vector2(0.440, 0.543), Vector2(0.400, 0.597), Vector2(0.723, 0.430), Vector2(0.720, 0.563)]

var you := Vector2(0.50, 0.66)  # share of the picture
var _picture: Texture2D = load(Land.DIR + "world.webp")


func _draw() -> void:
	var window: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, window), Color(0.008, 0.012, 0.022))
	var from := Vector2((window.x - SIZE) / 2.0, window.y * 0.5 - SIZE / 2.0)
	draw_texture_rect(_picture, Rect2(from, Vector2.ONE * SIZE), false)
	var font: Font = ThemeDB.fallback_font
	for at: Vector2 in GATES:
		draw_arc(from + at * SIZE, 8.0, 0, TAU, 24, Marks.SIDES["gate"], 2.0, true)
	for point: Array in POINTS:
		var big: bool = String(point[0]).begins_with("world.")
		var px: int = 21 if big else 16
		var words: String = S.t(point[0])
		var wide: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at: Vector2 = from + (point[1] as Vector2) * SIZE
		if big:
			at.y -= 62.0
			draw_line(at + Vector2(0, 8), at + Vector2(0, 44), Color(point[2], 0.8), 1.5, true)
		at.x = clampf(at.x, wide / 2.0 + 14.0, window.x - wide / 2.0 - 14.0)
		draw_rect(Rect2(at - Vector2(wide / 2.0 + 8.0, px * 0.8), Vector2(wide + 16.0, px * 1.45)), Marks.INK)
		draw_line(at + Vector2(-wide / 2.0 - 8.0, px * 0.65), at + Vector2(wide / 2.0 + 8.0, px * 0.65), Color(point[2], 0.9), 1.5)
		draw_string(font, at + Vector2(-wide / 2.0, px * 0.33), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, (point[2] as Color).lightened(0.25))
	var here: Vector2 = from + you * SIZE
	draw_circle(here, 6.0, Marks.SIDES["yours"])
	draw_arc(here, 12.0, 0, TAU, 6, Marks.SIDES["yours"], 2.0, true)
