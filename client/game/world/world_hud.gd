extends "res://game/hud_base.gd"
## The sector map's interface: a clean map until something is tapped, then a card
## slides up from the bottom with what's known and the orders that fit. Choosing
## who goes happens in the same place, in reach of a thumb. Buttons at the sides jump
## home and follow your armies; arrows at the edges point to what matters off screen.
## It shows what scenes/world.gd hands it and reports taps as signals.

signal order_chosen(order: String)
signal send_chosen(order: String, army: Dictionary)
signal army_changed(army: Dictionary)
signal recall_chosen(march_id: Variant)
signal march_chosen(march_id: Variant)
signal spot_chosen(map_px: Vector2)
signal camp_chosen(site_id: String)
signal home_chosen
signal base_chosen
signal rift_chosen
signal card_closed

const EmpireRun := preload("res://game/empire_run.gd")
const UnitPortrait := preload("res://game/unit_portrait.gd")
const HeroPortrait := preload("res://game/hero_portrait.gd")
const WorldArt := preload("res://game/world/world_art.gd")
const WorldText := preload("res://game/world/world_text.gd")
const Clock := preload("res://game/world/clock.gd")
const Rank := preload("res://game/base/rank.gd")
const Garrison := preload("res://game/base/garrison.gd")
const Places := preload("res://game/region/places.gd")

## Room the shared frame takes (game/base/shell.gd): resources above, navigation below.
const TOP := 92.0
const BOTTOM := 112.0
const EDGE := 14.0
const ROW := 58.0
const HOLD_S := 0.35  # + and - repeat when held this long
const ARROW := 30.0

var config: RefCounted
var army: Dictionary = {}
var commander: String = ""  # who leads it, or ""
var _leaders: Array = []  # commanders free to lead, as the empire lists them
var _leader: Button
var _picker: Control  # who leads, over everything, while it is open
var _card: PanelContainer
var _slide: float = 0.0
var _rows: Dictionary = {}
var _troops: Dictionary = {}
var _order: String = ""
var _limit: int = 0
var _supply: Label
var _bar: Control
var _facts: Label
var _detour: Button
var _detour_to: String = ""
var _risks: VBoxContainer
var _risks_shown: Array = []
var _matchup: HBoxContainer
var _go: Button
var _hold: Array = []  # [unit id, +1 or -1] while a finger holds the button
var _hold_t: float = 0.0
var _hold_next: float = 0.0  # when it counts again
var _armies := VBoxContainer.new()
var _army_buttons: Dictionary = {}
var _arrows := Control.new()
var _places := PackedVector2Array()  # where each pointer is drawn
var _pointers: Array = []  # [map spot, screen spot, color, icon, text]
var top: float = TOP  # what the shared frame takes above, with its alarm
var low: float = BOTTOM  # what the shared frame takes at the bottom just now
var _alarm := Control.new()
var _alarm_beat: float = 3.2
var _alarm_t: float = 0.0
var _timers: Array = []  # [Label, string key, unix end]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	get_viewport().size_changed.connect(_fit)
	_alarm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_alarm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alarm.visible = false
	_alarm.draw.connect(_draw_alarm)
	_alarm.resized.connect(_alarm.queue_redraw)
	add_child(_alarm)
	_arrows.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrows.draw.connect(_draw_arrows)
	add_child(_arrows)
	_armies.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)  # out of the sky, where the thrones stand
	_armies.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_armies.offset_left = EDGE
	_armies.add_theme_constant_override("separation", 6)
	_armies.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_armies)
	var sides := VBoxContainer.new()
	sides.name = "sides"
	sides.add_theme_constant_override("separation", 10)
	sides.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sides.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	sides.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sides.offset_right = -EDGE
	sides.offset_bottom = -BOTTOM - 16.0
	add_child(sides)
	for entry: Array in [["home", home_chosen, "world.find_home"], ["base", base_chosen, "world.to_base"]]:
		var button: Button = _button("", func() -> void: (entry[1] as Signal).emit())
		button.name = entry[0]
		button.icon = WorldArt.icon(entry[0])
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_color_override("icon_normal_color", Palette.YOU)
		button.custom_minimum_size = Vector2(76, 76)
		button.tooltip_text = S.t(entry[2])
		var solid := button.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		solid.bg_color = Color(Palette.PANEL, 0.92)
		button.add_theme_stylebox_override("normal", solid)
		button.add_theme_stylebox_override("hover", solid)
		sides.add_child(button)


func _process(delta: float) -> void:
	(get_node("sides") as Control).offset_bottom = -low - 16.0
	_armies.offset_bottom = -low - 16.0
	_armies.visible = _card == null
	if _alarm.visible:
		_alarm_t += delta * _alarm_beat
		_alarm.modulate.a = 0.55 + 0.45 * sin(_alarm_t)  # a slow swell, never a flash
	if _card != null:
		_slide = minf(1.0, _slide + delta * 7.0)
		_place_card()
	if not _hold.is_empty():
		_hold_t += delta
		while not _hold.is_empty() and _hold_t > _hold_next:
			_hold_next += 0.09 if _hold_t < 1.4 else 0.03
			_change(_hold[0], _hold[1])


## The parts of the screen its buttons cover.
func covers() -> Array:
	var out: Array = (get_node("sides") as Control).get_children().map(func(one: Control) -> Rect2: return one.get_global_rect())
	for one: Control in _armies.get_children():
		if one.visible:
			out.append(one.get_global_rect())
	return out


## While someone is coming for you the edges of the screen burn red, faster as they get close.
func set_alarm(on: bool, seconds_left: int) -> void:
	_alarm.visible = on
	if on:
		_alarm_beat = 7.0 if seconds_left < 30 else 3.2


func _draw_alarm() -> void:
	var deep: float = 70.0
	var clear := Color(Palette.DANGER, 0.0)
	var red := Color(Palette.DANGER, 0.36)
	var a := Vector2(0, TOP)
	var b := Vector2(size.x, size.y - BOTTOM)
	for side: Array in [[a, Vector2(a.x, b.y), Vector2(deep, 0)], [Vector2(b.x, a.y), b, Vector2(-deep, 0)], [a, Vector2(b.x, a.y), Vector2(0, deep)], [Vector2(a.x, b.y), b, Vector2(0, -deep)]]:
		_alarm.draw_polygon(PackedVector2Array([side[0], side[1], side[1] + side[2], side[0] + side[2]]), PackedColorArray([red, red, clear, clear]))


# --- The card -------------------------------------------------------------------------------

func card_open() -> bool:
	return _card != null


## How far the card reaches up from the bottom of the screen.
func card_height() -> float:
	return BOTTOM + (_card.get_combined_minimum_size().y if _card != null else 0.0)


func close_card() -> void:
	_close_picker()
	_order = ""
	_hold = []
	_timers.clear()
	_rows.clear()
	if _card != null:
		_card.queue_free()
		_card = null
	(get_node("sides") as Control).show()


## A new card with its title bar. Returns the column to fill.
func _open_card(icon: Texture2D, title: String, about: String, accent: Color) -> VBoxContainer:
	var was_open: bool = _card != null
	close_card()
	_card = PanelContainer.new()
	var style := _panel_style(Color(Palette.PANEL, 0.97), 0)
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_detail = 1
	style.border_color = Color(accent, 0.75)
	style.border_width_top = 3
	style.content_margin_bottom = 14
	_card.add_theme_stylebox_override("panel", style)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	_slide = 1.0 if was_open else 0.0
	(get_node("sides") as Control).hide()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_card.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var badge := _icon(icon, 44)
	badge.modulate = accent
	row.add_child(badge)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", -2)
	row.add_child(words)
	var heading := _label(title, 28)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(heading)
	words.add_child(_label(about, 20, accent))
	var close := _button("✕", func() -> void: card_closed.emit(), Palette.MUTED)
	close.name = "close"
	close.custom_minimum_size = Vector2(64, 56)
	_compact(close)
	row.add_child(close)
	return column


func _place_card() -> void:
	var tall: float = _card.get_combined_minimum_size().y
	var eased: float = 1.0 - pow(1.0 - _slide, 3.0)
	_card.size = Vector2(size.x, tall)
	_card.position = Vector2(0.0, size.y - BOTTOM - tall + (1.0 - eased) * 160.0)
	_card.modulate.a = eased


## What stands on a site. orders: what you can do there, best first ("base" and "rift" too).
## refused: order -> why it can't be given now. holder: whose army works there, or "". rank_said: [text, color, rank] of whoever is there, or []. enemy_said: [text, color] of an enemy, or [].
func show_site(site: Dictionary, whose: String, tiles_away: int, orders: Array, refused: Dictionary, holder: String, now: int, rank_said: Array = [], enemy_said: Array = []) -> void:
	var accent: Color = WorldArt.color(whose)
	var about: String = WorldText.whose(site, whose)
	if int(site["level"]) > 0:
		about = S.t("world.level_of", [int(site["level"]), about])
	if tiles_away > 0:
		about += "  ·  " + S.t("world.away", [tiles_away])
	var badge: String = {"yours": "yours", "guild": "guild", "rival": "rival", "chorus": "rift" if site["kind"] == "rift" else "chorus"}.get(whose, "gather")
	var column: VBoxContainer = _open_card(WorldArt.icon(badge), WorldText.site_name(site), about, accent)
	if int(site.get("respawns", 0)) > now:
		var back := _label("", 22, Palette.MUTED)
		column.add_child(back)
		_timers.append([back, "world.respawns", int(site["respawns"])])
		tick(now)
		return
	if Places.is_ship(site):
		_add_ship(column, whose)
	var known: Dictionary = site.get("known", {})
	if not known.is_empty():
		_add_report(column, known, whose, now)
	else:
		var hint: String = "world.about." + String(site["kind"])
		if S.has(hint):
			column.add_child(_wrapped(S.t(hint), 21, Palette.MUTED))
	if not rank_said.is_empty():
		var line: Control = _risk(rank_said)
		line.name = "Ranks"
		column.add_child(line)
	if not enemy_said.is_empty():
		var line: Control = _risk(enemy_said)
		line.name = "Enemy"
		column.add_child(line)
	if site["kind"] == "wreck":
		_add_wreck(column, site, now)
	if int(site.get("amount", 0)) > 0:
		column.add_child(_label(S.t("world.holds", [Clock.number(int(site["amount"]))]), 22))
	if not holder.is_empty():
		column.add_child(_label(S.t("world.held_by." + String(site["kind"]), [holder]), 22, Palette.RIVAL))
	if int(site.get("leaves_at", 0)) > now:  # friends hold it
		column.add_child(_wrapped(Garrison.words(site["id"], int(site["leaves_at"])), 21, Palette.EYE))
	_add_orders(column, orders, refused)


## A base with the rare look: a picture of it in its owner's light, and what it is.
func _add_ship(column: VBoxContainer, whose: String) -> void:
	var picture := TextureRect.new()
	picture.name = "Ship"
	picture.texture = load("res://art/world/fallen_ship.webp")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size.y = 190
	picture.clip_contents = true
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.material = Places.Forts.ship_light(whose)
	column.add_child(picture)
	column.add_child(_wrapped(S.t("world.look.fallen_ship"), 21, Palette.TEXT))


func show_ground(tile: Vector2i, tiles_away: int) -> void:
	var column: VBoxContainer = _open_card(WorldArt.icon("camp"), S.t("world.ground"), S.t("world.ground_at", [tile.x, tile.y, tiles_away]), Palette.YOU)
	column.add_child(_wrapped(S.t("world.about.ground"), 21, Palette.MUTED))
	_add_orders(column, ["camp"])


func show_march(march: Dictionary, whose: String, danger: bool, from: String, to: String, leader: String, now: int, site: Dictionary = {}, orders: Array = [], refused: Dictionary = {}) -> void:
	var accent: Color = Palette.DANGER if danger else WorldArt.color(whose)
	var at_wreck: bool = site.get("kind", "") == "wreck" and march["phase"] == "busy"
	var key: String = "world.march." + ("back" if march["phase"] == "back" else String(march["order"]) + (".wreck" if at_wreck else ".busy" if march["phase"] == "busy" else ""))
	var title: String = S.t("world.march.at_you") if danger else S.t("raids.turning.title") if march.get("turns", false) else S.t(key)
	var column: VBoxContainer = _open_card(WorldArt.icon("danger" if danger else "return" if march["phase"] == "back" else march["order"]), title, S.t("world.march.way", [from, to]), accent)
	if march.get("turns", false):
		column.add_child(_wrapped(S.t("raids.turns"), 21, Palette.CLAN))
	var known: Dictionary = march.get("army", {})
	if not known.is_empty():
		column.add_child(_army_chips(known, whose))
		var hurt: int = 0
		for id: String in march.get("wounded", {}):
			hurt += int(march["wounded"][id])
		if hurt > 0:
			column.add_child(_label(S.t("world.wounded", [hurt]), 20, Palette.RIVAL))
		var load: Dictionary = march.get("load", {})
		if load.values().any(func(n: Variant) -> bool: return int(n) > 0):
			var row := _flow()
			for id: String in load:
				row.add_child(_chip(Art.texture(WorldArt.DIR + "deposit_%s.svg" % id), int(load[id])))
			column.add_child(row)
	elif march["order"] != "scout":
		column.add_child(_wrapped(S.t("world.march.unknown"), 21, Palette.MUTED))
	if at_wreck:
		_add_wreck(column, site, now)
	var due: int = WorldText.due(march)
	if due > now and site.get("kind", "") == "gate" and march["phase"] == "busy":
		column.add_child(_wrapped(Garrison.words(site["id"], due), 22, Palette.EYE))
	elif due > now and not at_wreck:
		var line := _label("", 24)
		column.add_child(line)
		_timers.append([line, "world.march.home_in" if march["phase"] == "back" else "world.march.done_in" if march["phase"] == "busy" else "world.march.arrives_in", due])
		tick(now)
	if whose == WorldArt.YOURS and march["phase"] != "back":
		var text: String = S.t("world.retreat" if march["phase"] == "busy" else "world.recall")
		var back := _button(text, func() -> void: recall_chosen.emit(march["id"]))
		back.name = "recall"
		column.add_child(back)
		column.add_child(_wrapped(S.t("world.recall_note"), 18, Palette.MUTED))
	if not orders.is_empty():
		_add_orders(column, orders, refused)


## A piece of a crashed ship: when it opens or closes, what it pays, and what your army has so far.
func _add_wreck(column: VBoxContainer, site: Dictionary, now: int) -> void:
	var line := _label("", 24)
	column.add_child(line)
	var shut: bool = now < int(site["opens_at"])
	_timers.append([line, "world.wreck.opens_in" if shut else "world.wreck.closes_in", int(site["opens_at"] if shut else site["closes_at"])])
	tick(now)
	for one: Array in [["world.wreck.so_far", site.get("stripped", {})], ["world.wreck.pays", site["pays"]]]:
		if (one[1] as Dictionary).is_empty():
			continue
		var row := _flow()
		row.add_child(_label(S.t(one[0]), 20, Palette.MUTED))
		for id: String in one[1]:
			if int(one[1][id]) > 0 or one[0] == "world.wreck.so_far":
				row.add_child(_chip(Art.texture(WorldArt.DIR + "deposit_%s.svg" % id), int(one[1][id])))
		column.add_child(row)


## Every second: the times on the card and beside your armies.
func tick(now: int) -> void:
	for entry: Array in _timers:
		if is_instance_valid(entry[0]):
			(entry[0] as Label).text = S.t(entry[1], [Clock.ticking(maxi(0, entry[2] - now)), Clock.at(entry[2], now)])


func _add_orders(column: VBoxContainer, orders: Array, refused: Dictionary = {}) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for order: String in orders:
		var accent: Color = {"attack": Palette.DANGER, "ambush": Palette.DANGER, "rift": Palette.HIVE}.get(order, Palette.YOU)
		var button := _button(S.t("world.order." + order), func() -> void:
			match order:
				"base":
					base_chosen.emit()
				"rift":
					rift_chosen.emit()
				_:
					order_chosen.emit(order)
		, accent)
		button.name = "Order_" + order
		button.disabled = refused.has(order)
		button.icon = WorldArt.icon(order)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 30)
		button.add_theme_color_override("icon_normal_color", accent)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	column.add_child(row)
	var said: Array = []
	for order: String in orders:
		if refused.has(order) and not said.has(refused[order]):
			said.append(refused[order])
			column.add_child(_wrapped(refused[order], 19, Palette.RIVAL))


## A scout's report: how old it is, the army, the towers and what there is to take.
func _add_report(column: VBoxContainer, known: Dictionary, whose: String, now: int) -> void:
	var minutes: int = maxi(0, now - int(known.get("at", now))) / 60
	var stale: bool = _is_stale(known, now)
	column.add_child(_warning(S.t("world.stale", [minutes])) if stale else _label(S.t("world.scouted_now") if minutes < 1 else S.t("world.scouted_ago", [minutes]) if minutes < 120 else S.t("world.scouted_hours", [minutes / 60]), 19, Palette.MUTED))
	var there: Dictionary = known.get("army", {})
	column.add_child(_army_chips(there, whose) if not there.is_empty() else _label(S.t("world.no_army"), 21))
	var row := _flow()
	for id: String in _counted(known.get("towers", {})):
		var chip: Control = _chip(Art.tower_head(id), _counted(known["towers"])[id])
		(chip.get_child(0) as Control).material = WorldArt.material(whose)
		row.add_child(chip)
	for id: String in known.get("resources", {}):
		var held: Variant = known["resources"][id]
		row.add_child(_chip(Art.texture(WorldArt.DIR + "deposit_%s.svg" % id), int(held["amount"]) if held is Dictionary else int(held)))
	if row.get_child_count() > 0:
		column.add_child(row)
	else:
		row.free()


## Whether a scout's report is too old to trust.
static func _is_stale(known: Dictionary, now: int) -> bool:
	return now >= int(known.get("stale_at", now + 1))


## A line with a warning sign before it.
func _warning(text: String, color: Color = Palette.RIVAL) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var sign := _icon(WorldArt.icon("danger"), 24)
	sign.modulate = color
	row.add_child(sign)
	var words := _wrapped(text, 20, color)
	words.custom_minimum_size.x = size.x - 72.0
	row.add_child(words)
	return row


## Towers come as a list or as counts; either way, as counts.
static func _counted(towers: Variant) -> Dictionary:
	if towers is Dictionary:
		return towers
	var out: Dictionary = {}
	for one: Variant in towers:
		var id: String = one if one is String else String(one.get("tower", one.get("id", "")))
		out[id] = int(out.get(id, 0)) + (int(one.get("count", 1)) if one is Dictionary else 1)
	return out


func _army_chips(there: Dictionary, whose: String) -> Control:
	var row := _flow()
	for id: String in there:
		if int(there[id]) <= 0:
			continue
		if config != null and config.unit_ids().has(id):
			var chip := HBoxContainer.new()
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			LongPress.attach(chip, func() -> void: unit_info_pressed.emit(id))
			var picture: Control = UnitPortrait.make(id, 46, whose)
			chip.add_child(picture)
			chip.add_child(_label("×%d" % int(there[id]), 22))
			row.add_child(chip)
		else:
			row.add_child(_chip(Art.alien(id), int(there[id])))
	return row


func _flow() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 18)
	return row


func _chip(texture: Texture2D, count: int) -> Control:
	var chip := HBoxContainer.new()
	chip.add_theme_constant_override("separation", 4)
	chip.add_child(_icon(texture, 40))
	chip.add_child(_label("×%d" % count if count < 1000 else Clock.number(count), 22))
	return chip


func _icon(texture: Texture2D, side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(side, side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var label := _label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(size.x - 40.0, 0.0)
	return label


# --- Who goes --------------------------------------------------------------------------------------

## Choose an army for an order. troops: unit id -> how many are at home. last: the army sent
## before. leaders: the commanders who are free.
func show_army(order: String, target_name: String, troops: Dictionary, last: Dictionary, leaders: Array = []) -> void:
	army = {}
	_leaders = leaders
	commander = leaders[0]["id"] if not leaders.is_empty() else ""
	_troops = troops
	var accent: Color = Palette.DANGER if order in ["attack", "ambush"] else Palette.YOU
	var column: VBoxContainer = _open_card(WorldArt.icon(order), S.t("world.order." + order), target_name, accent)
	_order = order
	if troops.is_empty():
		column.add_child(_wrapped(S.t("world.nobody_home"), 22, Palette.MUTED))
		_add_orders(column, ["base"])
		return
	for id: String in troops:
		column.add_child(_unit_row(id))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	_supply = _label("", 23)
	line.add_child(_supply)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.draw.connect(_draw_bar)
	line.add_child(_bar)
	column.add_child(line)
	if not leaders.is_empty():
		_leader = _button("", _pick_leader)
		_leader.name = "leader"
		_leader.custom_minimum_size = Vector2(0, 52)
		_leader.add_theme_font_size_override("font_size", 21)
		_leader.add_theme_constant_override("icon_max_width", 40)
		_leader.expand_icon = true
		_compact(_leader)
		column.add_child(_leader)
		_show_leader()
	_matchup = HBoxContainer.new()
	_matchup.custom_minimum_size = Vector2(0, 34)
	_matchup.add_theme_constant_override("separation", 6)
	column.add_child(_matchup)
	_facts = _label("", 22)
	column.add_child(_facts)
	_detour = _button("", func() -> void: camp_chosen.emit(_detour_to), Palette.RIVAL)
	_detour.name = "detour"
	_detour.icon = WorldArt.icon("danger")
	_detour.custom_minimum_size = Vector2(0, 56)
	_detour.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_detour.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detour.add_theme_font_size_override("font_size", 21)
	_detour.add_theme_constant_override("icon_max_width", 24)
	_detour.visible = false
	_compact(_detour)
	column.add_child(_detour)
	_risks = VBoxContainer.new()
	_risks.add_theme_constant_override("separation", 4)
	column.add_child(_risks)
	_risks_shown = []
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	var again := _button(S.t("world.last_army"), func() -> void: set_army(last))
	again.name = "last_army"
	again.disabled = last.is_empty()
	var full := _button(S.t("world.fill"), _fill)
	full.name = "fill"
	_go = _button("", func() -> void: send_chosen.emit(_order, army), accent)
	_go.name = "Send"
	for button: Button in [again, full, _go]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	_go.size_flags_stretch_ratio = 1.5


## What the empire says about the army as it stands: {"seconds", "supply", "supply_limit", "carry", "blocked"}.
func show_preview(preview: Dictionary, now: int, reason: String) -> void:
	if _order.is_empty() or _rows.is_empty():
		return
	_limit = int(preview.get("supply_limit", 0))
	var used: int = int(preview.get("supply", 0))
	_supply.text = S.t("world.supply", [used, _limit])
	_bar.queue_redraw()
	for id: String in _rows:
		(_rows[id]["count"] as Label).text = str(int(army.get(id, 0)))
		(_rows[id]["less"] as Button).disabled = int(army.get(id, 0)) == 0
		(_rows[id]["more"] as Button).disabled = not _can_add(id)
	for child in _matchup.get_children():
		child.queue_free()
	if used == 0:
		_matchup.add_child(_label(S.t("world.pick_army"), 20, Palette.MUTED))
	elif _order in ["attack", "ambush", "camp", "reinforce"]:
		var facing: Dictionary = EmpireRun.current().matchups(army)
		for grade: String in ["strong", "weak"]:
			if facing[grade].is_empty():
				continue
			_matchup.add_child(_label(S.t("world.army." + grade), 20, Palette.YOU if grade == "strong" else Palette.RIVAL))
			for klass: String in facing[grade]:
				_matchup.add_child(_icon(Art.icon(klass), 28))
			_matchup.add_child(_gap(16))
	var seconds: int = int(preview.get("seconds", 0))
	_facts.text = "" if seconds <= 0 else S.t("world.travel", [Clock.ticking(seconds), Clock.at(now + seconds, now)])
	if _order in ["attack", "gather"] and int(preview.get("carry", 0)) > 0:
		_facts.text += "  ·  " + S.t("world.carry", [Clock.number(int(preview["carry"]))])
	if used > 0 and not reason.is_empty():
		_facts.text = reason
	_facts.add_theme_color_override("font_color", Palette.RIVAL if used > 0 and not reason.is_empty() else Palette.TEXT)
	_go.disabled = used == 0 or not reason.is_empty()
	_go.text = S.t("world.send") if seconds <= 0 or used == 0 else S.t("world.send_in", [Clock.ticking(seconds)])


## Whose camp makes the way longer; a tap goes to it. words: "" if the way is open.
func show_detour(words: String, camp: String) -> void:
	if _order.is_empty() or _rows.is_empty():
		return
	_detour_to = camp
	_detour.text = words
	_detour.visible = not words.is_empty()
	_detour.get_parent().add_theme_constant_override("separation", 10 if words.is_empty() else 6)  # so a full card still clears the frame on the shortest phones


## Everyone who is free, and nobody, over the card. A tap beside them changes nothing.
func _pick_leader() -> void:
	_close_picker()
	_picker = Control.new()
	_picker.name = "LeaderPicker"
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_picker)
	var shade := Button.new()
	shade.name = "Beside"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var dark := StyleBoxFlat.new()
		dark.bg_color = Color(0, 0, 0, 0.45)
		shade.add_theme_stylebox_override(state, dark)
	shade.pressed.connect(_close_picker)
	_picker.add_child(shade)
	var sheet := PanelContainer.new()
	var style := _panel_style(Color(Palette.PANEL, 0.99), 0)
	style.border_color = Color(Palette.YOU, 0.75)
	style.border_width_top = 3
	style.content_margin_bottom = 18
	sheet.add_theme_stylebox_override("panel", style)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sheet.offset_bottom = -BOTTOM
	_picker.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	sheet.add_child(column)
	column.add_child(_label(S.t("heroes.pick"), 26))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	for one: Dictionary in _leaders:
		grid.add_child(HeroPortrait.tile(one, one["id"] == commander, _lead_with.bind(one["id"]), 116))
	var nobody := _button(S.t("heroes.nobody"), _lead_with.bind(""))
	nobody.name = "Commander_nobody"
	nobody.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nobody.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_child(nobody)


func _close_picker() -> void:
	if _picker != null:
		_picker.queue_free()
		_picker = null


func _lead_with(who: String) -> void:
	_close_picker()
	commander = who
	_show_leader()
	army_changed.emit(army)


func _show_leader() -> void:
	_leader.icon = null
	_leader.text = S.t("world.no_leader")
	for one: Dictionary in _leaders:
		if one["id"] == commander:
			_leader.icon = HeroPortrait.icon(commander)
			_leader.text = S.t("world.leader", [S.t("commander." + commander), int(one["level"])])


## What could go wrong, and what is at stake, said before it does: [[text, color], ...], with a veteran rank
## as a third where a badge says it better than the warning sign, 0 for none.
func show_risks(risks: Array) -> void:
	if _order.is_empty() or _rows.is_empty() or risks == _risks_shown:
		return
	_risks_shown = risks
	for child in _risks.get_children():
		child.queue_free()
	for risk: Array in risks:
		_risks.add_child(_risk(risk))


func _risk(risk: Array) -> Control:
	if risk.size() < 3:
		return _warning(risk[0], risk[1])
	return Rank.line(risk[2], risk[0], risk[1], 40.0) if int(risk[2]) > 0 else _wrapped(risk[0], 22, risk[1])


func set_army(new_army: Dictionary) -> void:
	army = {}
	for id: String in new_army:
		for i in mini(int(new_army[id]), int(_troops.get(id, 0))):
			if not _can_add(id):
				break
			army[id] = int(army.get(id, 0)) + 1
	army_changed.emit(army)


## The strongest mix that fits: units in turns, the heaviest first.
func _fill() -> void:
	var ids: Array = _troops.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return EmpireRun.supply(a) > EmpireRun.supply(b))
	var added: bool = true
	while added:
		added = false
		for id: String in ids:
			if _can_add(id):
				army[id] = int(army.get(id, 0)) + 1
				added = true
	army_changed.emit(army)


func _supply_used() -> int:
	var sum: int = 0
	for id: String in army:
		sum += int(army[id]) * EmpireRun.supply(id)
	return sum


func _can_add(id: String) -> bool:
	return int(army.get(id, 0)) < int(_troops.get(id, 0)) and _supply_used() + EmpireRun.supply(id) <= _limit \
			and (config.unit(id).max_per_army <= 0 or int(army.get(id, 0)) < config.unit(id).max_per_army)


func _change(id: String, by: int) -> void:
	if by > 0 and not _can_add(id) or by < 0 and int(army.get(id, 0)) <= 0:
		_hold = []
		return
	army[id] = int(army.get(id, 0)) + by
	if army[id] == 0:
		army.erase(id)
	army_changed.emit(army)


func _unit_row(id: String) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, ROW)
	row.add_theme_constant_override("separation", 10)
	var about := HBoxContainer.new()
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	about.add_theme_constant_override("separation", 10)
	about.mouse_filter = Control.MOUSE_FILTER_STOP
	LongPress.attach(about, func() -> void: unit_info_pressed.emit(id))
	about.add_child(UnitPortrait.make(id, ROW))
	about.add_child(_icon(Art.icon(config.unit(id).unit_class), 24))
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -4)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(_label(S.t("unit." + id), 23))
	words.add_child(_label(S.t("world.unit_home", [int(_troops[id]), EmpireRun.supply(id)]), 17, Palette.MUTED))
	about.add_child(words)
	row.add_child(about)
	var less := _button("−", func() -> void: pass)
	var count := _label("0", 28, Palette.EYE)
	count.custom_minimum_size = Vector2(60, 0)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var more := _button("+", func() -> void: pass)
	for pair: Array in [[less, -1], [more, 1]]:
		var button: Button = pair[0]
		button.custom_minimum_size = Vector2(76, ROW)
		button.add_theme_font_size_override("font_size", 32)
		_compact(button)
		button.button_down.connect(func() -> void:
			_hold = [id, pair[1]]
			_hold_t = 0.0
			_hold_next = HOLD_S
			_change(id, pair[1])
		)
		button.button_up.connect(func() -> void: _hold = [])
	less.name = id + "_less"
	more.name = id + "_more"
	for part: Control in [less, count, more]:
		row.add_child(part)
	_rows[id] = {"count": count, "less": less, "more": more}
	return row


func _draw_bar() -> void:
	var whole := Rect2(Vector2.ZERO, _bar.size)
	var share: float = clampf(float(_supply_used()) / maxf(1.0, _limit), 0.0, 1.0)
	_bar.draw_rect(whole, Color(0, 0, 0, 0.5))
	_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(whole.size.x * share, whole.size.y)), Palette.YOU)
	_bar.draw_rect(whole, Color(Palette.YOU, 0.6), false, 2.0)


func _gap(wide: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(wide, 0)
	return gap


# --- Your armies, at the left -------------------------------------------------------------------------

## entries: [march id, order icon, text, color], one for each of your armies away.
func show_armies(entries: Array, slots: String) -> void:
	var seen: Dictionary = {"": true}
	for entry: Array in entries:
		seen[entry[0]] = true
		if not _army_buttons.has(entry[0]):
			var button := _button("", func() -> void: march_chosen.emit(entry[0]))
			button.custom_minimum_size = Vector2(112, 48)
			button.add_theme_font_size_override("font_size", 19)
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", 20)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_compact(button)
			var solid := button.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
			solid.bg_color = Color(Palette.PANEL, 0.88)
			button.add_theme_stylebox_override("normal", solid)
			button.add_theme_stylebox_override("hover", solid)
			_armies.add_child(button)
			_army_buttons[entry[0]] = button
		_army_buttons[entry[0]].icon = WorldArt.icon(entry[1])
		_army_buttons[entry[0]].text = entry[2]
	if not _army_buttons.has(""):
		var count := _label("", 20, Palette.MUTED)
		count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		count.add_theme_constant_override("outline_size", 6)
		_armies.add_child(count)
		_army_buttons[""] = count
	(_army_buttons[""] as Label).text = slots
	_armies.move_child(_army_buttons[""], 0)
	for id: Variant in _army_buttons.keys():
		if not seen.has(id):
			_army_buttons[id].queue_free()
			_army_buttons.erase(id)


# --- What's off screen ----------------------------------------------------------------------------------

## spots: [map spot, screen spot, color, icon id, text], for whatever deserves an arrow when it's out of sight.
func point_to(spots: Array) -> void:
	var inside: Rect2 = _clear_view()
	var before: int = _pointers.size()
	_pointers = spots.filter(func(p: Array) -> bool: return not inside.grow(24.0).has_point(p[1]))
	_places.clear()
	for p: Array in _pointers:  # two for the same way stand beside each other
		_places.append(_free_place(_pointer_at(p[1]), inside))
	if before > 0 or not _pointers.is_empty():
		_arrows.queue_redraw()


## The nearest place along its edge that no arrow has taken and that can be seen: beside it at the top and
## the bottom, above or below it at the sides. Never further in, where it would take the taps meant for what
## you look at. When there are more arrows than room, the last ones share.
func _free_place(at: Vector2, inside: Rect2) -> Vector2:
	var middle: Vector2 = inside.get_center()
	var along: Vector2 = Vector2.DOWN if absf(at.x - middle.x) > inside.size.x / 2.0 - ARROW - 24.0 else Vector2.RIGHT
	var toward: float = 1.0 if (at - middle).dot(along) < 0.0 else -1.0
	for i in 2 * _places.size() + 13:
		var here: Vector2 = at + along * ARROW * 2.7 * ceilf(i / 2.0) * (toward if i % 2 == 1 else -toward)
		if not _crowded(here) and (i == 0 or inside.has_point(here)):
			return here
	return at


func _crowded(at: Vector2) -> bool:
	for other: Vector2 in _places:
		if other.distance_to(at) < ARROW * 2.6:
			return true
	return covers().any(func(box: Rect2) -> bool: return box.grow(ARROW).has_point(at))


func _clear_view() -> Rect2:
	var under: float = card_height() if _card != null else low
	return Rect2(0.0, top, size.x, size.y - top - under)


## Where a pointer sits: on the edge of the clear part of the map, on the way to its spot.
func _pointer_at(spot: Vector2) -> Vector2:
	var room: Rect2 = _clear_view().grow(-ARROW - 22.0)
	var middle: Vector2 = room.get_center()
	var way: Vector2 = spot - middle
	var reach: float = minf(room.size.x / 2.0 / maxf(absf(way.x), 0.01), room.size.y / 2.0 / maxf(absf(way.y), 0.01))
	return middle + way * minf(reach, 1.0)


func _draw_arrows() -> void:
	var font: Font = ThemeDB.fallback_font
	for i in _pointers.size():
		var p: Array = _pointers[i]
		var at: Vector2 = _places[i]
		var way: Vector2 = (p[1] - at).normalized()
		var tip: Vector2 = at + way * (ARROW + 13.0)
		_arrows.draw_circle(at, ARROW + 3.0, Color(0, 0, 0, 0.4))
		_arrows.draw_colored_polygon(PackedVector2Array([tip, at + way.rotated(0.62) * ARROW, at + way.rotated(-0.62) * ARROW]), p[2])
		_arrows.draw_circle(at, ARROW, Color(0.05, 0.08, 0.15, 0.95))
		_arrows.draw_arc(at, ARROW, 0.0, TAU, 40, p[2], 3.0, true)
		_arrows.draw_texture_rect(WorldArt.icon(p[3]), Rect2(at - Vector2(17, 17), Vector2(34, 34)), false, p[2])
		if not String(p[4]).is_empty():
			var wide: float = font.get_string_size(p[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			var left: float = clampf(at.x - wide / 2.0, 8.0, size.x - wide - 8.0)
			_arrows.draw_string_outline(font, Vector2(left, at.y + ARROW + 22.0), p[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 7, Color(0, 0, 0, 0.85))
			_arrows.draw_string(font, Vector2(left, at.y + ARROW + 22.0), p[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, p[2])


## A tap on an arrow takes you there. Returns true when it hit one.
func tap_pointer(at: Vector2) -> bool:
	for i in _pointers.size():
		if _places[i].distance_to(at) < ARROW + 12.0:
			spot_chosen.emit(_pointers[i][0])
			return true
	return false
