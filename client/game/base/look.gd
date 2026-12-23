extends RefCounted
## The look of the empire game's interface: panels, buttons, rows and price tags
## shared by the base, the map and what opens over them.

const Palette := preload("res://art/palette.gd")
const Plan := preload("res://game/base/plan.gd")
const Clock := preload("res://game/base/clock.gd")
const S := preload("res://game/strings.gd")

const RESOURCES := ["alloy", "energy", "glass"]
const RESOURCE_COLORS := {"alloy": Palette.METAL, "energy": Palette.YOU, "glass": Palette.HIVE}


## The smallest text and touch target, in pixels of the 720 wide layout. A phone is about
## 360 dp across, so 2 px is 1 dp: 11 sp, Android's smallest label, and its 48 dp to touch.
const MIN_TEXT := 22
const MIN_TOUCH := 96.0


static func box(color: Color, radius: int = 14, border: Color = Color.TRANSPARENT, width: int = 0, pad: int = 14) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(width)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = pad * 0.7
	style.content_margin_bottom = pad * 0.7
	return style


static func label(text: String, size: int = 22, color: Color = Palette.TEXT, wrap: bool = false) -> Label:
	var out := Label.new()
	out.text = text
	out.add_theme_font_size_override("font_size", maxi(size, MIN_TEXT))
	out.add_theme_color_override("font_color", color)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


static func button(text: String, on_press: Callable, accent: Color = Palette.YOU, height: float = MIN_TOUCH) -> Button:
	var out := Button.new()
	out.text = text
	out.custom_minimum_size = Vector2(0, maxf(height, MIN_TOUCH))
	out.add_theme_font_size_override("font_size", 24)
	out.add_theme_stylebox_override("normal", box(Color(accent, 0.18), 14, Color(accent, 0.8), 2))
	out.add_theme_stylebox_override("hover", box(Color(accent, 0.18), 14, Color(accent, 0.8), 2))
	out.add_theme_stylebox_override("pressed", box(Color(accent, 0.42), 14, accent, 2))
	out.add_theme_stylebox_override("disabled", box(Color(Palette.PANEL, 0.7), 14, Color(Palette.MUTED, 0.3), 2))
	out.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	out.add_theme_color_override("font_color", Palette.TEXT)
	out.add_theme_color_override("font_disabled_color", Color(Palette.MUTED, 0.75))
	out.add_theme_constant_override("icon_max_width", 34)
	out.pressed.connect(on_press)
	return out


static func row(gap: int = 12) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", gap)
	return out


static func column(gap: int = 10) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", gap)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


static func card(color: Color = Color(Palette.PANEL_2, 0.75), border: Color = Color.TRANSPARENT) -> PanelContainer:
	var out := PanelContainer.new()
	out.add_theme_stylebox_override("panel", box(color, 14, border, 0 if border.a == 0.0 else 2))
	return out


static func picture(texture: Texture2D, side: float) -> TextureRect:
	var out := TextureRect.new()
	out.texture = texture
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	out.custom_minimum_size = Vector2(side, side)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func spacer() -> Control:
	var out := Control.new()
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## A price in icons, red where the base can't pay it. have: Empire.resources(), or {} not to check.
static func price(cost: Dictionary, have: Dictionary = {}, size: int = 21) -> HBoxContainer:
	var out: HBoxContainer = row(6)
	for id: String in RESOURCES:
		var n: int = int(cost.get(id, 0))
		if n <= 0:
			continue
		out.add_child(picture(Plan.icon(id), size + 5))
		var short: bool = have.has(id) and int(have[id]["amount"]) < n
		out.add_child(label(Clock.number(n), size, Palette.DANGER if short else Palette.TEXT))
	return out


static func seconds(s: int, size: int = 21) -> HBoxContainer:
	var out: HBoxContainer = row(6)
	out.add_child(picture(Plan.icon("clock"), size + 3))
	out.add_child(label(Clock.short(s), size, Palette.MUTED))
	return out


## 1550 as "15.5", 1500 as "15".
## places: 2 where quarters of a percent matter.
static func percent(bp: int, places: int = 1) -> String:
	return ("%.*f" % [places, bp / 100.0]).rstrip("0").trim_suffix(".")


## "120 Alloy, 40 Energy", for sentences.
static func words(amounts: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in RESOURCES:
		if int(amounts.get(id, 0)) > 0:
			parts.append("%s %s" % [Clock.number(int(amounts[id])), S.t("resource." + id)])
	return ", ".join(parts)


## "8 Troopers, 2 Hornet"
static func army_words(army: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in army:
		if int(army[id]) > 0:
			parts.append("%d %s" % [int(army[id]), S.t("unit.%s.short" % id)])
	return ", ".join(parts)


static func bar(color: Color, height: float = 14.0) -> ProgressBar:
	var out := ProgressBar.new()
	out.show_percentage = false
	out.custom_minimum_size = Vector2(0, height)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.max_value = 1.0
	out.step = 0.0
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_stylebox_override("background", box(Color(0, 0, 0, 0.45), 7, Color.TRANSPARENT, 0, 0))
	out.add_theme_stylebox_override("fill", box(color, 7, Color.TRANSPARENT, 0, 0))
	return out
