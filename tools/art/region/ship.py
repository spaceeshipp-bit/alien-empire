"""The Fallen Ship: a warship that came down hard, broke in two and was made a fortress where it lies (D-070).
Two ways to lie, so that two of them side by side aren't the same: "ship" with its stern to the back and its bow
to the player, "broadside" across. One model serves every side: what shines blue here takes the owner's color in
the game (forts.gd). forts.py bakes it like the other places.
"""

import math

from kit import STAGE, Spot, block, boulder, drum, loft, luck, prism, solid
from sites import GATES, Seat, around, columns, crates, deck, fallen, gap, gateway, hall, hangar, hut, rounded, sheet, tanks, tower, turret

R = 1.92
LOW = -0.30  # the floor of its hole
LONG = 5.3  # how far out the furrow begins
WIDE = 0.62  # half the furrow
HALVES = {"ship": (67, -94), "broadside": (150, -14)}  # which way the stern and the bow lie from the middle, in degrees


def off(turn: float, way: float) -> float:
    return abs((turn - way + math.pi) % math.tau - math.pi)


def opening(kind: str):
    """How far out the ground is open, for each direction: the crater and the furrow the ship plowed."""
    way = math.radians(HALVES[kind][0])

    def far(turn: float) -> float:
        a = off(turn, way)
        return max(R * 1.17 * rounded(turn), min(LONG, WIDE * 0.96 / math.sin(a)) if 0 < a < 1.2 else (LONG if a == 0 else 0))
    return far


class Hull:
    """Half a ship: u along to its bow, v to its left, w up; nose down by pitch, leaning by roll."""

    def __init__(self, x: float, y: float, z: float, way: float, pitch: float, roll: float, size: float):
        self.size = size
        self.x, self.y, self.z, self.way, self.pitch, self.roll = x, y, z, way, pitch, roll

    def at(self, u: float, v: float, w: float) -> tuple:
        u, v, w = u * self.size, v * self.size, w * self.size
        v, w = v * math.cos(self.roll) - w * math.sin(self.roll), v * math.sin(self.roll) + w * math.cos(self.roll)
        u, w = u * math.cos(self.pitch) + w * math.sin(self.pitch), -u * math.sin(self.pitch) + w * math.cos(self.pitch)
        c, s = math.cos(self.way), math.sin(self.way)
        return self.x + u * c - v * s, self.y + u * s + v * c, self.z + w

    def within(self, x, y, z) -> tuple:
        """The other way: where a spot of the world lies on this hull."""
        x, y, w = x - self.x, y - self.y, z - self.z
        c, s = math.cos(self.way), math.sin(self.way)
        u, v = x * c + y * s, -x * s + y * c
        u, w = u * math.cos(self.pitch) - w * math.sin(self.pitch), u * math.sin(self.pitch) + w * math.cos(self.pitch)
        v, w = v * math.cos(self.roll) + w * math.sin(self.roll), -v * math.sin(self.roll) + w * math.cos(self.roll)
        return u / self.size, v / self.size, w / self.size

    def skin(self, rings: list, mat: str, lid: bool = False) -> None:
        loft([[self.at(*p) for p in one] for one in rings], mat, lid)

    def box(self, u, v, w, long, wide, high, mat, top=1.0, lean=0.0) -> None:
        """lean: how far its top is moved along u."""
        points = [self.at(u + du * long * k / 2 + shift, v + dv * wide * k / 2, w + z) for z, k, shift in ((0, 1.0, 0.0), (high, top, lean)) for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        loft([points[:4], points[4:]], mat)

    def slab(self, corners: list, thick: float, mat: str) -> None:
        """A plate: corners as (u, v, w), as thick as said, downward."""
        n = len(corners)
        points = [self.at(*p) for p in corners] + [self.at(u, v, w - thick) for u, v, w in corners]
        solid(points, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], mat, True)

    def barrel(self, u0, u1, v, w, r0, r1, mat, n=12, lid=True) -> None:
        rings = [[(u, v + r * math.cos(math.tau * i / n), w + r * math.sin(math.tau * i / n)) for i in range(n)] for u, r in ((u0, r0), (u1, r1))]
        self.skin(rings, mat, lid)

    def gun(self, u, v, w, turn, size) -> None:
        x, y, z = self.at(u, v, w)
        turret(x, y, z + 0.02, turn, "steel", "trim", "cold", size * self.size)


def section(b: float, t: float, u: float) -> list:
    """The outline of the hull: a steep flank, a broad shoulder, a ridge along the back."""
    half = [(b * 0.80, -0.16), (b, t * 0.20), (b * 0.94, t * 0.46), (b * 0.62, t * 0.76), (b * 0.30, t * 0.84), (b * 0.24, t)]
    return [(u, v, w) for v, w in half] + [(u, -v, w) for v, w in reversed(half)]


def between(a: list, b: list, k: float) -> list:
    return [tuple(p + (q - p) * k for p, q in zip(one, two)) for one, two in zip(a, b)]


def mouth(hull: Hull, end: list, inward: float, teeth: float) -> None:
    """The torn end of a half: a ragged edge, ribs that stick out, decks in the dark behind it. inward: -1 if the ship goes on toward -u."""
    mid = (end[0][0], 0.0, sum(p[2] for p in end) / len(end))
    rough = [(u - inward * luck.uniform(-0.05, 0.12), v, w) for u, v, w in end]
    inner = [(p[0], mid[1] + (p[1] - mid[1]) * 0.88, mid[2] + (p[2] - mid[2]) * 0.88) for p in rough]
    deep = [(mid[0] + inward * 0.42, p[1], p[2]) for p in inner]
    rings = [end, rough, inner, deep] if inward < 0 else [deep, inner, rough, end]
    for a, b, mat in zip(rings, rings[1:], ("steel", "trim", "dark") if inward < 0 else ("dark", "trim", "steel")):
        hull.skin([a, b], mat)
    wall = [hull.at(*p) for p in deep]
    solid(wall, [tuple(range(len(wall)))] if inward < 0 else [tuple(range(len(wall) - 1, -1, -1))], "dark")
    n = len(end)
    for i in range(n * 2):  # bent ribs
        p = between([end[i // 2]], [end[(i // 2 + 1) % n]], 0.25 + 0.5 * (i % 2))[0]
        if p[2] < 0.02:
            continue
        long = teeth * luck.uniform(0.35, 1.0)
        out = luck.uniform(-0.10, 0.12)
        a, b = p, (p[0] - inward * long, p[1] * (1 + out), mid[2] + (p[2] - mid[2]) * (1 + out))
        w = 0.017
        points = [hull.at(q[0], q[1] + dv * k, q[2] + dw * k) for q, k in ((a, 1.5), (b, 0.8)) for dv, dw in ((-w, -w), (w, -w), (w, w), (-w, w))]
        solid(points, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], ("trim", "iron")[i % 2], True)


def plates(hull: Hull, rings: list) -> None:
    """Armor laid over the shoulders and flanks, some of it gone."""
    for a, b in zip(rings, rings[1:]):
        for i in (0, 1, 2, 3, 7, 8, 9, 10):
            if luck.random() < 0.22:
                continue
            quad = [a[i], b[i], b[i + 1], a[i + 1]]
            middle = tuple(sum(p[k] for p in quad) / 4 for k in range(3))
            lift = [tuple(middle[k] + (p[k] - middle[k]) * (0.90 if k == 0 else 0.86) for k in range(3)) for p in quad]
            y, z = quad[3][1] - quad[0][1], quad[3][2] - quad[0][2]
            far = math.hypot(y, z)
            raised = [(p[0], p[1] + z / far * 0.022, p[2] - y / far * 0.022) for p in lift]
            solid([hull.at(*p) for p in lift + raised], [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], luck.choice(["steel", "steel", "deck", "trim", "rust"]), False)


def stern(hull: Hull, wing: float) -> None:
    """wing: how far its wings reach."""
    shape = [(-1.86, 0.34, 0.50), (-1.62, 0.44, 0.62), (-1.15, 0.50, 0.72), (-0.62, 0.52, 0.74), (-0.2, 0.50, 0.70), (0.0, 0.48, 0.66)]
    rings = [section(b, t, u) for u, b, t in shape]
    hull.skin(rings, "steel")
    solid([hull.at(*p) for p in rings[0]], [tuple(range(len(rings[0]) - 1, -1, -1))], "trim")
    plates(hull, rings)
    mouth(hull, rings[-1], -1, 0.26)
    # The reactor, laid open: rings around a light
    hull.barrel(-0.40, -0.16, 0, 0.27, 0.36, 0.31, "trim", 16)
    hull.barrel(-0.165, -0.155, 0, 0.27, 0.27, 0.27, "blue", 16)
    hull.barrel(-0.16, -0.08, 0, 0.27, 0.23, 0.20, "trim", 16)
    hull.barrel(-0.085, -0.075, 0, 0.27, 0.17, 0.17, "core", 14)
    hull.barrel(-0.08, 0.03, 0, 0.27, 0.12, 0.07, "core", 10)
    for i in range(8):
        a = math.tau * i / 8
        hull.box(-0.11, 0.255 * math.cos(a), 0.27 + 0.255 * math.sin(a) - 0.02, 0.10, 0.04, 0.04, "core")
    # Engines and fins at the far end
    for v, w, r in ((0.0, 0.30, 0.20), (-0.25, 0.16, 0.14), (0.25, 0.16, 0.14)):
        hull.barrel(-2.10, -1.80, v, w, r * 1.12, r, "trim", 10, False)
        hull.barrel(-2.10, -1.84, v, w, r * 0.9, r * 0.8, "dark", 10)
    for side in (-1, 1):
        hull.slab([(-1.95, side * 0.30, 0.45), (-1.35, side * 0.30, 0.50), (-1.80, side * 0.60, 1.10), (-2.08, side * 0.64, 1.14)], 0.07, "steel")
        hull.slab([(-1.99, side * 0.33, 0.60), (-1.90, side * 0.31, 0.60), (-2.02, side * 0.655, 1.17), (-2.12, side * 0.665, 1.17)], 0.09, "rust")
        # Wings: broad armor, one of them shorn off
        far = wing * (1.0 if side < 0 else 0.84)
        hull.slab([(-1.48, side * 0.44, 0.40), (-0.42, side * 0.46, 0.42), (-0.62, side * far, 0.24), (-1.30, side * (far + 0.04), 0.26)], 0.15, "steel")
        hull.slab([(-1.30, side * 0.47, 0.44), (-0.62, side * 0.49, 0.45), (-0.74, side * (far - 0.12), 0.315), (-1.20, side * (far - 0.10), 0.32)], 0.05, "deck")
        hull.box(-0.96, side * (far + 0.01), 0.10, 0.60, 0.06, 0.15, "trim")
        for k in range(4):
            hull.box(-1.18 + 0.15 * k, side * (far + 0.045), 0.15, 0.07, 0.012, 0.035, "warm")
        for k in range(6):  # lit slits along the flank
            hull.box(-1.52 + 0.24 * k, side * 0.492, 0.17, 0.09, 0.02, 0.03, "warm")
    # The castle on its back
    hull.box(-0.98, 0, 0.66, 0.86, 0.44, 0.16, "steel", 0.93)
    hull.box(-1.02, 0, 0.81, 0.62, 0.34, 0.16, "deck", 0.90)
    hull.box(-1.08, 0, 0.96, 0.36, 0.27, 0.20, "steel", 0.86)
    hull.box(-1.10, 0, 1.15, 0.22, 0.20, 0.24, "trim", 0.92)
    hull.box(-1.06, 0, 1.38, 0.24, 0.46, 0.09, "steel", 0.94)
    hull.box(-1.06, 0, 1.47, 0.16, 0.22, 0.08, "trim", 0.85)
    hull.box(-0.937, 0, 1.41, 0.012, 0.40, 0.035, "cold")
    for v in (-0.14, 0.0, 0.14):
        hull.box(-0.545, v, 0.70, 0.02, 0.07, 0.05, "warm")
        hull.box(-0.70, v * 0.8, 0.86, 0.02, 0.06, 0.05, "warm")
        hull.box(-0.89, v * 0.6, 1.03, 0.02, 0.05, 0.05, "warm")
    for side in (-1, 1):
        for k in range(4):
            hull.box(-1.30 + 0.20 * k, side * 0.205, 0.68, 0.05, 0.05, 0.27, "trim", 0.8)
    hull.box(-1.12, 0.04, 1.54, 0.022, 0.022, 0.42, "trim", 0.5)
    hull.box(-1.02, -0.08, 1.54, 0.016, 0.016, 0.26, "trim", 0.5)
    front = hull.way
    hull.gun(-0.36, 0.0, 0.71, front, 0.9)
    hull.gun(-0.80, -0.82, 0.36, front - 0.5, 1.0)
    STAGE[0] = 1
    hull.gun(-0.86, 0.68, 0.38, front + 0.5, 0.95)
    hull.gun(-1.50, 0.0, 0.70, front + math.pi, 0.9)
    STAGE[0] = 2
    hull.gun(-1.14, -0.80, 0.36, front - 1.0, 0.85)
    for side in (-1, 1):
        hull.box(-1.10, side * 0.30, 1.40, 0.07, 0.16, 0.05, "trim")
        hull.box(-1.10, side * 0.37, 1.42, 0.02, 0.02, 0.30, "trim", 0.5)
    STAGE[0] = 3  # its mast, rebuilt
    hull.box(-1.24, 0, 0.96, 0.12, 0.12, 0.74, "steel", 0.6)
    hull.box(-1.24, 0, 1.70, 0.05, 0.05, 0.50, "trim", 0.4)
    for w, wide in ((1.76, 0.40), (1.92, 0.26)):
        hull.box(-1.24, 0, w, 0.03, wide, 0.03, "trim")
    hull.box(-1.24, 0, 2.18, 0.045, 0.045, 0.045, "cold")
    STAGE[0] = 0


def bow(hull: Hull) -> None:
    shape = [(0.0, 0.47, 0.60), (0.30, 0.47, 0.58), (0.68, 0.42, 0.51), (1.02, 0.31, 0.41), (1.32, 0.16, 0.27), (1.44, 0.07, 0.17)]
    rings = [section(b, t, u) for u, b, t in shape]
    hull.skin(rings, "steel", True)
    plates(hull, rings[:-1])
    mouth(hull, rings[0], 1, 0.30)
    hull.box(0.34, 0, 0.52, 0.42, 0.28, 0.10, "deck", 0.9)
    hull.box(0.94, 0, 0.34, 0.60, 0.07, 0.07, "trim", 0.8)
    for side in (-1, 1):
        for k in range(4):
            hull.box(0.20 + 0.22 * k, side * (0.478 - 0.028 * k * k * 0.6), 0.15, 0.08, 0.02, 0.03, "warm")
        hull.slab([(0.10, side * 0.45, 0.30), (0.62, side * 0.42, 0.28), (0.44, side * 0.72, 0.15), (0.16, side * 0.74, 0.16)], 0.09, "steel")
    front = hull.way
    hull.gun(0.34, 0.0, 0.62, front, 1.05)
    STAGE[0] = 1
    hull.gun(0.80, 0.0, 0.46, front, 0.85)
    STAGE[0] = 0


def furrow(way: float) -> None:
    """The ground it plowed: a trench that gets shallower to where it first touched, with torn banks."""
    c, s = math.cos(way), math.sin(way)
    steps, across = 12, (-1.0, -0.80, -0.62, -0.40, 0.0, 0.40, 0.62, 0.80, 1.0)
    grid = []
    for i in range(steps + 1):
        t = i / steps
        far = R * 0.80 + (LONG - R * 0.80) * t
        deep, narrow = LOW * 1.25 * (1 - t ** 2.2), 1.0 - 0.45 * t ** 2
        for v in across:
            up = {0.62: 0.13, 0.80: 0.21, 1.0: -0.05}.get(abs(v))
            if up is None:
                z = deep * (1.0 if abs(v) < 0.1 else 0.86) + luck.uniform(-0.02, 0.02)
            else:
                z = up * (1 - 0.75 * t) * luck.uniform(0.6, 1.3) if up > 0 else up
            side = v * narrow * luck.uniform(0.95, 1.05)
            grid.append((far * c - side * s, far * s + side * c, z))
    n = len(across)
    for mat, spans in (("ground", (3, 4)), ("cliff", (2, 5)), ("ground", (0, 1, 6, 7))):
        solid(grid, [(i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1) for i in range(steps) for j in spans], mat)
    for i in range(46):  # what it pushed aside
        t = luck.random() ** 1.3
        far = R * 0.98 + (LONG - R * 0.98) * t
        side = luck.choice((-1, 1)) * (0.62 + luck.uniform(0.0, 0.36)) * (1.0 - 0.45 * t ** 2)
        x, y, r = far * c - side * s, far * s + side * c, luck.uniform(0.05, 0.13) * (1.15 - 0.6 * t)
        if i % 3:
            boulder(x, y, r, r * luck.uniform(0.8, 1.7), "ground" if i % 2 else "cliff")
        else:
            prism(x, y, r, -0.1, r * luck.uniform(1.0, 2.4), "basalt", 5, 0.25, r * 0.5)
    for _ in range(7):  # plates it lost on the way
        far, side = luck.uniform(R * 1.25, LONG * 0.97), luck.uniform(-0.45, 0.45)
        Spot(far * c - side * s, far * s + side * c, LOW * 0.4, luck.random() * 6, luck.uniform(0.7, 1.2)).box(0, 0, 0, 0.22, 0.05, luck.uniform(0.10, 0.26), ("steel", "trim", "rust")[luck.randrange(3)], 0.7)


def crash(kind: str) -> Seat:
    """The hole it made: a rim of broken rock, open where it slid in, a floor, and a wound under the reactor."""
    way = math.radians(HALVES[kind][0])
    out = rounded
    seat = Seat(R, out, 0.30)
    fore = math.radians(HALVES[kind][1])
    walls = [math.radians(-109 + 9.5 * k) for k in range(5)]
    open_at = GATES + [way + d for d in (-0.30, -0.15, 0.0, 0.15, 0.30)] + [fore - 0.07, fore, fore + 0.07]
    high = seat.high
    columns(R, out, [(1.17, -0.1, high * 0.26, 0.3), (1.055, -0.1, high * 0.95, 1.0), (0.995, LOW * 0.5, high * 1.04, 1.0), (0.935, LOW, high * 0.70, 1.0),
                     (0.885, LOW, LOW * 0.35, 0.2)], open_at + walls, seat.rim, 0.12)
    fallen(R * 1.17, out, open_at, 64, (0.05, 0.14))
    for i in range(46):  # earth heaped up all around, highest on the side of the bow
        t = luck.random() * math.tau
        if gap(t, open_at) < 0.16 or gap(t, walls) < 0.10:
            continue
        far, r = R * luck.uniform(1.06, 1.20) * out(t), luck.uniform(0.10, 0.22)
        boulder(far * math.cos(t), far * math.sin(t), r, r * luck.uniform(0.6, 1.3) * (1.35 if off(t, fore) < 1.2 else 1.0), "ground")
    for i in range(9):  # and split open by the bow
        side, a = luck.choice((-1, 1)), luck.uniform(1.0, 1.28) * R
        x, y, r = a * math.cos(fore) - side * luck.uniform(0.28, 0.46) * math.sin(fore), a * math.sin(fore) + side * luck.uniform(0.28, 0.46) * math.cos(fore), luck.uniform(0.07, 0.15)
        prism(x, y, r, -0.1, r * luck.uniform(1.2, 2.6), "basalt", 5, 0.25, r * 0.7)
    n = 96
    shut = [i for i in range(n) if off(math.tau * (i + 0.5) / n, way) * R < WIDE * 1.02]
    rings = [around(R * share, out, z, n) for share, z in ((1.19, -0.06), (1.10, 0.04), (1.0, 0.05), (0.92, 0.0), (0.86, LOW))]
    for k, mat in enumerate(("ground", "ground", "ground", "cliff")):
        solid(rings[k] + rings[k + 1], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n) if i not in shut], mat)
    pit = [(0.30 * luck.uniform(0.75, 1.3) * math.cos(math.tau * i / 24), 0.30 * luck.uniform(0.75, 1.3) * math.sin(math.tau * i / 24)) for i in range(24)]
    edge = [(x * 1.0, y * 1.0, LOW) for x, y in pit]
    floor = [around(R * 0.86, out, LOW, 24), edge]
    sheet(floor, ["ground"])
    sheet([edge, [(x * 0.88, y * 0.88, LOW - 0.25) for x, y in pit], [(x * 0.7, y * 0.7, LOW - 0.55) for x, y in pit]], ["lit_blue", "lit_blue"])
    solid([(x * 0.7, y * 0.7, LOW - 0.55) for x, y in pit], [tuple(range(24))], "blue")
    for g in GATES:  # the ways in
        for a, b, za, zb in ((1.13, 1.0, 0.005, 0.012), (1.0, 0.80, 0.012, LOW + 0.01)):
            points = []
            for share, z in ((a, za), (b, zb)):
                far = R * share * out(g)
                points += [(far * math.cos(g) - side * 0.21 * math.sin(g), far * math.sin(g) + side * 0.21 * math.cos(g), z) for side in (1, -1)]
            solid(points, [(0, 1, 3, 2)], "track", True)
    # A wall across the front, between two gates
    for k in range(5):
        turn = math.radians(-111 + 10.5 * k)
        if off(turn, fore) < 0.20:
            continue
        far = R * 1.04 * out(turn)
        s = Spot(far * math.cos(turn), far * math.sin(turn), 0.0, turn + math.pi / 2, 1.0)
        s.hull([(-0.13, -0.05), (-0.08, 0.34), (0.08, 0.34), (0.11, -0.05)], -0.18, 0.18, "steel")
        s.box(0, -0.085, 0.33, 0.36, 0.05, 0.08, "trim")
        s.box(0, -0.125, 0.0, 0.06, 0.05, 0.30, "trim", 0.8)
    seat.heart = LOW
    furrow(way)
    return seat


def gantry(a: tuple, b: tuple, z: float) -> None:
    """A way from a building to the hull, on legs."""
    x, y, long, turn = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, math.dist(a, b), math.atan2(b[1] - a[1], b[0] - a[0])
    block(x, y, z, long, 0.10, 0.03, "deck", turn)
    for side in (-0.05, 0.05):
        block(x - side * math.sin(turn), y + side * math.cos(turn), z + 0.03, long, 0.012, 0.035, "yellow", turn)
    for k in (-0.28, 0.12):
        block(x + k * long * math.cos(turn), y + k * long * math.sin(turn), LOW, 0.05, 0.09, z - LOW, "trim", turn, 0.8)


def hulls(kind: str) -> tuple:
    """The two halves, as they lie."""
    aft, fore = (math.radians(a) for a in HALVES[kind])
    return (Hull(0.26 * math.cos(aft), 0.26 * math.sin(aft), LOW + 0.05, aft + math.pi, math.radians(4), math.radians(-6 if kind == "ship" else -17), 1.16),
            Hull(0.56 * math.cos(fore), 0.56 * math.sin(fore), LOW + 0.02, fore + math.radians(-6 if kind == "ship" else 5), math.radians(-7), math.radians(12 if kind == "ship" else 15), 1.06))


def build(kind: str) -> None:
    aft, fore = (math.radians(a) for a in HALVES[kind])
    seat = crash(kind)
    first, second = hulls(kind)
    stern(first, 0.92 if kind == "ship" else 1.14)
    bow(second)
    # What was built around it: pads as (direction, distance, building, stage, size)
    pads = {"ship": ((-30, 1.12, hangar, 0, 0.95), (163, 1.22, hall, 0, 1.0), (205, 1.10, tower, 1, 0.92), (2, 1.42, tanks, 2, 0.80), (-66, 1.42, deck, 1, 0.72)),
            "broadside": ((-91, 1.12, hall, 0, 1.0), (-160, 1.40, tanks, 2, 0.85), (68, 1.22, hangar, 0, 0.95), (-52, 0.86, deck, 1, 0.75), (92, 1.0, tower, 1, 0.92))}[kind]
    taken = []
    for degrees, far, what, stage, size in pads:
        t = math.radians(degrees)
        x, y = far * math.cos(t), far * math.sin(t)
        STAGE[0] = 0
        drum(x, y, 0.40 * size, LOW - 0.05, 0.075, "deck", 8, 0.97)
        STAGE[0] = stage
        what(Spot(x, y, LOW + 0.025, 0.35 * math.cos(t), size), "steel", "trim", "warm")
        crates(Spot(x + 0.46 * size, y - 0.26 * size, LOW, t, 0.8), "trim")
        taken.append((x, y))
    STAGE[0] = 0
    for i, one in enumerate(taken[:3]):
        away = first if (one[0] * math.cos(aft) + one[1] * math.sin(aft)) > 0 else second
        goal = away.at(-0.55 if away is first else 0.45, 0, 0)[:2]
        near = math.dist(one, goal)
        STAGE[0] = i % 2
        gantry(tuple(one[k] + (goal[k] - one[k]) * 0.26 / near for k in (0, 1)), tuple(goal[k] + (one[k] - goal[k]) * 0.42 / near for k in (0, 1)), 0.0)
    STAGE[0] = 0
    count = 0
    for i in range(16):  # huts along the foot of the rim, clear of the ship, the pads and the ways in
        t = math.radians(-90 + 22.5 * i + 8)
        far = R * 0.77
        x, y = far * math.cos(t), far * math.sin(t)
        if gap(t, GATES) < 0.32 / R or off(t, aft) < 0.62 or off(t, fore) < 0.42 or any(math.dist((x, y), one) < 0.44 for one in taken):
            continue
        count += 1
        STAGE[0] = (0, 1, 2)[count % 3]
        hut(Spot(x, y, LOW, 0.5 * math.cos(t), 1.0), count % 3, "steel", "trim", "warm")
    STAGE[0] = 0
    for i, g in enumerate(GATES):
        gateway(seat, g, "steel", "trim", "cold", i == 0)
    for i, a in enumerate((-4, 172, 80 if kind == "broadside" else 140)):
        STAGE[0] = (0, 1, 3)[i]
        t = math.radians(a)
        turret(R * rounded(t) * math.cos(t), R * rounded(t) * math.sin(t), seat.on_rim(t) - 0.02, t, "steel", "trim", "cold", 1.05)
    STAGE[0] = 0


SHIPS = {"ship": lambda: build("ship"), "broadside": lambda: build("broadside")}
