"""The base's terraces as a plain 3D model, seen by the game's own eye, for a painter to work over.
Needs `pip install bpy` (Blender 5.3 was used).

python tools/art/base/terraces.py <out.png> <back|mid|front|all> [pixels wide] [depth|owner]
  depth: how far down everything lies instead; owner: which of the three pictures a place is taken from
python tools/art/base/terraces.py walls     writes where the walls and the guns' stands are for the game

Everything is placed by where it's seen in the base (plan.gd's coordinates): a point of the plan keeps its
place on the picture whatever height it's given, so a high terrace and a low one both fit the plan. A circle
on the ground is seen 0.6 times as tall as wide; a height shows by 0.8 of itself. So a high terrace needs
0.8 times its height of room to a lower one before it.
"""

import math
import random
import sys
from pathlib import Path

FLAT, UP = 0.6, 0.8
MIDDLE = 1150
WHOLE = (-130, -250, 2560, 4800)  # left, top, wide, tall: everything a player can get to see
FRAMES = {"back": (-130, -250, 2560, 1920), "mid": (-130, 1330, 2560, 1920), "front": (-130, 2000, 2560, 2560), "all": WHOLE,
          "west_low": (-1380, 2320, 2133, 1600), "west_high": (-1380, 640, 2133, 2133), "east_low": (1547, 2320, 2133, 1600), "east_high": (1547, 640, 2133, 2133), "plan": (-1380, -250, 5060, 4800)}
luck = random.Random(7)
meshes: dict[tuple[str, str], tuple[list, list]] = {}
group = ["none"]

# each terrace: its height, its outline from above, which picture it's taken from, whether it's walled
LAND = {
    "rift": (150.0, [(760, 330), (930, 232), (1100, 250), (1230, 205), (1420, 250), (1560, 330), (1640, 470), (1600, 620), (1650, 700), (1480, 800), (1300, 815), (1262, 862), (1040, 862), (1000, 812), (860, 830), (690, 690), (720, 560), (655, 450)], "back", True),
    "west_ridge": (90.0, [(130, 420), (300, 345), (470, 380), (560, 480), (585, 610), (540, 760), (440, 850), (250, 870), (95, 770), (45, 600)], "back", True),
    "east_ridge": (40.0, [(1790, 400), (1990, 350), (2190, 400), (2262, 560), (2250, 720), (2130, 860), (1850, 868), (1730, 760), (1722, 480)], "back", True),
    "watch": (60.0, [(210, 1010), (520, 975), (700, 1040), (880, 1090), (975, 1230), (960, 1420), (860, 1560), (640, 1590), (560, 1632), (330, 1625), (150, 1520), (90, 1330), (120, 1130)], "back", True),
    "flight": (0.0, [(1420, 1090), (1620, 1040), (1700, 975), (2060, 975), (2190, 1080), (2215, 1300), (2160, 1480), (1960, 1560), (1880, 1632), (1660, 1632), (1440, 1570), (1330, 1420), (1325, 1220)], "back", True),
    "mines": (-70.0, [(300, 1800), (560, 1782), (720, 1860), (795, 2010), (800, 2240), (700, 2400), (600, 2520), (430, 2575), (280, 2530), (150, 2370), (95, 2200), (80, 2000), (150, 1860)], "mid", True),
    "power": (30.0, [(1700, 1800), (1980, 1782), (2140, 1850), (2225, 2010), (2215, 2250), (2110, 2420), (1990, 2545), (1760, 2530), (1640, 2430), (1520, 2330), (1500, 2010), (1570, 1870)], "mid", True),
    "nexus": (84.0, [(905, 1990), (1010, 1915), (1290, 1915), (1395, 1990), (1442, 2110), (1442, 2250), (1390, 2355), (1285, 2440), (1015, 2440), (910, 2355), (858, 2250), (858, 2110)], "mid", False),
    "yard": (0.0, [(560, 2610), (640, 2560), (940, 2535), (992, 2592), (1308, 2592), (1350, 2545), (1620, 2560), (1790, 2650), (1880, 2760), (1872, 2960), (1925, 3010), (1930, 3180), (1840, 3290), (1700, 3420), (1400, 3430), (1262, 3456), (1038, 3456), (990, 3405), (760, 3440), (590, 3380), (425, 3290), (415, 3130), (455, 3060), (395, 2960), (410, 2780), (480, 2690)], "front", True),
    "gate": (-60.0, [(700, 3680), (980, 3640), (1038, 3625), (1262, 3625), (1330, 3660), (1620, 3690), (1760, 3800), (1800, 3980), (1700, 4140), (1480, 4200), (1330, 4290), (970, 4290), (860, 4215), (600, 4190), (500, 4040), (520, 3860)], "front", True),
    # the wings on either side, for the buildings that open late
    "ears": (110.0, [(-640, 960), (-450, 900), (-270, 930), (-150, 1040), (-120, 1190), (-170, 1330), (-310, 1430), (-520, 1440), (-690, 1340), (-740, 1160)], "west", True),
    "glass": (-20.0, [(-860, 1850), (-640, 1770), (-380, 1770), (-190, 1830), (-100, 1960), (-90, 2150), (-170, 2310), (-350, 2400), (-520, 2390), (-640, 2470), (-860, 2480), (-1050, 2370), (-1100, 2170), (-1040, 1970)], "west", True),
    "drift": (-40.0, [(-760, 2860), (-560, 2800), (-300, 2770), (-130, 2870), (-80, 3010), (-90, 3190), (-190, 3330), (-420, 3390), (-560, 3500), (-820, 3560), (-1030, 3450), (-1090, 3230), (-1000, 3010)], "west", True),
    "drones": (60.0, [(2560, 900), (2790, 830), (3010, 880), (3130, 1010), (3110, 1230), (2980, 1370), (2740, 1410), (2560, 1330), (2470, 1190), (2470, 1020)], "east", True),
    "cell": (130.0, [(3250, 1450), (3420, 1400), (3570, 1470), (3630, 1620), (3560, 1780), (3380, 1850), (3220, 1780), (3170, 1610)], "east", True),
    "staff": (10.0, [(2540, 1900), (2760, 1840), (3010, 1890), (3200, 1980), (3330, 2110), (3320, 2310), (3190, 2440), (2950, 2430), (2800, 2510), (2560, 2470), (2420, 2320), (2410, 2060)], "east", True),
    "guns": (-50.0, [(2500, 2920), (2700, 2830), (2920, 2790), (3130, 2730), (3350, 2790), (3480, 2930), (3470, 3130), (3350, 3270), (3130, 3320), (2930, 3440), (2680, 3480), (2470, 3400), (2390, 3240), (2400, 3060)], "east", True),
}
# where bridges meet the terraces: (x, y, terrace) to (x, y, terrace), how wide
SPANS = [((1150, 850, "rift"), (1150, 1930, "nexus"), 104), ((560, 610, "west_ridge"), (710, 585, "rift"), 84), ((1740, 610, "east_ridge"), (1600, 585, "rift"), 84), ((420, 850, "west_ridge"), (440, 990, "watch"), 84),
         ((1900, 860, "east_ridge"), (1870, 985, "flight"), 84), ((490, 1620, "watch"), (470, 1795, "mines"), 88), ((1810, 1622, "flight"), (1830, 1800, "power"), 88), ((780, 2180, "mines"), (872, 2180, "nexus"), 92),
         ((1512, 2180, "power"), (1428, 2180, "nexus"), 92), ((1150, 2430, "nexus"), (1150, 2600, "yard"), 116), ((1150, 3448, "yard"), (1150, 3634, "gate"), 108),
         ((-132, 1230, "ears"), (108, 1210, "watch"), 84), ((-94, 2060, "glass"), (84, 2070, "mines"), 88), ((-84, 3100, "drift"), (424, 3110, "yard"), 96), ((-400, 1436, "ears"), (-430, 1770, "glass"), 80), ((-560, 2426, "glass"), (-590, 2806, "drift"), 84),
         ((2196, 1110, "flight"), (2470, 1100, "drones"), 84), ((2222, 2020, "power"), (2416, 2110, "staff"), 88), ((3190, 1980, "staff"), (3300, 1812, "cell"), 60), ((2690, 2490, "staff"), (2740, 2822, "guns"), 84), ((1930, 3150, "yard"), (2396, 3160, "guns"), 96)]
OUT_BRIDGE = ((1150, 4280, "gate"), (1150, 4900, None), 116)
# where a gun can stand, most needed first
STANDS = [(965, 4282, "gate"), (1338, 4280, "gate"), (852, 4212, "gate"), (1486, 4196, "gate"), (600, 4186, "gate"), (1702, 4138, "gate"), (428, 3288, "yard"), (1838, 3288, "yard"), (402, 2870, "yard"), (1874, 2770, "yard"),
          (98, 2200, "mines"), (2216, 2130, "power"), (94, 1330, "watch"), (2210, 1300, "flight"), (1230, 215, "rift")]


def at(x: float, s: float, z: float) -> "Vector":
    return Vector(((x - MIDDLE) / 100, (-s - UP * z) / FLAT / 100, z / 100))


def solid(points: list, faces: list, what: str) -> None:
    p, f = meshes.setdefault((group[0], what), ([], []))
    n = len(p)
    p.extend(points)
    f.extend([tuple(i + n for i in face) for face in faces])


def slab(shape: list, z: float, deep: float, what: str, top: float = 1.0) -> None:
    """A flat-topped body: shape is its top as seen, z its height. top < 1 makes the foot wider than the top."""
    if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(shape, shape[1:] + shape[:1])) > 0:
        shape = shape[::-1]
    n = len(shape)
    high = [at(x, s, z) for x, s in shape]
    mid = sum(high, Vector()) / n
    low = [mid + (p - mid) / top - Vector((0, 0, deep / 100)) for p in high]
    solid(high + low, [tuple(range(n))] + [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)], what)


def ring(x: float, s: float, r: float, n: int, turn: float = 0.5) -> list:
    return [(x + r * math.cos(math.tau * (i + turn) / n), s + r * FLAT * math.sin(math.tau * (i + turn) / n)) for i in range(n)]


def cut(x: float, s: float, a: float, b: float, c: float) -> list:
    """A rectangle with cut corners; b and c across the ground, not as seen."""
    b, d = b * FLAT, c * FLAT
    return [(x - a + c, s - b), (x + a - c, s - b), (x + a, s - b + d), (x + a, s + b - d), (x + a - c, s + b), (x - a + c, s + b), (x - a, s + b - d), (x - a, s - b + d)]


def box(x: float, s: float, z: float, wide: float, long: float, tall: float, what: str, turn: float = 0.0, top: float = 1.0) -> None:
    """Stands on height z at the point seen at (x, s)."""
    c, w = math.cos(turn), math.sin(turn)
    foot = at(x, s, z)
    up = [foot + Vector(((i * wide * c - j * long * w) * top / 200, (i * wide * w + j * long * c) * top / 200, tall / 100)) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    low = [foot + Vector(((i * wide * c - j * long * w) / 200, (i * wide * w + j * long * c) / 200, 0)) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    solid(up + low, [(0, 1, 2, 3)] + [(i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4) for i in range(4)], what)


def drum(x: float, s: float, z: float, r: float, tall: float, what: str, n: int = 14, top: float = 1.0) -> None:
    foot = at(x, s, z)
    turn = [(math.cos(math.tau * i / n) * r / 100, math.sin(math.tau * i / n) * r / 100) for i in range(n)]
    solid([foot + Vector((a * top, b * top, tall / 100)) for a, b in turn] + [foot + Vector((a, b, 0)) for a, b in turn], [tuple(range(n))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)], what)


def bar(a: tuple, b: tuple, wide: float, tall: float, what: str, lift: float = 0.0) -> None:
    """A beam between two points (x, s, z) as seen."""
    p, q = at(*a), at(*b)
    way = q - p
    side = Vector((-way.y, way.x, 0)).normalized() * wide / 200
    l, h = Vector((0, 0, lift / 100)), Vector((0, 0, (lift + tall) / 100))
    solid([p + side + h, p - side + h, q - side + h, q + side + h, p + side + l, p - side + l, q - side + l, q + side + l],
          [(0, 1, 2, 3), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0), (4, 7, 6, 5)], what)


def inside(x: float, s: float, shape: list) -> bool:
    out = False
    for (a, b), (c, d) in zip(shape, shape[1:] + shape[:1]):
        if (b > s) != (d > s) and x < (c - a) * (s - b) / (d - b) + a:
            out = not out
    return out


def along(shape: list, step: float):
    """Points on its edge, with the way out."""
    mx, ms = sum(p[0] for p in shape) / len(shape), sum(p[1] for p in shape) / len(shape)
    for (a, b), (c, d) in zip(shape, shape[1:] + shape[:1]):
        long = math.hypot(c - a, (d - b) / FLAT)
        n = max(1, round(long / step))
        ox, oy = (d - b) / FLAT / long, -(c - a) / long
        if ox * (a + c - 2 * mx) + oy * (b + d - 2 * ms) < 0:
            ox, oy = -ox, -oy
        for i in range(n):
            t = (i + 0.5) / n
            yield a + (c - a) * t, b + (d - b) * t, ox, oy


def cliffs(shape: list, z: float) -> None:
    slab(shape, z - 2, 900, "rock", 0.97)
    for reach, high, low, big, step in ((4, 14, 70, 34, 40), (34, 90, 240, 40, 56), (70, 260, 470, 48, 76)):
        for x, s, ox, oy in along(shape, step):
            r = big * luck.uniform(0.7, 1.3)
            top = z - luck.uniform(high, high + (low - high) * luck.random() + 1)
            go = reach * luck.uniform(0.5, 1.3)
            foot = at(x, s, z)
            px, pr = (foot.x * 100 + MIDDLE) + ox * go, foot.y * 100 - oy * go
            turn = luck.random() * 6
            n = luck.choice((5, 6, 7))
            ring_ = [(px + r * luck.uniform(0.8, 1.15) * math.cos(turn + math.tau * i / n), pr + r * luck.uniform(0.8, 1.15) * math.sin(turn + math.tau * i / n)) for i in range(n)]
            tilt = luck.uniform(-14, 14)
            solid([Vector(((a - MIDDLE) / 100, b / 100, (top + (tilt if i % 2 else 0)) / 100)) for i, (a, b) in enumerate(ring_)]
                  + [Vector(((a - MIDDLE + ox * 26) / 100, (b - oy * 26) / 100, (top - 800) / 100)) for a, b in ring_],
                  [tuple(range(n))] + [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)], "rock")


def wall(points: list, z: float, broken: float = 0.0) -> None:
    gone = 0
    for (a, b), (c, d) in zip(points, points[1:]):
        if luck.random() < broken:
            continue
        tall = 54 + luck.choice((0, 0, 12, -8))  # no stretch quite like the next
        bar((a, b, z), (c, d, z), 26, tall, "metal")
        bar((a, b, z), (c, d, z), 36, 9, "plate", tall)
        bar((a, b, z), (c, d, z), 38, 14, "dark")
        long = math.hypot(c - a, (d - b) / FLAT)
        n = max(1, round(long / luck.uniform(66, 100)))
        for i in range(n + 1):
            t = i / n
            x, s = a + (c - a) * t, b + (d - b) * t
            turn = math.atan2(-(d - b) / FLAT, c - a)
            box(x, s, z, luck.choice((18, 20, 30)), 50, tall + luck.choice((14, 20, 20, 32)), "plate", turn, 0.86)
            gone += 1
            if i < n and gone % 5 == 2:
                box(a + (c - a) * (t + 0.5 / n), b + (d - b) * (t + 0.5 / n), z + 34, 5, 41, 8, "lamp", turn)


def bastion(x: float, s: float, z: float) -> None:
    drum(x, s, z, 50, 60, "metal", 8, 0.88)
    drum(x, s, z + 60, 52, 10, "plate", 8)
    drum(x, s, z + 70, 34, 5, "dark", 14)


def bridge(points: list, wide: float, arch: bool = True) -> None:
    """points: (x, s, z). A deck with thickness, rails, pylons and what carries it."""
    for a, b in zip(points, points[1:]):
        bar(a, b, wide, 16, "plate", -16)
        bar(a, b, wide * 0.72, 26, "dark", -42)
        bar(a, b, 3.5, 3, "cyan")
        p, q = at(*a), at(*b)
        way = (q - p)
        flat = Vector((way.x, way.y, 0))
        side = Vector((-flat.y, flat.x, 0)).normalized()
        long = flat.length * 100
        n = max(1, round(long / 92))
        for e in (-1, 1):
            off = side * e * (wide / 200 - 0.05)
            for lift, w, t, m in ((0, 9, 20, "metal"), (20, 14, 6, "plate")):
                pts = [p + off + Vector((0, 0, lift / 100)), q + off + Vector((0, 0, lift / 100))]
                s2 = side * w / 200
                h = Vector((0, 0, t / 100))
                solid([pts[0] + s2 + h, pts[0] - s2 + h, pts[1] - s2 + h, pts[1] + s2 + h, pts[0] + s2, pts[0] - s2, pts[1] - s2, pts[1] + s2],
                      [(0, 1, 2, 3), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], m)
            for i in range(n + 1):
                c = p + way * i / n + off * 1.06
                r = 0.11
                solid([c + Vector((u * r * 0.8, v * r * 0.8, 0.44)) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))] + [c + Vector((u * r, v * r, -0.5)) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                      [(0, 1, 2, 3)] + [(k, k + 4, (k + 1) % 4 + 4, (k + 1) % 4) for k in range(4)], "metal")
        if arch:
            for i in range(9):
                t0, t1 = i / 9, (i + 1) / 9
                drop = [-0.42 - 1.5 * (abs(t * 2 - 1) ** 2.2) for t in (t0, t1)]
                for e in (-1, 1):
                    off = side * e * wide * 0.0034
                    c, d = p + way * t0 + off, p + way * t1 + off
                    s2 = side * 0.08
                    solid([c + s2 + Vector((0, 0, -0.4)), c - s2 + Vector((0, 0, -0.4)), d - s2 + Vector((0, 0, -0.4)), d + s2 + Vector((0, 0, -0.4)),
                           c + s2 + Vector((0, 0, drop[0] - 0.2)), c - s2 + Vector((0, 0, drop[0] - 0.2)), d - s2 + Vector((0, 0, drop[1] - 0.2)), d + s2 + Vector((0, 0, drop[1] - 0.2))],
                          [(0, 1, 2, 3), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0), (4, 7, 6, 5)], "dark")


def lot(shape: list, x: float, s: float, z: float, tall: float, down: bool) -> None:
    """A socket for a building: a raised plate, steps toward the street, a rim of blocks and a sunken floor."""
    slab(shape, z + tall, tall + 4, "plate", 0.95)
    small = [(x + (a - x) * 0.90, s + (b - s) * 0.90) for a, b in shape]
    tiny = [(x + (a - x) * 0.82, s + (b - s) * 0.82) for a, b in shape]
    slab(small, z + tall + 1, 3, "dark")
    slab(tiny, z + tall + 3, 5, "deck", 0.98)
    for (a, b), (c, d) in zip(shape, shape[1:] + shape[:1]):
        if abs((a + c) / 2 - x) < 40 and ((b + d) / 2 > s) == down:
            continue  # the way in
        k = 0.955
        a, b, c, d = x + (a - x) * k, s + (b - s) * k, x + (c - x) * k, s + (d - s) * k
        bar((a + (c - a) * 0.12, b + (d - b) * 0.12, z + tall), (a + (c - a) * 0.88, b + (d - b) * 0.88, z + tall), 13, 9, "metal")
    for i in range(3):  # studs a building's legs could lock into
        t = math.tau * (i / 3 + 0.08)
        drum(x + 118 * math.cos(t), s + 118 * FLAT * math.sin(t), z + tall + 3, 13, 3, "dark", 8)
    way = 1 if down else -1
    edge = max(b for _, b in shape) if down else min(b for _, b in shape)
    for i in range(5):
        h = tall * (1 - (i + 1) / 6)
        box(x, edge + way * (5 + i * 7), z, 92, 14, h, "plate")
    for e in (-1, 1):
        box(x + e * 54, edge + way * 16, z, 12, 62, tall * 0.9, "metal")


def clutter(x: float, s: float, z: float) -> None:
    kind = luck.randrange(5)
    turn = luck.choice((0, 0, 0.5, -0.4))
    if kind == 0:
        for i in range(3):
            drum(x + i * 25 - 25, s + luck.uniform(-4, 4), z, 11, 32, "metal")
            drum(x + i * 25 - 25, s, z + 32, 8, 5, "plate")
    elif kind == 1:
        for i in range(luck.randint(3, 6)):
            box(x + luck.uniform(-34, 34), s + luck.uniform(-15, 15), z, luck.uniform(16, 28), luck.uniform(16, 24), luck.uniform(10, 24), luck.choice(("metal", "plate", "dark")), turn)
    elif kind == 2:
        box(x, s, z, 58, 42, 24, "metal", turn, 0.8)
        box(x, s, z + 24, 34, 20, 7, "plate", turn)
        box(x + 14, s + 9, z + 6, 12, 14, 7, "amber", turn)
    elif kind == 3:
        drum(x, s, z, 30, 9, "plate", 8)
        drum(x, s, z + 9, 20, 4, "dark")
        drum(x, s, z, 4, 74, "metal", 6)
        box(x, s, z + 74, 9, 9, 9, "cyan")
    else:
        for i in range(4):
            bar((x - 40, s - 10 + i * 6, z), (x + 40, s - 10 + i * 6, z), 6, 8 + (i % 2) * 5, "metal")
        box(x - 40, s, z, 18, 50, 20, "plate")
        box(x + 40, s, z, 18, 50, 20, "plate")


def channel(points: list, z: float) -> None:
    """A trench in the deck with a line of light on its floor."""
    for (a, b), (c, d) in zip(points, points[1:]):
        bar((a, b, z), (c, d, z), 34, 1.5, "dark")
        bar((a, b, z), (c, d, z), 4, 2.6, "cyan")
        long = math.hypot(c - a, (d - b) / FLAT)
        ox, oy = (d - b) / FLAT / long * 17, (c - a) / long * 17 * FLAT
        for e in (-1, 1):
            bar((a + ox * e, b - oy * e, z), (c + ox * e, d - oy * e, z), 6, 6, "metal")


def way(points: list, step: float) -> list:
    """Its points and, between them, one about every step."""
    out = []
    for (a, b), (c, d) in zip(points, points[1:]):
        n = max(1, round(math.hypot(c - a, d - b) / step))
        out += [(a + (c - a) * i / n, b + (d - b) * i / n) for i in range(n)]
    return out + [points[-1]]


def runs(name: str) -> list:
    """Where the terrace's wall stands: its edge where that looks outward, clear of the bridges."""
    shape = LAND[name][1]
    mx, ms = sum(p[0] for p in shape) / len(shape), sum(p[1] for p in shape) / len(shape)
    ends = [e[:2] for a, b, _ in [*SPANS, OUT_BRIDGE] for e in (a, b) if e[2] == name]
    points = way(shape + shape[:1], 36)[:-1]
    free = []
    for i, (x, s) in enumerate(points):
        (a, b), (c, d) = points[i - 1], points[(i + 1) % len(points)]
        ox, oy = d - b, a - c
        long = math.hypot(ox, oy)
        if ox * (x - mx) + oy * (s - ms) < 0:
            ox, oy = -ox, -oy
        ahead = [(x + ox / long * far, s + oy / long * far) for far in (90, 170)]
        free.append(all(math.hypot(x - ex, s - es) > 92 for ex, es in ends) and not any(inside(*p, other[1]) for key, other in LAND.items() if key != name for p in ahead))
    if all(free):
        return [points + points[:1]]
    first = free.index(False)
    out, run = [], []
    for k in range(len(points) + 1):
        i = (first + k) % len(points)
        if free[i] and k < len(points):
            x, s = points[i]
            far = math.hypot(mx - x, ms - s)
            run.append((x + (mx - x) * 16 / far, s + (ms - s) * 16 / far))
        else:
            if len(run) > 2:
                out.append(run)
            run = []
    return out


def corners(run: list) -> list:
    """The run without the points that lie on a straight line."""
    out = run[:1]
    for p, q, r in zip(run, run[1:], run[2:]):
        if abs((q[0] - p[0]) * (r[1] - q[1]) - (q[1] - p[1]) * (r[0] - q[0])) > 60:
            out.append(q)
    return out + run[-1:]


def waiting(x: float, s: float, z: float, r: float, sides: int, turn: float = 0.5) -> None:
    """A foundation nothing has been built on yet: a sunk floor, bare ribs, stakes with amber lamps, material beside it."""
    slab(ring(x, s, r, sides, turn), z + 9, 12, "plate", 0.97)
    slab(ring(x, s, r * 0.86, sides, turn), z + 10, 4, "dark")
    slab(ring(x, s, r * 0.80, sides, turn), z + 5, 3, "deck")
    for i in range(-2, 3):  # ribs laid for a floor
        wide = r * (0.74 - 0.10 * abs(i))
        bar((x - wide, s + i * r * 0.15, z + 9), (x + wide, s + i * r * 0.15, z + 9), 9, 6, "metal")
    for i in range(sides):
        t = math.tau * (i + turn) / sides
        px, ps = x + r * 0.93 * math.cos(t), s + r * 0.93 * FLAT * math.sin(t)
        box(px, ps, z + 9, 16, 16, 20, "metal", t, 0.7)
        if i % 2 == 0:
            box(px, ps, z + 29, 6, 6, 5, "amber", t)
    for i in range(4):
        box(x + r * 0.35 + luck.uniform(-14, 14), s - r * 0.22 + luck.uniform(-8, 8), z + 12, luck.uniform(20, 44), 14, luck.uniform(8, 18), luck.choice(("plate", "metal")), luck.uniform(-0.3, 0.3))


def pad(x: float, s: float, z: float, r: float) -> None:
    """A place to land."""
    slab(ring(x, s, r, 10), z + 8, 10, "plate", 0.97)
    slab(ring(x, s, r * 0.9, 10), z + 9, 4, "deck")
    slab(ring(x, s, r * 0.62, 28), z + 10, 3, "dark")
    slab(ring(x, s, r * 0.56, 28), z + 11, 3, "deck")
    for i in range(5):
        t = math.tau * (i + 0.5) / 5
        box(x + r * 0.78 * math.cos(t), s + r * 0.78 * FLAT * math.sin(t), z + 9, 14, 5, 2, "lamp", -t)


def shard(x: float, s: float, z: float, tall: float) -> None:
    """The glass that has taken hold on stone."""
    for _ in range(luck.randint(3, 5)):
        t, r = luck.uniform(0, math.tau), luck.uniform(0, tall * 0.35)
        foot = at(x + r * math.cos(t), s + r * 0.6 * math.sin(t), z)
        high = tall * luck.uniform(0.4, 1.0) / 100
        w = high * luck.uniform(0.13, 0.2)
        tip = foot + Vector((math.cos(t) * high * 0.35, -math.sin(t) * high * 0.35, high))
        base = [foot + Vector((math.cos(k) * w, math.sin(k) * w, -0.05)) for k in (0, 1.26, 2.5, 3.8, 5.0)]
        neck = [p + (tip - foot) * 0.72 for p in base]
        solid(base + neck + [tip], [(i, (i + 1) % 5, (i + 1) % 5 + 5, i + 5) for i in range(5)] + [(i + 5, (i + 1) % 5 + 5, 10) for i in range(5)], "glass")


def ground(name: str, wall_broken: float = 0.0) -> float:
    z, shape, owner, walled = LAND[name]
    group[0] = owner
    cliffs(shape, z)
    slab(shape, z, 40, "deck", 0.985)
    left, right, top, low = min(p[0] for p in shape), max(p[0] for p in shape), min(p[1] for p in shape), max(p[1] for p in shape)
    for _ in range(round((right - left) * (low - top) / 3600)):  # plates of the deck, none like the other
        x, s = luck.uniform(left, right), luck.uniform(top, low)
        if all(inside(x + dx, s + dy, shape) for dx in (-75, 75) for dy in (-45, 45)):
            box(x, s, z, luck.uniform(30, 120), luck.uniform(30, 90), luck.uniform(1, 4), luck.choice(("deck", "deck", "plate")))
    if walled:
        for run in runs(name):
            wall(corners(run), z, wall_broken)
    for x, s, on in STANDS:
        if on == name:
            bastion(x, s, z)
    return z


def back() -> None:
    z = ground("rift", 0.3)
    slab(ring(1150, 560, 330, 9), z + 14, 16, "rock", 0.95)  # stone the gate broke out of
    slab(ring(1150, 560, 292, 9), z + 26, 14, "plate", 0.97)
    slab(ring(1150, 560, 262, 18), z + 27, 4, "dark")
    slab(ring(1150, 560, 246, 9), z + 29, 5, "deck")
    for i in range(9):
        t = math.tau * (i + 0.5) / 9
        box(1150 + 292 * math.cos(t), 560 + 292 * FLAT * math.sin(t), z + 20, 26, 40, 46, "metal", -t, 0.6)
    for i in range(6):
        box(1150, 742 + i * 7, z, 130, 14, 26 * (1 - (i + 1) / 7), "plate")
    channel([(1150, 790), (1150, 850)], z)
    for x, s, tall in ((800, 420, 110), (740, 640, 80), (880, 300, 90), (1540, 400, 120), (1590, 560, 70), (1500, 720, 90), (900, 740, 60), (1330, 290, 80), (1010, 270, 60), (1600, 690, 60), (780, 740, 50)):
        shard(x, s, z, tall)
    for x, s in ((950, 770), (1390, 750), (830, 560)):
        clutter(x, s, z)

    z = ground("west_ridge")
    waiting(310, 610, z, 165, 8)
    for x, s in ((190, 760), (450, 470), (420, 780), (150, 500)):
        clutter(x, s, z)
    z = ground("east_ridge")
    waiting(1990, 610, z, 165, 6, 0)
    for x, s in ((1830, 780), (2150, 770), (1820, 470), (2170, 480)):
        clutter(x, s, z)

    z = ground("watch")
    slab([(170, 1130), (560, 1060), (620, 1150), (590, 1420), (440, 1500), (200, 1440)], z + 34, 38, "deck", 0.98)  # the tower stands higher
    lot(ring(400, 1270, 176, 8), 400, 1270, z + 34, 14, True)
    waiting(740, 1360, z, 160, 8)
    channel([(640, 1200), (640, 1500), (520, 1590)], z)
    for x, s in ((230, 1180), (560, 1110), (880, 1240), (690, 1130), (880, 1480), (310, 1560), (720, 1530)):
        clutter(x, s, z if x > 600 or s > 1500 else z + 34)

    z = ground("flight")
    slab([(1700, 1010), (2050, 1010), (2160, 1100), (2180, 1290), (2130, 1450), (1960, 1510), (1760, 1420), (1720, 1200)], z + 26, 30, "deck", 0.98)
    lot(ring(1950, 1270, 208, 8), 1950, 1270, z + 26, 14, True)
    lot(ring(1535, 1330, 176, 10), 1535, 1330, z, 16, True)
    channel([(1735, 1100), (1735, 1500), (1790, 1600)], z)
    for x, s in ((1420, 1160), (1570, 1110), (1760, 1050), (2120, 1130), (1420, 1500), (1640, 1540), (2060, 1470), (1870, 1080)):
        clutter(x, s, z + 26 if x > 1745 and s < 1500 else z)
    group[0] = "back"
    pad(2250, 1470, z - 90, 118)  # hangs on the cliff
    bar((2180, 1430, z - 90), (2120, 1400, z), 30, 14, "metal")
    drum(2250, 1470, z - 420, 60, 330, "rock", 7, 0.7)


def mid() -> None:
    z = ground("mines")
    for x, s, down in ((618, 2040, True), (283, 2060, True), (450, 2400, False)):
        lot(ring(x, s, 160, 10), x, s, z, 12, down)
    crack = [(150, 2250), (240, 2215), (330, 2240), (420, 2205), (520, 2235), (610, 2200), (690, 2260)]  # molten stone runs across, bridged by grates
    for a, b in zip(crack, crack[1:]):
        bar((*a, z), (*b, z), 58, 2, "dark")
        bar((*a, z), (*b, z), luck.uniform(16, 30), 3, "molten")
    for x, s in ((300, 2230), (565, 2218)):
        box(x, s, z, 44, 100, 9, "metal")
    for x, s in ((130, 2080), (180, 1910), (440, 1880), (700, 1930), (735, 2110), (620, 2390), (260, 2400), (560, 2490), (330, 2500), (760, 2280)):
        clutter(x, s, z)
    for x in (470, 520):  # what is melted goes to the Nexus
        bar((x, 1960, z), (x + 200, 2120, z), 14, 14, "metal")

    z = ground("power")
    for x, s, down in ((1682, 2040, True), (2017, 2060, True), (1850, 2400, False)):
        lot(ring(x, s, 160, 8), x, s, z, 16, down)
    channel([(1530, 2180), (1700, 2215), (1850, 2215), (2010, 2215)], z)
    channel([(1850, 2215), (1850, 2280)], z)
    drum(1850, 2215, z, 46, 8, "plate", 12)
    drum(1850, 2215, z + 8, 34, 4, "dark", 24)
    for x, s in ((1620, 1900), (1850, 1900), (2120, 1920), (2170, 2170), (2040, 2310), (1650, 2290), (1700, 2420), (2010, 2450), (1560, 2100), (1850, 2030)):
        clutter(x, s, z)

    z = LAND["nexus"][0]
    shape = LAND["nexus"][1]
    group[0] = "mid"
    cliffs(shape, z)
    slab(shape, z, 60, "deck", 0.97)
    for (a, b), (c, d) in zip(shape, shape[1:] + shape[:1]):
        if not (abs((a + c) / 2 - 1150) < 30 or abs((b + d) / 2 - 2180) < 30):
            bar((a, b, z), (c, d, z), 16, 20, "metal")
    for i, (x, s) in enumerate(shape):  # blades that lean in around the terrace
        turn = math.atan2(-(s - 2180) / FLAT, x - 1150)
        high = (62, 84, 50)[i % 3]
        box(x, s, z - 40, 56, 22, 64, "metal", turn, 0.95)
        box(x, s, z + 24, 40, 16, high, "plate", turn, 0.35)
        if i % 3 == 1:
            box(x, s, z - 14, 59, 4, 30, "lamp", turn)
    slab(ring(1150, 2190, 248, 16), z + 12, 16, "plate", 0.97)
    slab(ring(1150, 2188, 226, 32), z + 24, 14, "plate", 0.98)
    slab(ring(1150, 2186, 206, 32), z + 25, 4, "dark")
    slab(ring(1150, 2186, 196, 16), z + 27, 4, "deck")
    for i in range(16):
        t = math.tau * (i + 0.5) / 16
        bar((1150 + 150 * math.cos(t), 2186 + 150 * FLAT * math.sin(t), z + 27), (1150 + 196 * math.cos(t), 2186 + 196 * FLAT * math.sin(t), z + 27), 8, 5, "metal")
    for i in range(5):
        box(1150, 2338 + i * 7, z, 100, 14, 24 * (1 - (i + 1) / 6), "plate")
    channel([(1150, 2372), (1150, 2436)], z)
    for x, s in ((930, 2310), (1370, 2310), (925, 2060), (1375, 2060), (1010, 2395)):
        clutter(x, s, z)


def front() -> None:
    z = ground("yard")
    # the ground rises to the back: a shelf of three heights, the street sunk between it and the front
    shelf = [([(500, 2700), (600, 2612), (930, 2575), (985, 2630), (985, 2925), (440, 2925), (440, 2800)], 60.0), ([(985, 2690), (1345, 2690), (1345, 2895), (985, 2895)], 78.0), ([(1345, 2625), (1390, 2585), (1600, 2592), (1760, 2675), (1840, 2770), (1840, 2960), (1345, 2960)], 46.0)]
    for shape, high in shelf:
        slab(shape, high, high + 4, "deck", 0.99)
    for i in range(8):  # stairs from the bridge's foot up to the middle shelf
        box(1150, 2658 + i * 3.6, 0, 250, 14, 78 * (i + 1) / 9, "plate")
    slab([(470, 3080), (980, 3080), (980, 3340), (900, 3385), (640, 3350), (480, 3240)], 16, 20, "deck", 0.99)
    slab([(1360, 3110), (1850, 3110), (1850, 3240), (1660, 3375), (1360, 3375)], 24, 28, "deck", 0.99)
    lot(cut(720, 2800, 188, 170, 44), 720, 2800, 60, 16, True)
    lot(ring(1165, 2770, 176, 6, 0), 1165, 2770, 78, 14, True)
    lot(ring(1585, 2830, 178, 8), 1585, 2830, 46, 16, True)
    lot(cut(690, 3195, 186, 170, 60), 690, 3195, 16, 14, False)
    lot(ring(1120, 3235, 184, 12), 1120, 3235, 0, 14, False)
    lot(ring(1560, 3225, 182, 8), 1560, 3225, 24, 14, False)
    channel([(470, 3010), (900, 3010), (1010, 2985), (1330, 2985)], 0)
    channel([(1330, 2985), (1420, 3040), (1860, 3040)], 0)
    for x in (560, 610, 900, 950):  # pipes from the shelf over the street's edge
        bar((x, 2925, 60), (x, 2968, 0), 12, 12, "metal")
    for i in range(5):  # a bundle of pipes along the west wall
        bar((470 + i * 15, 2990, 0), (486 + i * 15, 3330, 0), 10, 14 + i % 2 * 8, "metal")
    for x, s, h in ((470, 2830, 60), (500, 2885, 60), (935, 2660, 60), (950, 2890, 60), (1385, 2660, 46), (1390, 2930, 46), (1800, 2800, 46), (1800, 2925, 46), (1760, 2730, 46), (580, 2660, 60),
                    (620, 3045, 0), (890, 3055, 0), (1080, 3045, 0), (1300, 3050, 0), (1380, 2995, 0), (1700, 3000, 0), (1890, 3080, 0),
                    (930, 3120, 16), (900, 3330, 16), (600, 3330, 16), (1000, 3390, 0), (1310, 3380, 0), (1400, 3150, 24), (1390, 3340, 24), (1780, 3170, 24), (1700, 3340, 24)):
        clutter(x, s, z + h)
    group[0] = "front"
    shape = [(1700, 3480), (1810, 3400), (1990, 3390), (2040, 3480), (1960, 3580), (1770, 3600)]  # a landing deck on the cliff's east side
    cliffs(shape, -100)
    slab(shape, -100, 24, "plate", 0.98)
    pad(1872, 3490, -100, 112)
    bar((1830, 3400, -90), (1800, 3330, 0), 34, 14, "metal")
    shape = [(330, 3390), (480, 3450), (640, 3510), (630, 3580), (470, 3570), (340, 3480)]  # tanks on the west side, lower
    cliffs(shape, -150)
    slab(shape, -150, 24, "plate", 0.98)
    for k in range(4):
        drum(400 + k * 58, 3470 + k * 16, -150, 24, 88 - k % 2 * 24, "metal")
        drum(400 + k * 58, 3470 + k * 16, -62 - k % 2 * 24, 16, 10, "plate")
        bar((400 + k * 58, 3466 + k * 16, -70), (470 + k * 52, 3330 + k * 14, 0), 11, 11, "metal")
    for e in (-1, 1):  # posts of the ways in
        box(1150 + e * 78, 3452, 0, 34, 46, 112, "metal", 0, 0.7)
        box(1150 + e * 84, 2592, 0, 34, 46, 100, "metal", 0, 0.7)

    z = ground("gate")
    slab([(560, 3880), (720, 3730), (960, 3700), (960, 4060), (900, 4140), (640, 4120), (560, 4020)], z + 22, 26, "deck", 0.99)
    slab([(1400, 3730), (1600, 3745), (1720, 3830), (1745, 3970), (1660, 4090), (1400, 4120)], z + 40, 44, "deck", 0.99)
    waiting(740, 3920, z + 22, 160, 8)
    waiting(1150, 3900, z, 156, 10)
    waiting(1560, 3920, z + 40, 160, 6, 0)
    channel([(1150, 4040), (1150, 4270)], z)
    for x, s, h in ((590, 3950, 22), (920, 3760, 22), (900, 4090, 22), (1010, 4110, 0), (1300, 4120, 0), (1330, 3740, 0), (1430, 3780, 40), (1700, 3960, 40), (1450, 4080, 40), (990, 3730, 0), (1040, 4210, 0), (1280, 4200, 0), (700, 4140, 0)):
        clutter(x, s, z + h)
    for e in (-1, 1):  # the gate to the outside
        box(1150 + e * 92, 4284, z, 52, 66, 150, "metal", 0, 0.62)
        box(1150 + e * 92, 4296, z + 40, 6, 70, 56, "lamp")
        box(1150 + e * 134, 4284, z, 40, 50, 92, "plate", 0, 0.8)
    box(1150, 4284, z + 112, 170, 40, 18, "plate")


def stairs(x: float, s: float, z: float, tall: float, wide: float = 110) -> None:
    """Down toward the viewer from an edge that looks to the front."""
    for i in range(6):
        box(x, s + i * 7, z, wide, 14, tall * (1 - (i + 1) / 7), "plate")
    for e in (-1, 1):
        box(x + e * (wide / 2 + 8), s + 18, z, 12, 66, tall * 0.95, "metal")


def pipes(x: float, s: float, z: float, long: float, n: int = 3) -> None:
    for i in range(n):
        bar((x, s + i * 9, z), (x + long, s + i * 9 - 6, z), 11, 12 + i % 2 * 7, "metal")
    for t in (0.1, 0.5, 0.9):
        box(x + long * t, s + 8, z, 16, n * 18 + 14, 26, "plate")


def wings() -> None:
    """Ground for the ten later buildings, there from the start: every terrace on more than one height, like the old ones."""
    z = ground("ears", 0.08)
    slab([(-640, 1030), (-420, 965), (-250, 1010), (-205, 1150), (-240, 1290), (-420, 1335), (-600, 1290), (-670, 1160)], z + 38, 42, "deck", 0.98)
    stairs(-430, 1332, z, 38)
    waiting(-430, 1160, z + 38, 168, 8)
    for x, s, h in ((-610, 1090, 38), (-280, 1070, 38), (-190, 1300, 0), (-640, 1330, 0), (-590, 1240, 38), (-300, 1385, 0)):
        clutter(x, s, z + h)
    channel([(-430, 1380), (-300, 1350), (-190, 1240)], z)

    z = ground("glass", 0.08)
    slab([(-1010, 1960), (-860, 1890), (-650, 1880), (-600, 1990), (-600, 2270), (-690, 2380), (-900, 2390), (-1030, 2280), (-1050, 2110)], z + 52, 56, "deck", 0.98)  # the depot stands higher
    slab([(-540, 1850), (-370, 1810), (-220, 1870), (-160, 1980), (-160, 2130), (-240, 2250), (-420, 2280), (-540, 2230)], z + 18, 22, "deck", 0.98)
    stairs(-820, 2386, z, 52)
    stairs(-360, 2272, z, 18)
    waiting(-360, 2070, z + 18, 168, 10)
    waiting(-820, 2160, z + 52, 168, 6, 0)
    channel([(-570, 1850), (-570, 2300), (-560, 2390)], z)
    channel([(-570, 2320), (-300, 2330), (-180, 2240)], z)
    pipes(-560, 1815, z, 300)
    for x, s, h in ((-660, 1960, 52), (-960, 2030, 52), (-660, 2330, 52), (-960, 2320, 52), (-200, 2050, 18), (-500, 1900, 18), (-500, 2210, 18), (-380, 2350, 0), (-740, 2440, 0), (-130, 2130, 0), (-760, 1830, 0)):
        clutter(x, s, z + h)

    z = ground("drift", 0.08)  # the great engine's pit: rings of armor stepping up, blades around it
    slab(ring(-590, 3150, 395, 16), z + 22, 26, "plate", 0.97)
    slab(ring(-590, 3150, 352, 16), z + 48, 28, "deck", 0.97)
    waiting(-590, 3150, z + 48, 300, 16)
    for i in range(8):
        t = math.tau * (i + 0.5) / 8
        box(-590 + 372 * math.cos(t), 3150 + 372 * FLAT * math.sin(t), z + 22, 34, 66, 74, "metal", -t, 0.55)
        box(-590 + 372 * math.cos(t), 3150 + 372 * FLAT * math.sin(t), z + 60, 36, 40, 7, "lamp", -t)
    stairs(-590, 3362, z + 20, 28, 150)
    stairs(-590, 3388, z, 22, 170)
    channel([(-215, 3110), (-90, 3100)], z)
    channel([(-590, 2918), (-590, 2830)], z)
    pipes(-960, 3050, z, 120, 4)
    pipes(-300, 3300, z, 130, 4)
    for x, s in ((-300, 2880), (-180, 2980), (-170, 3210), (-930, 2990), (-1030, 3250), (-930, 3440), (-740, 3500), (-420, 3350)):
        clutter(x, s, z)

    z = ground("drones", 0.08)
    slab([(2580, 960), (2790, 890), (2990, 930), (3080, 1040), (3060, 1200), (2950, 1310), (2720, 1330), (2570, 1250), (2530, 1120)], z + 30, 34, "deck", 0.98)
    stairs(2800, 1326, z, 30)
    waiting(2800, 1105, z + 30, 172, 6)
    for x, s, h in ((2620, 1000, 30), (2990, 980, 30), (3000, 1230, 30), (2610, 1230, 30), (2530, 1290, 0), (3050, 1290, 0)):
        clutter(x, s, z + h)
    channel([(2560, 1300), (2700, 1375), (2900, 1370)], z)

    z = ground("cell", 0.0)
    slab([(3260, 1530), (3400, 1480), (3530, 1530), (3570, 1630), (3510, 1730), (3380, 1770), (3260, 1720), (3225, 1620)], z + 30, 34, "plate", 0.97)
    waiting(3400, 1630, z + 30, 150, 8)
    for x, s in ((3240, 1500), (3560, 1740)):
        clutter(x, s, z)

    z = ground("staff", 0.08)
    slab([(2480, 1980), (2620, 1900), (2810, 1900), (2850, 1990), (2850, 2280), (2770, 2360), (2560, 2370), (2470, 2260)], z + 62, 66, "deck", 0.98)  # the war room looks down on the rest
    slab([(2900, 2060), (3060, 1990), (3210, 2050), (3270, 2160), (3250, 2290), (3150, 2370), (2960, 2370), (2900, 2290)], z + 22, 26, "deck", 0.98)
    stairs(2640, 2364, z, 62)
    stairs(3080, 2364, z, 22)
    waiting(2640, 2150, z + 62, 168, 6, 0)
    waiting(3080, 2200, z + 22, 164, 14)
    channel([(2875, 1960), (2875, 2380), (2700, 2430)], z)
    pipes(2900, 1945, z, 180)
    for x, s, h in ((2520, 2020, 62), (2800, 1950, 62), (2800, 2310, 62), (2930, 2090, 22), (3220, 2110, 22), (2930, 2340, 22), (3180, 2410, 0), (2500, 2420, 0), (2900, 2400, 0)):
        clutter(x, s, z + h)

    z = ground("guns", 0.08)
    slab([(2990, 2840), (3150, 2780), (3330, 2830), (3420, 2950), (3410, 3110), (3310, 3210), (3120, 3250), (2990, 3190), (2950, 3010)], z + 66, 70, "deck", 0.98)  # the cannon's height
    slab([(2470, 3040), (2600, 2940), (2780, 2930), (2890, 3010), (2890, 3260), (2800, 3370), (2600, 3390), (2480, 3300)], z + 24, 28, "deck", 0.98)
    stairs(3170, 3240, z, 66)
    stairs(2690, 3384, z, 24)
    waiting(2680, 3150, z + 24, 170, 8)
    waiting(3180, 3020, z + 66, 166, 10)
    channel([(2760, 2850), (2925, 2930), (2925, 3300), (2880, 3400)], z)
    channel([(2400, 3150), (2470, 3150)], z)
    for i in range(5):  # shells for the great gun
        drum(2990 + i * 27, 3310 - i * 3, z, 10, 40, "metal")
        drum(2990 + i * 27, 3310 - i * 3, z + 40, 10, 12, "plate", 10, 0.3)
    for x, s, h in ((2520, 3050, 24), (2850, 3060, 24), (2850, 3330, 24), (2520, 3340, 24), (3020, 2880, 66), (3370, 2900, 66), (3370, 3150, 66), (2600, 2890, 0), (3280, 3260, 0)):
        clutter(x, s, z + h)
    group[0] = "none"
    for low, high in ((-1900, -300), (2600, 4200)):
        for _ in range(420):
            drum(luck.uniform(low, high), luck.uniform(-450, 5000), -760, luck.uniform(30, 90), luck.uniform(20, 300), "rock", luck.choice((5, 6, 7)), luck.uniform(0.6, 0.95))
    for x, s, r, z in ((-1150, 700, 280, -340), (-500, 330, 330, -300), (-1250, 1500, 260, -360), (-900, 2700, 170, -380), (-1300, 2800, 200, -340), (-330, 2620, 150, -420), (-1180, 3950, 330, -330), (-480, 4060, 340, -380), (-900, 4600, 330, -420), (-250, 1560, 120, -400),
                       (2750, 260, 330, -320), (3350, 620, 330, -340), (3500, 1130, 250, -360), (2500, 1650, 150, -400), (3560, 2500, 260, -340), (3150, 2480, 160, -390), (2600, 3880, 320, -360), (3300, 3850, 340, -330), (2900, 4550, 340, -410), (3600, 4500, 250, -380)):
        n = luck.randint(8, 12)
        cliffs([(x + r * luck.uniform(0.7, 1.15) * math.cos(math.tau * i / n), s + r * FLAT * luck.uniform(0.7, 1.15) * math.sin(math.tau * i / n)) for i in range(n)], z)
        for _ in range(round(r / 7)):
            t, f = luck.uniform(0, math.tau), luck.random() ** 0.6
            drum(x + r * f * 0.9 * math.cos(t), s + r * f * 0.9 * FLAT * math.sin(t), z - 40, luck.uniform(26, 70), 40 + (1.1 - f) * luck.uniform(40, 260), "rock", luck.choice((4, 5, 6)), luck.uniform(0.25, 0.7))


def abyss() -> None:
    group[0] = "none"
    deep = -760.0
    _, top, _, tall = WHOLE
    y0, y1 = at(0, top - 700, deep).y, at(0, top + tall + 700, deep).y
    solid([Vector((-30, y1, deep / 100)), Vector((30, y1, deep / 100)), Vector((30, y0, deep / 100)), Vector((-30, y0, deep / 100))], [(0, 1, 2, 3)], "rock")
    for _ in range(620):
        x, s = luck.uniform(-300, 2600), luck.uniform(top - 200, top + tall + 500)
        drum(x, s, deep, luck.uniform(30, 90), luck.uniform(20, 300), "rock", luck.choice((5, 6, 7)), luck.uniform(0.6, 0.95))
    # other cliffs, far down in the fog
    for x, s, r, z in ((90, -90, 300, -330), (640, -190, 260, -430), (1180, -160, 330, -360), (1760, -170, 280, -420), (2290, 10, 280, -340), (-80, 1000, 150, -330), (2400, 860, 170, -400), (1150, 1240, 170, -430), (1150, 1640, 210, -350), (-90, 1700, 190, -380), (2390, 1720, 190, -340),
                       (-100, 2780, 240, -400), (2370, 2700, 230, -430), (120, 3200, 170, -330), (2230, 3130, 180, -360), (150, 3900, 280, -400), (2160, 3950, 290, -350), (560, 4560, 330, -420), (1800, 4600, 330, -390), (-60, 4500, 260, -340), (2380, 4480, 240, -430)):
        n = luck.randint(8, 12)
        cliffs([(x + r * luck.uniform(0.7, 1.15) * math.cos(math.tau * i / n), s + r * FLAT * luck.uniform(0.7, 1.15) * math.sin(math.tau * i / n)) for i in range(n)], z)
        for _ in range(round(r / 7)):  # crags, not tables
            t, f = luck.uniform(0, math.tau), luck.random() ** 0.6
            drum(x + r * f * 0.9 * math.cos(t), s + r * f * 0.9 * FLAT * math.sin(t), z - 40, luck.uniform(26, 70), 40 + (1.1 - f) * luck.uniform(40, 260), "rock", luck.choice((4, 5, 6)), luck.uniform(0.25, 0.7))
    for x, s, length in ((960, 1450, 400), (1330, 1050, 500), (20, 1250, 500), (2280, 1200, 400), (380, 2640, 300), (1960, 2620, 300), (700, 3560, 400), (1650, 3560, 400), (330, 4250, 400), (2000, 4200, 400), (880, 1000, 700), (1420, 1500, 600), (850, 1720, 500), (1480, 1720, 500), (60, 2560, 700), (2260, 2560, 700), (300, 3700, 700), (2020, 3680, 700), (640, 60, 400), (1700, 60, 400), (60, 1700, 300), (900, 3560, 500), (1420, 3560, 500), (900, 4480, 500), (1450, 4480, 500)):
        t = luck.uniform(1.2, 1.9)  # light in the ground, winding
        wide = luck.uniform(20, 44)
        while length > 0 and wide > 5:
            step = luck.uniform(40, 90)
            e = (x + step * math.cos(t), s + step * FLAT * math.sin(t))
            bar((x, s, deep + 90), (*e, deep + 90), wide, 60, "violet")
            x, s = e
            t += luck.uniform(-0.8, 0.8)
            wide *= luck.uniform(0.75, 1.1)
            length -= step


def depth(name: str) -> "bpy.types.Material":
    """White up here, black in the deep: how much of the picture the fog leaves (stand.py)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    tree = m.node_tree
    place, split, how, glow = (tree.nodes.new(f"ShaderNode{k}") for k in ("NewGeometry", "SeparateXYZ", "MapRange", "Emission"))
    how.inputs["From Min"].default_value, how.inputs["From Max"].default_value = -5.6, -1.4
    tree.links.new(place.outputs["Position"], split.inputs[0])
    tree.links.new(split.outputs["Z"], how.inputs["Value"])
    tree.links.new(how.outputs[0], glow.inputs[0])
    tree.links.new(glow.outputs[0], tree.nodes["Material Output"].inputs["Surface"])
    return m


def paint(name: str, color: tuple, rough: float, metal: float, glow: float = 0.0) -> "bpy.types.Material":
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    tree = m.node_tree
    b = tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if glow:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = glow
        return m
    # what lies deep is drowned in dark violet
    place = tree.nodes.new("ShaderNodeNewGeometry")
    split = tree.nodes.new("ShaderNodeSeparateXYZ")
    how = tree.nodes.new("ShaderNodeMapRange")
    how.inputs["From Min"].default_value, how.inputs["From Max"].default_value = -1.2, -6.5
    fog = tree.nodes.new("ShaderNodeEmission")
    fog.inputs[0].default_value, fog.inputs[1].default_value = (0.010, 0.005, 0.024, 1), 1.0
    mix = tree.nodes.new("ShaderNodeMixShader")
    out = tree.nodes["Material Output"]
    tree.links.new(place.outputs["Position"], split.inputs[0])
    tree.links.new(split.outputs["Z"], how.inputs["Value"])
    tree.links.new(how.outputs[0], mix.inputs[0])
    tree.links.new(b.outputs[0], mix.inputs[1])
    tree.links.new(fog.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def plain(name: str, color: tuple) -> "bpy.types.Material":
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    glow = m.node_tree.nodes.new("ShaderNodeEmission")
    glow.inputs[0].default_value = (*color, 1)
    m.node_tree.links.new(glow.outputs[0], m.node_tree.nodes["Material Output"].inputs["Surface"])
    return m


def write_walls() -> None:
    row = lambda points: "PackedVector2Array([" + ", ".join(f"Vector2({x:.0f}, {y:.0f})" for x, y in points) + "])"
    out = Path(__file__).resolve().parents[3] / "client/art/base/walls.gd"
    every = [run for name, what in LAND.items() if what[3] for run in runs(name)]
    out.write_text("extends RefCounted\n## Made by tools/art/base/terraces.py: where the painted walls run and where guns can stand on them, most needed first.\n\n"
                   "static var RUNS: Array = [\n" + "".join(f"\t{row(r)},\n" for r in every) + "]\nconst STANDS := [" + ", ".join(f"Vector2({x}, {s})" for x, s, _ in STANDS) + "]\n", encoding="utf-8")


def main() -> None:
    out, frame = sys.argv[1], sys.argv[2]
    wide = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
    kind = sys.argv[4] if len(sys.argv) > 4 else ""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    abyss()
    back()
    mid()
    front()
    wings()
    order = {"west": -1, "east": -1, "back": 0, "mid": 1, "front": 2}
    for (x, s, a), (u, v, b), w in SPANS:
        group[0] = min(LAND[a][2], LAND[b][2], key=order.get)
        bridge([(x, s, LAND[a][0]), (u, v, LAND[b][0])], w, math.hypot(u - x, v - s) > 70 and (a, b) != ("nexus", "yard"))
    group[0] = "front"
    bridge([(1150, 4280, LAND["gate"][0]), (1150, 4900, LAND["gate"][0] - 40)], 116)
    looks = {"rock": ((0.11, 0.115, 0.13), 0.9, 0.0), "deck": ((0.16, 0.18, 0.21), 0.34, 0.5), "plate": ((0.25, 0.28, 0.32), 0.42, 0.6), "metal": ((0.17, 0.19, 0.225), 0.4, 0.7), "dark": ((0.035, 0.04, 0.05), 0.5, 0.4),
             "cyan": ((0.05, 0.75, 1.0), 0.5, 0, 4.0), "lamp": ((0.10, 0.55, 0.75), 0.5, 0, 1.5), "amber": ((1.0, 0.45, 0.08), 0.5, 0, 6.0), "violet": ((0.36, 0.06, 0.95), 0.5, 0, 0.9), "glass": ((0.50, 0.16, 0.95), 0.3, 0, 0.9), "molten": ((1.0, 0.25, 0.03), 0.5, 0, 6.0)}
    owners = {"none": (0, 0, 0), "back": (1, 0, 0), "mid": (0, 1, 0), "front": (0, 0, 1), "west": (1, 1, 0), "east": (1, 1, 0)}
    scene = bpy.context.scene
    for (owner, what), (points, faces) in meshes.items():
        name = owner + what
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points, [], faces)
        mesh.validate()
        body = bpy.data.objects.new(name, mesh)
        body.data.materials.append(depth(name) if kind == "depth" else plain(name, owners[owner]) if kind == "owner" else paint(name, *looks[what]))
        scene.collection.objects.link(body)
        bpy.context.view_layer.objects.active = body
        body.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        body.select_set(False)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = 3.0, math.radians(4), (0.82, 0.90, 1.0)
    sun.rotation_euler = (math.radians(-30), math.radians(-42), 0)
    scene.collection.objects.link(sun)
    sky = bpy.data.worlds.new("sky")
    sky.use_nodes = True
    sky.node_tree.nodes["Background"].inputs[0].default_value = (0.30, 0.38, 0.52, 1)
    sky.node_tree.nodes["Background"].inputs[1].default_value = 0.38
    scene.world = sky
    left, top, w, h = FRAMES[frame]
    cam = bpy.data.objects.new("eye", bpy.data.cameras.new("eye"))
    cam.data.type, cam.data.clip_end = "ORTHO", 1000
    cam.data.sensor_fit, cam.data.ortho_scale = "HORIZONTAL", w / 100
    cam.rotation_euler = (math.radians(90) - math.asin(FLAT), 0, 0)
    cam.location = at(left + w / 2, top + h / 2, 0) + Vector((0, -UP, FLAT)) * 200
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.max_bounces = 26 if "_" not in frame and frame != "plan" else 10, True, 3
    scene.render.threads_mode, scene.render.threads = "FIXED", 3
    scene.render.resolution_x, scene.render.resolution_y = wide, round(wide * h / w)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.5
    if kind:
        scene.cycles.samples, scene.cycles.use_denoising = 6, False
        scene.view_settings.view_transform, scene.view_settings.look, scene.view_settings.exposure = "Raw", "None", 0
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)


if sys.argv[1:] == ["walls"]:
    write_walls()
else:
    import bpy
    from mathutils import Vector

    main()
