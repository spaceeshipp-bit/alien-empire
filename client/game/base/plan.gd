extends RefCounted
## Where each building stands in the base, and which sprite shows it. Buildings are
## placed by type, in the order they were built: slot numbers mean nothing here.
## Positions are the middle of a building's footprint, in base pixels.

const Info := preload("res://art/buildings/info.gd")
const Art := preload("res://game/art.gd")

const SIZE := Vector2(2300, 4400)
## All of it, with the terraces on both sides.
const AREA := Rect2(-1200, 0, 4700, 4400)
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
	{"id": "ears", "at": Vector2(-430, 1180), "half": Vector2(310, 270), "deep": 150.0, "walled": true},
	{"id": "glass", "at": Vector2(-595, 2125), "half": Vector2(505, 355), "deep": 150.0, "walled": true},
	{"id": "drift", "at": Vector2(-590, 3160), "half": Vector2(505, 400), "deep": 150.0, "walled": true},
	{"id": "drones", "at": Vector2(2800, 1120), "half": Vector2(330, 290), "deep": 150.0, "walled": true},
	{"id": "cell", "at": Vector2(3400, 1625), "half": Vector2(230, 225), "deep": 150.0, "walled": true},
	{"id": "staff", "at": Vector2(2870, 2175), "half": Vector2(460, 335), "deep": 150.0, "walled": true},
	{"id": "guns", "at": Vector2(2940, 3105), "half": Vector2(545, 375), "deep": 150.0, "walled": true},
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
	[Vector2(-140, 1230), Vector2(120, 1210)], [Vector2(-110, 2060), Vector2(110, 2070)], [Vector2(-100, 3100), Vector2(450, 3110)],
	[Vector2(-400, 1430), Vector2(-430, 1790)], [Vector2(-560, 2430), Vector2(-590, 2780)],
	[Vector2(2180, 1110), Vector2(2490, 1100)], [Vector2(2190, 2020), Vector2(2430, 2110)], [Vector2(1860, 3150), Vector2(2410, 3160)],
	[Vector2(3190, 1990), Vector2(3300, 1800)], [Vector2(2690, 2470), Vector2(2740, 2830)],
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
	"command_academy": [Vector2(740, 1360)],
	"deep_shelter": [Vector2(310, 610)],
	"veil_spire": [Vector2(1990, 610)],
	"foundry": [Vector2(740, 3920)],
	"march_command": [Vector2(1150, 3900)],
	"salvage_yard": [Vector2(1560, 3920)],
}
## The sealed foundations on the terraces at both sides, and what will stand on them once the game has it.
const LATER := {
	"listening_post": Vector2(-430, 1165),
	"glassworks": Vector2(-360, 2070),
	"guild_depot": Vector2(-820, 2160),
	"drift_engine": Vector2(-590, 3150),
	"drone_bay": Vector2(2800, 1105),
	"interrogation_block": Vector2(3400, 1630),
	"war_room": Vector2(2640, 2150),
	"simulation_dome": Vector2(3080, 2200),
	"defense_grid": Vector2(2680, 3150),
	"siege_cannon": Vector2(3180, 3020),
}
## Those terraces on each side, in the order stand.py has them, by what opens them: until one of these
## stands there, a terrace lies dark.
const OPENS := {
	"west": [["listening_post"], ["glassworks", "guild_depot"], ["drift_engine"]],
	"east": [["drone_bay"], ["interrogation_block"], ["war_room", "simulation_dome"], ["defense_grid", "siege_cannon"]],
}
## All of them, most needed first: the order empty plots are offered in.
const TYPES := ["command_nexus", "alloy_extractor", "fusion_reactor", "warehouse", "barracks", "watchtower", "rift_gate",
		"research_lab", "hospital", "vehicle_factory", "relay_hall", "airfield", "resonance_chamber",
		"foundry", "deep_shelter", "march_command", "command_academy", "salvage_yard", "veil_spire",
		"listening_post", "defense_grid", "glassworks", "drift_engine", "war_room", "interrogation_block", "siege_cannon", "drone_bay", "simulation_dome", "guild_depot"]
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
	for kind: String in [".svg", ".webp"] if old_look else [".webp", ".png", ".svg"]:
		if ResourceLoader.exists("res://art/buildings/" + name + kind):
			return Art.texture("res://art/buildings/" + name + kind)
	return null


static func part(id: String) -> Texture2D:
	return Art.texture("res://art/buildings/parts/%s.svg" % id)


static func icon(id: String) -> Texture2D:
	return Art.texture("res://art/buildings/icons/%s.svg" % id)


## Where buildings of this type stand, in the order they are built.
static func spots(type: String) -> Array:
	return [LATER[type]] if LATER.has(type) else SPOTS.get(type, [])


## {building id: its position} for Empire.buildings().
static func places(buildings: Array) -> Dictionary:
	var used: Dictionary = {}
	var out: Dictionary = {}
	for b: Dictionary in buildings:
		var type: String = b["type"]
		var n: int = used.get(type, 0)
		used[type] = n + 1
		if n < spots(type).size():
			out[b["id"]] = spots(type)[n]
	return out


## How dark each terrace of a side lies: 1 until something stands there.
static func shut(side: String, buildings: Array) -> Vector4:
	var out := Vector4.ZERO
	for i in (OPENS[side] as Array).size():
		var opened: bool = buildings.any(func(b: Dictionary) -> bool: return (OPENS[side][i] as Array).has(b["type"]))
		out[i] = 0.0 if opened else 1.0
	return out


## Whether a foundation is there that waits for its building.
static func foundation_at(at: Vector2) -> bool:
	var all: Array = LATER.values()
	for type: String in SPOTS:
		all.append_array(SPOTS[type])
	return all.any(func(spot: Vector2) -> bool: return ((at - spot) / Vector2(170, 130)).length() < 1.0)


## The next empty plot of each type: [[type, position]].
static func plots(buildings: Array) -> Array:
	var used: Dictionary = {}
	for b: Dictionary in buildings:
		used[b["type"]] = int(used.get(b["type"], 0)) + 1
	var out: Array = []
	for type: String in TYPES:
		var n: int = used.get(type, 0)
		if n < spots(type).size():
			out.append([type, spots(type)[n]])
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
