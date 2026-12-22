extends Node2D
## One place on the sector map: its picture, and under it a plaque with whose it is,
## its level and its name. The plaque keeps its size on the screen as the map zooms.
## Both are drawn once and only again when something about the site changes.

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const WorldArt := preload("res://game/world/world_art.gd")

const TILE := 100.0
## Zoomed out past these, names go first and then levels, so the map never drowns in text.
const NAMES_FROM := 0.62
const LEVELS_FROM := 0.36
const FONT_PX := 19

var site: Dictionary = {}
var fighting: bool = false  # a fight is still playing here, so what it left isn't shown yet
var whose: String = ""
var _name: String = ""
var _picture := Sprite2D.new()
var _plaque := Node2D.new()
var _zoom: float = 1.0
var _detail: int = -1  # 0: badge only, 1: with the level, 2: with the name


func _init() -> void:
	add_child(_picture)
	add_child(_plaque)
	_plaque.draw.connect(_draw_plaque)


func show_site(new_site: Dictionary, side: String, shown_name: String) -> void:
	var same: bool = not site.is_empty() and site["level"] == new_site["level"] and whose == side and _name == shown_name and site.get("resource") == new_site.get("resource") and site.get("alien") == new_site.get("alien")
	site = new_site
	_picture.modulate = Color(0.6, 0.55, 0.75, 0.35) if gone() and not fighting else Color.WHITE
	if same:
		return
	whose = side
	_name = shown_name
	position = (Vector2(float(site["x"]), float(site["y"])) + Vector2(0.5, 0.5)) * TILE
	_picture.texture = WorldArt.site_texture(site)
	_picture.scale = Vector2.ONE * WorldArt.site_scale(site, TILE)
	_picture.material = null if site["kind"] == "deposit" else WorldArt.material(whose)  # ore stays ore, whoever digs
	_plaque.queue_redraw()


## Cleared out, and not back yet.
func gone() -> bool:
	return int(site.get("respawns", 0)) > 0


func set_zoom(zoom: float) -> void:
	_zoom = zoom
	_plaque.scale = Vector2.ONE / zoom
	# From far off, things are drawn a little bigger than life, so they still read.
	_picture.scale = Vector2.ONE * WorldArt.site_scale(site, TILE) * clampf(0.62 / zoom, 1.0, 1.6)
	_plaque.position = Vector2(0, reach() * 0.8)
	var detail: int = 2 if zoom >= NAMES_FROM or whose == WorldArt.YOURS and site["kind"] == "home" else 1 if zoom >= LEVELS_FROM else 0
	if detail != _detail:
		_detail = detail
		_plaque.queue_redraw()


## Half the width of what's drawn, in pixels at zoom 1. A young colony fills little of its sprite.
func reach() -> float:
	if site.get("kind", "") in ["home", "rival", "guild"]:
		return WorldArt.COLONY_REACH[WorldArt.colony_tier(int(site["level"])) - 1]
	return 45.0 if _picture.texture == null else _picture.texture.get_width() * _picture.scale.x * 0.5


func _draw_plaque() -> void:
	var color: Color = WorldArt.color(whose)
	var badge: Texture2D = WorldArt.icon({"yours": "yours", "guild": "guild", "rival": "rival", "chorus": "rift" if site["kind"] == "rift" else "chorus"}.get(whose, "gather"))
	var font: Font = ThemeDB.fallback_font
	var level: String = str(int(site["level"])) if _detail >= 1 and int(site["level"]) > 0 else ""
	var words: String = _name if _detail >= 2 else ""
	var level_wide: float = font.get_string_size(level, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x if not level.is_empty() else 0.0
	var words_wide: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x if not words.is_empty() else 0.0
	var wide: float = 22.0 + (level_wide + 5.0 if level_wide > 0.0 else 0.0) + (words_wide + 8.0 if words_wide > 0.0 else 0.0)
	var at := Vector2(-wide / 2.0, 0.0)
	if not level.is_empty() or not words.is_empty():
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.03, 0.05, 0.1, 0.78)
		box.border_color = Color(color, 0.65)
		box.set_border_width_all(1)
		box.set_corner_radius_all(8)
		box.corner_detail = 1  # cut, not rounded: hard country
		var frame := Rect2(at - Vector2(5, 13), Vector2(wide + 12, 27))
		_plaque.draw_style_box(box, frame)
		if site["kind"] == "deposit" and not whose.is_empty():  # held: a bar in the holder's color on top
			_plaque.draw_rect(Rect2(frame.position + Vector2(8, -5), Vector2(frame.size.x - 16, 4)), color)
	_plaque.draw_texture_rect(badge, Rect2(at + Vector2(0, -10), Vector2(20, 20)), false, color)
	at += Vector2(25, 7)
	if not level.is_empty():
		_plaque.draw_string(font, at, level, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, color)
		at.x += level_wide + 8.0
	if not words.is_empty():
		_plaque.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Palette.TEXT)
