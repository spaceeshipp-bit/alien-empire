extends Control
## The strip under the top bar that belongs to the boss: a notice while the next
## wave brings one, then its name and health for as long as one is alive. A boss
## is any alien of the Titan class. It never takes a tap.

const Palette := preload("res://art/palette.gd")
const Art := preload("res://game/art.gd")
const S := preload("res://game/strings.gd")
const SimConfig := preload("res://sim/core/sim_config.gd")

const HEIGHT := 46.0
const STRIDE := 10  # sim/core/battle.gd's alien_view()
const TITAN := "titan"

var _name: Label
var _count: Label
## What shows now: an alien's id and how, or "" for nothing.
var _id: String = ""
var _alive: bool = false
var _health: float = 1.0
var _shield: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_name = _label()
	_count = _label()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Palette.TEXT)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("outline_size", 5)
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = 48
	label.offset_right = -14
	label.offset_top = 1
	add_child(label)
	return label


## The bosses alive in an alien_view: {} for none, else {"id" (the alien type of the
## one furthest along), "count", "health" and "shield" (its shares left, 0 to 1)}.
## An alien's id only grows and bosses of one speed keep their order, so the
## first in the list is the one furthest along.
static func find(view: PackedInt64Array, config: SimConfig) -> Dictionary:
	var titan: int = SimConfig.CLASSES.find(TITAN)
	var out: Dictionary = {}
	for i in range(0, view.size(), STRIDE):
		if view[i + 2] != titan:
			continue
		if out.is_empty():
			out = {"id": config.enemy_ids()[view[i + 1]], "count": 0,
					"health": float(view[i + 6]) / maxf(1.0, float(view[i + 7])),
					"shield": float(view[i + 8]) / maxf(1.0, float(view[i + 9]))}
		out["count"] += 1
	return out


## The first boss among a wave's groups, as an alien id, or "".
static func in_wave(groups: Array, config: SimConfig) -> String:
	for group: Dictionary in groups:
		if config.enemy(String(group["enemy"])).enemy_class == TITAN:
			return group["enemy"]
	return ""


## boss is what find() gave; coming the boss the next wave brings, or "".
func show_boss(boss: Dictionary, coming: String) -> void:
	var alive: bool = not boss.is_empty()
	var id: String = boss["id"] if alive else coming
	if id != _id or alive != _alive:
		_id = id
		_alive = alive
		visible = not id.is_empty()
		if visible:
			var called: String = S.t("enemy." + id)
			_name.text = called if alive else S.t("boss.next", [called])
			_name.offset_top = 1.0 if alive else 8.0
		queue_redraw()
	if not alive:
		_count.text = ""
		return
	var count: int = boss["count"]
	_count.text = S.t("boss.count", [count]) if count > 1 else S.t("boss.health", [ceili(boss["health"] * 100.0)])
	if not is_equal_approx(_health, boss["health"]) or not is_equal_approx(_shield, boss["shield"]):
		_health = boss["health"]
		_shield = boss["shield"]
		queue_redraw()


func _draw() -> void:
	var color: Color = Palette.CLASS_COLORS[TITAN]
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(Palette.GROUND, 0.82)
	frame.border_color = Color(color, 0.8)
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(10)
	draw_style_box(frame, Rect2(Vector2.ZERO, size))
	draw_texture_rect(Art.icon(TITAN), Rect2(9, 7, 32, 32), false)
	if not _alive:
		return
	var bar := Rect2(48, 29, size.x - 62, 9)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _health, bar.size.y)), color)
	if _shield > 0.0:
		draw_rect(Rect2(bar.position - Vector2(0, 3), Vector2(bar.size.x * _shield, 3)), Palette.CLASS_COLORS["shielded"])
