extends RefCounted
## Everything about the base's buildings that depends on how they are drawn, so
## new art needs changes here and nowhere else. A building is one image per look,
## with a shadow, a light and moving parts of their own if there are pictures of
## them (Plan.layer). An image is scaled to WIDE units across times its size here,
## whatever its pixels, with its foot where the stand-in's is: a taller picture grows
## upward. With a painted picture in place, the lights and moving parts
## below, made for the stand-ins, are left out.
## Layout, taps, names and bubbles use only half() and top().

const Feet := preload("res://art/base/feet.gd")
const Info := preload("res://art/buildings/info.gd")
const Palette := preload("res://art/palette.gd")
const KZ := 0.74  # how much of a height the slant shows, as in tools/art/buildings.py

## How much bigger than drawn: the Nexus stands far over everything, the Rift Gate second.
const BIG := {"command_nexus": 1.75, "rift_gate": 1.75}
const USUAL := 1.34
## Half a building's footprint across, in the base's units.
const HALF := {"command_nexus": 128.0, "rift_gate": 134.0, "resonance_chamber": 126.0, "watchtower": 84.0, "veil_spire": 90.0,
		"drift_engine": 210.0, "interrogation_block": 112.0}
## How tall it stands, for what floats over it.
const TALL := {"command_nexus": 190.0, "rift_gate": 170.0, "resonance_chamber": 130.0, "watchtower": 150.0, "relay_hall": 150.0, "research_lab": 128.0,
		"fusion_reactor": 92.0, "vehicle_factory": 112.0, "airfield": 110.0, "alloy_extractor": 108.0,
		"foundry": 150.0, "deep_shelter": 100.0, "march_command": 160.0, "command_academy": 130.0, "veil_spire": 260.0, "salvage_yard": 120.0,
		"listening_post": 200.0, "defense_grid": 190.0, "glassworks": 190.0, "drift_engine": 260.0, "war_room": 190.0,
		"interrogation_block": 170.0, "siege_cannon": 170.0, "drone_bay": 170.0, "simulation_dome": 180.0, "guild_depot": 190.0}
## The Nexus's beam, seen from anywhere in the base: its foot, width and height.
const BEAM := [Vector2(0, -70), 0.5, 5.4]
## Lights that breathe: where (from the footprint's middle), size, color, pace.
const LIGHTS := {
	"command_nexus": [[Vector2(0, -62), 1.1, Palette.YOU, 1.1]],
	"alloy_extractor": [[Vector2(-26, 10), 0.55, Palette.HEAT, 2.6]],
	"fusion_reactor": [[Vector2(0, -36), 0.9, Palette.YOU, 3.2]],
	"vehicle_factory": [[Vector2(0, 26), 0.6, Palette.HEAT, 4.1]],
	"hospital": [[Vector2(0, -52), 0.6, Palette.YOU, 0.9]],
	"relay_hall": [[Vector2(0, -101), 0.8, Palette.CLAN, 1.4]],
	"research_lab": [[Vector2(0, -68), 0.9, Palette.ION, 1.3]],
	"airfield": [[Vector2(66, 26), 0.5, Palette.YOU, 2.0]],
}


## The color each painted building is known by from afar: what it throws on the ground.
## As in tools/art/base/prompts.json.
const PAINTED := {
	"command_nexus": {"color": Color(0.25, 0.90, 1.0)},
	"rift_gate": {"color": Color(0.65, 0.25, 1.0)},
	"alloy_extractor": {"color": Color(1.0, 0.45, 0.12)},
	"fusion_reactor": {"color": Color(0.20, 0.60, 1.0)},
	"warehouse": {"color": Color(1.0, 0.75, 0.20)},
	"barracks": {"color": Color(1.0, 0.20, 0.16)},
	"vehicle_factory": {"color": Color(1.0, 0.62, 0.15)},
	"airfield": {"color": Color(0.60, 0.55, 1.0)},
	"hospital": {"color": Color(0.35, 1.0, 0.75)},
	"watchtower": {"color": Color(0.80, 0.93, 1.0)},
	"relay_hall": {"color": Color(0.15, 1.0, 0.55)},
	"resonance_chamber": {"color": Color(1.0, 0.40, 0.85)},
	"research_lab": {"color": Color(0.60, 1.0, 0.20)},
	"foundry": {"color": Color(1.0, 0.72, 0.42)},
	"deep_shelter": {"color": Color(1.0, 0.86, 0.62)},
	"march_command": {"color": Color(1.0, 0.26, 0.10)},
	"command_academy": {"color": Color(1.0, 0.84, 0.46)},
	"veil_spire": {"color": Color(0.80, 0.76, 1.0)},
	"salvage_yard": {"color": Color(0.84, 1.0, 0.16)},
	"listening_post": {"color": Color(0.10, 0.82, 0.74)},
	"defense_grid": {"color": Color(0.16, 0.42, 1.0)},
	"glassworks": {"color": Color(1.0, 0.30, 0.52)},
	"drift_engine": {"color": Color(0.12, 0.45, 1.0)},
	"war_room": {"color": Color(1.0, 0.48, 0.20)},
	"interrogation_block": {"color": Color(0.62, 0.50, 1.0)},
	"siege_cannon": {"color": Color(1.0, 0.10, 0.14)},
	"drone_bay": {"color": Color(0.20, 0.95, 0.86)},
	"simulation_dome": {"color": Color(0.70, 0.58, 1.0)},
	"guild_depot": {"color": Color(1.0, 0.66, 0.16)},
}
## Where the Academy's arena is, in all its looks.
const ARENA := Vector2(-14, -2)
## What moves on these painted buildings, where they glow the most: how, how long it takes, how large.
const LIFE := {
	"foundry": ["strike", 1.7, 1.0],
	"deep_shelter": ["breath", 0.9, 1.1],
	"march_command": ["signal", 2.6, 0.8],
	"command_academy": ["ring", 3.2, 1.1],
	"veil_spire": ["climb", 4.2, 0.6],
	"salvage_yard": ["weld", 1.3, 0.55],
	"listening_post": ["breath", 1.6, 0.8],
	"defense_grid": ["signal", 3.4, 0.9],
	"glassworks": ["breath", 0.8, 1.0],
	"drift_engine": ["breath", 0.5, 1.8],
	"war_room": ["breath", 1.1, 1.1],
	"interrogation_block": ["signal", 5.0, 0.6],
	"siege_cannon": ["strike", 4.6, 0.7],
	"drone_bay": ["signal", 1.9, 0.7],
	"simulation_dome": ["breath", 0.6, 1.2],
	"guild_depot": ["breath", 1.3, 0.9],
}
## The tear in the Rift Gate's ring for each look: its middle from the foot and its width, in the base's units.
const TEAR := {1: [Vector2(0, -120), 200.0], 5: [Vector2(0, -170), 256.0], 10: [Vector2(0, -158), 310.0], 15: [Vector2(0, -166), 325.0]}


## Where a painted building's picture stands, from the middle of its ground, or none for other pictures.
static func stand(type: String, image: Texture2D) -> Rect2:
	var name: String = image.resource_path.get_file().get_basename()
	if image.resource_path.get_extension() != "webp" or not Feet.AT.has(name):
		return Rect2()
	return Rect2(-(Feet.AT[name][0] as Vector2) / Feet.PX, image.get_size() / Feet.PX)


## The glass columns on each look of the painted Warehouse that show how full it is: the middle of the
## foot, the width and the height of each, in pixels of its picture.
const GAUGE := {
	1: [[307, 178, 18, 68], [391, 182, 10, 60]],
	5: [[195, 220, 15, 128], [391, 264, 15, 126]],
	10: [[187, 290, 14, 78], [322, 200, 16, 104], [377, 335, 15, 82], [475, 256, 8, 68]],
	15: [[157, 384, 15, 134], [308, 268, 16, 160], [369, 436, 16, 134], [478, 350, 8, 152]],
}


static func half(type: String) -> float:
	return HALF.get(type, 108.0) * size(type)


static func size(type: String) -> float:
	return BIG.get(type, USUAL)


## The y of a building's top at this step of its looks (0 to 3), from its footprint's middle.
static func top(type: String, step: int) -> float:
	return (-float(TALL.get(type, 96.0)) - 4.0 * step) * size(type)


## The y of a picture's middle: its foot stays on the ground however tall it is.
static func middle(type: String, image: Texture2D) -> float:
	var at: Rect2 = stand(type, image)
	if at.has_area():
		return at.get_center().y
	var wide: float = float(Info.WIDE[type]) * size(type)
	return -float(Info.DROP[type]) * size(type) + wide / 2.0 - image.get_height() * scale(type, image) / 2.0


## The y of a painted picture's top, a little inside its empty edge.
static func top_of(type: String, image: Texture2D) -> float:
	if stand(type, image).has_area():
		return stand(type, image).position.y + 14.0
	return middle(type, image) - image.get_height() * scale(type, image) * 0.45


static func scale(type: String, image: Texture2D) -> float:
	if stand(type, image).has_area():
		return 1.0 / Feet.PX
	return float(Info.WIDE[type]) / image.get_width() * size(type)


## The first corner of the Warehouse yard's stock, the step to the next resource, and to the next
## container across, back and up.
const YARD := [Vector2(-66, 22), Vector2(58, 0), Vector2(28, 0), Vector2(0, 20), Vector2(0, -11)]


static func radar(step: int) -> Vector2:
	return Vector2(0, -(118 + 14 * step + 52) * KZ)


static func glass(step: int) -> Vector2:
	return Vector2(0, -(84 + 8 * step) * KZ)


static func rift(step: int) -> Vector2:
	return Vector2(0, -66 - 3 * step)
