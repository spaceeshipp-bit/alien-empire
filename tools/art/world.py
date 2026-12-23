"""The sector map's sprites (D-048): colonies that grow with their level, what the
Chorus and the stone leave out there, and the icons for orders. Same rules as
sprites.py, which writes these files: 100 units is a tile, everything that belongs
to a side is drawn in cyan, and the game turns it amber or green."""
from __future__ import annotations

import math

import sprites as s
from sprites import HIVE, INK, METAL_2, YOU, _turn, circle, ellipse, f, hexagon, path, poly, prism, shard

PLATE = "#3a4a63"
PLATE_TOP = "#53667f"
PLATE_EDGE = "#8ea3b8"
WALL_SIDE = "#6f83a0"
GLASS = "#ff9be8"

DEFS = f"""
<radialGradient id="cityGlow"><stop offset="0" stop-color="{YOU}" stop-opacity="0.5"/><stop offset="0.6" stop-color="{YOU}" stop-opacity="0.16"/><stop offset="1" stop-color="{YOU}" stop-opacity="0"/></radialGradient>
<radialGradient id="roof" cx="38%" cy="28%" r="80%"><stop offset="0" stop-color="#ffffff"/><stop offset="0.5" stop-color="#cfdcec"/><stop offset="1" stop-color="#8296b3"/></radialGradient>
<radialGradient id="riftDeep"><stop offset="0" stop-color="#050210"/><stop offset="0.7" stop-color="#1c0838"/><stop offset="1" stop-color="#3a1273"/></radialGradient>
<radialGradient id="riftGlow"><stop offset="0" stop-color="{HIVE}" stop-opacity="0.75"/><stop offset="0.55" stop-color="#8a3df0" stop-opacity="0.35"/><stop offset="1" stop-color="#8a3df0" stop-opacity="0"/></radialGradient>
<radialGradient id="energyGlow"><stop offset="0" stop-color="#ffffff"/><stop offset="0.3" stop-color="#9dc8ff" stop-opacity="0.9"/><stop offset="1" stop-color="#4aa8ff" stop-opacity="0"/></radialGradient>
<radialGradient id="glassGlow"><stop offset="0" stop-color="{GLASS}" stop-opacity="0.6"/><stop offset="1" stop-color="{GLASS}" stop-opacity="0"/></radialGradient>
"""


# --- Colonies ---------------------------------------------------------------------------------

def plate(x, y, r, rot=30.0, trim=True) -> str:
    """A hexagonal deck, seen from above with a little of its near side."""
    flat = [(px, y + (py - y) * 0.86) for px, py in hexagon(x, y, r, rot)]
    g = [poly([(px, py + 7) for px, py in flat], fill="#1a2438", stroke=INK, sw=2.2), poly(flat, fill=PLATE, stroke=INK, sw=2.2),
         poly([(x + (px - x) * 0.87, y + (py - y) * 0.87) for px, py in flat], fill=PLATE_TOP, stroke=PLATE_EDGE, sw=1.0)]
    if trim:
        g.append(path(f"M{f(x - r * 0.4)} {f(y + r * 0.66)} L{f(x + r * 0.4)} {f(y + r * 0.66)}", stroke=YOU, sw=2.2))
    return "".join(g)


def block(x, y, w, d, high, lit=2, roof="url(#roof)") -> str:
    """A building: its roof and its near wall, with lit windows. (x, y) is the middle of its foot."""
    top = y - high
    g = [ellipse(x + 4, y + 2, w * 0.62, d * 0.5, fill="url(#shadow)"),
         path(f"M{f(x - w / 2)} {f(top)} L{f(x - w / 2)} {f(y)} L{f(x + w / 2)} {f(y)} L{f(x + w / 2)} {f(top)} Z", fill=WALL_SIDE, stroke=INK, sw=1.8)]
    cut = min(w, d) * 0.22
    x0, x1, y0, y1 = x - w / 2, x + w / 2, top - d, top
    g.append(poly([(x0 + cut, y0), (x1 - cut, y0), (x1, y0 + cut), (x1, y1), (x0, y1), (x0, y0 + cut)], fill=roof, stroke=INK, sw=1.8))
    g.append(path(f"M{f(x0 + w * 0.22)} {f(y0 + d * 0.5)} L{f(x1 - w * 0.22)} {f(y0 + d * 0.5)}", stroke="#6f83a0", sw=1.4))
    for i in range(lit):
        at = x0 + w * (i + 0.5) / lit
        g.append(path(f"M{f(at - w * 0.12)} {f(y - high * 0.45)} L{f(at + w * 0.12)} {f(y - high * 0.45)}", stroke=YOU, sw=2.4))
    return "".join(g)


def nexus(x, y, r) -> str:
    """The Command Nexus: a crown of plates around a reactor."""
    g = [ellipse(x + 3, y + r * 0.45, r * 1.25, r * 0.85, fill="url(#shadow)")]
    ring = hexagon(x, y, r, 30)
    low = [(px, y + (py - y) * 0.9 + r * 0.34) for px, py in ring]
    g.append(poly(low, fill="#5b6f8c", stroke=INK, sw=2.2))
    g.append(poly([(px, y + (py - y) * 0.9) for px, py in ring], fill="#9fb2cb", stroke=INK, sw=2.2))
    for i in range(6):  # panels, lit from the upper left
        a, b = math.radians(60 * i + 36), math.radians(60 * i + 84)
        pts = [(x + math.cos(t) * q, y + math.sin(t) * q * 0.9) for t, q in ((a, r * 0.94), (b, r * 0.94), (b - 0.08, r * 0.6), (a + 0.08, r * 0.6))]
        g.append(poly(pts, fill=("#dfe9f5", "#b9c9dd", "#e9f1fb", "#ffffff", "#f4f9ff", "#d5e1ef")[i], stroke="#3b5074", sw=1.0))
    g.append(circle(x, y, r * 0.52, fill="#123250", stroke=YOU, sw=max(1.6, r * 0.07)))
    g.append(circle(x, y, r * 0.8, fill="url(#coreGlow)", op=0.75) + circle(x, y, r * 0.2, fill="#ffffff"))
    return "".join(g)


def turret(x, y, size=1.0, aim=-90.0) -> str:
    """A tower on its stub, far enough away to be only a shape."""
    g = [ellipse(x + 2, y + 5 * size, 11 * size, 7 * size, fill="url(#shadow)"), poly(hexagon(x, y, 9 * size, 30), fill="#24344f", stroke=YOU, sw=1.6)]
    g.append(poly(_turn([(5 * size, -2.6 * size), (16 * size, -1.9 * size), (16 * size, 1.9 * size), (5 * size, 2.6 * size)], x, y, aim), fill="#dbe7f5", stroke=INK, sw=1.2))
    g.append(circle(x, y, 5.6 * size, fill="url(#roof)", stroke=INK, sw=1.4) + circle(x, y, 2 * size, fill=YOU))
    return "".join(g)


def link(x0, y0, x1, y1) -> str:
    d = f"M{f(x0)} {f(y0)} L{f(x1)} {f(y1)}"
    return path(d, stroke=INK, sw=9) + path(d, stroke="#5d7391", sw=6) + path(d, stroke=YOU, sw=1.8)


def reactor(x, y, r) -> str:
    g = [circle(x, y, r, fill="#24344f", stroke=INK, sw=1.8)]
    g += [poly(_turn([(-r * 0.3, -r * 1.2), (r * 0.3, -r * 1.2), (r * 0.22, -r * 0.66), (-r * 0.22, -r * 0.66)], x, y, a), fill="#dbe7f5", stroke=INK, sw=1.2) for a in (45, 135, 225, 315)]
    return "".join(g) + circle(x, y, r * 1.1, fill="url(#coreGlow)") + circle(x, y, r * 0.3, fill="#ffffff")


def drill(x, y) -> str:
    legs = f"M{f(x - 13)} {f(y + 3)} L{f(x)} {f(y - 15)} L{f(x + 13)} {f(y + 3)}"
    return (ellipse(x, y, 11, 9, fill="#0b111d", stroke=METAL_2, sw=2.2) + path(legs, stroke=INK, sw=5) + path(legs, stroke="#dbe7f5", sw=2.8)
            + path(f"M{f(x)} {f(y - 14)} L{f(x)} {f(y + 2)}", stroke=YOU, sw=2.4))


def rampart(r, gate=26.0) -> tuple[str, str]:
    """A wall around the colony, open toward the bottom: what stands behind the houses, and before them."""
    corners = [(r * math.cos(math.radians(a)), r * 0.86 * math.sin(math.radians(a))) for a in (90, 150, 210, 270, 330, 390, 450)]
    behind, before = [], []
    for i in range(6):
        a, b = corners[i], corners[i + 1]
        if i == 0:
            a = (-gate * 0.6, a[1] - gate * 0.3)
        if i == 5:
            b = (gate * 0.6, b[1] - gate * 0.3)
        d = f"M{f(a[0])} {f(a[1])} L{f(b[0])} {f(b[1])}"
        bit = path(f"M{f(a[0])} {f(a[1] + 5)} L{f(b[0])} {f(b[1] + 5)}", stroke=INK, sw=9) + path(d, stroke=INK, sw=9) + path(d, stroke="#b9c9dd", sw=6) + path(d, stroke=YOU, sw=1.6)
        (behind if i in (2, 3) else before).append(bit)
    return "".join(behind), "".join(before)


def colony(tier: int) -> str:
    """A colony from above, tier 1 to 4: an outpost, a settlement, a walled town, a citadel."""
    far = (0, 62, 80, 96, 106)[tier]
    g = [ellipse(0, 6, far, far * 0.86, fill="url(#cityGlow)"), ellipse(3, 14, far * 0.92, far * 0.74, fill="url(#shadow)")]
    if tier == 1:
        g += [plate(0, 0, 40), block(-22, 6, 17, 13, 9, 1), block(23, 8, 16, 12, 8, 1), nexus(0, -8, 16), turret(0, 26, 0.8, 90)]
        return "".join(g)
    if tier == 2:
        g += [link(0, 0, -44, 18), link(0, 0, 44, 18), link(0, 0, 0, -44), plate(0, -46, 25), plate(-46, 20, 26), plate(46, 20, 26), plate(0, 4, 42)]
        g += [reactor(0, -48, 11), block(-53, 24, 17, 13, 11, 1), block(-36, 27, 14, 11, 7, 1), drill(46, 20), block(-24, 14, 15, 12, 9, 1), block(25, 16, 15, 12, 8, 1)]
        g += [nexus(0, -4, 20), turret(-22, 48, 0.9, 110), turret(22, 48, 0.9, 70)]
        return "".join(g)
    r = 84 if tier == 3 else 98
    behind, before = rampart(r)
    g += [poly([(px, py * 0.86) for px, py in hexagon(0, 0, r, 30)], fill="#26344b", stroke=INK, sw=2), behind]
    ring = 50 if tier == 3 else 57
    spots = [(ring * math.cos(math.radians(a)), ring * 0.84 * math.sin(math.radians(a))) for a in (270, 210, 330, 150, 30, 90)]
    g += [link(0, 0, x, y) for x, y in spots]
    size = 23 if tier == 3 else 27
    houses = [lambda x, y: reactor(x, y - 1, size * 0.45), lambda x, y: block(x - 7, y + 6, 15, 13, 13, 1) + block(x + 9, y + 9, 13, 11, 9, 1), lambda x, y: drill(x, y + 1),
              lambda x, y: block(x, y + 9, 28, 17, 10, 3), lambda x, y: block(x - 8, y + 8, 14, 12, 18, 1) + block(x + 8, y + 9, 13, 12, 9, 1), lambda x, y: turret(x, y, 1.0, 90)]
    for (x, y), house in zip(spots, houses):
        g.append(plate(x, y, size, trim=False) + house(x, y))
    g.append(plate(0, 0, 33 if tier == 3 else 38))
    if tier == 4:  # spires at the citadel's heart
        for x in (-24, 24):
            g.append(block(x, 6, 11, 9, 34, 1) + circle(x, -36, 5, fill="url(#coreGlow)"))
    g += [nexus(0, -5, 22 if tier == 3 else 25), before]
    corners = [(r * math.cos(math.radians(a)), r * 0.86 * math.sin(math.radians(a)), a) for a in (210, 330, 150, 30)] + ([(0, -r * 0.86, 270)] if tier == 4 else [])
    g += [turret(x, y, 1.05 if tier == 4 else 0.95, a) for x, y, a in corners]
    g += [turret(-17, r * 0.8, 0.85, 90), turret(17, r * 0.8, 0.85, 90)]
    return "".join(g)


def camp() -> str:
    """An army's camp: shelters around a beacon, inside a ring of light posts."""
    g = [ellipse(0, 4, 48, 40, fill="url(#cityGlow)"), ellipse(0, 8, 40, 30, fill="url(#shadow)")]
    g.append(plate(0, 7, 44, trim=False))
    posts = [(36 * math.cos(math.radians(a)), 6 + 27 * math.sin(math.radians(a))) for a in range(0, 360, 45)]
    g.append(poly(posts, stroke=YOU, sw=1.2, op=0.6))
    for x, y, k in ((-17, -4, 1.0), (17, -3, 1.0), (0, 18, 1.12)):  # domed shelters
        g.append(ellipse(x + 2, y + 6 * k, 15 * k, 8 * k, fill="url(#shadow)"))
        g.append(path(f"M{f(x - 13 * k)} {f(y + 6 * k)} Q{f(x - 12 * k)} {f(y - 12 * k)} {f(x)} {f(y - 12 * k)} Q{f(x + 12 * k)} {f(y - 12 * k)} {f(x + 13 * k)} {f(y + 6 * k)} Z", fill="url(#roof)", stroke=INK, sw=1.8))
        g.append(poly([(x - 4 * k, y + 5.4 * k), (x - 3 * k, y - 3 * k), (x + 3 * k, y - 3 * k), (x + 4 * k, y + 5.4 * k)], fill="#123250", stroke=YOU, sw=1.4))
    g.append(path("M0 2 L0 -34", stroke=INK, sw=4) + path("M0 2 L0 -34", stroke="#dbe7f5", sw=2) + path("M1 -34 L20 -28 L1 -21 Z", fill=YOU, stroke=INK, sw=1.2))
    g += [circle(x, y, 3.4, fill="#24344f", stroke=INK, sw=1) + circle(x, y, 1.7, fill=YOU) for x, y in posts]
    return "".join(g)


# --- What was there before you --------------------------------------------------------------------

def nest(big=False) -> str:
    """A Chorus nest: crystal grown around a furnace, in a ring of its own sound."""
    k = 1.0 if big else 0.8
    g = [ellipse(0, 10, 62 * k, 44 * k, fill="url(#riftGlow)"), ellipse(0, 14, 50 * k, 32 * k, fill="url(#shadow)")]
    g += [ellipse(0, 14, rx * k, ry * k, stroke=HIVE, sw=1.4, op=op) for rx, ry, op in ((56, 33, 0.35), (47, 27, 0.65))]
    back = [(-27, 8, 15, 40, -20, 2), (27, 8, 15, 38, 20, 2), (-14, 6, 15, 54, -9, 1), (15, 6, 15, 52, 9, 1)]
    if big:
        back = [(-38, 12, 13, 36, -30, 2), (38, 12, 13, 34, 30, 2)] + back + [(0, 4, 18, 72, 0, 0)]
    g += [prism(x * k, y * k, w * k, h * k, deg, dark) for x, y, w, h, deg, dark in back]
    g.append(circle(0, 4 * k, 26 * k, fill="url(#forge)", op=0.9) + s.core_light(0, 4 * k, 8 * k))
    front = [(-30, 26, 14, 30, -34, 1), (30, 26, 14, 30, 34, 1), (-14, 32, 13, 24, -14, 0), (14, 32, 13, 23, 15, 0), (0, 35, 11, 17, 0, 1)]
    g += [prism(x * k, y * k, w * k, h * k, deg, dark) for x, y, w, h, deg, dark in front]
    return "".join(g)


def rock(x, y, r, tone="#46536c", seed=0) -> str:
    pts = [(x + r * (0.82 + 0.2 * math.sin(i * 2.3 + seed)) * math.cos(math.radians(i * 51.4)), y + r * 0.78 * (0.85 + 0.2 * math.cos(i * 1.7 + seed)) * math.sin(math.radians(i * 51.4))) for i in range(7)]
    top = [(x + (px - x) * 0.66 - r * 0.08, y + (py - y) * 0.6 - r * 0.2) for px, py in pts]
    return poly(pts, fill=tone, stroke=INK, sw=2) + poly(top, fill="#7e8ea8", op=0.55)


def deposit(kind: str) -> str:
    """Something to gather, told apart by shape first: ingots of alloy, orbs of energy, shards of glass."""
    g = [ellipse(0, 10, 44, 28, fill="url(#shadow)"), rock(-22, 12, 17, seed=1), rock(22, 13, 16, "#3d4a62", 2), rock(1, -4, 20, "#4d5b75", 3), rock(3, 22, 13, "#3d4a62", 4)]
    if kind == "alloy":
        for x, y, deg in ((-15, 5, -14), (15, 6, 12), (0, -13, 4), (0, 17, -3)):
            top = _turn([(-13, -5), (9, -5), (13, 2), (-9, 2)], x, y, deg)
            side = _turn([(-9, 2), (13, 2), (13, 8), (-9, 8)], x, y, deg)
            end = _turn([(-13, -5), (-9, 2), (-9, 8), (-13, 1)], x, y, deg)
            g.append(poly(side, fill="#93a6bf", stroke=INK, sw=1.6) + poly(end, fill="#61748f", stroke=INK, sw=1.6) + poly(top, fill="#f4f9ff", stroke=INK, sw=1.6))
    elif kind == "energy":
        for x, y, r in ((-15, 5, 9), (15, 6, 9), (0, -11, 12)):
            g.append(circle(x, y, r * 2.1, fill="url(#energyGlow)", op=0.8) + circle(x, y, r, fill="#2d6bd8", stroke="#d6e8ff", sw=1.8))
            g.append(path(f"M{f(x + r * 0.2)} {f(y - r * 0.7)} L{f(x - r * 0.4)} {f(y + r * 0.1)} L{f(x + r * 0.3)} {f(y + r * 0.05)} L{f(x - r * 0.2)} {f(y + r * 0.75)}", stroke="#ffffff", sw=2.2))
    else:
        g.append(ellipse(0, 2, 44, 34, fill="url(#glassGlow)"))
        for x, y, w, h, deg in ((-15, 12, 11, 30, -20), (15, 12, 11, 28, 20), (0, 10, 14, 42, 0), (-5, 20, 9, 18, -12), (9, 21, 9, 16, 14)):
            p = _turn([(-w / 2, 0), (-w / 2, -h * 0.7), (0, -h), (w / 2, -h * 0.66), (w / 2, 0)], x, y, deg)
            g.append(poly(p, fill="#c04fb8", stroke=INK, sw=1.6) + poly([p[0], p[1], p[2], (x, y)], fill="#ffe3f8"))
    return "".join(g)


def rift() -> str:
    """The rift: a tear in the stone the Chorus comes through. It opens a lane battle."""
    g = [ellipse(0, 0, 92, 78, fill="url(#riftGlow)")]
    edge = [(0, -70), (9, -46), (24, -34), (19, -16), (33, 0), (22, 16), (26, 34), (11, 46), (3, 70), (-10, 48), (-23, 36), (-18, 14), (-32, -2), (-20, -18), (-23, -38), (-8, -48)]
    g.append(poly([(x * 1.32, y * 1.1) for x, y in edge], fill="#2b1650", stroke=HIVE, sw=1.4))
    g.append(poly(edge, fill="url(#riftDeep)", stroke=HIVE, sw=7, op=0.5) + poly(edge, fill="url(#riftDeep)", stroke="#ffd2f6", sw=2))
    g += [path(d, stroke="#c79bff", sw=1.6, op=op) for d, op in (("M-9 -30 Q8 -10 -4 8 Q-14 24 4 40", 0.7), ("M8 -26 Q-6 -6 9 12 Q16 24 2 36", 0.45))]
    g.append(circle(0, 2, 20, fill="url(#coreLight)") + circle(0, 2, 5, fill="#fffbe0"))
    for x, y, h, w, deg in ((-52, -30, 26, 12, -30), (54, -24, 24, 11, 34), (-56, 30, 22, 11, -110), (52, 36, 25, 11, 120), (-30, -62, 16, 8, -12), (34, 62, 17, 8, 160)):
        g.append(shard(x, y, h, w, deg))
    return "".join(g)


def drone() -> str:
    """A scout drone, seen from above and facing up: small, quick, all lens."""
    g = [ellipse(4, 8, 24, 20, fill="url(#shadow)")]
    g += [path(f"M0 0 L{x} {y}", stroke=INK, sw=6) + path(f"M0 0 L{x} {y}", stroke=METAL_2, sw=3) + circle(x, y, 8, fill="#24344f", stroke=YOU, sw=1.6) for x, y in ((-19, -14), (19, -14), (-19, 16), (19, 16))]
    g.append(poly([(0, -24), (11, -8), (9, 13), (0, 19), (-9, 13), (-11, -8)], fill="url(#metal)", stroke=INK, sw=2))
    g.append(circle(0, -4, 7, fill="#123250", stroke=YOU, sw=2) + circle(0, -4, 2.8, fill="#ffffff"))
    return "".join(g)


# --- Icons, 32 across: white, tinted by the game -----------------------------------------------------

SHIELD = "M0 -13 L11 -8 L10 3 Q6 10 0 13 Q-6 10 -10 3 L-11 -8 Z"


def icon(kind: str) -> str:
    w = "#ffffff"

    def line(d, sw=2.6):
        return path(d, stroke=w, sw=sw)

    star = [(13 * (1 if i % 2 == 0 else 0.6) * math.cos(math.radians(i * 45 - 90)), 13 * (1 if i % 2 == 0 else 0.6) * math.sin(math.radians(i * 45 - 90))) for i in range(8)]
    return {
        "attack": line("M-10 -11 L7 6 M10 -11 L-7 6") + line("M-11 5 L-5 11 M11 5 L5 11") + line("M-8 8 L-12 12 M8 8 L12 12", 3.4),
        # Two ways that meet: one runs on, the other cuts it off
        "ambush": line("M-13 -10 L-5 -10 M-1 -10 L13 -10", 3.4) + line("M-10 11 L3 -3 M-5 -4 L4 -4 L4 5"),
        "scout": line("M-13 0 Q0 -14 13 0 Q0 14 -13 0 Z") + circle(0, 0, 4.2, fill=w),
        "gather": line("M-11 -5 Q0 -14 11 -5") + line("M0 -9 L0 12", 3.4) + line("M-6 12 L6 12"),
        "camp": line("M-13 11 L0 -11 L13 11 Z") + line("M-4 11 L0 3 L4 11"),
        "reinforce": line(SHIELD) + line("M0 -6 L0 6 M-6 0 L6 0"),
        "return": line("M-12 -2 L-3 -11 L-3 -5 Q12 -5 12 10 Q8 2 -3 2 L-3 7 Z"),
        "home": line("M-12 0 L0 -11 L12 0") + line("M-8 -2 L-8 11 L8 11 L8 -2") + line("M0 11 L0 4"),
        "base": poly(hexagon(0, 0, 12.5, 30), stroke=w, sw=2.6) + circle(0, 0, 4.4, fill=w),
        "march": line("M-10 -9 L-1 0 L-10 9 M1 -9 L10 0 L1 9", 3.2),
        "clock": circle(0, 0, 11.5, stroke=w, sw=2.6) + line("M0 -6.5 L0 0 L5 3"),
        "rift": line("M1 -13 L6 -4 L3 0 L7 6 L0 13 L-5 5 L-3 0 L-7 -5 Z") + circle(0, 0, 2.2, fill=w),
        # Whose something is, by shape as well as color: a hexagon, a shield, a jagged star, a shard.
        "yours": poly(hexagon(0, 0, 12, 30), fill=w),
        "guild": path(SHIELD, fill=w),
        "rival": poly(star, fill=w),
        "chorus": poly([(0, -13), (8, -2), (3, 13), (-7, 3)], fill=w),
        "danger": poly([(0, -13), (13, 10), (-13, 10)], fill=w) + path("M0 -5 L0 2", stroke=INK, sw=3) + circle(0, 6.2, 1.7, fill=INK),
    }[kind]


ICONS = ("attack", "ambush", "scout", "gather", "camp", "reinforce", "return", "home", "base", "march", "clock", "rift", "yours", "guild", "rival", "chorus", "danger")
# name: (drawing, size in units). What belongs to a side is in SIDED.
SPRITES = {f"colony_{tier}": (lambda tier=tier: colony(tier), 220) for tier in (1, 2, 3, 4)}
SPRITES |= {"camp": (camp, 110), "nest_1": (nest, 130), "nest_2": (lambda: nest(True), 160), "rift": (rift, 200), "scout": (drone, 70)}
SPRITES |= {f"deposit_{kind}": (lambda kind=kind: deposit(kind), 110) for kind in ("alloy", "energy", "glass")}
SIDED = ("colony_1", "colony_2", "colony_3", "colony_4", "camp", "scout")


def files(sprite_svg) -> dict[str, str]:
    out = {f"world/{name}.svg": sprite_svg(draw(), size, s.CHORUS_DEFS + DEFS) for name, (draw, size) in SPRITES.items()}
    return out | {f"world/icons/{kind}.svg": sprite_svg(icon(kind), 32) for kind in ICONS}
