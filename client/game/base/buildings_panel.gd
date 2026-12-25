extends "res://game/base/panel.gd"
## Every building the colony has, and what could be built now, on one page: a tap flies there and opens it.
## Each says what it could be doing: idle, ready for its next level, or how long its work still takes.

const Research := preload("res://game/base/research.gd")

## What a card can say, the most useful first, and its color.
const COLORS := {"idle": Palette.EYE, "beds": Palette.EYE, "up": Palette.YOU, "going": Palette.HEAT, "ready": Palette.YOU, "": Palette.MUTED}
const PICTURE := 78.0

var _shown: Array = []


func title() -> String:
	return S.t("buildings.title")


func tall() -> bool:
	return true


## Whether a card would say something else by now.
func outdated() -> bool:
	return _key() != _shown


static func _key() -> Array:
	return all().map(func(b: Dictionary) -> Array: return [b["id"], b["level"], state(b)])


## The buildings in the order Plan has them, each kind together.
static func all() -> Array:
	var out: Array = EmpireRun.current().buildings()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var one: int = Plan.TYPES.find(a["type"])
		var two: int = Plan.TYPES.find(b["type"])
		return one < two if one != two else int(a["slot"]) < int(b["slot"]))
	return out


## "going", "idle", "beds", "up" or "".
static func state(b: Dictionary) -> String:
	if int(b["upgrade_ends"]) > 0:
		return "going"
	if idle(b):
		return "beds" if str(b["type"]) == "hospital" else "idle"
	return "up" if str(b["blocked"]).is_empty() else ""


## It has work it could start now and doesn't do any.
static func idle(b: Dictionary) -> bool:
	var e: RefCounted = EmpireRun.current()
	var type: String = b["type"]
	if int(b["level"]) < 1 or int(b["upgrade_ends"]) > 0:
		return false
	if type == "research_lab":
		return Research.idle(e)
	if type == "hospital":
		return str(e.hospital()["blocked"]).is_empty()
	if not Plan.TRAINS.has(type):
		return false
	var troops: Dictionary = e.troops()
	var own: Array = e.trainable().filter(func(t: Dictionary) -> bool: return str(t["building"]) == type)
	return own.any(func(t: Dictionary) -> bool: return str(t["blocked"]).is_empty()) and own.all(func(t: Dictionary) -> bool: return int(troops.get(t["unit"], {}).get("training", 0)) == 0)


## How many of them could be put to work.
static func waiting() -> int:
	return EmpireRun.current().buildings().filter(idle).size()


func build() -> void:
	_shown = _key()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(grid)
	for b: Dictionary in all():
		var id: String = b["id"]
		var says: String = state(b)
		var line: Label = _card(grid, "Building_" + id, b["type"], maxi(1, int(b["level"])), S.t("building." + str(b["type"])), S.t("buildings.level", [int(b["level"])]), says, func() -> void: shell.open_building(id))
		if says == "going":
			var ends: int = int(b["upgrade_ends"])
			live(func() -> void: line.text = Clock.short(maxi(0, ends - EmpireRun.now())))
	for o: Dictionary in empire().buildable():
		var type: String = o["type"]
		if Plan.TYPES.has(type) and str(o["blocked"]).is_empty():
			_card(grid, "Plot_" + type, type, 1, S.t("building." + type), "", "ready", func() -> void: shell.show_plot.emit(type))


## A building in a line: its picture, its name, its level and what it says. Returns what says that.
func _card(grid: GridContainer, id: String, type: String, level: int, name_: String, second: String, says: String, on_press: Callable) -> Label:
	var color: Color = COLORS[says]
	var out: Button = Look.button("", on_press, color)
	out.name = id
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_stylebox_override("normal", Look.box(Color(color, 0.05 if says.is_empty() else 0.13), 14, Color(color, 0.25 if says.is_empty() else 0.75), 2))
	grid.add_child(out)
	var row: HBoxContainer = Look.row(8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(row)
	var picture: TextureRect = Look.picture(Plan.sprite(type, level), PICTURE)
	picture.modulate.a = 0.55 if says == "ready" else 1.0
	row.add_child(picture)
	var words: VBoxContainer = Look.column(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var title_: Label = Look.label(name_, 22)
	title_.clip_text = true
	title_.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(title_)
	var under: HBoxContainer = Look.row(8)
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(under)
	if not second.is_empty():
		under.add_child(Look.label(second, 22, Palette.MUTED))
	var line: Label = Look.label("" if says in ["", "going"] else S.t("buildings." + says), 22, color)
	line.name = "Says"
	under.add_child(line)
	return line
