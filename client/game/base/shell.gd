extends Control
## The frame around the empire game's screens: resources and builders along the
## top, an alarm when an attack is on its way, the navigation along the bottom, and
## the sheets that open over them (reports, army, guild, buildings). It keeps the
## empire moving. Put one on a CanvasLayer with current set to "base" or "map"
## before adding it, and keep TOP and BOTTOM clear.

## What just happened, from Empire.advance(): the screen redraws what it shows.
signal news(events: Array)
## Something the player did went through; read the state again.
signal acted
## A building to point out, by its type or its id; the base screen glides to it.
signal show_building(what: String)

## The list wants an empty plot shown.
signal show_plot(type: String)

const EmpireRun := preload("res://game/empire_run.gd")
const Look := preload("res://game/base/look.gd")
const Clock := preload("res://game/base/clock.gd")
const Plan := preload("res://game/base/plan.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")
const Panel_ := preload("res://game/base/panel.gd")
const BuildingsPanel := preload("res://game/base/buildings_panel.gd")
const BuildingPanel := preload("res://game/base/building_panel.gd")
const Art := preload("res://game/art.gd")
const Raids := preload("res://game/base/raids.gd")
const Threats := preload("res://game/base/threats.gd")
const GuildPanel := preload("res://game/base/guild_panel.gd")
const Chances := preload("res://game/base/chances.gd")
const Thrones := preload("res://game/base/thrones.gd")
const Moment := preload("res://game/base/throne_moment.gd")
const RankMoment := preload("res://game/base/rank_moment.gd")
const Garrison := preload("res://game/base/garrison.gd")
const Rank := preload("res://game/base/rank.gd")
const BattleShow := preload("res://game/world/battle_show.gd")
const Swarm := preload("res://game/base/swarm.gd")
const Advice := preload("res://game/base/advice.gd")
const Guide := preload("res://game/base/guide.gd")
const PANELS := {
	"away": "res://game/base/away_panel.gd",
	"army": "res://game/base/army_panel.gd",
	"reports": "res://game/base/reports_panel.gd",
	"guild": "res://game/base/guild_panel.gd",
	"building": "res://game/base/building_panel.gd",
	"buildings": "res://game/base/buildings_panel.gd",
	"plot": "res://game/base/plot_panel.gd",
	"ranks": "res://game/base/ranks_panel.gd",
	"lost": "res://game/base/lost_panel.gd",
	"alarm": "res://game/base/alarm_panel.gd",
	"chances": "res://game/base/chances_panel.gd",
	"thrones": "res://game/base/thrones_panel.gd",
	"more": "res://game/base/more_panel.gd",
	"heroes": "res://game/base/heroes_panel.gd",
}

const TOP := 92.0
const BOTTOM := 112.0
const NAV := ["base", "army", "map", "reports", "guild", "ranks"]
## A sheet ignores taps for a moment after it opens: a double tap must not also press what appeared.
const LOCK_MS := 350
const TOAST_SECONDS := 2.2
## The alarm shows this many threats besides the first; its sheet has them all.
const SLIM := 2

var current: String = "base"
## True while the map plays battles where they happen and says how they went itself.
var shows_battles: bool = false
## True while the screen shows something of its own at the bottom: the guide's banner stays away.
var quiet: bool = false:
	set(value):
		if value != quiet:
			quiet = value
			if is_node_ready():
				_guide.refresh()
				_show_list()
				_show_alarm()
				_show_chances()
				_place_toast()

var _chips: Dictionary = {}  # resource -> [label, bar]
var _builders: Label
var _badge: Label
var _list: Button  # on the base: every building on one page
var _list_badge: Label
## What's coming, most pressing first (threats.gd), without what the player let go.
var threats: Array = []
var _alarm_key: Array = []  # the ids the bar shows, how many there are, and how many march in the first
var _alarm_ms: int = 0  # when it last turned to another threat: a tap meant for the one before doesn't count
var _alarm_stake: HBoxContainer
var _alarm_more: Label
var _others: VBoxContainer  # the next ones, a slim row each
var _chances: VBoxContainer  # what opened out there, on the base while nothing threatens
var _chances_key: Array = []
var _moment: Control  # a big moment of a war, or a new rank, over everything
var _moments: Array = []  # the ones waiting behind it
var _alarm: Button
var _alarm_text: Label
var _alarm_icon: TextureRect
var _alarm_clock: Label
var _answers: HBoxContainer
var _vignette: TextureRect
var _nav: Dictionary = {}
var _toast: PanelContainer
var _toast_text: Label
var _toast_left: float = 0.0
var _toasts: PackedStringArray = []
var _shade: ColorRect
var _sheet: PanelContainer
var _title: Label
var _scroll: ScrollContainer
var _panel: Panel_
var _panel_name: String = ""
var _opened_ms: int = 0
var _finger: bool = false  # one is down
var _stale: bool = false  # news came while it was: the sheet is built again once it lifts
var _beat: float = 0.0
var _guide: Guide


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	get_viewport().size_changed.connect(_fit)
	_make_top()
	_make_vignette()
	_make_alarm()
	_make_list()
	_guide = Guide.new()
	_guide.shell = self
	add_child(_guide)
	_make_sheet()
	_make_nav()
	_make_toast()
	refresh()


func _enter_tree() -> void:
	get_tree().quit_on_go_back = false


func _exit_tree() -> void:
	get_tree().quit_on_go_back = true


## The phone's back button closes what's open, then leads to the base, then out.
## Leaving the app saves, so the time away counts from then.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_finger = false  # its lifting may never be told
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if _moment != null:
				end_moment()
			elif covered():
				close()
			elif current == "map":
				go("base")
			else:
				EmpireRun.save()
				get_tree().quit()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			EmpireRun.save()
		NOTIFICATION_APPLICATION_RESUMED:
			if is_node_ready():
				beat()


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


## The part of the screen the bars leave open.
func area() -> Rect2:
	return Rect2(0, TOP, size.x, size.y - TOP - BOTTOM)


## How many pixels are taken at the bottom now: the navigation, and the guide's banner when it shows.
func low() -> float:
	return BOTTOM + (_guide.size.y + 24.0 if _guide != null and _guide.visible else 0.0)


## Where the open part of the screen starts now: under the bar, an alarm and what opened out there.
func busy_top() -> float:
	var out: float = TOP
	for stack: Control in [_alarm.get_parent(), _chances]:
		if stack != null and stack.visible:
			out = maxf(out, stack.position.y + stack.get_combined_minimum_size().y + 6.0)
	return out


## Whether a finger is on something that opens or does things.
func holds() -> bool:
	return _finger


func _process(delta: float) -> void:
	if _stale and not _finger:
		_stale = false
		if _panel != null:
			_rebuild()
	if _vignette.visible:
		_vignette.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.003)
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left / 0.3, 0.0, 1.0)
		_toast.visible = _toast_left > 0.0
	elif not _toasts.is_empty():
		_show_toast(_toasts[0])
		_toasts.remove_at(0)
	_beat += delta
	if _beat >= 1.0:
		_beat = 0.0
		beat()


## Once a second, and by tests: moves the empire to now and shows it.
func beat() -> void:
	var events: Array = EmpireRun.tick()
	refresh()
	if _panel != null and _panel_name in ["alarm", "chances", "thrones", "buildings"] and _panel.outdated():
		_stale = true  # built again as soon as no finger is on it
	if not events.is_empty():
		_tell(events)
		news.emit(events)
		if _panel != null and _panel_name != "alarm":
			# Never between a finger going down and up: the button under it would be gone, and the tap lost.
			_stale = _finger
			if not _finger:
				_rebuild()
	if _panel != null:
		_panel.tick()


## Sends a command, says done if it went through or why it didn't. Returns whether it did.
func send(what: String, args: Array = [], done: String = "") -> bool:
	var refused: String = EmpireRun.command(what, args)
	if not refused.is_empty():
		refuse(refused)
		return false
	if not done.is_empty():
		toast(done)
	changed()
	return true


## After a command went through: everything on screen reads the state again.
func changed() -> void:
	refresh()
	acted.emit()
	if _panel != null:
		_rebuild()


## Short news for what the player would want to know at once.
func _tell(events: Array) -> void:
	for e: Dictionary in events:
		var key: String = "news." + str(e["kind"])
		var fought: Dictionary = Swarm.report_of(e)
		if not fought.is_empty():
			if current != "base":  # the base shows the fight first
				tell_swarm(fought)
			continue
		match str(e["kind"]):
			"built":
				toast(S.t(key, [S.t("building." + str(e.get("type", ""))), e.get("level", 1)]))
			"researched":
				toast(S.t(key, [S.t("research." + str(e["node"])), int(e["level"])]))
			"trained":
				toast(S.t(key, [e.get("count", 1), S.t("unit.%s.short" % e.get("unit", ""))]))
			"battle":
				if not shows_battles:
					toast(S.t(key + (".won" if e.get("won", false) else ".lost")))
			"scouted", "scouted_by":
				toast(S.t(key, [e.get("from_name", "")]))
			"gate_taken":
				toast(S.t(key, [Threats.owner_name(str(e["by"])), e["name"] if not str(e["name"]).is_empty() else S.t("news.gate")]))
			"gate_ending":
				toast(S.t(key, [Garrison.title(str(e["name"])), Clock.short(int(e["ends"]) - EmpireRun.now())]))
			"guild_attacked":
				toast(S.t(key, [e["name"]]))
			"march_home":
				var died: int = Advice.count(e.get("died", {}))
				if died > 0:
					toast(S.t("news.no_bed", [died]))
			"wreck_down", "wreck_open":  # the base shows them; a word elsewhere, and none about one waved off
				if current != "base" and not Chances.dismissed.has(str(e["site"])):
					toast(S.t(key, [S.t("chance." + str(e["piece"]))]))
			"wreck_closed":
				pass
			"wreck_taken":
				if not Chances.dismissed.has(str(e["site"])):
					toast(S.t(key + (".you" if str(e["by"]) == EmpireRun.HOME else ""), [S.t("chance." + str(e["piece"])), e["name"]]))
			"war_announced", "throne_taken", "war_over":
				_moments.append(e)
				_next_moment()
			"rank_up", "season_over":
				# Several ranks from one homecoming are one moment
				_moments = _moments.filter(func(one: Dictionary) -> bool: return e["kind"] != "rank_up" or one["kind"] != "rank_up")
				_moments.append(e)
				_after_the_fight(events, _next_moment)
			"rank_lost":
				_after_the_fight(events, toast.bind(Rank.words(e)["title"]))
			"war_open":
				toast(S.t(key, [Thrones.title(str(e["throne"])), int(e["window"])]))
			"war_closed":
				toast(S.t(key, [Thrones.title(str(e["throne"])), int(e["window"])]))
			"goal_done":
				toast(S.t(key, [GuildPanel.reward_words(e)]))
			"march_arrived":  # the map shows the rest
				if e.get("gone", false) and str(e["order"]) != "ambush":
					toast(S.t("news.too_late"))
			"attack_incoming", "boost_started":
				pass  # the map and the alarm show these
			_:
				if S.has(key):
					toast(S.t(key))


## What a fight led to waits until the map has played it: it would give away who won.
func _after_the_fight(events: Array, then: Callable) -> void:
	if shows_battles and events.any(func(e: Dictionary) -> bool: return str(e["kind"]) == "battle"):
		get_tree().create_timer(BattleShow.FIGHT_S + 1.2).timeout.connect(then)
	else:
		then.call_deferred()


## The next big moment, once the one before is answered.
func _next_moment() -> void:
	if _moment != null or _moments.is_empty():
		return
	_moment = (RankMoment if RankMoment.KINDS.has(str(_moments[0]["kind"])) else Moment).new()
	_moment.shell = self
	_moment.size = size
	add_child(_moment)
	_moment.show_event(_moments.pop_front())


func end_moment() -> void:
	if _moment == null:
		return
	remove_child(_moment)
	_moment.queue_free()
	_moment = null
	_next_moment.call_deferred()


func tell_swarm(report: Dictionary) -> void:
	toast(S.t("news.swarm.won" if report["won"] else "news.swarm.lost"))


## Whether the Chorus is on its way to the base.
func swarm_nears() -> bool:
	return not Swarm.coming().is_empty()


# --- The bars ----------------------------------------------------------------------

func _make_top() -> void:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, TOP)
	var style: StyleBoxFlat = Look.box(Color(Palette.GROUND, 0.94), 0, Color.TRANSPARENT, 0, 10)
	style.border_color = Color(Palette.YOU, 0.3)
	style.border_width_bottom = 2
	bar.add_theme_stylebox_override("panel", style)
	add_child(bar)
	var row: HBoxContainer = Look.row(8)
	bar.add_child(row)
	for id: String in Look.RESOURCES:
		var chip: PanelContainer = Look.card(Color(Palette.PANEL_2, 0.7))
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.size_flags_stretch_ratio = 0.7 if id == "glass" else 1.0
		var inside: HBoxContainer = Look.row(8)
		chip.add_child(inside)
		inside.add_child(Look.picture(Plan.icon(id), 34))
		var column: VBoxContainer = Look.column(3)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		inside.add_child(column)
		var amount: Label = Look.label("0", 23)
		var full: ProgressBar = Look.bar(Look.RESOURCE_COLORS[id], 6)
		column.add_child(amount)
		column.add_child(full)
		row.add_child(chip)
		_chips[id] = [amount, full]
	var crew: PanelContainer = Look.card(Color(Palette.PANEL_2, 0.7))
	var crew_row: HBoxContainer = Look.row(6)
	crew.add_child(crew_row)
	crew_row.add_child(Look.picture(Plan.icon("builder"), 30))
	_builders = Look.label("0/2", 22)
	crew_row.add_child(_builders)
	row.add_child(crew)
	var more: Button = Look.button("", func() -> void: open("more"), Palette.MUTED, 60)
	more.name = "More"
	more.icon = Plan.icon("gear")
	more.custom_minimum_size = Vector2(84, 78)  # all the bar's height
	if EmpireRun.trial > 0:  # not your own colony: the way back is in here
		more.text = S.t("trial.day", [EmpireRun.trial])
		more.icon = null
		more.add_theme_stylebox_override("normal", Look.box(Color(Palette.EYE, 0.3), 14, Palette.EYE, 3))
	row.add_child(more)


func _make_nav() -> void:
	var bar := PanelContainer.new()
	bar.name = "NavBar"
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -BOTTOM
	bar.custom_minimum_size = Vector2(0, BOTTOM)
	var style: StyleBoxFlat = Look.box(Color(Palette.PANEL, 0.98), 0, Color.TRANSPARENT, 0, 8)
	style.border_color = Color(Palette.YOU, 0.35)
	style.border_width_top = 2
	bar.add_theme_stylebox_override("panel", style)
	add_child(bar)
	var row: HBoxContainer = Look.row(6)
	bar.add_child(row)
	for id: String in NAV:
		var b := Button.new()
		b.name = "Nav_" + id
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.pressed.connect(go.bind(id))
		var column: VBoxContainer = Look.column(2)
		column.set_anchors_preset(Control.PRESET_FULL_RECT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(column)
		column.add_child(Look.picture(Plan.icon(id), 44))
		var text: Label = Look.label(S.t("nav." + id), 18)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(text)
		row.add_child(b)
		_nav[id] = b
		if id == "reports":
			_badge = Look.label("", 17, Color.WHITE)
			_badge.add_theme_stylebox_override("normal", Look.box(Palette.DANGER, 14, Color.TRANSPARENT, 0, 8))
			_badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
			_badge.position += Vector2(12, 0)
			_badge.visible = false
			b.add_child(_badge)


## The way to any building: a button in the corner by the navigation, with how many of them have nothing to do.
func _make_list() -> void:
	_list = Look.button("", func() -> void: open("buildings"), Palette.YOU)
	_list.name = "Buildings"
	_list.custom_minimum_size.x = Look.MIN_TOUCH
	_list.size = Vector2.ONE * Look.MIN_TOUCH
	_list.add_theme_stylebox_override("normal", Look.box(Color(0.04, 0.08, 0.15, 0.92), 18, Color(Palette.YOU, 0.55), 2, 6))
	_list.icon = Plan.icon("list")
	_list.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_theme_constant_override("icon_max_width", 54)
	_list.tooltip_text = S.t("buildings.title")
	add_child(_list)
	_list_badge = Look.label("", 22, Color.BLACK)
	_list_badge.add_theme_stylebox_override("normal", Look.box(Palette.EYE, 14, Color.TRANSPARENT, 0, 8))
	_list_badge.position = Vector2(64, -14)
	_list.add_child(_list_badge)


func _show_list() -> void:
	_list.visible = current == "base" and not (quiet or covered())
	if not _list.visible:
		return
	_list.position = Vector2(10, size.y - low() - Look.MIN_TOUCH - 10)
	var idle: int = BuildingsPanel.waiting()
	_list_badge.visible = idle > 0
	_list_badge.text = str(idle)


## What's coming, over everything: the most pressing threat with its answers one tap each, and the next ones under it.
func _make_alarm() -> void:
	var stack: VBoxContainer = Look.column(8)
	stack.name = "AlarmStack"
	stack.set_anchors_preset(Control.PRESET_TOP_WIDE)
	stack.offset_left = 12
	stack.offset_right = -12
	stack.offset_top = TOP + 10
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	_alarm = Look.button("", func() -> void: open("alarm"), Palette.DANGER, 82)
	_alarm.name = "Alarm"
	stack.add_child(_alarm)
	var row: HBoxContainer = _inside(_alarm, 12)
	_alarm_icon = Look.picture(Plan.icon("alert"), 50)
	row.add_child(_alarm_icon)
	var words: VBoxContainer = Look.column(2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	_alarm_text = _one_line("", 23)
	words.add_child(_alarm_text)
	_alarm_stake = Look.row(0)
	_alarm_stake.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(_alarm_stake)
	_alarm_more = Look.label("", 24, Palette.EYE)
	row.add_child(_alarm_more)
	_alarm_clock = Look.label("", 34, Color.WHITE)
	row.add_child(_alarm_clock)
	_answers = Look.row(8)
	stack.add_child(_answers)
	_others = Look.column(6)
	_others.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_others)
	stack.visible = false


## What opened out there: calm, a line each, gone with one tap. A war for a throne comes first, and is the only thing shown beside an alarm. Only on the base: the map shows the places themselves. A garrison about to leave its gate is said on both.
func _show_chances() -> void:
	if _chances == null:
		_chances = Look.column(6)
		_chances.name = "Chances"
		_chances.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_chances.offset_left = 12
		_chances.offset_right = -12
		_chances.offset_top = TOP + 10
		_chances.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_chances)
		move_child(_chances, _alarm.get_parent().get_index())
	var on_base: bool = current == "base"
	_chances.visible = (on_base or current == "map") and not (quiet or covered())
	if not _chances.visible:
		return
	var leaving: Array = Garrison.leaving().slice(0, SLIM)
	var wars: Array = [] if not on_base else Thrones.all().filter(func(t: Dictionary) -> bool: return Thrones.at_war(t) and not Thrones.dismissed.has(Thrones.strip_key(t)))
	var open_now: Array = Chances.open().slice(0, SLIM) if threats.is_empty() and on_base else []
	var alarm: Control = _alarm.get_parent()
	_chances.offset_top = TOP + 10 if threats.is_empty() else alarm.position.y + alarm.get_combined_minimum_size().y + 8  # a war shows under an alarm too
	var rests: bool = on_base and threats.is_empty() and Raids.shows_strip()
	var key: Array = [rests] + leaving + wars.map(Thrones.strip_key) + Chances.key(open_now)
	if key != _chances_key and not _finger:
		_chances_key = key
		_clear(_chances)
		if rests:
			_add_strip(Raids.strip(func() -> void: open_type("watchtower")), "repairs", Raids.wave_off)
		for g: Dictionary in leaving:
			_add_strip(Garrison.strip(g, func() -> void: show_site(g["gate"])), g["gate"], func() -> void: Garrison.wave_off(g))
		for t: Dictionary in wars:
			var throne: String = t["id"]
			var stage: String = Thrones.strip_key(t)
			_add_strip(Thrones.strip(t, func() -> void: open("thrones", throne)), throne, func() -> void: Thrones.dismissed[stage] = true)
		for c: Dictionary in open_now:
			var id: String = c["id"]
			_add_strip(Chances.strip(c, func() -> void: open("chances", id)), id, func() -> void: Chances.dismissed[id] = true)
	for row: Node in _chances.get_children():
		(row.get_child(0).get_meta("tick") as Callable).call()


func _add_strip(line: Button, id: String, wave_off: Callable) -> void:
	var row: HBoxContainer = Look.row(6)
	_chances.add_child(row)
	row.add_child(line)
	var skip: Button = Look.button("×", func() -> void:
		wave_off.call()
		refresh.call_deferred(), Palette.MUTED)
	skip.name = "Skip_" + id
	skip.custom_minimum_size.x = 64
	row.add_child(skip)


static func _inside(button: Button, pad: int) -> HBoxContainer:
	var row: HBoxContainer = Look.row(12)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, pad)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	return row


static func _one_line(text: String, size: int) -> Label:
	var out: Label = Look.label(text, size)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.clip_text = true
	out.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return out


## The edges of the screen redden while the base itself is the target.
func _make_vignette() -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color(Palette.DANGER, 0.0))
	fade.set_color(1, Color(Palette.DANGER, 0.55))
	fade.set_offset(0, 0.62)
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	texture.width = 128
	texture.height = 128
	_vignette = TextureRect.new()
	_vignette.texture = texture
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.visible = false
	add_child(_vignette)


func _show_alarm() -> void:
	threats = Threats.open()
	_vignette.visible = under_attack() and current == "base"
	(_alarm.get_parent() as Control).visible = not threats.is_empty() and not (quiet or covered())
	if threats.is_empty():
		_alarm_key = []
		return
	var key: Array = threats.slice(0, SLIM + 1).map(func(t: Dictionary) -> String: return str(t["id"]))
	key.append_array([threats.size(), threats[0]["by"].size()])
	if key != _alarm_key and not _finger:  # never swapped under a finger
		if _alarm_key.is_empty() or _alarm_key[0] != key[0]:
			_alarm_ms = Time.get_ticks_msec()
		_alarm_key = key
		_dress_alarm()
	var now: int = EmpireRun.now()
	for t: Dictionary in threats:
		if str(t["id"]) == str(_alarm_key[0]):
			_alarm_clock.text = Clock.short(int(t["arrives"]) - now)
			_show_stake(t)
			Threats.freshen(_answers, t)
		for slim: Node in _others.get_children():
			if slim.has_meta("threat") and str(slim.get_meta("threat")) == str(t["id"]):
				(slim.get_meta("clock") as Label).text = Clock.short(int(t["arrives"]) - now)


func _show_stake(t: Dictionary) -> void:
	_clear(_alarm_stake)
	_alarm_stake.add_child(Threats.stake_row(t))


static func _clear(box: Node) -> void:
	for old: Node in box.get_children():
		box.remove_child(old)
		old.queue_free()


## The first in full, the next ones slim. The Chorus is violet and shown as itself; a rival is red.
## The map marks the marches themselves, so there the bar only says how many more there are.
func _dress_alarm() -> void:
	var first: Dictionary = threats[0]
	var color: Color = Threats.color(first)
	var on_base: bool = current == "base"
	_alarm.add_theme_stylebox_override("normal", Look.box(Color(color.darkened(0.78), 0.97), 14, color, 3))
	_alarm_icon.texture = Threats.picture(first)
	_alarm_text.text = Threats.title(first)
	_alarm_more.text = "" if on_base or threats.size() == 1 else "+%d" % (threats.size() - 1)
	_answers.visible = on_base
	_others.visible = on_base
	_clear(_answers)
	_clear(_others)
	if not on_base:
		return
	var id: String = first["id"]
	Threats.add_answers(_answers, first, func(what: String) -> void: answer(what, id))
	for t: Dictionary in threats.slice(1, SLIM + 1):
		_others.add_child(_slim(t))
	if threats.size() > SLIM + 1:
		var more: Button = Look.button(S.t("threat.more", [threats.size() - SLIM - 1]), func() -> void: open("alarm"), Palette.MUTED)
		more.name = "MoreThreats"
		more.add_theme_stylebox_override("normal", Look.box(Color(0.05, 0.08, 0.15, 0.97), 12, Color(Palette.MUTED, 0.5), 2))
		_others.add_child(more)


func _slim(t: Dictionary) -> Button:
	var color: Color = Threats.color(t)
	var out: Button = Look.button("", func() -> void: open("alarm", str(t["id"])), color)
	out.name = "Threat_" + str(t["id"])
	out.add_theme_stylebox_override("normal", Look.box(Color(color.darkened(0.84), 0.97), 12, Color(color, 0.7), 2))
	var row: HBoxContainer = _inside(out, 10)
	row.add_child(Look.picture(Threats.picture(t), 38))
	row.add_child(_one_line(S.t("threat.%s.short" % t["kind"]), 21))
	row.add_child(Threats.stake_row(t, 18, 2))
	var left: Label = Look.label("", 24, Color.WHITE)
	left.custom_minimum_size.x = 100
	left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(left)
	out.set_meta("threat", str(t["id"]))
	out.set_meta("clock", left)
	return out


## Whether the base itself is what they're coming for.
func under_attack() -> bool:
	return attacks().any(func(m: Dictionary) -> bool: return str(m["to_site"]) == EmpireRun.HOME)


## Marches of yours that could still turn round to defend.
func armies_out() -> Array:
	return Threats.armies_out()


## The bar has only just turned to another threat.
func alarm_locked() -> bool:
	return Time.get_ticks_msec() - _alarm_ms < LOCK_MS


## One tap against the threat with this id. A tap just after the bar turned to another threat doesn't count.
func answer(what: String, id: String) -> void:
	if _panel == null and alarm_locked():
		return
	for t: Dictionary in Threats.all():
		if str(t["id"]) != id:
			continue
		var went: Array = Threats.answer(what, t)
		if not str(went[0]).is_empty():
			refuse(went[0])
			return
		toast(went[1])
		changed()
		return


func _make_toast() -> void:
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", Look.box(Color(0.03, 0.07, 0.14, 0.95), 16, Color(Palette.YOU, 0.5), 2))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast_text = Look.label("", 23)
	_toast_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_child(_toast_text)
	add_child(_toast)


## Shows a short message; at most three wait their turn.
func toast(text: String) -> void:
	if _toast_left > 0.0:
		if text != _toast_text.text and not _toasts.has(text) and _toasts.size() < 3:
			_toasts.append(text)
		return
	_show_toast(text)


func _show_toast(text: String) -> void:
	_toast_text.text = text
	_toast_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text.length() > 46 else TextServer.AUTOWRAP_OFF
	_toast_text.custom_minimum_size.x = 620 if text.length() > 46 else 0
	_toast.reset_size()
	_place_toast.call_deferred()  # once the text has its size
	_toast.modulate.a = 1.0
	_toast.visible = true
	_toast_left = TOAST_SECONDS


## Above the navigation while the base or the map is clear; at the top, on the dimmed
## part, while a sheet or the map's own card is open; over the resources when the sheet
## reaches up there. Never over a panel's title, words or close button.
func _place_toast() -> void:
	_toast.reset_size()
	var y: float = TOP + 14.0 if covered() or quiet else size.y - low() - 16.0 - _toast.size.y
	if covered() and _sheet.position.y < y + _toast.size.y:
		y = maxf(6.0, (TOP - _toast.size.y) / 2.0)
	_toast.position = Vector2((size.x - _toast.size.x) / 2.0, y).round()


## Says why a command was refused.
func refuse(reason: String) -> void:
	toast(S.t("reason." + reason))


func refresh() -> void:
	var empire: RefCounted = EmpireRun.current()
	if empire == null:
		return
	var have: Dictionary = empire.resources()
	for id: String in _chips:
		var r: Dictionary = have.get(id, {"amount": 0, "cap": 1})
		(_chips[id][0] as Label).text = Clock.number(int(r["amount"]))
		(_chips[id][1] as ProgressBar).value = float(r["amount"]) / maxf(1.0, float(r["cap"]))
		var full: bool = int(r["amount"]) >= int(r["cap"])
		(_chips[id][0] as Label).add_theme_color_override("font_color", Palette.EYE if full else Palette.TEXT)
	var status: Dictionary = empire.status()
	var busy: int = int(status["builders_busy"])
	var crews: int = int(status["builders"])
	_builders.text = "%d/%d" % [crews - busy, crews]
	_builders.add_theme_color_override("font_color", Palette.HEAT if busy < crews else Palette.MUTED)
	var unread: int = unread_reports()
	_badge.visible = unread > 0
	_badge.text = str(mini(unread, 99))
	for id: String in _nav:
		var on: bool = id == (_panel_name if _nav.has(_panel_name) else "army" if _panel_name == "heroes" else current)
		(_nav[id] as Button).modulate = Color.WHITE if on else Color(0.62, 0.70, 0.82, 0.85)
	_show_alarm()
	_show_chances()
	_guide.refresh()
	_show_list()


## Enemy marches on their way to you, soonest first, without those that turn back at a base just broken into.
func attacks() -> Array:
	var rest: int = Raids.rest_until()
	var out: Array = EmpireRun.current().marches().filter(func(m: Dictionary) -> bool: return bool(m.get("hostile", false)) and not Raids.turns_back(m, rest))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["arrives"]) < int(b["arrives"]))
	return out


func own_marches() -> Array:
	return EmpireRun.current().marches().filter(func(m: Dictionary) -> bool: return str(m["owner"]) == EmpireRun.HOME)


## A site's name for a sentence, or its tile when it's bare ground.
func site_name(id: String, tile: Variant = null) -> String:
	for site: Dictionary in EmpireRun.current().world()["sites"]:
		if str(site["id"]) == id:
			return S.t("site.home") if str(site["kind"]) == "home" else S.t("site.name", [site_title(site), int(site["level"])])
	return S.t("site.tile", [int(tile[0]), int(tile[1])]) if tile != null else S.t("site.unknown")


static func site_title(site: Dictionary) -> String:
	if site.has("piece"):
		return S.t("chance." + str(site["piece"]))
	var given: String = str(site.get("name", ""))
	return given if not given.is_empty() else S.t("site." + str(site["kind"]))


## Opens the map on a site.
func show_site(id: String) -> void:
	EmpireRun.focus_site = id
	if current == "map":
		close()
		get_tree().current_scene.open_site(id)
	else:
		go("map")


## Opens the panel of the first building of a type, on the base.
func open_type(type: String) -> void:
	for b: Dictionary in EmpireRun.current().buildings():
		if str(b["type"]) == type:
			open_building(str(b["id"]))
			return
	toast(S.t("base.not_built", [S.t("building." + type)]))


## Glides to a building and opens its panel, on the base.
func open_building(id: String) -> void:
	if current == "base":
		show_building.emit(id)
		open("building", id)
	else:
		EmpireRun.open_panel = id
		go("base")


## Opens an empty plot of the base, or its building if it stands by now.
func open_plot(type: String) -> void:
	if EmpireRun.current().buildings().any(func(b: Dictionary) -> bool: return str(b["type"]) == type):
		open_type(type)
	elif current == "base":
		open("plot", type)
	else:
		EmpireRun.open_panel = "plot:" + type
		go("base")


func unread_reports() -> int:
	return EmpireRun.current().reports().filter(func(r: Dictionary) -> bool: return not EmpireRun.has_read(r)).size()


# --- Navigation and sheets ---------------------------------------------------------------

func go(where: String) -> void:
	if where == "base" or where == "map":
		if where == current:
			close()
		else:
			EmpireRun.save()
			get_tree().change_scene_to_file(EmpireRun.BASE_SCENE if where == "base" else EmpireRun.WORLD_SCENE)
	elif _panel_name == where:
		close()
	else:
		open(where)


## Opens a sheet: a name from PANELS. arg: what it's about, such as a building's id.
func open(what: String, arg: String = "") -> void:
	_toasts.clear()  # what waited its turn is old news now
	if _panel != null:
		_drop_panel()
	_panel = (load(PANELS[what]) as GDScript).new()
	_panel.shell = self
	_panel.arg = arg
	_panel_name = what
	var tall: bool = _panel.tall()
	_sheet.anchor_top = 0.0 if tall else 0.36
	_sheet.offset_top = TOP if tall else 0.0
	_scroll.add_child(_panel)
	_scroll.scroll_vertical = 0
	_rebuild()
	_shade.visible = true
	_sheet.visible = true
	_opened_ms = Time.get_ticks_msec()
	refresh()
	_place_toast()


## Builds the open sheet again from its top, for a panel that turned to something else.
func reopen() -> void:
	_scroll.scroll_vertical = 0
	_opened_ms = Time.get_ticks_msec()
	_rebuild()
	refresh()


func close() -> void:
	if _panel == null:
		return
	_drop_panel()
	_shade.visible = false
	_sheet.visible = false
	refresh()
	_place_toast()


func covered() -> bool:
	return _panel != null


func open_name() -> String:
	return _panel_name


## Just opened: taps that were meant for what was there before don't count.
func locked() -> bool:
	return Time.get_ticks_msec() - _opened_ms < LOCK_MS


func _drop_panel() -> void:
	_scroll.remove_child(_panel)
	_panel.queue_free()
	_panel = null
	_panel_name = ""


func _rebuild() -> void:
	_panel.rebuild()
	if _panel != null:  # a panel whose subject is gone may close itself
		_title.text = _panel.title()


func _make_sheet() -> void:
	_shade = ColorRect.new()
	_shade.color = Color(0.01, 0.02, 0.06, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.offset_top = TOP
	_shade.visible = false
	_shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and not locked():
			close())
	add_child(_shade)
	_sheet = PanelContainer.new()
	_sheet.name = "Sheet"
	_sheet.anchor_top = 0.36
	_sheet.anchor_bottom = 1.0
	_sheet.anchor_right = 1.0
	_sheet.offset_bottom = -BOTTOM
	var style: StyleBoxFlat = Look.box(Color(Palette.PANEL, 0.98), 24, Color(Palette.YOU, 0.5), 2, 20)
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	_sheet.add_theme_stylebox_override("panel", style)
	_sheet.visible = false
	add_child(_sheet)
	var column: VBoxContainer = Look.column(8)
	_sheet.add_child(column)
	var head: HBoxContainer = Look.row()
	column.add_child(head)
	_title = Look.label("", 30, Palette.YOU)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var shut: Button = Look.button("×", close, Palette.MUTED, 60)
	shut.name = "Close"
	shut.custom_minimum_size.x = 68
	shut.add_theme_font_size_override("font_size", 34)
	head.add_child(shut)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)


## Taps don't reach a sheet that opened under the finger a moment ago.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_finger = event.pressed
	if _panel != null and locked() and event is InputEventMouseButton and event.pressed and _sheet.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
