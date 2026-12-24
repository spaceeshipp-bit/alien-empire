extends RefCounted
## Where each building stands in the base, and which sprite shows it. Buildings are
## placed by type, in the order they were built: slot numbers mean nothing here.
## Positions are the middle of a building's footprint, in base pixels.

const Info := preload("res://art/buildings/info.gd")
const Art := preload("res://game/art.gd")

const SIZE := Vector2(2300, 4400)
## The land the base stands on, back to front: raised terraces over the abyss. "deep"
## is how far down its cliff shows. "walled" ones carry the wall where they face outward.
## One big terrace instead of these, without bridges, makes one walled city: nothing else changes.
const TERRACES := [
	{"id": "rift", "at": Vector2(1150, 540), "half": Vector2(480, 330), "deep": 190.0, "walled": true},
	{"id": "west_ridge", "at": Vector2(310, 610), "half": Vector2(270, 270), "deep": 150.0, "walled": true},
	{"id": "east_ridge", "at": Vector2(1990, 610), "half": Vector2(270, 270), "deep": 150.0, "walled": true},
	{"id": "watch", "at": Vector2(540, 1300), "half": Vector2(440, 330), "deep": 150.0, "walled": true},
	{"id": "flight", "at": Vector2(1760, 1300), "half": Vector2(440, 330), "deep": 150.0, "walled": true},
	{"id": "mines", "at": Vector2(450, 2180), "half": Vector2(350, 400), "deep": 150.0, "walled": true},
	{"id": "power", "at": Vector2(1850, 2180), "half": Vector2(350, 400), "deep": 150.0, "walled": true},
	{"id": "nexus", "at": Vector2(1150, 2180), "half": Vector2(280, 260), "deep": 230.0, "walled": false},
	{"id": "yard", "at": Vector2(1150, 3000), "half": Vector2(720, 420), "deep": 150.0, "walled": true},
	{"id": "gate", "at": Vector2(1150, 3960), "half": Vector2(640, 330), "deep": 230.0, "walled": true},
]
## From one terrace to the next: where each bridge starts and ends.
const BRIDGES := [
	[Vector2(1150, 830), Vector2(1150, 1960)],
	[Vector2(560, 610), Vector2(690, 580)], [Vector2(1740, 610), Vector2(1610, 580)],
	[Vector2(400, 850), Vector2(440, 1000)], [Vector2(1900, 850), Vector2(1860, 1000)],
	[Vector2(500, 1600), Vector2(480, 1810)], [Vector2(1800, 1600), Vector2(1820, 1810)],
	[Vector2(770, 2180), Vector2(900, 2180)], [Vector2(1530, 2180), Vector2(1400, 2180)],
	[Vector2(1150, 2410), Vector2(1150, 2610)],
	[Vector2(1150, 3390), Vector2(1150, 3660)],
]
## The way in, at the near edge: where an attack arrives.
const GATE := Vector2(1150, 4290)
const NEXUS := Vector2(1150, 2180)
const SPOTS := {
	"command_nexus": [NEXUS],
	"rift_gate": [Vector2(1150, 560)],
	"watchtower": [Vector2(400, 1270)],
	"airfield": [Vector2(1950, 1270)],
	"resonance_chamber": [Vector2(1535, 1330)],
	"alloy_extractor": [Vector2(618, 2040), Vector2(283, 2060), Vector2(450, 2400)],
	"fusion_reactor": [Vector2(1682, 2040), Vector2(2017, 2060), Vector2(1850, 2400)],
	# the tall ones at the back, so that none ever stands over another's name
	"vehicle_factory": [Vector2(720, 2800)],
	"relay_hall": [Vector2(1165, 2770)],
	"warehouse": [Vector2(1585, 2830)],
	"barracks": [Vector2(690, 3195)],
	"hospital": [Vector2(1120, 3235)],
	"research_lab": [Vector2(1560, 3225)],
}
## Leveled ground kept free for buildings the game doesn't have yet.
const RESERVED := [Vector2(740, 1360), Vector2(310, 610), Vector2(1990, 610), Vector2(740, 3920), Vector2(1150, 3900), Vector2(1560, 3920)]
## All of them, most needed first: the order empty plots are offered in.
const TYPES := ["command_nexus", "alloy_extractor", "fusion_reactor", "warehouse", "barracks", "watchtower", "rift_gate",
		"research_lab", "hospital", "vehicle_factory", "relay_hall", "airfield", "resonance_chamber"]
const PRODUCES := {"alloy_extractor": "alloy", "fusion_reactor": "energy"}
const TRAINS := ["barracks", "vehicle_factory", "airfield"]


## Where the names of the town's back row begin, and where the town ends.
const TOWN_FRONT := 2945.0
const TOWN_END := 3600.0

## The Developer menu's way back to the drawn stand-ins, until the app restarts.
static var old_look: bool = false
## Pictures a test puts in the slots: {"warehouse_1_light": Texture2D}.
static var swapped: Dictionary = {}


## The level whose look a building of this level has: 1, 5, 10 or 15.
static func look(level: int) -> int:
	var out: int = Info.LOOKS[0]
	for from: int in Info.LOOKS:
		if level >= from:
			out = from
	return out


## The picture of a building at this level: client/art/buildings/<type>_<look>, as .webp,
## .png or .svg, the first found. The stand-ins are the .svg ones.
static func sprite(type: String, level: int) -> Texture2D:
	return _picture("%s_%d" % [type, _painted_look(type, level)])


## The look a painted building has: its own, or while that isn't painted yet, the nearest that is.
static func _painted_look(type: String, level: int) -> int:
	var want: int = look(level)
	if old_look:
		return want
	var best: int = -1
	for from: int in Info.LOOKS:
		if (best < 0 or absi(from - want) < absi(best - want)) and ResourceLoader.exists("res://art/buildings/%s_%d.webp" % [type, from]):
			best = from
	return want if best < 0 else best


## One of the pictures that may lie with it, drawn on the same canvas: "shadow" on the
## ground under every building, "light" added over it and breathing, "anim" its moving
## parts as frames side by side. <type>_<look>_<layer> or, for all looks, <type>_<layer>.
## Null without one.
static func layer(type: String, level: int, name: String) -> Texture2D:
	var own: Texture2D = _picture("%s_%d_%s" % [type, _painted_look(type, level), name])
	return own if own != null else _picture("%s_%s" % [type, name])


## A terrace's painted ground, client/art/buildings/ground_<terrace>, or null without one.
static func ground(terrace: String) -> Texture2D:
	return _picture("ground_" + terrace)


## What such a picture covers: the terrace, a little around it, and its cliff below.
static func canvas(terrace: Dictionary) -> Rect2:
	var edge := Vector2(40, 60)
	return Rect2(terrace["at"] - terrace["half"] - edge, terrace["half"] * 2.0 + edge * 2.0 + Vector2(0, float(terrace["deep"]) * 1.2))


## Whether a building still has its stand-in, whose lights and moving parts dress.gd adds.
static func stands_in(type: String, level: int) -> bool:
	var shown: Texture2D = sprite(type, level)
	return shown != null and shown.resource_path.get_extension() == "svg"


static func _picture(name: String) -> Texture2D:
	if swapped.has(name):
		return swapped[name]
	for kind: String in [".svg"] if old_look else [".webp", ".png", ".svg"]:
		if ResourceLoader.exists("res://art/buildings/" + name + kind):
			return Art.texture("res://art/buildings/" + name + kind)
	return null


static func part(id: String) -> Texture2D:
	return Art.texture("res://art/buildings/parts/%s.svg" % id)


static func icon(id: String) -> Texture2D:
	return Art.texture("res://art/buildings/icons/%s.svg" % id)


## {building id: its position} for Empire.buildings().
static func places(buildings: Array) -> Dictionary:
	var used: Dictionary = {}
	var out: Dictionary = {}
	for b: Dictionary in buildings:
		var type: String = b["type"]
		var n: int = used.get(type, 0)
		used[type] = n + 1
		if SPOTS.has(type) and n < (SPOTS[type] as Array).size():
			out[b["id"]] = SPOTS[type][n]
	return out


## The next empty plot of each type: [[type, position]].
static func plots(buildings: Array) -> Array:
	var used: Dictionary = {}
	for b: Dictionary in buildings:
		used[b["type"]] = int(used.get(b["type"], 0)) + 1
	var out: Array = []
	for type: String in TYPES:
		var n: int = used.get(type, 0)
		if n < (SPOTS[type] as Array).size():
			out.append([type, SPOTS[type][n]])
	return out


## The lowest slot no building uses.
static func free_slot(buildings: Array) -> int:
	var taken: Dictionary = {}
	for b: Dictionary in buildings:
		taken[int(b["slot"])] = true
	var slot: int = 0
	while taken.has(slot):
		slot += 1
	return slot
