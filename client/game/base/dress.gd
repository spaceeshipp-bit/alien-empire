extends RefCounted
## Everything about the base's buildings that depends on how they are drawn, so
## new art needs changes here and nowhere else. A building is one image per look:
## client/art/buildings/<type>_<look>, as .webp, .png or .svg (the first found).
## It is scaled to WIDE units across, whatever its size in pixels, and stood with
## its footprint's middle DROP units below the image's middle.
## Layout, taps, names and bubbles use only half() and top().

const Info := preload("res://art/buildings/info.gd")
const Palette := preload("res://art/palette.gd")
const KZ := 0.74  # how much of a height the slant shows, as in tools/art/buildings.py

## False with new art until its lights and moving parts are placed: plain images then, and all else works.
const MOVING := true
## Half a building's footprint across, in the base's units.
const HALF := {"command_nexus": 128.0, "rift_gate": 134.0, "resonance_chamber": 126.0, "watchtower": 84.0}
## How tall it stands, for what floats over it.
const TALL := {"command_nexus": 128.0, "rift_gate": 170.0, "resonance_chamber": 130.0, "watchtower": 150.0, "relay_hall": 150.0, "research_lab": 128.0,
		"fusion_reactor": 92.0, "vehicle_factory": 112.0, "airfield": 110.0, "alloy_extractor": 108.0}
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


static func half(type: String) -> float:
	return HALF.get(type, 108.0)


## The y of a building's top at this step of its looks (0 to 3), from its footprint's middle.
static func top(type: String, step: int) -> float:
	return -float(TALL.get(type, 96.0)) - 4.0 * step


static func scale(type: String, image: Texture2D) -> float:
	return float(Info.WIDE[type]) / image.get_width()


## The first corner of the Warehouse yard's stock, the step to the next resource, and to the next
## container across, back and up.
const YARD := [Vector2(-66, 22), Vector2(58, 0), Vector2(28, 0), Vector2(0, 20), Vector2(0, -11)]


static func radar(step: int) -> Vector2:
	return Vector2(0, -(118 + 14 * step + 52) * KZ)


static func glass(step: int) -> Vector2:
	return Vector2(0, -(84 + 8 * step) * KZ)


static func rift(step: int) -> Vector2:
	return Vector2(0, -66 - 3 * step)
