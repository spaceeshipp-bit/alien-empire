"""The land's pieces. Every piece is SIZE by SIZE land units, and any two fit side by side:
near its edges a piece is the same plain as all the others, and a ravine always crosses an edge
in the middle. So a world of any size is a grid of these few pictures (see docs/ART.md).
"""

SIZE = 1024
MARGIN = 64  # extra picture around a piece, to fade into its neighbors, in pixels
SQUASH = 0.70710678  # a view from 45 degrees up shortens depth by this much
WIDE = SIZE + 2 * MARGIN
TALL = round(SIZE * SQUASH) + 2 * MARGIN

# name: (sides a ravine crosses, ways across it as roads would run, what else is there)
PIECES = {}


def _add(name: str, sides: str, variants: list) -> None:
    for i, extra in enumerate(variants):
        PIECES[f"{name}_{i + 1}"] = {"sides": sides, **extra}


# craters: (x, y, radius); ridges: (x, y, reach, height); shelf: how much of it is raised rock
_add("open", "", [
    {"stony": 0.2, "shelf": 0.0}, {"stony": 0.8, "shelf": 0.0}, {"stony": 0.5, "shelf": 0.5},
    {"craters": [(560, 480, 120)], "stony": 0.2}, {"craters": [(360, 640, 70), (700, 380, 95), (610, 760, 40)], "stony": 0.3},
    {"ridges": [(520, 470, 330, 250)]}, {"ridges": [(380, 420, 230, 190), (680, 620, 230, 220)]}, {"ridges": [(640, 350, 260, 200)], "craters": [(360, 690, 85)]},
    {"stony": 1.0, "shelf": 1.0}, {"stony": 0.6, "shelf": 0.8, "ridges": [(330, 640, 210, 150)]}, {"stony": 0.0, "shelf": 0.0, "ash": 1.0}, {"stony": 0.1, "shelf": 0.25, "ash": 0.8},
])
_add("ns", "ns", [{"stony": 0.6}, {"stony": 0.3, "ridges": [(230, 500, 200, 170)]}, {"stony": 0.6, "shelf": 0.5}, {"bridge": True}, {"bridge": True, "stony": 0.7}])
_add("ew", "ew", [{"stony": 0.6}, {"stony": 0.3, "ridges": [(520, 220, 220, 180)]}, {"stony": 0.6, "shelf": 0.5}, {"bridge": True}, {"bridge": True, "stony": 0.7}])
_add("ne", "ne", [{"stony": 0.6}, {"ridges": [(330, 700, 240, 190)]}])
_add("es", "es", [{"stony": 0.6}, {"ridges": [(330, 330, 240, 190)]}])
_add("sw", "sw", [{"stony": 0.6}, {"ridges": [(720, 330, 240, 190)]}])
_add("nw", "nw", [{"stony": 0.6}, {"ridges": [(720, 720, 240, 190)]}])
_add("nes", "nes", [{"stony": 0.5}])
_add("esw", "esw", [{"stony": 0.5}])
_add("nsw", "nsw", [{"stony": 0.5}])
_add("new", "new", [{"stony": 0.5}])
_add("nesw", "nesw", [{"stony": 0.5}])
