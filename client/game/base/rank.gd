extends RefCounted
## Veteran rank on screen (docs/milestones/EMPIRE.md, D-062): its badge and its words, the same on the
## army screen, the map, the reports and the moment it goes up. The rules are in empire/veterans.gd.

const EmpireRun := preload("res://game/empire_run.gd")
const Look := preload("res://game/base/look.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

const FULL := 10000
## The badge changes its metal every five ranks.
const TIER := 5
const METALS := [Palette.METAL, Palette.CLAN, Palette.ION, Palette.HIVE, Palette.EYE]


static func color_of(rank: int) -> Color:
	return METALS[clampi((rank - 1) / TIER, 0, METALS.size() - 1)] if rank > 0 else Palette.MUTED


## What a rank adds to attack and health, in percent.
static func percent(rank: int) -> String:
	return Look.percent(rank * int(EmpireRun.rules()["veterans"]["bp_per_rank"]))


## The metal plate with the rank on it, and a stripe for each rank since the last metal.
static func badge(rank: int, side: float) -> Control:
	var out := Control.new()
	out.custom_minimum_size = Vector2(side, side * 1.12)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.draw.connect(_draw_badge.bind(out, rank, side))
	return out


static func _draw_badge(on: Control, rank: int, side: float) -> void:
	var metal: Color = color_of(rank)
	var middle := Vector2(on.size.x / 2.0, on.size.y / 2.0)
	for layer: Array in [[1.0, metal.lightened(0.45), metal.darkened(0.45)], [0.88, metal.darkened(0.55), metal.darkened(0.25)], [0.80, Color(0.09, 0.13, 0.22), Color(0.03, 0.05, 0.10)]]:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for at: Vector2 in [Vector2(0, -0.56), Vector2(0.46, -0.38), Vector2(0.46, 0.12), Vector2(0.30, 0.36), Vector2(0, 0.56), Vector2(-0.30, 0.36), Vector2(-0.46, 0.12), Vector2(-0.46, -0.38)]:
			points.append(middle + at * side * float(layer[0]))
			colors.append((layer[1] as Color).lerp(layer[2], at.y + 0.5))
		on.draw_polygon(points, colors)
	var font: Font = on.get_theme_default_font()
	var tall: int = int(side * 0.42)
	on.draw_string(font, Vector2(0, middle.y + side * 0.07), str(rank) if rank > 0 else "–", HORIZONTAL_ALIGNMENT_CENTER, on.size.x, tall, metal.lightened(0.5))
	var stripes: int = (rank - 1) % TIER + 1 if rank > 0 else 0
	for i in stripes:
		var x: float = middle.x + (i - (stripes - 1) / 2.0) * side * 0.105
		on.draw_line(Vector2(x, middle.y + side * 0.17), Vector2(x, middle.y + side * 0.28), metal, side * 0.055)


## A badge and a line of words beside it.
static func line(rank: int, text: String, color: Color, side: float = 46.0) -> HBoxContainer:
	var row: HBoxContainer = Look.row(12)
	row.add_child(badge(rank, side))
	var words: Label = Look.label(text, 22, color, true)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	return row


## Your rank against theirs and what it does to the fight: [text, color], or [] when neither has one.
## then: it's about a fight that is over.
static func against(yours: int, theirs: int, then: bool = false) -> Array:
	if yours == 0 and theirs == 0:
		return []
	var key: String = "rank.against." + ("even" if yours == theirs else "over" if yours > theirs else "under") + (".then" if then else "")
	return [S.t(key, [yours, theirs, percent(yours), percent(theirs)]), Palette.TEXT if yours == theirs else Palette.CLAN if yours > theirs else Palette.RIVAL]


## What attacking this rival pays and costs in honors: [text, color], or [] where honors don't come into it.
## said: Empire.preview() of the attack. level: the rival's Nexus.
static func stake(said: Dictionary, level: int) -> Array:
	var now: Dictionary = EmpireRun.current().veteran()
	var rules: Dictionary = EmpireRun.rules()["honors"]
	var honors: Dictionary = said.get("honors", {})
	if not str(now["blocked"]).is_empty():
		return []
	if level < EmpireRun.current().nexus() - int(rules["levels_below"]):
		return [S.t("rank.no.low", [int(rules["levels_below"])]), Palette.MUTED]
	if int(now["next_cost"]) == 0:
		return [S.t("rank.no.top"), Palette.MUTED]
	if honors.is_empty():
		return [S.t("rank.no.unseen"), Palette.MUTED]
	if int(honors["win"]) > 0:
		var costs: int = mini(int(honors["lose"]), int(now["honors"])) if int(now["rank"]) == int(now["season_floor"]) else int(honors["lose"])
		return [S.t("rank.stake" if costs > 0 else "rank.stake.free", [int(honors["win"]), costs]), Palette.EYE]
	var least: int = ceili(float(said["supply_limit"]) * int(rules["army_min_bp"]) / FULL)
	if int(said["supply"]) < least:
		return [S.t("rank.no.army", [least]), Palette.MUTED]
	return [S.t("rank.no.weak", [int(rules["worthy_bp"]) / 100]), Palette.MUTED]


## "+50 honors", "-15 honors" or "" for a fight that moved nothing.
static func earned(honors: int) -> String:
	return "" if honors == 0 else S.t("rank.earned" if honors > 0 else "rank.lost", [absi(honors)])


## How far the next rank is: words and a bar.
static func progress(now: Dictionary, into: Control) -> void:
	var top: bool = int(now["next_cost"]) == 0
	into.add_child(Look.label(S.t("rank.top") if top else S.t("rank.progress", [int(now["honors"]), int(now["next_cost"]), int(now["rank"]) + 1]), 22, Palette.TEXT, true))
	var bar: ProgressBar = Look.bar(color_of(int(now["rank"]) + (0 if top else 1)))
	bar.name = "RankBar"
	bar.value = 1.0 if top else clampf(float(now["honors"]) / float(now["next_cost"]), 0.0, 1.0)
	into.add_child(bar)


## {"title", "text"} for a rank that changed: rank_up, rank_lost or season_over.
static func words(e: Dictionary) -> Dictionary:
	var rank: int = int(e["rank"])
	match str(e["kind"]):
		"rank_up":
			return {"title": S.t("rank.up", [rank]), "text": S.t("rank.gives", [percent(rank)])}
		"rank_lost":
			return {"title": S.t("rank.down", [rank]), "text": S.t("rank.gives", [percent(rank)]) if rank > 0 else ""}
	return {"title": S.t("rank.season_over"), "text": S.t("rank.season_over.text", [int(e["from"]), rank])}
