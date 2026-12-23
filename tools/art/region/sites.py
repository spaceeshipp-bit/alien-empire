"""The places of the map, as models (forts.py bakes them). Shapes only: how each kind is laid out, and how a
base grows. A base is built on a seat, which gives its rock and its building ground: a crater, or a mountain.
"""

import math

from kit import STAGE, Spot, block, boulder, drum, loft, luck, prism, ring, shard, solid

GATES = [math.radians(a) for a in (-128, -52, 24, 112)]  # the breaches in every base's rim, which roads lead to
## The levels at which a base gets its next stage; the same in client/game/region/forts.gd.
GROWS = (1, 4, 9, 15)


def gap(turn: float, gates: list) -> float:
    """How far a direction is from the nearest gate, in radians."""
    return min((abs((turn - g + math.pi) % math.tau - math.pi) for g in gates), default=9.0)


# --- Rock -----------------------------------------------------------------------------------

def rounded(turn: float) -> float:
    return 1.0 + 0.04 * math.sin(3 * turn + 0.7) + 0.025 * math.sin(5 * turn + 2.0)


def torn(turn: float) -> float:
    """Straight runs between nine corners at different distances."""
    corners = (1.10, 0.92, 1.05, 0.90, 1.13, 0.94, 1.02, 0.90, 1.08)
    at = (turn % math.tau) / math.tau * len(corners)
    i = int(at) % len(corners)
    return corners[i] + (corners[(i + 1) % len(corners)] - corners[i]) * (at - int(at))


def six_sided(turn: float) -> float:
    return 1.02 * math.cos(math.pi / 6) / math.cos(turn % (math.pi / 3) - math.pi / 6) + 0.03


def around(r: float, out, z: float, n: int = 48) -> list:
    return [(r * out(math.tau * i / n) * math.cos(math.tau * i / n), r * out(math.tau * i / n) * math.sin(math.tau * i / n), z) for i in range(n)]


def sheet(rings: list, mats: list) -> None:
    """Ground between rings, outer ones first, seen from above and from inside."""
    n = len(rings[0])
    for k in range(len(rings) - 1):
        solid(rings[k] + rings[k + 1], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], mats[k])


def columns(r: float, out, rows: list, gates: list, blocks: list, thick: float, clear: float = 0.17) -> None:
    """Rows of basalt columns. rows: (how far out, foot, how high, how much the height follows its block).
    blocks: heights of the chunks the rock has broken into, all around."""
    for share, foot, high, follows in rows:
        count = int(math.tau * r * share / (thick * 1.55))
        start = luck.random()
        for i in range(count):
            turn = math.tau * (i + start) / count
            far = r * share * out(turn) + luck.uniform(-0.3, 0.3) * thick
            if gap(turn, gates) < (clear + thick * 0.8) / far:
                continue
            at = turn / math.tau * len(blocks)
            here = blocks[int(at) % len(blocks)]
            crack = abs(at - round(at)) < 0.10 and follows > 0.3  # deep clefts between the chunks
            top = high * (1 - follows + follows * here) * (0.55 if crack else luck.uniform(0.93, 1.07))
            prism(far * math.cos(turn), far * math.sin(turn), thick * luck.uniform(0.85, 1.2), foot, top, "cliff" if crack else "basalt")


def fallen(r: float, out, gates: list, count: int, sizes: tuple) -> None:
    """Rock that broke off, thickest on the side of the player."""
    for _ in range(count):
        turn = luck.random() * math.tau
        if gap(turn, gates) < 0.22 / r + 0.05:
            continue
        size = luck.uniform(*sizes) * (1.3 if math.sin(turn) < 0 else 0.8)
        far = r * out(turn) * luck.uniform(1.0, 1.14)
        if luck.random() < 0.5:
            prism(far * math.cos(turn), far * math.sin(turn), size, -0.08, size * luck.uniform(0.5, 1.5), "basalt", 5, 0.25, size * 0.3)
        else:
            boulder(far * math.cos(turn), far * math.sin(turn), size, size * luck.uniform(0.7, 1.3))


class Seat:
    """The ground a base is built on: pads to build on as (direction, distance, height), its rim's height, and the foot of its heart."""

    def __init__(self, r: float, out, high: float):
        self.r, self.out, self.high = r, out, high
        self.pads: list = []
        self.heart = 0.0
        self.rim = [luck.uniform(0.66, 1.18) for _ in range(17)]

    def on_rim(self, turn: float) -> float:
        return self.high * self.rim[int((turn % math.tau) / math.tau * len(self.rim)) % len(self.rim)]


def crater(r: float, out, high: float, deep: float, shaft: float, glow: str, thick: float = 0.115) -> Seat:
    """Sunk into the land: a rim of broken columns, a wall down to a terrace, and a shaft of light."""
    seat = Seat(r, out, high)
    low = -deep
    columns(r, out, [(1.17, -0.1, high * 0.26, 0.3), (1.115, -0.1, high * 0.58, 0.8), (1.055, -0.1, high * 0.95, 1.0), (0.995, low * 0.5, high * 1.04, 1.0), (0.935, low, high * 0.80, 1.0),
                     (0.885, low, low * 0.35, 0.2), (0.845, low, low * 0.72, 0.2)], GATES, seat.rim, thick)
    fallen(r * 1.17, out, GATES, int(30 * r), (0.05, 0.13))
    even = [0.6 * out(math.tau * i / 48) + 0.4 for i in range(48)]
    floor = [(r * 0.86 * even[i] * math.cos(math.tau * i / 48), r * 0.86 * even[i] * math.sin(math.tau * i / 48), low) for i in range(48)]
    edge = [(r * shaft * luck.uniform(0.94, 1.06) * math.cos(math.tau * i / 48), r * shaft * luck.uniform(0.94, 1.06) * math.sin(math.tau * i / 48), low) for i in range(48)]
    sheet([around(r * 1.19, out, -0.06), around(r * 1.10, out, 0.04), around(r * 1.0, out, 0.05), around(r * 0.92, out, 0.0), floor], ["ground", "ground", "ground", "cliff"])
    sheet([floor, edge, [(x * 0.93, y * 0.93, low - 0.35) for x, y, _ in edge], [(x * 0.84, y * 0.84, low - 0.8) for x, y, _ in edge], [(x * 0.7, y * 0.7, low - 1.25) for x, y, _ in edge]],
          ["ground", "lit_" + glow, "lit_" + glow, "lit_" + glow])
    solid([(x * 0.7, y * 0.7, low - 1.25) for x, y, _ in edge], [tuple(range(48))], glow)
    for g in GATES:  # the way in, down a ramp
        for a, b, za, zb in ((1.13, 1.0, 0.005, 0.012), (1.0, 0.80, 0.012, low + 0.01)):
            points = []
            for share, z in ((a, za), (b, zb)):
                far = r * share * out(g)
                points += [(far * math.cos(g) - side * 0.21 * math.sin(g), far * math.sin(g) + side * 0.21 * math.cos(g), z) for side in (1, -1)]
            solid(points, [(0, 1, 3, 2)], "track", True)
    seat.pads = [(math.radians(-90 + 60 * k), r * 0.60 * out(math.radians(-90 + 60 * k)) ** 0.6, low) for k in range(6)]
    seat.heart = low
    return seat


def mountain(r: float, out, high: float, deep: float, shaft: float, glow: str, thick: float = 0.12) -> Seat:
    """Raised out of the land: steps of columns, each with building ground on it, up to a peak that carries the heart."""
    seat = Seat(r, out, high)
    steps = [(1.06, high * 0.9), (0.80, high * 2.0), (0.52, high * 3.3)]
    under = -0.1
    for k, (share, top) in enumerate(steps):
        rough = [luck.uniform(0.9, 1.08) for _ in range(15)]
        gates = GATES if k == 0 else [math.radians(-52 + 104 * k)]
        rows = [(share * 1.09, under, under + (top - under) * 0.55, 0.6), (share * 1.03, under, under + (top - under) * 0.9, 0.8), (share * 0.97, under, top, 1.0)]
        columns(r, out, rows, gates, rough, thick)
        n = 40
        plateau = [(r * share * 0.96 * math.cos(math.tau * i / n), r * share * 0.96 * math.sin(math.tau * i / n), top * 0.93) for i in range(n)]
        solid(plateau, [tuple(range(n))], "ground")
        for i in range(2 + k):
            turn = math.radians(-90 + 360 / (2 + k) * i + 40 * k - 30)
            if k < 2:
                middle = (share + steps[k + 1][0]) / 2
                seat.pads.append((turn, r * middle, top * 0.93))
        under = top * 0.9
    seat.pads += [(math.radians(-35), r * 0.36, steps[2][1] * 0.93)]
    fallen(r * 1.15, out, GATES, int(34 * r), (0.06, 0.17))
    sheet([around(r * 1.22, out, -0.06), around(r * 1.12, out, 0.04), around(r * 1.0, out, 0.05)], ["ground", "ground"])
    seat.heart = steps[2][1] * 0.93
    return seat


SEATS = {"crater": crater, "mountain": mountain}


# --- Buildings: each a few boxes and hulls, told apart by outline -----------------------------

def windows(s: Spot, y: float, z: float, from_x: float, to_x: float, count: int, glow: str, high: float = 0.03) -> None:
    each = (to_x - from_x) / count
    for i in range(count):
        s.box(from_x + each * (i + 0.5), y, z, each * 0.62, 0.012, high, glow)


def hall(s: Spot, body: str, trim: str, glow: str) -> None:
    """Slab-sided and heavy, with ribs over its back and a lit gate."""
    s.box(0, 0, 0, 0.66, 0.46, 0.05, "deck", 0.97)
    side = [(-0.19, 0.05), (-0.19, 0.17), (-0.11, 0.27), (0.09, 0.27), (0.18, 0.16), (0.18, 0.05)]
    s.hull(side, -0.29, 0.29, body)
    for x in (-0.29, -0.10, 0.10, 0.29):
        s.hull([(y * 1.10, 0.05 + (z - 0.05) * 1.08) for y, z in side], x - 0.02, x + 0.02, trim)
    s.box(0.0, -0.20, 0.05, 0.15, 0.06, 0.15, trim, 0.94)
    s.box(0.0, -0.234, 0.05, 0.10, 0.012, 0.10, glow)
    for a, b in ((-0.27, -0.12), (0.12, 0.27)):
        windows(s, -0.193, 0.12, a, b, 3, glow, 0.025)
    s.box(-0.19, 0.0, 0.27, 0.13, 0.13, 0.06, trim, 0.85)
    s.drum(0.19, -0.01, 0.27, 0.045, 0.07, trim, 8, 0.8)
    s.drum(0.19, 0.09, 0.24, 0.03, 0.09, "dark", 6)


def hangar(s: Spot, body: str, trim: str, glow: str) -> None:
    """A long vault, open at the front, light pouring out."""
    s.box(0, 0, 0, 0.44, 0.66, 0.04, "deck", 0.98)
    arch = [(-0.17, 0.04), (-0.17, 0.12), (-0.12, 0.20), (0.0, 0.235), (0.12, 0.20), (0.17, 0.12), (0.17, 0.04)]
    s.hull(arch, -0.22, 0.30, body, True)
    for y in (-0.24, -0.06, 0.12, 0.29):
        s.hull([(x * 1.09, 0.04 + (z - 0.04) * 1.09) for x, z in arch], y - 0.02, y + 0.02, trim, True)
    s.hull([(x * 0.74, 0.04 + (z - 0.04) * 0.74) for x, z in arch], -0.268, -0.262, glow, True)
    s.box(0.0, -0.31, 0.04, 0.26, 0.10, 0.006, "track")
    for side in (-1, 1):
        s.drum(side * 0.25, 0.10, 0.0, 0.055, 0.15, trim, 8, 0.85)


def tower(s: Spot, body: str, trim: str, glow: str) -> None:
    """Stepped and narrow, with lit floors and masts."""
    s.box(0, 0, 0, 0.42, 0.42, 0.06, "deck", 0.95)
    for z, wide, high in ((0.06, 0.34, 0.20), (0.26, 0.26, 0.17), (0.43, 0.18, 0.15)):
        s.box(0, 0, z, wide, wide, high, body, 0.92)
        s.box(0, 0, z + high - 0.025, wide * 1.04, wide * 1.04, 0.025, trim)
        windows(s, -wide * 0.49, z + high * 0.45, -wide * 0.36, wide * 0.36, 3, glow, 0.03)
        for side in (-1, 1):
            s.box(side * wide * 0.5, -wide * 0.1, z, 0.035, wide * 0.5, high * 0.9, trim, 0.8)
    s.drum(0.04, 0.02, 0.58, 0.05, 0.05, trim, 8)
    s.box(-0.04, 0.03, 0.58, 0.012, 0.012, 0.26, trim)
    s.box(0.05, 0.02, 0.63, 0.012, 0.012, 0.16, trim)


def tanks(s: Spot, body: str, trim: str, glow: str) -> None:
    s.box(0, 0, 0, 0.58, 0.36, 0.035, "deck", 0.98)
    for i, (x, y, r, h) in enumerate(((-0.17, 0.04, 0.10, 0.22), (0.06, 0.06, 0.12, 0.17), (0.22, -0.06, 0.07, 0.25))):
        s.drum(x, y, 0.035, r, h, body, 10)
        s.drum(x, y, 0.035 + h, r, r * 0.35, body, 10, 0.45)
        s.drum(x, y, 0.035 + h * 0.45, r * 1.07, 0.02, trim, 10)
        s.box(x, y - r, 0.05, 0.02, 0.02, h * 0.7, glow if i == 1 else trim)
    s.box(-0.02, -0.11, 0.08, 0.44, 0.03, 0.03, trim)
    s.box(-0.2, -0.12, 0.035, 0.09, 0.07, 0.07, trim, 0.9)


def deck(s: Spot, body: str, trim: str, glow: str) -> None:
    """A landing deck on struts, with a flyer on it."""
    s.drum(0, 0, 0, 0.22, 0.05, trim, 8)
    s.drum(0, 0, 0.05, 0.31, 0.035, body, 8, 0.97)
    s.drum(0, 0, 0.086, 0.21, 0.004, "track", 8)
    for i in range(8):
        turn = math.tau * (i + 0.5) / 8
        s.box(0.28 * math.cos(turn), 0.28 * math.sin(turn), 0.085, 0.02, 0.02, 0.018, glow)
    s.hull([(-0.12, 0.10), (-0.06, 0.145), (0.05, 0.15), (0.12, 0.12), (0.12, 0.10)], -0.03, 0.03, "dark", False)
    for side in (-1, 1):
        s.box(side * 0.09, 0.03, 0.11, 0.13, 0.07, 0.018, "dark", 0.6)


def crates(s: Spot, trim: str) -> None:
    for i in range(6):
        s.box((i % 3 - 1) * 0.085, (i // 3) * 0.075, 0, 0.07, 0.055, 0.04 + 0.04 * (i * 7 % 3 > 0), ("drab", trim, "steel")[i % 3], 1.0, (i % 2) * 0.12)


def turret(x: float, y: float, z: float, turn: float, body: str, trim: str, glow: str, size: float = 1.0) -> None:
    """A gun tower: a leaning base, a collar and twin barrels."""
    s = Spot(x, y, z, turn - math.pi / 2, size)
    s.drum(0, 0, -0.1, 0.135, 0.22, body, 8, 0.80)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        s.box(0.11 * math.cos(a), 0.11 * math.sin(a), -0.1, 0.05, 0.05, 0.20, trim, 0.7, a)
    s.drum(0, 0, 0.12, 0.125, 0.03, trim, 8)
    s.hull([(-0.10, 0.15), (-0.09, 0.23), (0.01, 0.265), (0.10, 0.21), (0.12, 0.15)], -0.075, 0.075, body)
    for side in (-1, 1):
        s.box(side * 0.095, 0.0, 0.16, 0.04, 0.12, 0.07, trim, 0.9)
        s.box(side * 0.032, 0.20, 0.185, 0.026, 0.24, 0.026, "dark")
        s.box(side * 0.032, 0.315, 0.180, 0.036, 0.04, 0.036, trim)
    s.box(0, -0.104, 0.18, 0.05, 0.012, 0.018, glow)


def gateway(seat: Seat, g: float, body: str, trim: str, glow: str, shut: bool) -> None:
    """Two leaning pylons and a crossbeam in a breach of the rim."""
    far = seat.r * 1.04 * seat.out(g)
    s = Spot(far * math.cos(g), far * math.sin(g), 0.0, g + math.pi / 2, 1.0)
    h = seat.high * 1.15
    for side in (-1, 1):
        s.hull([(-0.17, -0.1), (-0.13, h * 0.72), (-0.07, h * 1.1), (0.07, h * 1.1), (0.13, h * 0.72), (0.15, -0.1)], side * 0.25 - 0.065, side * 0.25 + 0.065, body)
        s.box(side * 0.25, -0.02, h * 1.08, 0.17, 0.20, 0.06, trim, 0.86)
        s.box(side * 0.335, 0.0, -0.1, 0.06, 0.24, h * 0.72 + 0.1, trim, 0.8)
        s.box(side * 0.25, -0.155, h * 0.42, 0.028, 0.02, h * 0.30, glow)
    s.box(0, 0, h * 0.80, 0.40, 0.15, h * 0.18, body)
    s.box(0, 0, h * 0.98, 0.40, 0.08, 0.04, trim)
    s.box(0, -0.08, h * 0.86, 0.20, 0.014, 0.024, glow)
    for x in (-0.12, 0.0, 0.12):
        s.box(x, -0.077, h * 0.79, 0.03, 0.02, h * 0.19, trim)
    if shut:
        for side in (-1, 1):
            s.box(side * 0.093, 0.02, 0.0, 0.183, 0.035, h * 0.8, trim)
            s.box(side * 0.093, -0.004, h * 0.16, 0.12, 0.02, h * 0.42, body, 0.9)


def beacon(x: float, y: float, z: float, core: str, trim: str) -> None:
    drum(x, y, 0.085, z - 0.06, 0.13, trim, 6, 0.75)
    shard(x, y, 0.036, 0.26, (0, 0), core, z + 0.12)
    for i in range(3):
        a = math.tau * i / 3 + 0.5
        c, s = math.cos(a), math.sin(a)
        points = [(x + c * d - s * w, y + s * d + c * w, z + h) for d, h in ((0.05, 0.05), (0.10, 0.14), (0.075, 0.33)) for w in (-0.014, 0.014)] + [(x + c * 0.045, y + s * 0.045, z + 0.14)]
        solid(points, [(0, 1, 3, 2), (2, 3, 5, 4), (0, 2, 6), (1, 6, 3), (2, 4, 6), (3, 6, 5), (0, 6, 1), (4, 5, 6)], trim, True)


def bridge(turn: float, near: float, far: float, z: float, body: str, trim: str) -> None:
    """Over the shaft, from the heart to a terrace."""
    c, s = math.cos(turn), math.sin(turn)
    x, y, long = (near + far) / 2 * c, (near + far) / 2 * s, far - near
    block(x, y, z - 0.04, long, 0.13, 0.04, body, turn)
    block(x, y, z - 0.10, long * 0.8, 0.05, 0.06, trim, turn, 0.9)
    for side in (-0.06, 0.06):
        block(x - side * s, y + side * c, z, long, 0.014, 0.035, trim, turn)


def fin(turn: float, line: list, thick: float, mat: str, x: float = 0.0, y: float = 0.0) -> None:
    """An arm that stands around a middle: line is (inner, outer, height) from its foot up."""
    c, s = math.cos(turn), math.sin(turn)
    rings = []
    for inner, outer, z in line:
        w = thick * (0.45 + 0.55 * (outer - inner) / (line[0][1] - line[0][0]))
        rings.append([(x + d * c - e * s, y + d * s + e * c, z) for d, e in ((inner, -w), (outer, -w * 0.7), (outer, w * 0.7), (inner, w))])
    loft(rings, mat)


def spire(z: float, body: str, trim: str, core: str) -> None:
    """The Nexus: light in a glass shaft, held by four arms. It gets its crown as the base grows."""
    drum(0, 0, 0.40, z - 0.55, 0.50, trim, 8, 0.86)
    drum(0, 0, 0.42, z - 0.08, 0.06, body, 8)
    drum(0, 0, 0.31, z - 0.02, 0.10, trim, 8, 0.9)
    drum(0, 0, 0.24, z + 0.08, 0.16, body, 8, 0.78)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        block(0.295 * math.cos(a), 0.295 * math.sin(a), z + 0.02, 0.035, 0.05, 0.035, core, a)
    drum(0, 0, 0.105, z + 0.2, 1.06, core, 8, 0.94)
    for i in range(8):  # ribs of the glass
        a = math.tau * i / 8
        block(0.112 * math.cos(a), 0.112 * math.sin(a), z + 0.2, 0.024, 0.026, 1.05, trim, a)
    for up, wide in ((0.42, 0.165), (0.74, 0.15), (1.04, 0.155)):
        drum(0, 0, wide, z + up, 0.05, body, 8, 0.94)
        drum(0, 0, wide * 1.06, z + up + 0.012, 0.02, trim, 8)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        fin(a, [(0.24, 0.62, z - 0.05), (0.20, 0.40, z + 0.16), (0.15, 0.27, z + 0.52), (0.135, 0.215, z + 0.92), (0.14, 0.225, z + 1.14)], 0.055, body)
        fin(a, [(0.42, 0.64, z - 0.05), (0.36, 0.46, z + 0.14), (0.245, 0.29, z + 0.52)], 0.030, trim)
        block(0.45 * math.cos(a), 0.45 * math.sin(a), z + 0.05, 0.03, 0.075, 0.04, core, a)
    drum(0, 0, 0.17, z + 1.22, 0.07, trim, 8, 1.1)
    STAGE[0] = 1
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        fin(a, [(0.13, 0.21, z + 1.24), (0.16, 0.235, z + 1.42), (0.10, 0.12, z + 1.78)], 0.032, body)
    shard(0, 0, 0.05, 0.30, (0, 0), core, z + 1.34)
    STAGE[0] = 3
    for i in range(4):
        a = i * math.pi / 2
        fin(a, [(0.15, 0.22, z + 1.0), (0.22, 0.29, z + 1.22), (0.17, 0.19, z + 1.60)], 0.024, trim)
    STAGE[0] = 0


def hut(s: Spot, kind: int, body: str, trim: str, glow: str) -> None:
    """The small ones that fill the ground between: a block with a step in it, a silo pair, or a vent stack."""
    if kind == 0:
        s.box(0, 0, 0, 0.27, 0.20, 0.13, body, 0.94)
        s.box(-0.05, 0.02, 0.13, 0.14, 0.14, 0.08, trim, 0.9)
        s.box(0.08, 0.0, 0.13, 0.05, 0.09, 0.05, "dark")
        windows(s, -0.098, 0.05, -0.11, 0.11, 3, glow, 0.03)
    elif kind == 1:
        for x, h in ((-0.065, 0.24), (0.065, 0.19)):
            s.drum(x, 0, 0, 0.062, h, body, 8)
            s.drum(x, 0, h, 0.062, 0.03, trim, 8, 0.5)
            s.drum(x, 0, h * 0.5, 0.068, 0.018, trim, 8)
        s.box(0, -0.075, 0.0, 0.10, 0.05, 0.07, trim)
        s.box(0, -0.102, 0.02, 0.05, 0.01, 0.025, glow)
    else:
        s.box(0, 0, 0, 0.17, 0.17, 0.20, body, 0.86)
        s.box(0, 0, 0.20, 0.10, 0.10, 0.09, trim, 0.9)
        s.box(0, -0.079, 0.10, 0.09, 0.02, 0.03, glow)
        s.box(0.05, 0.05, 0.2, 0.012, 0.012, 0.24, trim)


def fill(seat: Seat, body: str, trim: str, glow: str, size: float, blocked: list) -> None:
    """Small buildings along the foot of the rim, between the pads and out of the ways in."""
    count = 0
    for k in range(6):
        for turn in (math.radians(-60 + 60 * k + 9), math.radians(-60 + 60 * k - 9)):
            count += 1
            if gap(turn, GATES) < 0.34 / seat.r or count in blocked:
                continue
            far = seat.r * 0.75 * (0.6 * seat.out(turn) + 0.4)
            STAGE[0] = (0, 1, 0, 2)[count % 4]
            z = seat.pads[0][2]
            hut(Spot(far * math.cos(turn), far * math.sin(turn), z, 0.5 * math.cos(turn), size), count % 3, body, trim, glow)
    STAGE[0] = 0


def build_on(seat: Seat, pads: list, body: str, trim: str, glow: str) -> None:
    """pads: which building stands on each pad of the seat, and at what stage it comes."""
    for (turn, far, z), (what, stage, size) in zip(seat.pads, pads):
        x, y = far * math.cos(turn), far * math.sin(turn)
        STAGE[0] = 0
        drum(x, y, 0.40 * size, z - 0.05, 0.075, "deck", 8, 0.97)
        STAGE[0] = stage
        face = 0.35 * math.cos(turn)  # fronts look at the player, turned a little to the middle
        what(Spot(x, y, z + 0.025, face, size), body, trim, glow)
        side = 0.5 * size
        crates(Spot(x - side * math.sin(turn) * 0.9, y + side * math.cos(turn) * 0.9, z, turn, 0.8), trim)
    STAGE[0] = 0


def home(seat_kind: str = "crater") -> None:
    """The player's: round and calm, a spire of light in the middle."""
    seat = SEATS[seat_kind](1.92, rounded, 0.42, 0.40, 0.335, "blue")
    spire(seat.heart, "steel", "trim", "core")
    if seat_kind == "crater":
        for turn, _far, z in seat.pads:
            bridge(turn, 0.36, 0.78, z, "steel", "trim")
    build_on(seat, [(deck, 1, 0.95), (hall, 0, 1.02), (tanks, 1, 1.05), (tower, 2, 1.05), (hangar, 0, 1.02), (hall, 3, 0.95)], "steel", "trim", "warm")
    if seat_kind == "crater":
        fill(seat, "steel", "trim", "warm", 1.05, [])
    for i, g in enumerate(GATES):
        gateway(seat, g, "steel", "trim", "cold", i == 0)
    for i, a in enumerate((-90, -12, 68, 156, -168, 90)):
        STAGE[0] = (0, 0, 1, 1, 2, 3)[i]
        t = math.radians(a)
        turret(1.92 * rounded(t) * math.cos(t), 1.92 * rounded(t) * math.sin(t), seat.on_rim(t) - 0.02, t, "steel", "trim", "cold", 1.05)
    for i, a in enumerate((8, 172, 100)):
        STAGE[0] = (0, 0, 2)[i]
        t = math.radians(a)
        beacon(1.96 * rounded(t) * math.cos(t), 1.96 * rounded(t) * math.sin(t), seat.on_rim(t) + 0.02, "core", "trim")
    STAGE[0] = 0


def rival(seat_kind: str = "crater") -> None:
    """A rival's: torn and lopsided, iron driven into the rock around a furnace that towers over it."""
    r = 1.58
    seat = SEATS[seat_kind](r, torn, 0.46, 0.34, 0.30, "fire_deep", 0.12)
    z = seat.heart
    s = Spot(-0.10, 0.16, z, 0.16, 1.0)
    s.box(0, 0, -0.4, 0.98, 0.78, 0.44, "iron", 0.96)
    s.hull([(-0.36, 0.0), (-0.33, 0.34), (-0.20, 0.52), (0.30, 0.52), (0.34, 0.0)], -0.42, 0.42, "rust")
    for x in (-0.42, -0.14, 0.14, 0.42):
        s.hull([(-0.43, 0.0), (-0.37, 0.36), (-0.21, 0.56), (0.31, 0.56), (0.37, 0.0)], x - 0.03, x + 0.03, "iron")
    s.hull([(-0.16, 0.52), (-0.10, 0.86), (0.24, 0.92), (0.28, 0.52)], -0.27, 0.20, "rust")
    s.hull([(-0.05, 0.88), (-0.02, 1.16), (0.18, 1.22), (0.20, 0.88)], -0.18, 0.06, "iron")
    s.box(-0.06, 0.08, 1.18, 0.34, 0.28, 0.06, "rust", 1.1)
    for x in (-0.28, 0.0, 0.28):
        s.hull([(-0.372, 0.05), (-0.36, 0.23), (-0.34, 0.23), (-0.34, 0.05)], x - 0.075, x + 0.075, "fire")
    windows(s, -0.145, 0.66, -0.22, 0.14, 3, "fire", 0.07)
    windows(s, -0.04, 1.0, -0.15, 0.03, 2, "fire", 0.06)
    for i, (x, y, h, k) in enumerate(((0.50, 0.20, 1.45, 0.105), (0.34, 0.40, 1.15, 0.09), (-0.42, 0.34, 1.05, 0.085))):
        STAGE[0] = (0, 1, 2)[i]
        s.drum(x, y, 0.0, k * 1.35, 0.5, "iron", 8, 0.8)
        s.drum(x, y, 0.5, k, h - 0.5, "rust", 8, 0.78)
        s.drum(x, y, h - 0.08, k * 1.02, 0.08, "iron", 8, 1.05)
        s.drum(x, y, h * 0.7, k * 1.08, 0.04, "iron", 8)
        s.drum(x, y, h - 0.004, k * 0.66, 0.012, "fire", 8)
    STAGE[0] = 0
    pads = [(tanks, 1, 0.82), (hangar, 0, 0.85), (hall, 1, 0.80), (tower, 2, 0.9), (tanks, 0, 0.8), (hall, 0, 0.88)]
    build_on(seat, pads, "rust", "iron", "fire")
    if seat_kind == "crater":
        fill(seat, "rust", "iron", "fire", 0.9, [])
    for i, g in enumerate(GATES):
        gateway(seat, g, "rust", "iron", "fire", False)
    for i in range(34):  # plates and stakes hammered into the rim, leaning out
        t = math.tau * (i + luck.uniform(-0.3, 0.3)) / 34
        if gap(t, GATES) < 0.30:
            continue
        STAGE[0] = (0, 1, 0, 2, 1, 0, 3)[i % 7]
        far, top = r * 1.08 * torn(t), luck.uniform(0.62, 1.02)
        x, y, c, k = far * math.cos(t), far * math.sin(t), math.cos(t), math.sin(t)
        w, out = luck.uniform(0.05, 0.10), luck.uniform(0.08, 0.24)
        points = [(x - w * k, y + w * c, 0.1), (x + w * k, y - w * c, 0.1), (x + w * k + out * c * 0.6, y - w * c + out * k * 0.6, top * 0.7), (x - w * k + out * c * 0.6, y + w * c + out * k * 0.6, top * 0.62),
                  (x + out * c, y + out * k, top), (x - 0.05 * c, y - 0.05 * k, 0.1)]
        solid(points, [(0, 1, 2, 3), (3, 2, 4), (1, 5, 2), (5, 0, 3), (5, 3, 4), (5, 4, 2), (0, 5, 1)], ("iron", "rust")[i % 2], True)
    for i, a in enumerate((-90, 70, 160, -5)):
        STAGE[0] = (0, 1, 2, 3)[i]
        t = math.radians(a)
        turret(r * torn(t) * math.cos(t), r * torn(t) * math.sin(t), seat.on_rim(t), t, "rust", "iron", "fire", 1.15)
    STAGE[0] = 0


def guild(seat_kind: str = "crater") -> None:
    """The guild's: six straight walls set into the rock, a domed command block, everything in rows."""
    r = 1.52
    seat = SEATS[seat_kind](r, six_sided, 0.30, 0.30, 0.27, "leaf_deep")
    corners = [(r * 1.07 * six_sided(math.tau * i / 6) * math.cos(math.tau * i / 6), r * 1.07 * six_sided(math.tau * i / 6) * math.sin(math.tau * i / 6)) for i in range(6)]
    for i in range(6):
        a, b = corners[i], corners[(i + 1) % 6]
        turn = math.atan2(b[1] - a[1], b[0] - a[0])
        for part in range(8):  # a wall in lengths, open at the gates
            t = (part + 0.5) / 8
            x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            if gap(math.atan2(y, x), GATES) < 0.36 / r:
                continue
            STAGE[0] = 0 if i in (3, 4, 5) else 1
            s = Spot(x, y, 0.0, turn, 1.0)
            long = math.dist(a, b) / 8
            s.hull([(-0.12, 0.0), (-0.07, 0.42), (0.07, 0.42), (0.10, 0.0)], -long * 0.48, long * 0.48, "olive")
            s.box(0, -0.075, 0.40, long * 0.98, 0.05, 0.085, "trim")
            s.box(0, -0.115, 0.10, 0.05, 0.05, 0.28, "trim", 0.8)
        STAGE[0] = 0 if i in (3, 4, 5, 0) else 1
        s = Spot(*a, 0.0, math.tau * i / 6, 1.0)
        s.drum(0, 0, -0.1, 0.22, 0.62, "olive", 6, 0.84)
        s.drum(0, 0, 0.52, 0.205, 0.05, "trim", 6)
        s.drum(0, 0, 0.57, 0.10, 0.07, "olive", 6, 0.8)
        s.drum(0, 0, 0.64, 0.045, 0.035, "leaf", 6)
    STAGE[0] = 0
    z = seat.heart
    s = Spot(0, 0, z, 0.0, 1.0)
    s.drum(0, 0, -0.45, 0.42, 0.47, "trim", 6, 0.92)
    s.drum(0, 0, 0.02, 0.36, 0.20, "olive", 12, 0.92)
    s.drum(0, 0, 0.115, 0.352, 0.025, "leaf", 12)
    dome = [ring(0, 0, 0.33 * math.cos(a), z + 0.22 + 0.27 * math.sin(a), 12) for a in (0.0, 0.42, 0.82, 1.2, 1.5)]
    loft(dome, "olive")
    for i in range(6):
        a = math.tau * i / 6
        fin(a, [(0.30, 0.40, z + 0.02), (0.29, 0.36, z + 0.25), (0.22, 0.27, z + 0.42), (0.08, 0.10, z + 0.53)], 0.028, "trim")
    s.drum(0, 0, 0.49, 0.06, 0.10, "trim", 8)
    STAGE[0] = 2
    s.box(0, 0, 0.59, 0.03, 0.03, 0.55, "trim", 0.6)
    for up, wide in ((0.75, 0.24), (0.9, 0.17), (1.02, 0.11)):
        s.box(0, 0, up, wide, 0.02, 0.02, "trim")
    s.box(0, 0, 1.13, 0.035, 0.035, 0.035, "leaf")
    STAGE[0] = 0
    for turn, _far, high in seat.pads:
        bridge(turn, 0.36, 0.62, high, "olive", "trim")
    build_on(seat, [(hangar, 0, 0.78), (hangar, 0, 0.82), (deck, 1, 0.95), (tower, 1, 0.85), (deck, 3, 0.95), (hangar, 2, 0.82)], "olive", "trim", "leaf")
    if seat_kind == "crater":
        fill(seat, "olive", "trim", "leaf", 0.85, [])
    for g in GATES:
        gateway(seat, g, "olive", "trim", "leaf", False)
    for i, a in enumerate((150, 48)):  # dishes on the rim
        STAGE[0] = (0, 2)[i]
        t = math.radians(a)
        x, y = r * 0.98 * six_sided(t) * math.cos(t), r * 0.98 * six_sided(t) * math.sin(t)
        drum(x, y, 0.07, 0.15, 0.25, "trim", 6, 0.8)
        loft([ring(x, y - 0.02, 0.06, 0.42, 12), ring(x, y + 0.02, 0.17, 0.49, 12, 0, 0.8), ring(x, y + 0.05, 0.24, 0.60, 12, 0, 0.8)], "olive", False)
        loft([ring(x, y - 0.02, 0.06, 0.435, 12), ring(x, y + 0.02, 0.165, 0.50, 12, 0, 0.8), ring(x, y + 0.05, 0.235, 0.605, 12, 0, 0.8)][::-1], "trim", False)
        block(x, y - 0.06, 0.45, 0.02, 0.02, 0.17, "trim")
    STAGE[0] = 0


def deposit() -> None:
    """A pit in benches of basalt, a shovel at work, silver ore in its floor."""
    out = rounded
    blocks = [luck.uniform(0.8, 1.15) for _ in range(13)]
    sheet([around(1.34, out, -0.05, 36), around(1.25, out, 0.05, 36), around(1.16, out, 0.06, 36), around(1.13, out, -0.20, 36), around(0.86, out, -0.22, 36), around(0.83, out, -0.45, 36), around(0.60, out, -0.47, 36),
           around(0.57, out, -0.70, 36)], ["ground", "ground", "cliff", "ground", "cliff", "ground", "cliff"])
    solid(around(0.57, out, -0.70, 36), [tuple(range(36))], "ground")
    way = [math.radians(-52)]
    columns(1.0, out, [(1.19, -0.1, 0.16, 0.5), (1.13, -0.22, 0.05, 0.3), (0.85, -0.46, -0.20, 0.1), (0.59, -0.71, -0.44, 0.1)], way, blocks, 0.075, 0.14)
    for a, b, za, zb in ((1.32, 1.1, 0.075, 0.03), (1.1, 0.88, 0.03, -0.21), (0.88, 0.62, -0.21, -0.46)):
        points = []
        for share, z in ((a, za), (b, zb)):
            points += [(share * math.cos(way[0]) - side * 0.13 * math.sin(way[0]), share * math.sin(way[0]) + side * 0.13 * math.cos(way[0]), z + 0.015) for side in (1, -1)]
        solid(points, [(0, 1, 3, 2)], "track", True)
    for x, y, r, h in ((0.10, 0.12, 0.10, 0.22), (0.22, 0.04, 0.08, 0.15), (0.0, 0.0, 0.07, 0.13), (0.28, 0.17, 0.07, 0.18), (-0.12, 0.17, 0.06, 0.11), (0.14, -0.10, 0.05, 0.09), (-0.98, 0.30, 0.06, 0.13), (-0.92, 0.42, 0.05, 0.1)):
        for _ in range(3):
            shard(x + luck.uniform(-0.04, 0.04), y + luck.uniform(-0.04, 0.04), r * luck.uniform(0.5, 0.8), h * luck.uniform(0.6, 1.1), (luck.uniform(-0.06, 0.06), luck.uniform(-0.04, 0.04)), "ore", -0.70 if abs(x) < 0.6 else -0.21)
    for x, y, z, turn, k in ((-0.98, -0.16, -0.21, 0.5, 1.25), (0.72, 0.62, -0.21, 2.6, 1.0), (-0.24, -0.20, -0.70, 0.8, 0.9)):
        s = Spot(x, y, z, turn - math.pi / 2, k)  # it reaches along +y
        for side in (-1, 1):
            s.box(side * 0.085, 0, 0, 0.05, 0.28, 0.06, "dark", 0.95)
        s.hull([(-0.13, 0.07), (-0.13, 0.17), (0.02, 0.20), (0.09, 0.15), (0.10, 0.07)], -0.085, 0.085, "yellow")
        s.hull([(0.0, 0.17), (0.01, 0.26), (0.08, 0.25), (0.10, 0.14)], -0.085, -0.01, "trim")
        s.box(-0.047, 0.095, 0.17, 0.05, 0.012, 0.045, "warm")
        s.hull([(0.05, 0.13), (0.26, 0.40), (0.32, 0.40), (0.30, 0.36), (0.12, 0.10)], 0.015, 0.05, "yellow")
        s.hull([(0.27, 0.41), (0.33, 0.41), (0.47, 0.12), (0.43, 0.10)], 0.018, 0.047, "yellow")
        s.hull([(0.38, 0.13), (0.50, 0.15), (0.48, 0.02), (0.36, 0.03)], -0.03, 0.095, "dark")
    for x, y, turn in ((0.80, -0.44, 2.3), (-0.55, 0.86, 0.1)):  # haulers
        s = Spot(x, y, -0.20, turn, 1.0)
        s.box(0, 0, 0.02, 0.24, 0.11, 0.04, "dark")
        s.box(-0.03, 0, 0.06, 0.16, 0.12, 0.05, "yellow", 1.12)
        s.box(0.09, 0, 0.06, 0.05, 0.10, 0.07, "trim", 0.9)
    tower(Spot(1.28, 0.10, 0.02, 0.2, 0.55), "drab", "iron", "warm")
    crates(Spot(-1.12, -0.62, 0.02, 0.5, 1.1), "iron")
    for a in (200, 330, 75):
        t = math.radians(a)
        x, y = 1.26 * math.cos(t), 1.26 * math.sin(t)
        block(x, y, 0, 0.03, 0.03, 0.42, "iron")
        block(x, y, 0.40, 0.12, 0.03, 0.05, "warm", t)
    fallen(1.26, out, way, 34, (0.03, 0.09))


def nest() -> None:
    """Glass that broke out of the ground around something hot, and split the rock on its way."""
    blocks = [luck.uniform(0.5, 1.3) for _ in range(9)]
    sheet([around(1.08, torn, -0.06, 27), around(0.98, torn, 0.05, 27), around(0.72, torn, 0.10, 27), around(0.21, torn, 0.08, 27)], ["ground", "ground", "ground"])
    solid(around(0.21, torn, 0.08, 27), [tuple(range(27))], "heart")
    columns(1.0, torn, [(1.0, -0.1, 0.12, 0.9), (0.88, -0.1, 0.24, 1.0), (0.74, -0.1, 0.26, 1.0), (0.42, -0.1, 0.20, 0.8), (0.27, -0.1, 0.13, 0.8)], [math.radians(-80)], blocks, 0.09, 0.14)
    # The tall ones stand behind the heart, in bundles; short ones ring it, leaning away
    for x, y, high, r, count in ((0.02, 0.40, 1.55, 0.155, 6), (-0.44, 0.24, 1.15, 0.13, 5), (0.47, 0.20, 1.02, 0.125, 5), (-0.62, -0.20, 0.62, 0.095, 4), (0.62, -0.24, 0.66, 0.10, 4), (-0.26, -0.52, 0.34, 0.07, 3), (0.32, -0.55, 0.30, 0.065, 3)):
        way = math.atan2(y, x)
        for i in range(count):
            a = luck.uniform(0, math.tau)
            off = 0.0 if i == 0 else r * luck.uniform(0.9, 1.7)
            tall = high * (1.0 if i == 0 else luck.uniform(0.35, 0.75))
            lean = tall * (0.16 if i == 0 else 0.34)
            shard(x + off * math.cos(a), y + off * math.sin(a), r * (1.0 if i == 0 else luck.uniform(0.45, 0.75)), tall,
                  (lean * (math.cos(way) * 0.8 + math.cos(a) * 0.6 * (i > 0)), lean * (math.sin(way) * 0.5 + math.sin(a) * 0.5 * (i > 0))), "glass")
    for _ in range(26):
        a, far = luck.random() * math.tau, luck.uniform(0.7, 1.2)
        shard(far * math.cos(a), far * math.sin(a), luck.uniform(0.02, 0.05), luck.uniform(0.08, 0.26), (0.08 * math.cos(a), 0.08 * math.sin(a)), "glass")
    fallen(1.05, torn, [], 20, (0.04, 0.12))


def gate() -> None:
    """An old ring of gold on worn steps, its light still on."""
    blocks = [luck.uniform(0.6, 1.2) for _ in range(9)]
    front = [-math.pi / 2]
    columns(1.0, rounded, [(1.14, -0.1, 0.07, 0.8), (1.04, -0.1, 0.13, 0.9)], front, blocks, 0.085, 0.24)
    for r, z in ((1.0, 0.12), (0.84, 0.21), (0.68, 0.30)):
        drum(0, 0, r, z - 0.2, 0.2, "worn", 14, 0.98)
    for i in range(6):
        block(0, -1.10 + 0.085 * i, -0.05, 0.42, 0.10, 0.08 + 0.055 * i, "worn")
    n, middle = 32, 1.02
    for i in range(n):  # plates, every fourth a clasp
        a, b = math.tau * (i + 0.04) / n, math.tau * (i + 0.96) / n
        big = i % 4 == 0
        inner, outer, deep = (0.54, 0.80, 0.15) if big else (0.57, 0.745, 0.105)
        points = [(rr * math.cos(t), d, middle + rr * math.sin(t)) for t in (a, b) for rr, d in ((inner, -deep * 0.6), (inner, deep * 0.6), (outer, deep), (outer, -deep))]
        solid(points, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "gold", True)
        if not big:
            t = (a + b) / 2
            block(0.655 * math.cos(t), -deep - 0.004, middle + 0.655 * math.sin(t) - 0.012, 0.035, 0.012, 0.024, "sunlight")
    points = [(rr * math.cos(math.tau * i / n), d, middle + rr * math.sin(math.tau * i / n)) for i in range(n) for rr, d in ((0.545, -0.045), (0.545, 0.045), (0.515, 0.0))]
    solid(points, [(i * 3 + j, i * 3 + (j + 1) % 3, ((i + 1) % n) * 3 + (j + 1) % 3, ((i + 1) % n) * 3 + j) for i in range(n) for j in range(3)], "sunlight", True)
    for side in (-1, 1):
        s = Spot(side * 0.62, 0.02, 0.28, 0.0, 1.0)
        s.hull([(-0.24, 0.0), (-0.17, 0.34), (0.17, 0.34), (0.24, 0.0)], -0.16, 0.16, "worn")
        s.hull([(-0.17, 0.32), (-0.10, 0.60), (0.10, 0.60), (0.17, 0.32)], -0.10, 0.10, "gold")
        for k, (x, y, h) in enumerate(((0.86, -0.42, 0.62), (0.98, 0.10, 0.80), (0.74, 0.62, 0.5))):
            broken = 0.6 if (k + side) % 3 == 0 else 1.0
            block(side * x, y, 0.0, 0.17, 0.17, 0.12, "worn", 0.2)
            block(side * x, y, 0.1, 0.12, 0.12, h * broken, "worn", 0.2, 0.72)
            if broken == 1.0:
                shard(side * x, y, 0.035, 0.13, (0, 0), "sunlight", 0.1 + h)
    fallen(1.12, rounded, front, 26, (0.04, 0.12))


def camp() -> None:
    """Tents and vehicles behind a bank of earth."""
    bank = [math.radians(-60), math.radians(110)]
    for i in range(30):
        t = math.tau * i / 30
        if gap(t, bank) > 0.24:
            boulder(0.80 * math.cos(t), 0.74 * math.sin(t), 0.095, luck.uniform(0.10, 0.17), "ground")
            if i % 3 == 0:
                block(0.80 * math.cos(t), 0.74 * math.sin(t), 0.08, 0.12, 0.05, 0.07, "drab", t + math.pi / 2)
    for x, y, turn, k in ((-0.36, 0.24, 0.2, 1.0), (0.10, 0.40, -0.1, 1.15), (0.44, 0.06, 1.3, 1.0), (-0.38, -0.24, -0.3, 1.0)):
        s = Spot(x, y, 0, turn, k)
        s.hull([(-0.13, 0.0), (-0.10, 0.08), (0.0, 0.17), (0.10, 0.08), (0.13, 0.0)], -0.19, 0.19, "canvas")
        s.box(0.0, -0.105, 0.0, 0.07, 0.03, 0.07, "warm", 0.9)
    tower(Spot(0.05, -0.02, 0, 0.1, 0.5), "drab", "iron", "warm")
    crates(Spot(0.32, -0.38, 0, 0.4, 0.9), "iron")
    fallen(0.92, rounded, bank, 14, (0.03, 0.08))


def rift() -> None:
    """A wound in the rock, open and burning violet."""
    def slit(turn: float) -> float:
        a = turn - 0.45
        return 1.15 / math.hypot(math.cos(a) / 1.0, math.sin(a) / 0.50) * (1 + 0.10 * math.sin(7 * turn))

    blocks = [luck.uniform(0.5, 1.4) for _ in range(13)]
    sheet([around(1.18, slit, -0.06, 36), around(1.08, slit, 0.04, 36), around(0.84, slit, 0.05, 36), around(0.79, slit, -0.18, 36), around(0.72, slit, -0.34, 36)], ["ground", "ground", "lit_void", "lit_void"])
    solid(around(0.72, slit, -0.34, 36), [tuple(range(36))], "void")
    columns(1.0, slit, [(1.12, -0.1, 0.10, 0.9), (1.0, -0.1, 0.20, 1.0), (0.88, -0.45, 0.17, 1.0)], [], blocks, 0.085)
    for i in range(22):
        a = luck.random() * math.tau
        far = slit(a) * luck.uniform(0.82, 1.08)
        shard(far * math.cos(a), far * math.sin(a), luck.uniform(0.03, 0.075), luck.uniform(0.2, 0.72), (-0.10 * math.cos(a), -0.08 * math.sin(a)), "glass")
    fallen(1.12, slit, [], 22, (0.04, 0.11))


def wreck() -> None:
    """A hull that came down hard and broke: ribs, plates and the furrow it plowed."""
    n = 11
    for part, (x0, x1, lift) in enumerate(((-1.35, 0.02, 0.0), (0.34, 1.30, 0.04))):
        rings = []
        steps = 9
        for i in range(steps):
            t = i / (steps - 1)
            r = (0.14 + 0.30 * math.sin(math.pi * (0.22 + 0.42 * t))) if part == 0 else 0.42 * (1 - 0.72 * t ** 1.4)
            rings.append([(x0 + (x1 - x0) * t, 0.13 * part + r * math.cos(math.pi * j / (n - 1)) * 1.12, lift + 0.04 + r * math.sin(math.pi * j / (n - 1))) for j in range(n)])
        points = [p for one in rings for p in one]
        faces = [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(steps - 1) for j in range(n - 1)]
        gone = {k for k in range(len(faces)) if luck.random() < (0.10 if part == 0 else 0.16) or (part == 0 and k // (n - 1) == steps - 2 and luck.random() < 0.5)}
        solid(points, [f for k, f in enumerate(faces) if k not in gone], "steel")
        solid([(x, y * 0.97, z * 0.96) for x, y, z in points], [f[::-1] for f in faces], "dark")
        for i in range(0, steps, 2):  # ribs
            for j in range(n - 1):
                a, b = rings[i][j], rings[i][j + 1]
                block((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 - 0.02, 0.035, math.dist(a[1:], b[1:]) * 0.9 * abs(math.sin(math.pi * (j + 0.5) / (n - 1))) + 0.03, 0.04, "trim")
        fin(0.0, [(x0 + 0.1, x0 + 0.5, 0.42), (x0 + 0.05, x0 + 0.25, 0.70)], 0.03, "trim", 0, 0.05) if part == 0 else None
    for _ in range(9):
        s = Spot(luck.uniform(-0.1, 0.5), luck.uniform(-0.62, 0.55), 0.0, luck.random() * 6, luck.uniform(0.6, 1.2))
        s.box(0, 0, 0, 0.22, 0.04, luck.uniform(0.05, 0.28), ("steel", "trim", "iron")[luck.randrange(3)], 0.7)
    for x, y, r in ((0.17, 0.06, 0.13), (0.22, -0.14, 0.08), (-0.6, -0.46, 0.05)):
        drum(x, y, r, 0.0, 0.05, "fire", 7, 0.6)
    for side in (-1, 1):  # the furrow
        for k in range(16):
            boulder(-1.75 + 0.19 * k, side * (0.55 + 0.05 * math.sin(k)), 0.11, luck.uniform(0.07, 0.17), "ground")
    fallen(1.2, lambda t: 1.0 - 0.35 * abs(math.sin(t)), [], 16, (0.03, 0.10))


## What stands for each kind. rows: see forts.py.
PLACES = {"home": home, "rival": rival, "guild": guild, "deposit": deposit, "nest": nest, "gate": gate, "camp": camp, "rift": rift, "wreck": wreck}
