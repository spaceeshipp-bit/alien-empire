extends Node2D
## The wear on something that can be destroyed in a raid: scorches and cracks
## that come up as its health falls, smoke below half, flames below a quarter,
## and its health bar. Towers, walls and the Core each put one on top of themselves.

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Detail := preload("res://game/detail.gd")
const SMOKE_BELOW := 0.5
const FLAMES_BELOW := 0.25
const REDRAW_S := 0.05

var ratio: float = 1.0
var ruined: bool = false
var _size: float = 80.0
var _bar_y: float = -44.0
var _time: float = 0.0
var _owed: float = 0.0


## size_px is how wide the damaged thing is; its bar sits bar_y above its middle (a negative number is up).
func setup(size_px: float, bar_y: float) -> void:
	_size = size_px
	_bar_y = bar_y
	_time = randf() * 9.0
	ruined = false
	ratio = 1.0
	queue_redraw()


func set_health(new_ratio: float) -> void:
	if not is_equal_approx(new_ratio, ratio):
		ratio = clampf(new_ratio, 0.0, 1.0)
		queue_redraw()


## It has fallen: no bar and no scorches (the wreck has its own), but it still smokes.
func ruin() -> void:
	ruined = true
	queue_redraw()


func animate(delta: float) -> void:
	if ruined or ratio < SMOKE_BELOW:
		_time += delta
		_owed += delta
		if _owed >= REDRAW_S:  # smoke is slow: 20 pictures a second are plenty
			_owed = 0.0
			queue_redraw()


func _draw() -> void:
	var light: Texture2D = Art.light()
	if not ruined:
		if ratio >= 0.999:
			return
		var wear: float = smoothstep(0.95, 0.25, ratio)
		draw_texture_rect(Art.damage(), Rect2(-_size / 2.0, -_size / 2.0, _size, _size), false, Color(1.0, 1.0, 1.0, wear))
	if ruined or ratio < SMOKE_BELOW:
		var thick: float = 0.5 if ruined else clampf((SMOKE_BELOW - ratio) * 1.6, 0.15, 0.7)
		for i in (2 if Detail.low else 4):
			var up: float = fposmod(_time * 0.45 + i * (0.5 if Detail.low else 0.25), 1.0)
			var wide: float = _size * (0.3 + 0.5 * up)
			var at := Vector2(sin(i * 2.4) * 0.16 + up * 0.14, -0.06 - up * 0.62) * _size
			draw_texture_rect_region(light, Rect2(at - Vector2(wide, wide) / 2.0, Vector2(wide, wide)), Art.GLOW, Color(0.09, 0.09, 0.12, thick * (1.0 - up) * minf(1.0, up * 5.0)))
	if ruined or ratio < FLAMES_BELOW:
		for i in 3:
			var flick: float = 0.7 + 0.3 * sin(_time * (11.0 + i * 3.0) + i)
			var tall := Vector2(0.24, 0.36) * _size * flick * (0.7 if ruined else 1.0)
			var at := Vector2([-0.17, 0.05, 0.21][i], [-0.12, 0.08, -0.04][i]) * _size
			draw_texture_rect_region(light, Rect2(at - Vector2(tall.x / 2.0, tall.y * 0.75), tall), Art.SPARK, Color(Palette.HEAT, 0.8))
			draw_texture_rect_region(light, Rect2(at - Vector2(tall.x / 4.0, tall.y * 0.4), tall / 2.0), Art.SPARK, Color(1.0, 0.9, 0.6, 0.8))
	if not ruined:
		draw_bar(self, Vector2(0, _bar_y), _size * 0.72, ratio, 5.0)


## A health bar on any node, from the light texture so bars draw together.
static func draw_bar(on: CanvasItem, at: Vector2, width: float, filled: float, height: float = 4.0, color: Variant = null) -> void:
	var bar := Rect2(at - Vector2(width / 2.0, 0.0), Vector2(width, height))
	var shown: Color = color if color != null else Color(0.55, 1.0, 0.55).lerp(Palette.DANGER, 1.0 - filled)
	on.draw_texture_rect_region(Art.light(), bar.grow(1.0), Art.SOLID, Color(0, 0, 0, 0.7))
	on.draw_texture_rect_region(Art.light(), Rect2(bar.position, Vector2(width * clampf(filled, 0.0, 1.0), height)), Art.SOLID, shown)
