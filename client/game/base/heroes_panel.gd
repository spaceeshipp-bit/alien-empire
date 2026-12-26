extends "res://game/base/panel.gd"
## The heroes: one in full, and all of them below to pick from, the ones the player doesn't have yet under a lock.
## The rules call them commanders. arg: whom to show first, or "".

const AbilityButton := preload("res://game/ability_button.gd")
const AbilityText := preload("res://game/ability_text.gd")
const HeroPortrait := preload("res://game/hero_portrait.gd")
const Rift := preload("res://empire/rift.gd")

const COLUMNS := 4


func title() -> String:
	return S.t("heroes.title")


func tall() -> bool:
	return true


func build() -> void:
	var all: Array = empire().heroes()
	var shown: Dictionary = all[0]
	for c: Dictionary in all:
		if str(c["id"]) == arg:
			shown = c
	_one(shown)
	var here: int = all.filter(func(c: Dictionary) -> bool: return not c["locked"]).size()
	note(S.t("heroes.have", [here, all.size()]))
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	for c: Dictionary in all:
		var id: String = c["id"]
		var tile: Button = HeroPortrait.tile(c.merged({"busy": ""}, true), id == str(shown["id"]), func() -> void:
			arg = id
			shell.reopen(), 104, false)
		tile.name = "Hero_" + id
		grid.add_child(tile)


func _one(c: Dictionary) -> void:
	var id: String = c["id"]
	var locked: bool = c["locked"]
	var card: PanelContainer = Look.card(Color(Palette.PANEL_2, 0.75), Color(Palette.MUTED if locked else Palette.YOU, 0.6))
	card.name = "Shown"
	add_child(card)
	var box: VBoxContainer = Look.column(12)
	card.add_child(box)
	var head: HBoxContainer = Look.row(18)
	box.add_child(head)
	head.add_child(HeroPortrait.make(id, 224, locked))
	var about: VBoxContainer = Look.column(6)
	about.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(about)
	about.add_child(Look.label(S.t("commander." + id), 32))
	about.add_child(Look.label(S.t("hero.%s.role" % id), 23, Palette.YOU))
	note(S.t("hero.%s.about" % id), Palette.MUTED, about)
	if locked:
		about.add_child(Look.label(S.t("heroes.locked"), 22, Palette.EYE))
	else:
		_level(c, about)
	_on_the_map(c, box)
	_in_the_rift(c, box)


func _level(c: Dictionary, box: Control) -> void:
	var line: HBoxContainer = Look.row(12)
	box.add_child(line)
	line.add_child(Look.label(S.t("commander.level", [int(c["level"])]), 24, Palette.EYE))
	line.add_child(Look.spacer())
	line.add_child(Look.label(S.t("heroes.home" if str(c["busy"]).is_empty() else "commander.busy"), 22, Palette.MUTED))
	if int(c["xp_next"]) > 0:
		var bar: ProgressBar = Look.bar(Palette.EYE)
		bar.value = float(c["xp"]) / float(c["xp_next"])
		box.add_child(bar)
		note(S.t("heroes.xp", [Clock.number(int(c["xp"])), Clock.number(int(c["xp_next"])), int(c["level"]) + 1]), Palette.MUTED, box)
	elif int(c["level"]) < int(EmpireRun.rules()["commanders"]["max_level"]):
		note(S.t("heroes.capped", [S.t("commander." + str(c["id"])), int(c["level"])]), Palette.RIVAL, box)
	else:
		note(S.t("heroes.top", [S.t("commander." + str(c["id"]))]), Palette.MUTED, box)


func _on_the_map(c: Dictionary, box: Control) -> void:
	var id: String = c["id"]
	box.add_child(Look.label(S.t("heroes.map", [S.t("hero.%s.skill" % id)]), 24, Palette.YOU))
	note(S.t("hero.%s.does" % id, [Look.percent(int(c["passive"]["bp"]))]), Palette.TEXT, box)
	var steps: Array = _steps(c)
	if not steps.is_empty():
		var first: Array = steps[0]
		var last: Array = steps[-1]
		note(S.t("heroes.grows_last", [Look.percent(last[1]), last[0]]) if steps.size() == 1 else S.t("heroes.grows", [Look.percent(first[1]), first[0], Look.percent(last[1]), last[0]]), Palette.MUTED, box)


## The levels above this one at which the skill on the map grows: [[level, bp], ...].
func _steps(c: Dictionary) -> Array:
	var rules: Dictionary = EmpireRun.rules()["commanders"]
	var out: Array = []
	for row: Dictionary in rules["list"]:
		if str(row["id"]) == str(c["id"]):
			var bp: int = int(c["passive"]["bp"])
			for level: int in range(int(c["level"]) + 1, int(rules["max_level"]) + 1):
				if Rift.passive_at(rules, row, level) > bp:
					bp = Rift.passive_at(rules, row, level)
					out.append([level, bp])
	return out


func _in_the_rift(c: Dictionary, box: Control) -> void:
	var id: String = c["id"]
	var ability: Dictionary = AbilityText.of(id, int(c["level"]))
	var color: Color = AbilityButton.COLORS[str(ability["type"])]
	var line: HBoxContainer = Look.row(10)
	box.add_child(line)
	line.add_child(AbilityButton.sign_picture(ability["type"], 34))
	line.add_child(Look.label(S.t("heroes.rift", [AbilityText.called(c["ability"])]), 24, color))
	note(AbilityText.does(ability, c["ability"]), Palette.TEXT, box)
	note(S.t("heroes.towers", [AbilityText.bonus(AbilityText.at_level(id, int(c["level"])), c["passive"]["towers"])]), Palette.MUTED, box)
