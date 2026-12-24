"""The base's terraces as a plain 3D model, seen by the game's own eye, for a painter to work over.
Needs `pip install bpy` (Blender 5.3 was used).

python tools/art/base/terraces.py <out.png> [pixels wide] [depth]    depth: how deep everything lies instead

Everything is placed by where it's seen in the base (plan.gd's coordinates): a point of the plan keeps its
place on the picture whatever height it's given, so a high terrace and a low one both fit the plan. A circle
on the ground is seen 0.6 times as tall as wide; a height shows by 0.8 of itself.
"""

import math
import random
import sys

import bpy
from mathutils import Vector

FLAT, UP = 0.6, 0.8
FRAME = (325, 1690, 1650, 2200)  # what the picture covers: left, top, wide, tall
MIDDLE = 1150
luck = random.Random(7)
meshes: dict[str, tuple[list, list]] = {}

TOWN = [(600, 2572), (952, 2540), (992, 2592), (1308, 2592), (1345, 2532), (1590, 2532), (1760, 2628), (1872, 2700), (1872, 2905), (1905, 2935), (1905, 3080), (1852, 3120), (1848, 3250), (1690, 3405),
        (1290, 3425), (1262, 3456), (1038, 3456), (1010, 3420), (800, 3428), (610, 3392), (446, 3240), (446, 3130), (408, 3090), (400, 2880), (440, 2840), (470, 2690)]
LEDGES = [([(395, 3300), (560, 3400), (700, 3462), (690, 3530), (560, 3520), (420, 3440), (380, 3370)], -105.0), ([(1700, 3440), (1860, 3300), (1935, 3310), (1940, 3420), (1830, 3520), (1700, 3530)], -70.0)]
HIGH = 78.0  # the Nexus's terrace over the town
NEXUS = [(905, 1990), (1010, 1915), (1290, 1915), (1395, 1990), (1442, 2110), (1442, 2250), (1390, 2355), (1285, 2440), (1015, 2440), (910, 2355), (858, 2250), (858, 2110)]


def at(x: float, s: float, z: float) -> Vector:
    return Vector(((x - MIDDLE) / 100, (-s - UP * z) / FLAT / 100, z / 100))


def solid(points: list, faces: list, what: str) -> None:
    p, f = meshes.setdefault(what, ([], []))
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


def wall(points: list, z: float) -> None:
    for (a, b), (c, d) in zip(points, points[1:]):
        bar((a, b, z), (c, d, z), 26, 54, "metal")
        bar((a, b, z), (c, d, z), 36, 9, "plate", 54)
        bar((a, b, z), (c, d, z), 38, 14, "dark")
        long = math.hypot(c - a, (d - b) / FLAT)
        n = max(1, round(long / 74))
        for i in range(n + 1):
            t = i / n
            x, s = a + (c - a) * t, b + (d - b) * t
            turn = math.atan2(-(d - b) / FLAT, c - a)
            box(x, s, z, 20, 50, 74, "plate", turn, 0.86)
            if i < n and i % 2 == 0:
                box(a + (c - a) * (t + 0.5 / n), b + (d - b) * (t + 0.5 / n), z + 22, 5, 41, 20, "cyan", turn)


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


def town() -> None:
    cliffs(TOWN, 0)
    slab(TOWN, 0, 40, "deck", 0.985)
    # the ground rises to the back: two shelves with the street sunk between them and the front
    back = 60.0
    left, right = [(510, 2690), (620, 2596), (940, 2576), (985, 2625), (985, 2905), (440, 2905), (478, 2850)], [(1315, 2625), (1360, 2566), (1580, 2566), (1735, 2650), (1838, 2715), (1838, 2905), (1315, 2905)]
    mid = [(985, 2700), (1315, 2700), (1315, 2925), (985, 2925)]
    for s in (left, right):
        slab(s, back, back + 4, "deck", 0.99)
    slab(mid, back, back + 4, "deck", 0.99)
    for i in range(8):  # stairs from the bridge's foot up to the middle shelf
        box(1150, 2672 + i * 3.4, 0, 300, 14, back * (i + 1) / 9, "plate")
    front = 16.0
    slab([(505, 3085), (1795, 3085), (1795, 3225), (1625, 3360), (675, 3360), (505, 3225)], front, front + 4, "deck", 0.99)
    lot(cut(730, 2790, 186, 172, 60), 730, 2790, back, 16, True)
    lot(ring(1150, 2810, 178, 8), 1150, 2810, back, 16, True)
    lot(ring(1570, 2790, 184, 12), 1570, 2790, back, 16, True)
    lot(cut(730, 3190, 188, 166, 40), 730, 3190, front, 14, False)
    lot(ring(1150, 3220, 184, 6, 0), 1150, 3220, front, 14, False)
    lot(ring(1570, 3190, 182, 8), 1570, 3190, front, 14, False)
    channel([(480, 2998), (1090, 2998)], 0)
    channel([(1210, 2998), (1820, 2998)], 0)
    drum(1150, 2998, 0, 62, 5, "plate", 12)
    drum(1150, 2998, 5, 46, 3, "cyan", 24)
    drum(1150, 2998, 5, 41, 5, "metal", 24)
    for x in (560, 900, 1400, 1740):  # pipes from the shelf over the street's edge
        bar((x, 2905, back), (x, 2950, 0), 12, 12, "metal")
    for x in range(480, 1830, 58):  # the shelf's own face
        if not any(abs(x - m) < 78 for m in (730, 1150, 1570)):
            box(x, 2934, 0, 12, 20, back + 5, "metal")
    spots = [(505, 2820), (505, 2870), (940, 2650), (945, 2880), (1360, 2880), (1360, 2650), (1800, 2800), (1800, 2870)]
    for x, s in spots:
        clutter(x, s, back)
    for x, s in [(560, 3050), (900, 3052), (985, 2955), (1330, 3052), (1700, 3052), (1650, 2955), (452, 2990), (1850, 3010), (880, 2955), (1420, 2952)]:
        clutter(x, s, 0)
    for x, s in [(545, 3130), (560, 3240), (640, 3325), (935, 3110), (945, 3330), (1365, 3110), (1355, 3330), (1660, 3325), (1755, 3240), (1765, 3130)]:
        clutter(x, s, front)
    for _ in range(90):  # plates of the deck, none like the other
        x, s = luck.uniform(470, 1830), luck.uniform(2950, 3052)
        box(x, s, 0, luck.uniform(30, 110), luck.uniform(24, 60), luck.uniform(1, 4), luck.choice(("deck", "deck", "plate")))
    wall([TOWN[2], TOWN[1], TOWN[0], *TOWN[:16:-1], (1075, 3456)], 0)
    wall([*TOWN[3:16], (1225, 3456)], 0)
    for shape, z in LEDGES:  # machines hang on the cliff below the wall
        cliffs(shape, z)
        slab(shape, z, 24, "plate", 0.98)
        mx, ms = sum(a for a, _ in shape) / len(shape), sum(b for _, b in shape) / len(shape)
        for k in range(3):
            drum(mx + k * 52 - 60, ms + k * (12 if mx < 1150 else -14), z, 22, 74, "metal")
            drum(mx + k * 52 - 60, ms + k * (12 if mx < 1150 else -14), z + 74, 15, 10, "plate")
        clutter(mx, ms + 38, z)
        bar((mx, ms, z + 20), (mx + (70 if mx < 1150 else -70), ms - 130, 0), 14, 14, "metal")
    for x, s in ((452, 3233), (1848, 3233), (600, 2574), (1760, 2628)):
        bastion(x, s, 0)
    for e in (-1, 1):  # posts of the two ways in
        box(1150 + e * 78, 3452, 0, 34, 46, 118, "metal", 0, 0.7)
        box(1150 + e * 78, 3462, 30, 5, 48, 60, "cyan")
        box(1150 + e * 84, 2592, 0, 34, 46, 100, "metal", 0, 0.7)


def nexus() -> None:
    cliffs(NEXUS, HIGH)
    slab(NEXUS, HIGH, 60, "deck", 0.97)
    for (a, b), (c, d) in zip(NEXUS, NEXUS[1:] + NEXUS[:1]):
        if not (abs((a + c) / 2 - 1150) < 30 or abs((b + d) / 2 - 2180) < 30):
            bar((a, b, HIGH), (c, d, HIGH), 16, 20, "metal")
    for x, s in NEXUS:  # blades that lean in around the terrace
        turn = math.atan2(-(s - 2180) / FLAT, x - 1150)
        box(x, s, HIGH - 40, 56, 22, 64, "metal", turn, 0.95)
        box(x, s, HIGH + 24, 40, 16, 62, "plate", turn, 0.35)
        box(x, s, HIGH - 20, 58, 5, 60, "cyan", turn)
    slab(ring(1150, 2190, 248, 16), HIGH + 12, 16, "plate", 0.97)
    slab(ring(1150, 2188, 232, 32), HIGH + 14, 6, "cyan")
    slab(ring(1150, 2188, 226, 32), HIGH + 24, 14, "plate", 0.98)
    slab(ring(1150, 2186, 206, 32), HIGH + 25, 4, "dark")
    slab(ring(1150, 2186, 196, 16), HIGH + 27, 4, "deck")
    for i in range(16):
        t = math.tau * (i + 0.5) / 16
        bar((1150 + 150 * math.cos(t), 2186 + 150 * FLAT * math.sin(t), HIGH + 27), (1150 + 196 * math.cos(t), 2186 + 196 * FLAT * math.sin(t), HIGH + 27), 8, 5, "metal")
    for i in range(5):
        box(1150, 2338 + i * 7, HIGH, 100, 14, 24 * (1 - (i + 1) / 6), "plate")
    channel([(1150, 2372), (1150, 2436)], HIGH)
    for x, s in ((930, 2310), (1370, 2310), (925, 2060), (1375, 2060), (1010, 2395), (1290, 2395)):
        clutter(x, s, HIGH)


def abyss() -> None:
    deep = -760.0
    y0, y1 = at(0, 1400, deep).y, at(0, 4300, deep).y
    solid([Vector((-20, y1, deep / 100)), Vector((20, y1, deep / 100)), Vector((20, y0, deep / 100)), Vector((-20, y0, deep / 100))], [(0, 1, 2, 3)], "rock")
    for _ in range(260):
        x, s = luck.uniform(250, 2050), luck.uniform(1500, 4100)
        drum(x, s, deep, luck.uniform(30, 90), luck.uniform(20, 260), "rock", luck.choice((5, 6, 7)), luck.uniform(0.6, 0.95))
    for line in ([(350, 1700), (460, 1900), (420, 2100), (560, 2300), (520, 2440)], [(1960, 2500), (1930, 2800), (1960, 3100), (1900, 3400), (1960, 3700)], [(520, 3900), (700, 3700), (900, 3760), (1080, 3680)], [(1560, 1700), (1640, 1960), (1590, 2200), (1700, 2420)]):
        for a, b in zip(line, line[1:]):
            bar((*a, deep + 40), (*b, deep + 40), luck.uniform(8, 20), 30, "violet")


def depth(name: str) -> bpy.types.Material:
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


def paint(name: str, color: tuple, rough: float, metal: float, glow: float = 0.0) -> bpy.types.Material:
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


def main() -> None:
    out, wide = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 1024
    deep = "depth" in sys.argv
    bpy.ops.wm.read_factory_settings(use_empty=True)
    abyss()
    nexus()
    town()
    bridge([(1150, 1500, HIGH + 20), (1150, 1950, HIGH)], 104)
    bridge([(1150, 2436, HIGH), (1150, 2600, 0)], 116, False)
    bridge([(1150, 3448, 0), (1150, 4100, 0)], 112)
    bridge([(560, 2180, HIGH - 60), (866, 2180, HIGH)], 96)
    bridge([(1434, 2180, HIGH), (1740, 2180, HIGH - 60)], 96)
    looks = {"rock": ((0.11, 0.115, 0.13), 0.9, 0.0), "deck": ((0.16, 0.18, 0.21), 0.34, 0.5), "plate": ((0.25, 0.28, 0.32), 0.42, 0.6), "metal": ((0.17, 0.19, 0.225), 0.4, 0.7), "dark": ((0.035, 0.04, 0.05), 0.5, 0.4),
             "cyan": ((0.05, 0.75, 1.0), 0.5, 0, 7.0), "amber": ((1.0, 0.45, 0.08), 0.5, 0, 6.0), "violet": ((0.36, 0.06, 0.95), 0.5, 0, 0.5)}
    scene = bpy.context.scene
    for what, (points, faces) in meshes.items():
        mesh = bpy.data.meshes.new(what)
        mesh.from_pydata(points, [], faces)
        mesh.validate()
        body = bpy.data.objects.new(what, mesh)
        body.data.materials.append(depth(what) if deep else paint(what, *looks[what]))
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
    left, top, w, h = FRAME
    cam = bpy.data.objects.new("eye", bpy.data.cameras.new("eye"))
    cam.data.type, cam.data.clip_end = "ORTHO", 1000
    cam.data.sensor_fit, cam.data.ortho_scale = "HORIZONTAL", w / 100
    cam.rotation_euler = (math.radians(90) - math.asin(FLAT), 0, 0)
    cam.location = at(left + w / 2, top + h / 2, 0) + Vector((0, -UP, FLAT)) * 200
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.max_bounces = 26, True, 3
    scene.render.threads_mode, scene.render.threads = "FIXED", 3
    scene.render.resolution_x, scene.render.resolution_y = wide, round(wide * h / w)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.5
    if deep:
        scene.cycles.samples, scene.cycles.use_denoising = 6, False
        scene.view_settings.view_transform, scene.view_settings.look, scene.view_settings.exposure = "Raw", "None", 0
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)


main()
