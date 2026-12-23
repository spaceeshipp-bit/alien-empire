extends RefCounted
## Where each building stands in the base, and which sprite shows it. Buildings are
## placed by type, in the order they were built: slot numbers mean nothing here.
## Positions are the middle of a building's footprint, in base pixels.

const Info := preload("res://art/buildings/info.gd")
const Art := preload("res://game/art.gd")

const SIZE := Vector2(960, 1960)
const SPOTS := {
	"rift_gate": [Vector2(480, 200)],
	"watchtower": [Vector2(158, 370)],
	"airfield": [Vector2(802, 360)],
	"command_nexus": [Vector2(480, 590)],
	"alloy_extractor": [Vector2(158, 640), Vector2(158, 1440), Vector2(158, 1710)],
	"fusion_reactor": [Vector2(802, 640), Vector2(802, 1440), Vector2(802, 1710)],
	"barracks": [Vector2(158, 905)],
	"vehicle_factory": [Vector2(802, 905)],
	"resonance_chamber": [Vector2(480, 960)],
	"hospital": [Vector2(158, 1170)],
	"warehouse": [Vector2(802, 1170)],
	"relay_hall": [Vector2(480, 1310)],
	"research_lab": [Vector2(480, 1655)],
}
## All of them, most needed first: the order empty plots are offered in.
const TYPES := ["command_nexus", "alloy_extractor", "fusion_reactor", "warehouse", "barracks", "watchtower", "rift_gate",
		"research_lab", "hospital", "vehicle_factory", "relay_hall", "airfield", "resonance_chamber"]
const PRODUCES := {"alloy_extractor": "alloy", "fusion_reactor": "energy"}
const TRAINS := ["barracks", "vehicle_factory", "airfield"]


## The level whose look a building of this level has: 1, 5, 10 or 15.
static func look(level: int) -> int:
	var out: int = Info.LOOKS[0]
	for from: int in Info.LOOKS:
		if level >= from:
			out = from
	return out


static func sprite(type: String, level: int) -> Texture2D:
	var path: String = "res://art/buildings/%s_%d" % [type, look(level)]
	for kind: String in [".webp", ".png"]:
		if ResourceLoader.exists(path + kind):
			return Art.texture(path + kind)
	return Art.texture(path + ".svg")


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
