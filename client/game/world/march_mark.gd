extends Node2D
## An army on the move: the unit that leads it in a round frame, what it's doing, and
## how long is left. It keeps its size on the screen. An army you know nothing about
## shows a question mark. The frame is redrawn once a second, as the time changes.

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const WorldArt := preload("res://game/world/world_art.gd")
const WorldText := preload("res://game/world/world_text.gd")
const Clock := preload("res://game/world/clock.gd")

const RADIUS := 27.0

var march: Dictionary = {}
var whose: String = ""
var danger: bool = false
var chosen: bool = false
var _left: int = -1
var _leader: String = ""
var _picture := Sprite2D.new()
var _over := Node2D.new()


func _init() -> void:
	add_child(_picture)
	add_child(_over)
	_over.draw.connect(_draw_over)


func show_march(new_march: Dictionary, side: String, at_you: bool, leader: String, now: int, picked: bool) -> void:
	march = new_march
	_leader = leader
	var due: int = WorldText.due(march)
	var left: int = maxi(0, due - now) if march["phase"] != "busy" or due > now else -1
	if left == _left and whose == side and danger == at_you and picked == chosen and _picture.texture != null:
		return
	_left = left
	whose = side
	danger = at_you
	chosen = picked
	var scouting: bool = march["order"] == "scout"
	_picture.texture = Art.texture(WorldArt.DIR + "scout.svg") if scouting else Art.unit(leader) if not leader.is_empty() else WorldArt.icon("march")
	_picture.modulate = Color.WHITE if scouting or not leader.is_empty() else Color(1, 1, 1, 0.0)
	_picture.scale = Vector2.ONE * (48.0 / _picture.texture.get_width())
	_picture.material = WorldArt.material(whose)
	queue_redraw()
	_over.queue_redraw()


## heading: the way it's going, in map pixels.
func face(heading: Vector2) -> void:
	_picture.rotation = heading.angle() + PI / 2.0 if march.get("order") == "scout" else 0.0


func _draw() -> void:
	var color: Color = Palette.DANGER if danger else WorldArt.color(whose)
	if chosen:
		draw_circle(Vector2.ZERO, RADIUS + 9.0, Color(color, 0.3))
	draw_circle(Vector2(0, 3), RADIUS + 3.0, Color(0, 0, 0, 0.4))
	draw_circle(Vector2.ZERO, RADIUS, Color(0.16, 0.05, 0.08, 0.96) if danger else Color(0.05, 0.09, 0.16, 0.94))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 40, color, 3.5, true)
	if danger:  # spikes: an attack on you has a shape of its own
		for i in 8:
			var out: Vector2 = Vector2.from_angle(TAU * i / 8.0)
			draw_colored_polygon(PackedVector2Array([out * (RADIUS + 11.0), out.rotated(0.17) * (RADIUS + 1.0), out.rotated(-0.17) * (RADIUS + 1.0)]), color)


func _draw_over() -> void:
	var color: Color = Palette.DANGER if danger else WorldArt.color(whose)
	var font: Font = ThemeDB.fallback_font
	if _leader.is_empty() and march["order"] != "scout":
		_over.draw_string(font, Vector2(-20, 12), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 34, color.lightened(0.4))
	var at := Vector2(RADIUS * 0.72, -RADIUS * 0.72)
	_over.draw_circle(at, 13.0, Color(0.03, 0.05, 0.1))
	_over.draw_circle(at, 11.5, color)
	_over.draw_texture_rect(WorldArt.icon("return" if march["phase"] == "back" else march["order"]), Rect2(at - Vector2(8.5, 8.5), Vector2(17, 17)), false, Color(0.03, 0.05, 0.1))
	if _left < 0:
		return
	var text: String = Clock.ticking(_left)
	var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Palette.DANGER.darkened(0.45), 0.95) if danger else Color(0.03, 0.05, 0.1, 0.85)
	box.set_corner_radius_all(6)
	box.corner_detail = 1
	_over.draw_style_box(box, Rect2(-wide / 2.0 - 8.0, RADIUS + 3.0, wide + 16.0, 24.0))
	_over.draw_string(font, Vector2(-wide / 2.0, RADIUS + 21.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Palette.TEXT)
