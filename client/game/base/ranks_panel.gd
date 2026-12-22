extends "res://game/base/panel.gd"
## Where everyone stands: by power, raids won and Rift depth. Your own row is
## always marked, and a rival's leads to them on the map.

const ICONS := {"home": "base", "rival": "strike", "guild": "guild"}

var _board: String = ""


func title() -> String:
	return S.t("ranks.title")


func build() -> void:
	var boards: Array = empire().ranking()["boards"]
	if _board.is_empty():
		_board = str(boards[0]["id"])
	var tabs: HBoxContainer = Look.row(8)
	add_child(tabs)
	for board: Dictionary in boards:
		var id: String = board["id"]
		var tab: Button = Look.button(S.t("ranks." + id), func() -> void:
			_board = id
			rebuild(), Palette.YOU if id == _board else Palette.MUTED, 60)
		tab.name = "Board_" + id
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
	note(S.t("ranks.%s.about" % _board))
	for board: Dictionary in boards:
		if str(board["id"]) == _board:
			for row: Dictionary in board["rows"]:
				_row(row)


func _row(r: Dictionary) -> void:
	var you: bool = str(r["kind"]) == "home"
	var color: Color = Palette.YOU if you else (Palette.CLAN if str(r["kind"]) == "guild" else Palette.RIVAL)
	var card: PanelContainer = Look.card(Color(color, 0.22 if you else 0.07), Color(color, 0.9 if you else 0.0))
	add_child(card)
	var row: HBoxContainer = Look.row(12)
	card.add_child(row)
	var rank: Label = Look.label(str(int(r["rank"])), 26, Palette.EYE if int(r["rank"]) <= 3 else Palette.TEXT)
	rank.custom_minimum_size.x = 46
	row.add_child(rank)
	row.add_child(Look.picture(Plan.icon(ICONS[str(r["kind"])]), 32))
	var name_label: Label = Look.label(S.t("ranks.you") if you else str(r["name"]), 23, color)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(Look.label(S.t("ranks.level", [int(r["level"])]), 20, Palette.MUTED))
	var score: Label = Look.label(Clock.number(int(r["score"])), 24)
	score.custom_minimum_size.x = 96
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(score)
	var site: String = str(r["site"])
	var seek: Button = Look.button("", func() -> void: shell.show_site(site), Palette.MUTED, 54)
	seek.icon = Plan.icon("map")
	seek.custom_minimum_size = Vector2(84, 72)  # as tall as its row
	seek.visible = not you and not site.is_empty()
	row.add_child(seek)
