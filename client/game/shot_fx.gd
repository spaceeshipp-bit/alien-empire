extends RefCounted
## What a tower's shot looks like, for the battle and the raid view: beams, fire,
## lightning and bursting shells, drawn by the shared effects layer. color is its
## side's: cyan for yours, amber for a rival's.

const FxLayer := preload("res://game/fx_layer.gd")
const Palette := preload("res://art/palette.gd")


## splash is the shot's splash radius in pixels, 0 for none.
static func tower(fx: FxLayer, tower_id: String, from: Vector2, impact: Vector2, splash: float, tile_px: float, color: Color) -> void:
	match tower_id:
		"railgun":
			fx.tracer(from, impact, color, tile_px * 0.16, 0.22)
			fx.ring(impact, tile_px * 0.05, tile_px * 0.35, color, 3.0, 0.25)
		"plasma_torch":
			fx.jet(from, impact, Palette.HEAT, 9, tile_px * 0.13, 0.26)
			fx.ring(impact, tile_px * 0.1, splash, Palette.HEAT, 4.0, 0.3)
			fx.burst(impact, Palette.HEAT, 6, tile_px * 1.2, tile_px * 0.07, 0.25)
		"ion_disruptor":
			fx.bolt(from, impact, Palette.ION, tile_px * 0.1, 0.2)
			fx.ring(impact, tile_px * 0.1, tile_px * 0.45, Palette.ION, 4.0, 0.28)
			fx.burst(impact, Palette.ION, 4, tile_px * 1.4, tile_px * 0.05, 0.22)
		"flak_battery":
			fx.jet(from, impact, Palette.HEAT, 4, tile_px * 0.07, 0.16)
			fx.flak(impact, splash, Palette.HEAT, 0.42)
			fx.ring(impact, splash * 0.3, splash, Palette.HEAT, 3.0, 0.3)
		_:
			fx.tracer(from, impact, color, tile_px * 0.06, 0.09)
			fx.burst(impact, color, 3, tile_px * 0.8, tile_px * 0.04, 0.15)
