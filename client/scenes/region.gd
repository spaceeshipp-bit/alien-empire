extends Node
## One region of the new world map, built to judge its look and its cost on a phone before the
## real map moves over to it (docs/ART.md, "The region"). Its land, places and armies are made up here;
## the game's own map is still scenes/world.tscn. Run it with: godot --path client res://scenes/region.tscn

const RegionView := preload("res://game/region/region_view.gd")
const LandPlan := preload("res://game/region/land_plan.gd")
const Roads := preload("res://game/region/roads.gd")
const PIECE := LandPlan.PIECE
const SHELL := "res://game/base/shell.gd"

## The plateau each corner of the land's grid belongs to.
const CORNERS: PackedStringArray = [
	"AAABBBBBB",
	"AAABBBCCC",
	"DDABBBCCC",
	"DDDEEBCCC",
	"DDDEEEFFF",
	"GGDHHEFFF",
	"GGHHHFFFF",
	"GGHHHFFFF",
	"GIIHHHFFF",
	"IIIIHHHFF",
	"IIIIHHHFF",
]
const BRIDGES: Array = [Vector2i(3, 4), Vector2i(3, 2), Vector2i(4, 6), Vector2i(2, 3), Vector2i(5, 1), Vector2i(6, 3), Vector2i(1, 6), Vector2i(0, 4), Vector2i(0, 1), Vector2i(2, 1), Vector2i(3, 9), Vector2i(5, 4)]
## kind, side, level, name, where in pieces
const PLACES: Array = [
	["home", "yours", 9, "Your base", Vector2(3.72, 5.6)],
	["guild", "guild", 8, "Emberfield", Vector2(1.62, 3.3)],
	["guild", "guild", 6, "Lowlight", Vector2(4.5, 8.6)],
	["rival", "rival", 11, "Korrin's Rest", Vector2(4.45, 1.5)],
	["rival", "rival", 7, "Ashfall", Vector2(0.5, 6.4)],
	["rival", "rival", 12, "Black Anvil", Vector2(6.6, 1.55)],
	["deposit", "yours", 3, "Alloy pit", Vector2(2.78, 5.82)],
	["deposit", "", 5, "Deep alloy pit", Vector2(5.6, 5.7)],
	["deposit", "", 6, "Alloy pit", Vector2(0.6, 0.5)],
	["nest", "chorus", 6, "Chorus nest", Vector2(3.62, 3.25)],
	["nest", "chorus", 8, "Chorus nest", Vector2(0.55, 2.6)],
	["nest", "chorus", 10, "Chorus nest", Vector2(7.45, 0.85)],
	["nest", "chorus", 4, "Chorus nest", Vector2(3.35, 7.6)],
	["nest", "chorus", 5, "Chorus nest", Vector2(1.4, 8.6)],
	["camp", "yours", 0, "Your camp", Vector2(2.75, 3.62)],
	["camp", "rival", 0, "Rival camp", Vector2(6.45, 4.35)],
	["gate", "", 0, "Relic gate", Vector2(3.72, 1.95)],
]
## Smooth lines through these, in pieces. A ravine is only crossed at a bridge, straight.
const ROADS: Dictionary = {
	"north": [Vector2(3.72, 5.42), Vector2(3.62, 5.2), Vector2(3.4, 5.02), Vector2(3.46, 4.78), Vector2(3.5, 4.5), Vector2(3.5, 4.2), Vector2(3.35, 3.85), Vector2(3.22, 3.45), Vector2(3.32, 2.95), Vector2(3.5, 2.7), Vector2(3.5, 2.5), Vector2(3.5, 2.3), Vector2(3.62, 2.02)],
	"rival": [Vector2(3.62, 2.02), Vector2(3.9, 1.85), Vector2(4.1, 1.62), Vector2(4.3, 1.58)],
	"far": [Vector2(4.62, 1.5), Vector2(5.1, 1.56), Vector2(5.5, 1.5), Vector2(5.9, 1.45), Vector2(6.4, 1.55)],
	"guild": [Vector2(3.22, 3.45), Vector2(2.8, 3.42), Vector2(2.5, 3.5), Vector2(2.15, 3.55), Vector2(1.75, 3.4)],
	"east": [Vector2(3.86, 5.72), Vector2(4.08, 6.0), Vector2(4.25, 6.4), Vector2(4.5, 6.5), Vector2(4.8, 6.5), Vector2(5.1, 6.3), Vector2(5.35, 5.95)],
	"north_east": [Vector2(5.75, 5.55), Vector2(6.15, 5.1), Vector2(6.2, 4.7), Vector2(6.4, 4.4), Vector2(6.62, 4.0), Vector2(6.5, 3.7), Vector2(6.5, 3.4), Vector2(6.42, 3.0), Vector2(6.75, 2.4), Vector2(6.62, 1.75)],
	"south": [Vector2(3.66, 5.8), Vector2(3.42, 6.3), Vector2(3.62, 6.9), Vector2(4.0, 7.5), Vector2(4.05, 8.0), Vector2(4.4, 8.45)],
	"mine": [Vector2(3.4, 5.02), Vector2(3.22, 5.3), Vector2(3.05, 5.62), Vector2(2.92, 5.78)],
	"west": [Vector2(3.42, 6.3), Vector2(2.9, 6.6), Vector2(2.25, 6.55), Vector2(1.85, 6.42), Vector2(1.5, 6.5), Vector2(1.15, 6.52), Vector2(0.65, 6.45)],
	"old": [Vector2(1.3, 3.55), Vector2(0.85, 3.8), Vector2(0.52, 4.2), Vector2(0.5, 4.5), Vector2(0.48, 4.85), Vector2(0.75, 5.5), Vector2(0.55, 6.25)],
	"out": [Vector2(6.0, 5.8), Vector2(6.6, 6.1), Vector2(7.2, 6.0), Vector2(8.4, 6.5)],
}
## road, side, vehicles, what drives, how far along (share), units a second, backward
const ARMIES: Array = [
	["north", "yours", 9, [0, 1, 0, 2], 0.40, 26.0, false],
	["east", "yours", 6, [2, 2, 1], 0.55, 22.0, true],
	["rival", "rival", 7, [0, 0, 1], 0.55, 24.0, true],
	["north_east", "rival", 9, [0, 1, 1, 2], 0.30, 24.0, false],
	["guild", "guild", 6, [1, 0, 2], 0.42, 24.0, false],
	["south", "guild", 6, [2, 1], 0.55, 24.0, true],
	["old", "rival", 6, [0, 1], 0.5, 24.0, false],
	["mine", "yours", 4, [2, 2], 0.8, 20.0, true],
]

## In the big online world (75 pieces wide), this region lies south of the War Voice. The Ward Voice is
## far to the right, out of sight. [picture, where, how wide]
const YOU := Vector2(0.345, 0.66)
const CITADELS: Array = [["war", Vector2(2.6, -6.4) * PIECE, 3400.0], ["ward", Vector2(27.2, -6.5) * PIECE, 3400.0]]

var view := RegionView.new()
var alone: bool = false  # without the shell around it
var _armies: Array = []


func _ready() -> void:
	add_child(view)
	lay_out()
	if not alone and ResourceLoader.exists(SHELL):
		var above := CanvasLayer.new()
		above.layer = 2
		add_child(above)
		var shell: Control = (load(SHELL) as GDScript).new()
		shell.set("current", "map")
		shell.set("quiet", true)
		above.add_child(shell)


func lay_out() -> void:
	var busy := PackedVector3Array()
	var sites: Array = []
	for row: Array in PLACES:
		var at: Vector2 = row[4] * PIECE
		sites.append({"kind": row[0], "side": row[1], "level": row[2], "name": row[3], "at": LandPlan.bend(at)})
		busy.append(Vector3(at.x, at.y, float(RegionView.Places.LOOKS[row[0]][1]) * (0.6 if row[0] == "home" else 0.85)))
	var roads: Dictionary = {}
	for name: String in ROADS:
		var line: PackedVector2Array = Roads.smooth(ROADS[name].map(func(at: Vector2) -> Vector2: return at * PIECE))
		for i in range(0, line.size(), 2):
			busy.append(Vector3(line[i].x, line[i].y, 78.0))
		for i in line.size():
			line[i] = LandPlan.bend(line[i])
		roads[name] = line
	view.land.citadels = CITADELS
	view.whole.you = YOU
	view.show_region(LandPlan.new(CORNERS, BRIDGES), busy, roads.values(), sites, Rect2(0.3 * PIECE, 0.8 * PIECE, 7.2 * PIECE, 8.6 * PIECE))
	for row: Array in ARMIES:
		var path: PackedVector2Array = roads[row[0]].duplicate()
		if row[6]:
			path.reverse()
		var far: float = 0.0
		for i in path.size() - 1:
			far += path[i].distance_to(path[i + 1])
		_armies.append({"path": path, "far": far, "gone": far * float(row[4]), "count": row[2], "mix": row[3], "side": row[1], "speed": row[5], "danger": row[0] == "rival", "left": 0})
	view.show_armies(_armies)
	view.look_at_land(Vector2(3.95, 4.95) * PIECE, 0.42)


## Sends out as many armies as this, on the same roads.
func crowd(count: int) -> void:
	for i in range(_armies.size(), count):
		var one: Dictionary = _armies[i % ARMIES.size()].duplicate()
		one["gone"] = fposmod(float(one["gone"]) + 300.0 * i, one["far"])
		_armies.append(one)
	view.show_armies(_armies)


func _process(delta: float) -> void:
	for army: Dictionary in _armies:
		army["gone"] = fposmod(float(army["gone"]) + delta * float(army["speed"]), float(army["far"]))
		army["left"] = (float(army["far"]) - float(army["gone"])) / float(army["speed"])
