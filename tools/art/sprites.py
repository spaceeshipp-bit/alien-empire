#!/usr/bin/env python3
"""The sprites of Alien Empire TD, drawn in code as SVG until final art (D-031).

Rules, so Godot's SVG importer draws them as the browser does (docs/ART.md):
plain shapes, linear and radial gradients and opacity only; no filters,
patterns, masks, images or text. One unit is a hundredth of a tile. Sprites are
centered on (0, 0) and face down the screen, toward the Core. Glow is baked in
as radial-gradient halos. A tower is a fixed base plus a head that turns."""
from __future__ import annotations

import math
from pathlib import Path

# --- Palette -----------------------------------------------------------------
# From the concept boards (client/ui/ui_kit.gd) and the build prompt's art direction.
# docs/ART.md lists what each color means; class colors are checked by
# tools/art/color_check.py (D-032).
GROUND = "#0b1626"
GROUND_2 = "#0e1b30"
PANEL = "#13213a"
PANEL_2 = "#1b2d4d"
TEXT = "#e8f1ff"
MUTED = "#9db0c8"
YOU = "#7cf3ff"        # cyan marks you
YOU_DEEP = "#1f9fc0"
CLAN = "#2ec4b6"       # teal: your clan
RIVAL = "#f5a524"      # amber: rivals
HIVE = "#ff4fd8"       # magenta: the AI and the hive
DANGER = "#ff5a5f"
SHELL = "#6b3fe6"      # every alien shares violet: shells or crystal...
SHELL_LIGHT = "#9b7dff"
SHELL_DARK = "#35208a"
SHELL_DEEP = "#22145e"
EYE = "#ffe14d"        # ...with a glowing yellow eye or core
METAL = "#dbe7f5"      # your towers: white and cyan tech
METAL_2 = "#a9bdd6"
HEAT = "#ff8a3d"
ION = "#4aa8ff"

# A class-colored glow on each alien, always paired with its icon and its own
# silhouette, so color is never the only cue. Chosen to stay apart under
# protanopia, deuteranopia and tritanopia (D-032).
CLASSES = {
    "swarm":    {"color": "#a5ef58", "name": "Swarm"},
    "armored":  {"color": "#f04b12", "name": "Armored"},
    "shielded": {"color": "#1791c5", "name": "Shielded"},
    "air":      {"color": "#f6f3eb", "name": "Air"},
    "cloaked":  {"color": "#edbbfb", "name": "Cloaked"},
    "titan":    {"color": "#f08c8e", "name": "Titan"},
}


def f(v: float) -> str:
    return f"{v:.1f}".rstrip("0").rstrip(".")


def circle(x, y, r, fill="none", stroke=None, sw=0, op=1.0, extra=""):
    s = f' stroke="{stroke}" stroke-width="{f(sw)}"' if stroke else ""
    o = f' opacity="{op}"' if op != 1.0 else ""
    return f'<circle cx="{f(x)}" cy="{f(y)}" r="{f(r)}" fill="{fill}"{s}{o} {extra}/>'


def ellipse(x, y, rx, ry, fill="none", stroke=None, sw=0, op=1.0, rot=0.0):
    s = f' stroke="{stroke}" stroke-width="{f(sw)}"' if stroke else ""
    o = f' opacity="{op}"' if op != 1.0 else ""
    t = f' transform="rotate({f(rot)} {f(x)} {f(y)})"' if rot else ""
    return f'<ellipse cx="{f(x)}" cy="{f(y)}" rx="{f(rx)}" ry="{f(ry)}" fill="{fill}"{s}{o}{t}/>'


def path(d, fill="none", stroke=None, sw=0, op=1.0, extra=""):
    s = f' stroke="{stroke}" stroke-width="{f(sw)}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
    o = f' opacity="{op}"' if op != 1.0 else ""
    return f'<path d="{d}" fill="{fill}"{s}{o} {extra}/>'


def poly(points, **kw):
    d = "M" + " L".join(f"{f(x)} {f(y)}" for x, y in points) + " Z"
    return path(d, **kw)


def hexagon(x, y, r, rot=0.0):
    return [(x + r * math.cos(math.radians(60 * i + rot)), y + r * math.sin(math.radians(60 * i + rot))) for i in range(6)]


# Gradients shared by every sprite (defined once in each document).
DEFS = f"""
<radialGradient id="shell" cx="40%" cy="30%" r="75%">
  <stop offset="0" stop-color="{SHELL_LIGHT}"/><stop offset="0.55" stop-color="{SHELL}"/><stop offset="1" stop-color="{SHELL_DARK}"/>
</radialGradient>
<radialGradient id="shellDark" cx="50%" cy="40%" r="70%">
  <stop offset="0" stop-color="{SHELL}"/><stop offset="1" stop-color="{SHELL_DEEP}"/>
</radialGradient>
<linearGradient id="metal" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#f4f9ff"/><stop offset="1" stop-color="{METAL_2}"/>
</linearGradient>
<radialGradient id="base" cx="50%" cy="40%" r="65%">
  <stop offset="0" stop-color="{PANEL_2}"/><stop offset="1" stop-color="#0d182c"/>
</radialGradient>
<radialGradient id="coreGlow" cx="50%" cy="50%" r="50%">
  <stop offset="0" stop-color="#ffffff"/><stop offset="0.35" stop-color="{YOU}"/><stop offset="1" stop-color="{YOU_DEEP}" stop-opacity="0"/>
</radialGradient>
<radialGradient id="eyeHalo"><stop offset="0" stop-color="{EYE}" stop-opacity="0.75"/><stop offset="1" stop-color="{EYE}" stop-opacity="0"/></radialGradient>
<radialGradient id="shadow"><stop offset="0" stop-color="#000000" stop-opacity="0.5"/><stop offset="1" stop-color="#000000" stop-opacity="0"/></radialGradient>
""" + "".join(
    f'<radialGradient id="halo-{k}"><stop offset="0" stop-color="{v["color"]}" stop-opacity="0.8"/>'
    f'<stop offset="1" stop-color="{v["color"]}" stop-opacity="0"/></radialGradient>' for k, v in CLASSES.items())


# --- Class icons (24 units across) -----------------------------------------------

def class_icon(kind: str, x=0.0, y=0.0, s=1.0) -> str:
    c = CLASSES[kind]["color"]
    sw = 2.6
    g = []
    if kind == "swarm":
        g += [circle(-5, 4, 3.6, fill=c), circle(5, 4, 3.6, fill=c), circle(0, -5, 3.6, fill=c)]
    elif kind == "armored":
        g += [poly(hexagon(0, 0, 10, 30), stroke=c, sw=sw), path("M-5 -2 L5 -2 M-5 3 L5 3", stroke=c, sw=sw)]
    elif kind == "shielded":
        g += [path("M0 -10 L9 -6 L8 3 Q5 9 0 11 Q-5 9 -8 3 L-9 -6 Z", stroke=c, sw=sw)]
    elif kind == "air":
        g += [path("M-10 4 L0 -6 L10 4", stroke=c, sw=sw), path("M-6 9 L0 3 L6 9", stroke=c, sw=sw)]
    elif kind == "cloaked":
        g += [path("M-10 0 Q0 -9 10 0 Q0 9 -10 0 Z", stroke=c, sw=sw), circle(0, 0, 2.8, fill=c), path("M-9 9 L9 -9", stroke=c, sw=sw)]
    elif kind == "titan":
        g += [path("M-10 7 L-10 -4 L-5 1 L0 -9 L5 1 L10 -4 L10 7 Z", stroke=c, sw=sw)]
    return f'<g transform="translate({f(x)} {f(y)}) scale({f(s)})">{"".join(g)}</g>'


# --- Aliens --------------------------------------------------------------------------
# Every alien: violet shell, glowing yellow eyes, glowing spots in its class color.

def eyes(points, r=3.0):
    halos = "".join(circle(x, y, r * 2.6, fill="url(#eyeHalo)") for x, y in points)
    return halos + "".join(circle(x, y, r, fill=EYE) + circle(x - r * 0.3, y - r * 0.3, r * 0.35, fill="#fffbe0") for x, y in points)


HALO_BY_COLOR = {v["color"]: f"url(#halo-{k})" for k, v in CLASSES.items()}


def spots(points, color, r=2.2):
    halo = HALO_BY_COLOR.get(color)
    halos = "".join(circle(x, y, r * 2.8, fill=halo) for x, y in points) if halo else ""
    return halos + "".join(circle(x, y, r, fill=color) for x, y in points)


def shadow(x, y, rx, ry):
    """A soft shadow under a unit; flyers cast theirs further away."""
    return ellipse(x, y, rx, ry, fill="url(#shadow)")


def legs(pairs, sw=3.2, color=SHELL_DEEP):
    return "".join(path(f"M{f(x0)} {f(y0)} L{f(x1)} {f(y1)} L{f(x2)} {f(y2)}", stroke=color, sw=sw) for (x0, y0), (x1, y1), (x2, y2) in pairs)


def mirror(pairs):
    out = []
    for p in pairs:
        out.append(p)
        out.append(tuple((-x, y) for x, y in p))
    return out


def swarmer() -> str:
    c = CLASSES["swarm"]["color"]
    g = [shadow(3, 4, 24, 26)]
    g.append(legs(mirror([((-9, -6), (-17, -10), (-21, -4)), ((-11, 1), (-19, 2), (-23, 8)), ((-9, 8), (-15, 13), (-17, 20))]), sw=3.4))
    g.append(ellipse(0, -1, 14, 17, fill="url(#shell)"))
    g.append(path("M0 -17 Q3 -6 0 6", stroke=SHELL_DARK, sw=1.6, op=0.8))
    g.append(ellipse(0, 13, 9, 6.5, fill="url(#shellDark)"))
    g.append(path("M-5 18 Q-3 23 -1 20 M5 18 Q3 23 1 20", stroke=SHELL_LIGHT, sw=1.6))
    g.append(spots([(-6, -7), (6, -5), (-3, 0)], c, 2.0))
    g.append(eyes([(-4, 14), (4, 14)], 2.6))
    return "".join(g)


def carapace_brute() -> str:
    c = CLASSES["armored"]["color"]
    g = [shadow(4, 6, 48, 50)]
    g.append(legs(mirror([((-24, -14), (-38, -18), (-42, -6)), ((-28, 6), (-42, 10), (-44, 22)), ((-20, 20), (-30, 30), (-30, 40))]), sw=6))
    g.append(path("M-30 -8 Q-34 -32 0 -36 Q34 -32 30 -8 Q34 18 18 28 Q0 34 -18 28 Q-34 18 -30 -8 Z", fill="url(#shellDark)"))
    for (x, y, r) in [(0, -16, 15), (-15, 4, 13), (15, 4, 13), (0, 14, 11)]:
        g.append(poly(hexagon(x, y, r, 30), fill="url(#shell)", stroke=SHELL_DEEP, sw=2.4))
        g.append(poly(hexagon(x, y - 1.5, r * 0.6, 30), fill=SHELL_LIGHT, op=0.35))
    g.append(spots([(-8, -6), (8, -6), (0, 4), (-21, 15), (21, 15)], c, 2.2))
    g.append(path("M-17 26 Q0 40 17 26 Q14 38 0 41 Q-14 38 -17 26 Z", fill=SHELL_DEEP))
    g.append(path("M-14 28 Q0 33 14 28", stroke=SHELL_LIGHT, sw=2.2))
    g.append(eyes([(-7, 33), (7, 33)], 2.4))
    return "".join(g)


def shield_drone() -> str:
    c = CLASSES["shielded"]["color"]
    g = [shadow(8, 12, 30, 30)]
    g.append(circle(0, 0, 29, fill=c, op=0.12))
    s6, cells = 6.0, []
    for row in range(-4, 5):
        for col in range(-4, 5):
            x, y = (col + (row % 2) * 0.5) * s6 * math.sqrt(3), row * s6 * 1.5
            if math.hypot(x, y) <= 29 - s6:
                cells.append("M" + " L".join(f"{f(px)} {f(py)}" for px, py in hexagon(x, y, s6 - 0.6, 30)) + " Z")
    g.append(path(" ".join(cells), stroke=c, sw=0.9, op=0.45))
    g.append(circle(0, 0, 29, stroke=c, sw=2.2, op=0.9))
    g.append(circle(0, 0, 25, stroke=c, sw=0.8, op=0.45))
    g.append(path("M-8 15 L-5 24 L-2 15 Z M8 15 L5 24 L2 15 Z", fill=c, op=0.8))
    g.append(circle(0, 0, 16, fill="url(#shell)"))
    g.append(path("M-16 2 Q0 9 16 2", stroke=SHELL_DEEP, sw=2.6))
    g.append(path("M-12 -9 Q0 -15 12 -9", stroke=SHELL_LIGHT, sw=1.6, op=0.7))
    g.append(spots([(-9, -4), (9, -4), (0, -10)], c, 1.9))
    g.append(eyes([(-5, 8), (5, 8)], 2.7))
    return "".join(g)


def skimmer() -> str:
    c = CLASSES["air"]["color"]
    g = [shadow(12, 26, 34, 16)]  # it flies, so its shadow falls further away
    g.append(path("M0 -14 Q-6 -24 -2 -36 M0 -14 Q6 -24 2 -36", stroke=SHELL_DEEP, sw=2.2))
    wing = "M0 -16 Q-14 -14 -34 -2 Q-26 4 -18 6 Q-10 8 -6 16 L0 20 L6 16 Q10 8 18 6 Q26 4 34 -2 Q14 -14 0 -16 Z"
    g.append(path(wing, fill="url(#shell)"))
    g.append(path("M-32 -2 Q-18 0 -8 10 M32 -2 Q18 0 8 10", stroke=SHELL_LIGHT, sw=1.6, op=0.8))
    g.append(ellipse(0, 2, 7, 13, fill="url(#shellDark)"))
    g.append(spots([(-22, -3), (-15, 0), (22, -3), (15, 0)], c, 1.8))
    g.append(eyes([(-3.5, 12), (3.5, 12)], 2.3))
    return "".join(g)


def phaser() -> str:
    c = CLASSES["cloaked"]["color"]
    g = [shadow(3, 4, 18, 28), '<g opacity="0.62">']
    g.append(legs(mirror([((-6, -10), (-14, -16), (-16, -24)), ((-6, -2), (-15, 0), (-18, 6))]), sw=2.2))
    g.append(path("M-6 6 L-14 14 L-8 24 M6 6 L14 14 L8 24", stroke=SHELL_LIGHT, sw=2.6))
    g.append(ellipse(0, -14, 7, 10, fill="url(#shell)"))
    g.append(ellipse(0, 0, 8, 9, fill="url(#shell)"))
    g.append(ellipse(0, 12, 6, 7, fill="url(#shellDark)"))
    g.append("</g>")
    g.append(path("M0 -25 Q10 -14 8 0 Q9 12 0 20 Q-9 12 -8 0 Q-10 -14 0 -25 Z", stroke=c, sw=1.6, extra='stroke-dasharray="3 3"'))
    g.append(spots([(-3, -14), (3, -8), (-2, 0)], c, 1.6))
    g.append(eyes([(-3, 14), (3, 14)], 2.2))
    return "".join(g)


def hive_carrier() -> str:
    c = CLASSES["titan"]["color"]
    g = [shadow(5, 8, 74, 76)]
    g.append(legs(mirror([((-36, -24), (-56, -32), (-62, -16)), ((-42, -2), (-62, 2), (-66, 18)), ((-38, 20), (-56, 30), (-58, 46)), ((-24, 36), (-34, 50), (-32, 62))]), sw=7))
    g.append(ellipse(0, -2, 48, 52, fill="url(#shellDark)"))
    g.append(ellipse(0, -8, 42, 42, fill="url(#shell)", op=0.9))
    for (x, y) in [(-16, -26), (16, -26), (-24, -2), (24, -2), (-10, 18), (10, 18)]:
        g.append(ellipse(x, y, 10.5, 12, fill=SHELL_DEEP))
        g.append(ellipse(x, y, 8, 9.5, fill="#2a1870"))
        g.append(circle(x - 2.4, y + 2, 1.3, fill=EYE) + circle(x + 2.4, y + 2, 1.3, fill=EYE))
    g.append(spots([(0, -40), (-34, -18), (34, -18), (0, 6), (-30, 22), (30, 22)], c, 3.0))
    g.append(path("M-26 38 Q0 64 26 38 Q22 60 0 66 Q-22 60 -26 38 Z", fill=SHELL_DEEP))
    g.append(path("M-22 42 Q0 52 22 42", stroke=SHELL_LIGHT, sw=2.6))
    g.append(path("M-40 46 Q0 84 40 46", stroke=CLASSES["shielded"]["color"], sw=2.4, op=0.55))
    g.append(eyes([(-10, 54), (10, 54)], 3.6))
    g.append(eyes([(-20, 48), (20, 48)], 2.2))
    return "".join(g)


# --- The Chorus ------------------------------------------------------------------------
# Living sound held in crystal and glass (D-042). Each being fills the same enemy
# id and class as its hive counterpart. Every one: a yellow core, facets of violet
# glass, and light in its class color. The bell, the lens and the cathedral stand
# upright whichever way they travel; the ribbon points down the screen like the hive.

GLASS = "#efe6ff"
GLASS_2 = "#c4adff"
AMETHYST = "#8f5bf0"
AMETHYST_DARK = "#4a2399"
ROCK_LIGHT = "#8d9ab4"
ROCK = "#5d6a86"
ROCK_DARK = "#333d57"
ROCK_DEEP = "#171b2d"

CHORUS_DEFS = f"""
<radialGradient id="coreLight"><stop offset="0" stop-color="#fffdf0"/><stop offset="0.3" stop-color="{EYE}"/><stop offset="0.55" stop-color="{EYE}" stop-opacity="0.45"/><stop offset="1" stop-color="{EYE}" stop-opacity="0"/></radialGradient>
<linearGradient id="glassBell" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="{GLASS}" stop-opacity="0.92"/><stop offset="0.35" stop-color="{GLASS_2}" stop-opacity="0.55"/><stop offset="0.7" stop-color="{SHELL_LIGHT}" stop-opacity="0.6"/><stop offset="1" stop-color="{GLASS}" stop-opacity="0.9"/></linearGradient>
<radialGradient id="bubble"><stop offset="0" stop-color="#7cc8ff" stop-opacity="0.04"/><stop offset="0.72" stop-color="#4aa8ff" stop-opacity="0.12"/><stop offset="1" stop-color="#8fd6ff" stop-opacity="0.5"/></radialGradient>
<radialGradient id="lensGlass"><stop offset="0" stop-color="#ffffff" stop-opacity="0.02"/><stop offset="0.75" stop-color="#d9c9ff" stop-opacity="0.1"/><stop offset="1" stop-color="#f3e9ff" stop-opacity="0.34"/></radialGradient>
<radialGradient id="violetGlow"><stop offset="0" stop-color="{SHELL_LIGHT}" stop-opacity="0.75"/><stop offset="1" stop-color="{SHELL}" stop-opacity="0"/></radialGradient>
<radialGradient id="forge"><stop offset="0" stop-color="#ffd27a"/><stop offset="0.4" stop-color="#ff7a2e" stop-opacity="0.8"/><stop offset="1" stop-color="#f04b12" stop-opacity="0"/></radialGradient>
"""


def core_light(x, y, r):
    """The yellow core every Chorus being carries."""
    return circle(x, y, r * 2.4, fill="url(#coreLight)") + circle(x, y, r * 0.55, fill="#fffbe0")


def _turn(points, x, y, deg):
    a = math.radians(deg)
    return [(x + px * math.cos(a) - py * math.sin(a), y + px * math.sin(a) + py * math.cos(a)) for px, py in points]


def shard(x, y, length, width, deg, tones=(GLASS, GLASS_2, SHELL_LIGHT, AMETHYST), edge="#ffffff", op=1.0) -> str:
    """A splinter of cut glass: four facets around an off-center ridge, pointing up before it turns."""
    top, right, foot, left, mid = _turn([(0, -length * 0.58), (width * 0.5, -length * 0.02), (width * 0.06, length * 0.42),
                                         (-width * 0.42, length * 0.06), (width * 0.08, -length * 0.02)], x, y, deg)
    g = [poly([top, mid, left], fill=tones[0]), poly([top, right, mid], fill=tones[1]),
         poly([left, mid, foot], fill=tones[2]), poly([mid, right, foot], fill=tones[3]),
         poly([top, right, foot, left], stroke=edge, sw=0.8, op=0.85)]
    return f'<g opacity="{op}">{"".join(g)}</g>' if op != 1.0 else "".join(g)


def prism(x, y, width, height, deg=0.0, dark=0.0, foot=0.0) -> str:
    """A standing crystal: three long facets under a cut point. (x, y) is the middle of its foot."""
    tones = [(GLASS, GLASS_2, AMETHYST), (GLASS_2, SHELL_LIGHT, "#6a3cc9"), (SHELL_LIGHT, AMETHYST, AMETHYST_DARK)][int(dark)]
    w, cap = width / 2, min(width * 1.05, height * 0.45)
    p = _turn([(-w, 0), (-w, -height + cap), (-w * 0.1, -height), (w, -height + cap * 1.15), (w, 0),
               (-w * 0.3, foot), (-w * 0.3, -height + cap * 1.3), (w * 0.45, foot), (w * 0.45, -height + cap * 1.4)], x, y, deg)
    g = [poly([p[0], p[1], p[2], p[6], p[5]], fill=tones[0]), poly([p[5], p[6], p[2], p[8], p[7]], fill=tones[1]),
         poly([p[7], p[8], p[2], p[3], p[4]], fill=tones[2]),
         path(f"M{f(p[1][0])} {f(p[1][1])} L{f(p[2][0])} {f(p[2][1])} L{f(p[3][0])} {f(p[3][1])}", stroke="#ffffff", sw=0.9, op=0.9),
         path(f"M{f(p[1][0])} {f(p[1][1])} L{f(p[6][0])} {f(p[6][1])} L{f(p[8][0])} {f(p[8][1])} L{f(p[3][0])} {f(p[3][1])}", stroke="#ffffff", sw=0.5, op=0.45)]
    return "".join(g)


def arc(r, a0, a1, **kw):
    p0, p1 = math.radians(a0), math.radians(a1)
    big = 1 if a1 - a0 > 180 else 0
    return path(f"M{f(r * math.cos(p0))} {f(r * math.sin(p0))} A{f(r)} {f(r)} 0 {big} 1 {f(r * math.cos(p1))} {f(r * math.sin(p1))}", **kw)


def chime() -> str:
    """Swarm: a ring of glass shards flying around a spark. The whole ring spins."""
    c = CLASSES["swarm"]["color"]
    g = [circle(0, 0, 44, fill="url(#shadow)"), circle(0, 0, 32, fill=HALO_BY_COLOR[c], op=0.5)]
    for i, length in enumerate([38, 32, 36, 31, 34]):
        a = i * 72 + (4 if i % 2 else -3)
        x, y = 24 * math.cos(math.radians(a)), 24 * math.sin(math.radians(a))
        blade = shard(x, y, length, 18, a + 118, tones=(GLASS, SHELL_LIGHT, c, SHELL), edge=GLASS)
        g.append(shard(x, y, length + 3.5, 20.5, a + 118, tones=(SHELL_DEEP,) * 4, edge=SHELL_DEEP) + blade)  # a dark rim parts it from the pack
    g.append(core_light(0, 0, 5.0))
    return "".join(g)


def _nearer(points, a, b):
    """The part of a polygon closer to a than to b."""
    mx, my, dx, dy = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, b[0] - a[0], b[1] - a[1]
    side = [(x - mx) * dx + (y - my) * dy for x, y in points]
    out = []
    for i, p in enumerate(points):
        q, s0, s1 = points[(i + 1) % len(points)], side[i], side[(i + 1) % len(points)]
        if s0 <= 0:
            out.append(p)
        if s0 * s1 < 0:
            t = s0 / (s0 - s1)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def geode(back=False) -> str:
    """Armored: a boulder broken open on amethyst, with fire in its cracks. It
    rolls: the game wraps this side and the back around a ball."""
    c = CLASSES["armored"]["color"]
    g = [shadow(3, 5, 50, 50)]
    for a, length in [(-58, 22), (-44, 15), (14, 16), (28, 22), (104, 15), (120, 21), (188, 20), (204, 14)]:
        x, y = 36 * math.cos(math.radians(a)), 36 * math.sin(math.radians(a))
        g.append(shard(x, y, length, 9, a + 90, tones=(GLASS_2, SHELL_LIGHT, AMETHYST, AMETHYST_DARK), edge=GLASS_2))
    body = [((41 if i % 2 else 38.5) * math.cos(math.radians(i * 30 + 8)), (40 if i % 3 else 42) * math.sin(math.radians(i * 30 + 8))) for i in range(12)]
    g.append(poly(body, fill="#5a1a14", stroke=ROCK_DEEP, sw=2.4))
    g.append(circle(0, 0, 39, fill="url(#forge)", op=0.6))
    # Slabs of rock: the cells around a scatter of points, each cut into facets that catch
    # light from the upper left. The gaps between them are the glowing cracks.
    mouth = (5, 5)
    seeds = [mouth, (-19, -23), (5, -33), (30, -20), (37, 8), (23, 34), (-4, 37), (-27, 24), (-35, 0), (-18, -13)]
    for i, seed in enumerate(seeds):
        cell = body
        for other in seeds:
            if other != seed:
                cell = _nearer(cell, seed, other)
        cx, cy = sum(x for x, _ in cell) / len(cell), sum(y for _, y in cell) / len(cell)
        gap = 1.7 if i in (2, 5, 8) else 1.0
        cell = [(x + (cx - x) * gap / max(1.0, math.hypot(x - cx, y - cy)), y + (cy - y) * gap / max(1.0, math.hypot(x - cx, y - cy))) for x, y in cell]
        if i == 0 and not back:
            hole = cell
            continue
        peak = (cx - 2.5, cy - 2.5)
        for j, p in enumerate(cell):
            q = cell[(j + 1) % len(cell)]
            facing = math.atan2((p[1] + q[1]) / 2 - peak[1], (p[0] + q[0]) / 2 - peak[0])
            lit = math.cos(facing - math.radians(235)) + 0.35 * math.cos(math.atan2(cy, cx) - math.radians(235))
            tone = "#b4bfd4" if lit > 0.95 else ROCK_LIGHT if lit > 0.45 else "#717e9a" if lit > 0.0 else ROCK if lit > -0.5 else ROCK_DARK
            g.append(poly([peak, p, q], fill=tone, stroke=tone, sw=0.3))
        g.append(poly(cell, stroke=ROCK_DEEP, sw=1.1))
    if back:
        for d in ("M-34 -14 L-20 -6 L-8 -14 L4 -8 L20 -16 L36 -10", "M-6 36 L-2 22 L8 14 L4 -8", "M8 14 L24 18 L34 26"):
            g.append(path(d, stroke=c, sw=2.8) + path(d, stroke="#ffc58a", sw=1.0))
        return "".join(g)
    g.append(poly(hole, fill="#2c1263", stroke=c, sw=2.0))
    for i in range(11):  # amethyst teeth, pointing in
        a = i * 360 / 11 + 9
        r = 17.5 if i % 2 else 15
        x, y = mouth[0] + r * math.cos(math.radians(a)), mouth[1] - 1 + r * math.sin(math.radians(a))
        g.append(shard(x, y, 19 if i % 2 else 14, 10 if i % 2 else 8, a - 90 + (12 if i % 3 else -10), tones=(GLASS_2, SHELL_LIGHT, AMETHYST, "#5f2fb8"), edge=GLASS_2))
    for d in ("M6 -13 L4 -22 L9 -31 L6 -39", "M19 16 L27 18 L30 24", "M-11 10 L-22 11 L-29 9 L-38 13", "M-2 -12 L-7 -19 L-6 -34"):
        g.append(path(d, stroke=c, sw=2.6) + path(d, stroke="#ffc58a", sw=1.0))
    g.append(core_light(mouth[0], mouth[1] - 1, 6.5))
    return "".join(g)


def bell() -> str:
    """Shielded: a glass bell ringing inside its own bubble."""
    c = CLASSES["shielded"]["color"]
    g = [shadow(4, 9, 42, 40), circle(0, 0, 43, fill=HALO_BY_COLOR[c], op=0.5)]
    g.append(circle(0, 0, 40, fill="url(#bubble)"))
    g.append(path("M-45 3 A45 9 0 0 1 45 3", stroke="#6fc9f5", sw=1.0, op=0.55))  # the orbit's far half
    # The bell: loop, crown, shoulders, a flared lip.
    g.append(circle(0, -28, 4.2, stroke=GLASS, sw=2.2))
    side = "M0 -24 C-10 -24 -14 -16 -15 -5 C-16 7 -18 14 -25 21 Q0 29 25 21 C18 14 16 7 15 -5 C14 -16 10 -24 0 -24 Z"
    g.append(path(side, fill="#2b2160", op=0.55))
    g.append(path(side, fill="url(#glassBell)", stroke=GLASS, sw=1.4))
    g.append(ellipse(0, 21, 25, 5.4, fill="#3b2a86", stroke=GLASS, sw=1.6))
    for x in (-9, 9):  # pleats of glass
        g.append(path(f"M{x * 0.45} -21 Q{x * 1.1} -4 {x * 1.55} 23 Q{x * 0.8} 12 {x * 0.25} -4 Z", fill=GLASS, op=0.5))
    g.append(path("M-12 -13 L-6 -6 L0 -14 L6 -6 L12 -13", stroke="#ffffff", sw=1.2, op=0.85))
    g.append(path("M-12.5 -8 C-13 4 -15 11 -19 17", stroke="#ffffff", sw=1.8, op=0.8))
    g.append(path("M0 2 L0 14", stroke=GLASS, sw=1.4))
    g.append(core_light(0, 6, 5.8))
    g.append(poly([(0, 14), (3.4, 20), (0, 28), (-3.4, 20)], fill=EYE, stroke="#fffbe0", sw=0.8))
    # The bubble over it, with the orbit's near half.
    g.append(circle(0, 0, 40, stroke="#8fdcff", sw=1.8, op=0.95) + circle(0, 0, 37.2, stroke=c, sw=1.1, op=0.8))
    g.append(path("M-45 3 A45 9 0 0 0 45 3", stroke="#a9e6ff", sw=1.7, op=0.95))
    g.append("".join(circle(x, y, 1.9, fill="#d8f5ff") for x, y in [(-39, 7.5), (-14, 11.6), (30, 9.8), (0, -40)]))
    g.append(path("M-31 -17 Q-26 -28 -14 -33", stroke="#ffffff", sw=3.0, op=0.75))
    g.append(path("M33 14 Q29 24 20 30", stroke="#ffffff", sw=1.6, op=0.45))
    return "".join(g)


def ribbon() -> str:
    """Air: one wave of glass, twisting as it glides. The game bends it as it flies."""
    c = CLASSES["air"]["color"]
    n = 60

    def at(i):
        t = i / n
        width = 17 * math.sin(math.pi * t) ** 0.8 * math.cos(math.pi * (1.9 * t - 0.45))
        x, y = 11 * math.sin(math.tau * (t * 0.95 + 0.02)), -48 + 96 * t
        return (x - width, y + width * 0.30), (x + width, y - width * 0.30)

    pts = [at(i) for i in range(n + 1)]
    g = [shadow(20, 20, 17, 30), ellipse(0, 0, 22, 48, fill="url(#violetGlow)", op=0.35)]
    turns = [0] + [i for i in range(1, n) if (pts[i][0][0] - pts[i][1][0]) * (pts[i - 1][0][0] - pts[i - 1][1][0]) < 0] + [n]
    for k in range(len(turns) - 1):  # between twists the ribbon shows one face, then the other
        i0, i1 = max(0, turns[k] - 1), turns[k + 1]
        face = pts[i0:i1 + 1]
        fill, inner = (("#e9defe", "#ffffff"), (GLASS_2, SHELL_LIGHT))[k % 2]
        g.append(poly([a for a, _ in face] + [b for _, b in reversed(face)], fill=fill, op=0.8))
        half = [((a[0] * 0.35 + b[0] * 0.65), (a[1] * 0.35 + b[1] * 0.65)) for a, b in face]
        g.append(poly([b for _, b in face] + list(reversed(half)), fill=inner, op=0.55))
    for side, color, sw in ((0, c, 2.0), (1, "#fff0b0", 1.5)):
        g.append(path("M" + " L".join(f"{f(p[side][0])} {f(p[side][1])}" for p in pts), stroke=color, sw=sw))
    thread = [(12 * math.sin(math.tau * (i / n * 1.3 + 0.45)) * math.sin(math.pi * i / n), -40 + 80 * i / n) for i in range(n + 1)]
    g.append(path("M" + " L".join(f"{f(x)} {f(y)}" for x, y in thread), stroke=EYE, sw=0.9, op=0.7))
    g.append(core_light(-4, 17, 5.0))
    return "".join(g)


def lens() -> str:
    """Cloaked: a disc of clear glass, seen by its rim and its ripples."""
    c = CLASSES["cloaked"]["color"]
    g = [circle(0, 0, 40, fill="url(#lensGlass)")]
    g += [circle(0, 0, r, stroke="#e6dcff", sw=0.8, op=op) for r, op in ((11, 0.6), (17, 0.42), (23, 0.32), (30, 0.22))]
    for a in (0, 90, 180, 270):  # threads of beads along the cross
        g.append(path(f"M{f(9 * math.cos(math.radians(a)))} {f(9 * math.sin(math.radians(a)))} L{f(38 * math.cos(math.radians(a)))} {f(38 * math.sin(math.radians(a)))}", stroke=c, sw=0.7, op=0.6))
        for r, size in ((17, 3.4), (26, 2.6), (34, 1.8)):
            pts = _turn([(0, -size), (size * 0.5, 0), (0, size), (-size * 0.5, 0)], r * math.cos(math.radians(a)), r * math.sin(math.radians(a)), a + 90)
            g.append(poly(pts, fill=GLASS, op=0.75))
    g.append(circle(0, 0, 40, stroke=c, sw=1.5, op=0.85))
    g += [arc(37, a0, a1, stroke=s, sw=sw, op=op) for a0, a1, s, sw, op in
          ((196, 252, "#ffffff", 3.2, 0.8), (260, 268, "#ffffff", 2.6, 0.7), (20, 62, "#8fdcff", 2.0, 0.55), (70, 100, "#ffb0ea", 2.0, 0.5))]
    g.append(arc(45, 130, 210, stroke=c, sw=0.7, op=0.5) + arc(45, -50, 30, stroke=c, sw=0.7, op=0.5))
    g.append(core_light(0, 0, 4.6))
    return "".join(g)


def stump(x, y, width, height, deg=0.0, dark=0.0) -> str:
    """A crystal snapped off: the facets of prism() under a jagged break, with fire showing in it."""
    tones = [(GLASS, GLASS_2, AMETHYST), (GLASS_2, SHELL_LIGHT, "#6a3cc9"), (SHELL_LIGHT, AMETHYST, AMETHYST_DARK)][int(dark)]
    w, c = width / 2, CLASSES["titan"]["color"]
    p = _turn([(-w, 0), (-w, -height), (-w * 0.3, -height + w * 0.9), (w * 0.45, -height - w * 0.5), (w, -height + w * 0.7), (w, 0),
               (-w * 0.3, 0), (w * 0.45, 0)], x, y, deg)
    top = "M" + " L".join(f"{f(q[0])} {f(q[1])}" for q in p[1:5])
    return "".join([poly([p[0], p[1], p[2], p[6]], fill=tones[0]), poly([p[6], p[2], p[3], p[7]], fill=tones[1]),
                    poly([p[7], p[3], p[4], p[5]], fill=tones[2]),
                    circle((p[1][0] + p[4][0]) / 2, (p[1][1] + p[4][1]) / 2, width * 0.95, fill="url(#forge)", op=0.7),
                    path(top, stroke=c, sw=3.0), path(top, stroke="#ffe3b0", sw=1.2)])


# Cracks that open as the Cathedral is worn down: at which wear, and where.
CATHEDRAL_CRACKS = [
    (0, "M0 -6 L-4 -18 L2 -30 L-2 -42"), (0, "M-12 12 L-22 6 L-27 -8 L-35 -12"), (0, "M12 12 L21 4 L28 -6 L36 -8"),
    (1, "M-2 -42 L5 -50 L0 -61"), (1, "M-22 6 L-34 8 L-43 0 L-49 -10"), (1, "M28 -6 L27 -20 L33 -31"), (1, "M-14 36 L-26 44 L-34 42 L-42 48"),
    (2, "M-27 -8 L-24 -22 L-31 -34"), (2, "M21 4 L35 9 L44 4 L50 10"), (2, "M14 36 L25 45 L36 42 L46 50"), (2, "M2 -30 L-7 -34 L-9 -44"), (2, "M-6 44 L-3 54 L-9 62"),
    (3, "M-10 18 L-17 24 L-28 22 L-38 30"), (3, "M10 18 L18 25 L27 21 L40 28"), (3, "M4 42 L9 52 L5 64"), (3, "M-4 -18 L-13 -14 L-18 -22"), (3, "M0 -6 L10 -12 L17 -8 L20 -20"),
]


def cathedral(wear=0) -> str:
    """Titan: organ pipes and spires of amethyst around a furnace that sings. Wear, 0 to 3,
    is how far it's been broken: cracks open, then spires snap and the fire inside shows.
    Its drifting splinters are the game's (client/game/titan_view.gd), so they can fly."""
    c = CLASSES["titan"]["color"]
    g = [shadow(3, 38, 82, 42), ellipse(0, 40, 80, 34, fill=HALO_BY_COLOR[c], op=0.55)]
    g += [ellipse(0, 42, rx, ry, stroke=c, sw=1.2, op=op) for rx, ry, op in ((82, 35, 0.4), (73, 30, 0.65))]
    if wear >= 2:  # firelight through the gaps
        g.append(circle(0, -4, 30 + wear * 8, fill="url(#forge)", op=0.55))
    for x, y, w, h, deg, dark, snaps, left in [  # back row: spires, the wear each snaps at, and how much of it stays
            (-44, 30, 13, 66, -14, 2, 2, 0.5), (44, 30, 13, 62, 14, 2, 3, 0.55), (-31, 28, 15, 88, -6, 1, 3, 0.52), (31, 28, 15, 84, 6, 1, 2, 0.58),
            (-17, 26, 11, 92, -2, 2, 9, 1.0), (17, 26, 11, 96, 2, 2, 3, 0.74)]:
        g.append(stump(x, y, w, h * left, deg, dark) if wear >= snaps else prism(x, y, w, h, deg, dark))
    g.append(stump(0, 28, 21, 78, 0, 0) if wear >= 3 else prism(0, 28, 21, 108, 0, 0))
    # Organ pipes: a rank rising to the middle on each side.
    for side in (-1, 1):
        for i in range(5):
            x, h = side * (12 + i * 6.2), 58 - i * 7
            if wear >= 2 and (i, side) in ((3, -1), (1, 1)) or wear >= 3 and (i, side) in ((1, -1), (4, 1)):
                h *= 0.62  # broken short
                g.append(circle(x, 34 - h, 5.5, fill="url(#forge)"))
            g.append(f'<rect x="{f(x - 2.9)}" y="{f(34 - h)}" width="5.8" height="{f(h)}" rx="2.6" fill="#d9ccf5" stroke="{AMETHYST_DARK}" stroke-width="0.9"/>')
            g.append(f'<rect x="{f(x + 0.4)}" y="{f(34 - h + 1.5)}" width="2.2" height="{f(h - 2)}" rx="1.1" fill="#7a54c4"/>')
            g.append(f'<rect x="{f(x - 1.9)}" y="{f(46 - h)}" width="3.8" height="4.6" rx="1.4" fill="{SHELL_DEEP}"/>')
    # The furnace: a pointed door with fire behind it.
    g.append(circle(0, 22, 27 + wear * 3, fill="url(#forge)", op=0.95))
    g.append(path("M-11 38 L-11 14 L0 -5 L11 14 L11 38 Z", fill="#5a1c1c", stroke=GLASS_2, sw=2.2))
    g.append(path("M-7.5 38 L-7.5 16 L0 3 L7.5 16 L7.5 38 Z", fill=HEAT))
    g.append(core_light(0, 20, 8.5 + wear))
    # Front row: shards bursting from the foot.
    for x, y, w, h, deg, dark in [(-58, 42, 12, 36, -48, 2), (58, 42, 12, 36, 48, 2), (-50, 48, 13, 40, -30, 1), (50, 48, 13, 40, 30, 1),
                                  (-36, 54, 13, 36, -20, 1), (36, 54, 13, 34, 22, 1), (-20, 58, 12, 28, -14, 0), (21, 58, 12, 27, 14, 0),
                                  (-64, 52, 9, 24, -68, 1), (64, 52, 9, 24, 68, 1), (0, 62, 13, 26, 3, 0), (-10, 63, 9, 17, -24, 1), (11, 63, 9, 17, 26, 1)]:
        g.append(prism(x, y, w, h, deg, dark))
    for at, d in CATHEDRAL_CRACKS:
        if at <= wear:
            wide = 1.0 + 0.12 * (wear - at)  # the older, the wider
            g.append((path(d, stroke=HEAT, sw=6.5 * wide, op=0.2) if wear else "") + path(d, stroke=c, sw=2.8 * wide) + path(d, stroke="#ffd9a0", sw=1.0 * wide))
    g.append(spots([(-28, 60), (29, 60), (-52, 52), (52, 53)], c, 2.2))
    return "".join(g)


# --- Factions ----------------------------------------------------------------------------
# (enemy id, name, class, drawing, scale against a tile). Enemy ids come from
# config/balance/enemies.json and are the same for every faction; client/game/art.gd
# picks the faction the game shows.

FACTIONS = {
    "hive": [
        ("swarmer", "Swarmer", "swarm", swarmer, 0.85),
        ("carapace_brute", "Carapace Brute", "armored", carapace_brute, 1.0),
        ("shield_drone", "Shield Drone", "shielded", shield_drone, 0.9),
        ("skimmer", "Skimmer", "air", skimmer, 0.95),
        ("phaser", "Phaser", "cloaked", phaser, 0.95),
        ("hive_carrier", "Hive Carrier", "titan", hive_carrier, 1.0),
    ],
    "chorus": [
        ("swarmer", "Chime", "swarm", chime, 0.72),
        ("carapace_brute", "Geode", "armored", geode, 1.1),
        ("shield_drone", "Bell", "shielded", bell, 1.05),
        ("skimmer", "Ribbon", "air", ribbon, 1.05),
        ("phaser", "Lens", "cloaked", lens, 1.0),
        ("hive_carrier", "Cathedral", "titan", cathedral, 1.35),
    ],
}
ALIENS = FACTIONS["hive"]  # the enemy ids and classes every faction covers
ALIEN_UNITS = {"hive_carrier": 170}  # 100 unless listed


# --- Towers ----------------------------------------------------------------------------
# Your towers: white and cyan tech on a dark base with a cyan rim.

def octagon(r):
    return [(r * math.cos(math.radians(45 * i + 22.5)), r * math.sin(math.radians(45 * i + 22.5))) for i in range(8)]


def tower_base(rim=YOU) -> str:
    """The plate every tower stands on: a cyan-rimmed octagon with a bolted turntable."""
    g = [poly([(x, y + 4) for x, y in octagon(48)], fill="#070d19"), poly(octagon(48), fill="#33435e", stroke="#0a1222", sw=1.6)]
    g.append(poly(octagon(43.5), fill="url(#base)", stroke=rim, sw=5, op=0.3))
    g.append(poly(octagon(43.5), fill="url(#base)", stroke=rim, sw=2.6))
    for a in (45, 135, 225, 315):  # feet
        g.append(poly(_turn([(-6, -36), (6, -36), (8, -25), (-8, -25)], 0, 0, a), fill=METAL_2, stroke="#1c2a44", sw=1.8))
        g.append(poly(_turn([(-2.5, -33.5), (2.5, -33.5), (3, -30), (-3, -30)], 0, 0, a), fill=HEAT))
    g.append(circle(0, 0, 28, fill="#3d4f6d", stroke="#1c2a44", sw=2.2) + circle(0, 0, 24, stroke="#7d92b0", sw=1.4))
    return "".join(g)


INK = "#1c2a44"  # the dark line that lifts white metal off the pad


def pulse_turret() -> str:
    """Twin barrels under a round armored dome."""
    g = [shadow(3, 5, 34, 34)]
    for x in (-8, 8):
        g.append(path(f"M{x} -12 L{x} -40", stroke=INK, sw=10))
        g.append(path(f"M{x} -12 L{x} -39", stroke=METAL_2, sw=7))
        g.append(path(f"M{x - 1.4} -14 L{x - 1.4} -37", stroke="#ffffff", sw=2.2, op=0.8))
        g.append(path(f"M{x - 3.5} -31 L{x + 3.5} -31 M{x - 3.5} -25 L{x + 3.5} -25", stroke=INK, sw=1.6))
        g.append(circle(x, -40, 7, fill="url(#coreGlow)") + circle(x, -40, 2.6, fill="#ffffff"))
    for sx in (-1, 1):  # shoulder plates
        g.append(poly([(sx * 12, -16), (sx * 25, -8), (sx * 27, 9), (sx * 15, 18)], fill=METAL_2, stroke=INK, sw=2))
        g.append(path(f"M{sx * 21} -5 L{sx * 22.5} 7", stroke=YOU, sw=2.4))
    g.append(circle(0, 0, 21, fill="url(#metal)", stroke=INK, sw=2.4))
    g.append(path("M-15 -13 Q0 -25 15 -13", stroke="#ffffff", sw=2.4, op=0.9))
    g.append(path("M-20 4 Q0 13 20 4 M0 9 L0 20", stroke="#8296b2", sw=1.5))
    g.append(poly([(-6, -9), (6, -9), (8, -1), (4, 5), (-4, 5), (-8, -1)], fill=INK))
    g.append(poly([(-4, -7), (4, -7), (5.5, -1), (3, 3), (-3, 3), (-5.5, -1)], fill=YOU))
    g.append(path("M-2.5 -5 L2.5 -5", stroke="#ffffff", sw=1.6))
    return "".join(g)


def plasma_torch() -> str:
    """Two fuel tanks feeding a wide burning nozzle."""
    g = [shadow(3, 5, 38, 34)]
    for sx in (-1, 1):
        x = sx * 21
        g.append(path(f"M{x} 14 Q{x} 25 {sx * 6} 22", stroke="#a2542c", sw=4))
        g.append(f'<rect x="{f(x - 7.5)}" y="-15" width="15" height="32" rx="7.5" fill="url(#metal)" stroke="{INK}" stroke-width="2.2"/>')
        g.append(path(f"M{x - 6} -5 L{x + 6} -5 M{x - 6} 7 L{x + 6} 7", stroke=HEAT, sw=3))
        g.append(path(f"M{x - 3} -10 L{x - 3} 11", stroke="#ffffff", sw=1.8, op=0.8))
    g.append(path("M-13 -10 L13 -10 L15 16 L9 23 L-9 23 L-15 16 Z", fill="url(#metal)", stroke=INK, sw=2.4))
    g.append(path("M-10 -2 L10 -2 M-10 14 L10 14", stroke="#8296b2", sw=1.5))
    g.append(path("M-8 -10 L-13 -31 L13 -31 L8 -10 Z", fill=METAL_2, stroke=INK, sw=2.2))
    g.append(path("M-10 -17 L10 -17 M-11.5 -24 L11.5 -24", stroke=HEAT, sw=2.4))
    g.append(circle(0, -34, 16, fill="url(#halo-armored)"))
    g.append(ellipse(0, -31, 13, 4.6, fill=HEAT, stroke="#8a3a14", sw=1.4))
    g.append(ellipse(0, -31, 7.5, 2.4, fill="#fff1d6"))
    g.append(circle(0, 6, 5.6, fill=INK) + circle(0, 6, 3.8, fill=HEAT) + circle(0, 5.4, 1.6, fill="#fff1d6"))
    return "".join(g)


def railgun() -> str:
    """Two long rails with charging coils between them."""
    g = [shadow(3, 4, 30, 34)]
    g.append(path("M0 -6 L0 -60", stroke=INK, sw=16))
    g.append(path("M0 -8 L0 -62", stroke=YOU, sw=4.5, op=0.9) + path("M0 -8 L0 -62", stroke="#ffffff", sw=1.6))
    for x in (-5.4, 5.4):
        g.append(path(f"M{x} -8 L{x} -62", stroke=METAL_2, sw=5) + path(f"M{x - 1} -10 L{x - 1} -60", stroke="#ffffff", sw=1.6, op=0.85))
    for y in (-20, -31, -42, -53):
        g.append(ellipse(0, y, 12, 3.6, stroke=INK, sw=5) + ellipse(0, y, 12, 3.6, stroke=YOU, sw=2.6))
    g.append(circle(0, -64, 8, fill="url(#coreGlow)"))
    for sx in (-1, 1):  # capacitors
        g.append(f'<rect x="{f(sx * 18 - 5)}" y="-14" width="10" height="28" rx="4" fill="url(#metal)" stroke="{INK}" stroke-width="2"/>')
        g.append(path(f"M{sx * 18 - 4} -8 L{sx * 18 + 4} -8", stroke=HEAT, sw=2.6))
    g.append(path("M-13 -12 L13 -12 L17 8 L10 20 L-10 20 L-17 8 Z", fill="url(#metal)", stroke=INK, sw=2.4))
    g.append(path("M-9 -7 L9 -7", stroke="#ffffff", sw=2, op=0.9))
    g.append(path("M-8 0 L8 0 M-7 6 L7 6 M-5 12 L5 12", stroke=YOU, sw=2.4))
    return "".join(g)


def ion_disruptor() -> str:
    """A dish that throws lightning from the ball on its feed arm."""
    g = [shadow(3, 6, 38, 38)]
    g.append(poly([(-13, 14), (13, 14), (17, 29), (-17, 29)], fill=METAL_2, stroke=INK, sw=2.2))
    g.append(path("M-9 23 L9 23", stroke=ION, sw=2.6))
    g.append(circle(0, 0, 28, fill="#8ea3c0", stroke=INK, sw=2.6))
    g.append(circle(0, -1.5, 25, fill="url(#metal)"))
    for a in range(0, 360, 45):
        x, y = math.cos(math.radians(a + 22.5)), math.sin(math.radians(a + 22.5))
        g.append(path(f"M{f(9 * x)} {f(9 * y)} L{f(25 * x)} {f(25 * y)}", stroke="#8296b2", sw=1.2))
    for radius, sw in ((20, 2.8), (12.5, 2.6)):
        g.append(circle(0, 0, radius, stroke=ION, sw=sw + 3, op=0.28) + circle(0, 0, radius, stroke=ION, sw=sw) + circle(0, 0, radius, stroke="#d8f0ff", sw=0.9))
    g.append(arc(26, 195, 285, stroke="#ffffff", sw=2, op=0.9))
    g.append(path("M0 0 L0 -36", stroke=INK, sw=7) + path("M0 0 L0 -36", stroke=METAL, sw=3.6))
    g.append(circle(0, 0, 6, fill=METAL_2, stroke=INK, sw=2))
    g.append(circle(0, -39, 15, fill="url(#coreGlow)", op=0.9) + circle(0, -39, 6.4, fill=ION, stroke="#e6f6ff", sw=1.8) + circle(-1.5, -40.5, 2, fill="#ffffff"))
    for d in ("M-5 -36 L-13 -33 L-11 -26 L-19 -21", "M5 -36 L12 -30 L10 -24 L18 -17", "M-3 -44 L-9 -50 L-6 -55", "M4 -44 L11 -48 L9 -54"):
        g.append(path(d, stroke=ION, sw=3.4, op=0.45) + path(d, stroke="#e6f6ff", sw=1.3))
    return "".join(g)


def flak_battery() -> str:
    """Four fat tubes in an armored box."""
    g = [shadow(3, 6, 42, 38)]
    for sx in (-1, 1):  # trunnions
        g.append(poly([(sx * 24, -8), (sx * 33, -5), (sx * 33, 12), (sx * 24, 15)], fill=METAL_2, stroke=INK, sw=2.2))
        g.append(circle(sx * 29, 3.5, 2.6, fill=INK))
    for x in (-18, -6, 6, 18):
        g.append(f'<rect x="{f(x - 5.6)}" y="-41" width="11.2" height="26" rx="2.4" fill="#7f93af" stroke="{INK}" stroke-width="2"/>')
        g.append(path(f"M{x - 2.4} -31 L{x - 2.4} -20", stroke="#ffffff", sw=1.8, op=0.7))
        g.append(ellipse(x, -40, 5.6, 3.6, fill=METAL, stroke=INK, sw=1.6) + ellipse(x, -40, 3.4, 2, fill="#0a1222"))
        g.append(path(f"M{x - 4.6} -26 L{x + 4.6} -26", stroke=HEAT, sw=2.6))
    g.append(poly([(-22, -20), (22, -20), (27, -13), (27, 18), (19, 27), (-19, 27), (-27, 18), (-27, -13)], fill="url(#metal)", stroke=INK, sw=2.6))
    g.append(path("M-21 -15 L21 -15", stroke="#ffffff", sw=2.2, op=0.9))
    g.append(path("M-12 -13 L-12 0 L-6 6 L-6 25 M12 -13 L12 0 L6 6 L6 25 M-26 12 L-12 12 M26 12 L12 12", stroke="#8296b2", sw=1.6))
    for x, y in ((-20, -6), (20, -6), (-16, 19), (16, 19)):
        g.append(f'<rect x="{x - 2}" y="{y - 4}" width="4" height="8" rx="1" fill="{HEAT}"/>')
    g.append(poly([(-4, -8), (4, -8), (6, -3), (0, 3), (-6, -3)], fill=YOU, stroke=INK, sw=1.8))
    return "".join(g)


def sensor_beacon() -> str:
    """A listening post: a lit mast, two dishes and a fan of teal light."""
    g = [path("M0 -6 L-27 -52 Q0 -66 27 -52 Z", fill=YOU, op=0.2), path("M0 -6 L-15 -56 Q0 -61 15 -56 Z", fill=YOU, op=0.22)]
    g.append(path("M-27 -52 Q0 -66 27 -52", stroke=YOU, sw=2.2, op=0.75))
    g.append(shadow(3, 6, 34, 34))
    for sx in (-1, 1):  # side dishes, turned outward
        g.append(path(f"M{sx * 12} -2 L{sx * 25} -9", stroke=INK, sw=6) + path(f"M{sx * 12} -2 L{sx * 25} -9", stroke=METAL_2, sw=3))
        g.append(ellipse(sx * 28, -11, 6.5, 14, fill="url(#metal)", stroke=INK, sw=2.2, rot=sx * 28))
        g.append(ellipse(sx * 29.2, -11.6, 3.2, 9, fill="#5d7391", rot=sx * 28) + circle(sx * 33, -14, 2.2, fill=YOU))
    g.append(poly(octagon(20), fill="url(#metal)", stroke=INK, sw=2.6))
    g.append(poly(octagon(14), fill="#8ea3c0", stroke=INK, sw=1.6))
    g.append(poly(octagon(10), fill=METAL, stroke="#ffffff", sw=1.0))
    for x in (-7, 0, 7):
        g.append(f'<rect x="{x - 2}" y="13.6" width="4" height="3.6" rx="0.8" fill="{YOU}"/>')
    g.append(path("M0 0 L0 -30", stroke=INK, sw=6.4) + path("M0 0 L0 -30", stroke=METAL, sw=3))
    g.append(circle(0, 0, 5.4, fill=INK) + circle(0, 0, 3.4, fill=YOU))
    g.append(circle(0, -31, 11, fill="url(#coreGlow)") + circle(0, -31, 3.6, fill="#ffffff", stroke=YOU, sw=1.6))
    return "".join(g)


def tower(head) -> str:
    """A whole tower for previews: the base with its head on top."""
    return tower_base() + head()


TOWERS = [
    ("pulse_turret", "Pulse Turret", pulse_turret),
    ("plasma_torch", "Plasma Torch", plasma_torch),
    ("railgun", "Railgun", railgun),
    ("ion_disruptor", "Ion Disruptor", ion_disruptor),
    ("flak_battery", "Flak Battery", flak_battery),
    ("sensor_beacon", "Sensor Beacon", sensor_beacon),
]


# --- Raid units ------------------------------------------------------------------------
# Human forces in white, steel and cyan. They face up, like tower heads. The game
# turns their cyan to amber for a rival's (client/game/art.gd, livery), so nothing
# here is drawn twice. Legs, rotors and the shield dome are their own sprites,
# because the game moves them.

STEEL = "#6f829e"
SUIT = "#3a4a66"


def _box(x, y, w, h, rx=2.0, fill="url(#metal)", stroke=INK, sw=2.0):
    return f'<rect x="{f(x - w / 2)}" y="{f(y - h / 2)}" width="{f(w)}" height="{f(h)}" rx="{f(rx)}" fill="{fill}" stroke="{stroke}" stroke-width="{f(sw)}"/>'


def _both(draw):
    """The same part on the left and the right: draw(side) with side -1 and 1."""
    return draw(-1) + draw(1)


def trooper(x, y) -> str:
    """One soldier from above: pack, shoulders, helmet, rifle held forward."""
    g = [_box(0, 11, 13, 8, 2.5, fill=STEEL)]
    g.append(path("M-9 2 L-6 -8 L4 -11 M10 1 L10 -7 L5 -9", stroke=INK, sw=8) + path("M-9 2 L-6 -8 L4 -11 M10 1 L10 -7 L5 -9", stroke=METAL_2, sw=5))
    g.append(path("M5 2 L5 -19", stroke=INK, sw=6) + path("M5 1 L5 -18", stroke=SUIT, sw=3) + circle(5, -20, 1.8, fill=YOU))
    g.append(ellipse(0, 3, 14.5, 8.5, fill="url(#metal)", stroke=INK, sw=2.2))
    g.append(_both(lambda s: circle(s * 11, 2.5, 5.2, fill="#f4f9ff", stroke=INK, sw=1.6) + path(f"M{s * 13.5} 0 L{s * 13.5} 5", stroke=YOU, sw=2.2)))
    g.append(circle(0, 0, 8.2, fill="url(#metal)", stroke=INK, sw=2.2) + path("M-5.5 -4 Q0 -9 5.5 -4", stroke=YOU, sw=3.4))
    g.append(path("M0 -1 L0 6", stroke="#8296b2", sw=1.4))
    return f'<g transform="translate({f(x)} {f(y)}) scale(1.16)">{"".join(g)}</g>'


# Each soldier stays inside a quarter of the sprite, so the game can march, and lose, them one by one.
def trooper_squad() -> str:
    return trooper(-25, -20) + trooper(24, -23) + trooper(-24, 31) + trooper(26, 28)


def hornet_gunship() -> str:
    g = [path("M-5 12 L-3 38 L3 38 L5 12 Z", fill=METAL_2, stroke=INK, sw=2)]
    g.append(poly([(-17, 38), (-3, 32), (3, 32), (17, 38), (18, 46), (4, 42), (-4, 42), (-18, 46)], fill="url(#metal)", stroke=INK, sw=2))
    g.append(_both(lambda s: path(f"M{s * 17} 36 L{s * 18} 46", stroke=YOU, sw=2.6)))
    g.append(_both(lambda s: path(f"M{s * 5} -24 L{s * 5} -45", stroke=INK, sw=5) + path(f"M{s * 5} -25 L{s * 5} -44", stroke=STEEL, sw=2.4)))
    g.append(poly([(-34, -9), (-8, -13), (8, -13), (34, -9), (34, 2), (9, 8), (-9, 8), (-34, 2)], fill="url(#metal)", stroke=INK, sw=2.2))
    g.append(_both(lambda s: circle(s * 32, -4, 15.6, fill="#0d182c", stroke=INK, sw=6) + circle(s * 32, -4, 15.6, stroke="url(#metal)", sw=3.6)
                   + path(f"M{s * 32 - 14} -4 L{s * 32 + 14} -4", stroke=SUIT, sw=2)))
    g.append(path("M0 -36 C8 -30 11 -18 11 -4 C11 8 8 16 5 22 L-5 22 C-8 16 -11 8 -11 -4 C-11 -18 -8 -30 0 -36 Z", fill="url(#metal)", stroke=INK, sw=2.4))
    g.append(path("M0 -31 C5 -26 6.5 -18 6 -9 L-6 -9 C-6.5 -18 -5 -26 0 -31 Z", fill="#17466a", stroke=INK, sw=1.6))
    g.append(path("M-3 -24 Q-4 -17 -3.6 -12", stroke=YOU, sw=2) + path("M-6 -18 L6 -18", stroke=INK, sw=1.2))
    g.append(_box(0, 5, 8, 11, 2, fill=STEEL, sw=1.6) + path("M-2.4 2 L2.4 2 M-2.4 5 L2.4 5 M-2.4 8 L2.4 8", stroke=YOU, sw=1.4))
    return "".join(g)


def rotor() -> str:
    """The Hornet's fan, spun by the game: blades in a blur."""
    g = [circle(0, 0, 44, fill=YOU, op=0.16)]
    for a in (0, 120, 240):
        g.append(poly(_turn([(-4, -6), (4, -6), (13, -43), (-3, -45)], 0, 0, a), fill="#e8f1ff", stroke=INK, sw=2, op=0.95))
        g.append(poly(_turn([(3, -30), (10.6, -33), (13, -43), (0, -44)], 0, 0, a), fill=YOU))
    g.append(circle(0, 0, 10, fill="url(#metal)", stroke=INK, sw=3))
    return "".join(g)


def aegis_walker() -> str:
    g = []
    g.append(_both(lambda s: _box(s * 27, -20, 7, 24, 2.5, fill=STEEL) + _box(s * 27, -34, 4.4, 8, 1.4, fill=SUIT, sw=1.6)
                   + _box(s * 27, 0, 13, 24, 3) + _box(s * 27, 1, 4.6, 12, 1.4, fill=YOU, stroke="#1f9fc0", sw=1.0)
                   + path(f"M{s * 13} 2 L{s * 21} 2", stroke=INK, sw=9) + path(f"M{s * 13} 2 L{s * 21} 2", stroke=STEEL, sw=5)))
    g.append(poly([(-9, -27), (9, -27), (19, -15), (21, 8), (12, 23), (-12, 23), (-21, 8), (-19, -15)], fill="url(#metal)", stroke=INK, sw=2.6))
    g.append(poly([(-7, -29), (7, -29), (10, -18), (-10, -18)], fill=YOU, stroke=INK, sw=2) + path("M-5 -26 L4 -26", stroke="#ffffff", sw=1.8))
    g.append(path("M-14 -13 L-17 6 L-10 18 M14 -13 L17 6 L10 18", stroke="#8296b2", sw=1.5))
    g.append(circle(0, 1, 13, fill=INK) + circle(0, 1, 10.6, stroke=METAL, sw=2.4) + circle(0, 1, 16, fill="url(#coreGlow)") + circle(0, 1, 5, fill="#ffffff"))
    g.append(path("M0 -13 L0 -9 M0 11 L0 15 M-14 1 L-10 1 M10 1 L14 1", stroke=METAL_2, sw=3))
    return "".join(g)


def aegis_walker_legs() -> str:
    """Left and right halves swing in turn."""
    return _both(lambda s: path(f"M{s * 12} -4 L{s * 19} 12 L{s * 17} 30", stroke=INK, sw=10) + path(f"M{s * 12} -4 L{s * 19} 12 L{s * 17} 30", stroke=METAL_2, sw=6)
                 + circle(s * 19, 12, 5, fill=STEEL, stroke=INK, sw=2)
                 + poly([(s * 11, 28), (s * 23, 28), (s * 26, 42), (s * 17, 38), (s * 8, 42)], fill="url(#metal)", stroke=INK, sw=2.2))


def ghost_infiltrator() -> str:
    g = [circle(4, 2, 40, fill="url(#ghostField)")]
    g.append(path("M-9 8 L-12 27 M8 10 L11 30", stroke=INK, sw=12) + path("M-9 8 L-12 26 M8 10 L11 29", stroke=SUIT, sw=8))
    g.append(path("M-17 4 L-13 -12 L2 -20 M18 2 L16 -12 L5 -17", stroke=INK, sw=12) + path("M-17 4 L-13 -12 L2 -20 M18 2 L16 -12 L5 -17", stroke="#8ea3c0", sw=7.4))
    g.append(path("M3 4 L3 -38", stroke=INK, sw=10) + path("M3 2 L3 -36", stroke=SUIT, sw=6))
    g.append(_box(3, -25, 8, 17, 2.5, fill=YOU, sw=1.8) + path("M3 -31 L3 -20", stroke="#ffffff", sw=2.2) + circle(3, -40, 9, fill="url(#coreGlow)") + circle(3, -40, 2.6, fill="#ffffff"))
    g.append(poly([(-22, 0), (-12, -8), (12, -8), (22, 0), (17, 13), (-17, 13)], fill=SUIT, stroke=INK, sw=2.4))
    g.append(path("M-17 0 L-12 9 M17 0 L12 9", stroke=YOU, sw=2.4) + _box(0, 14, 18, 11, 3, fill=STEEL) + path("M-5 14 L5 14", stroke=YOU, sw=2.4))
    g.append(path("M-11 5 L-13 -3 L-7 -13 L0 -15 L7 -13 L13 -3 L11 5 L0 9 Z", fill="#8ea3c0", stroke=INK, sw=2.4))
    g.append(path("M-8 -6 Q0 -14 8 -6 L6 -2 Q0 -7 -6 -2 Z", fill=YOU) + path("M0 0 L0 7", stroke=INK, sw=1.4))
    # Its right side breaks up into the stealth field.
    for x, y, size, op in [(20, 6, 6, 1.0), (25, -2, 5, 0.9), (16, 16, 5.5, 0.95), (22, 17, 4, 0.8), (29, 8, 4, 0.8), (28, 23, 3.4, 0.7), (15, 27, 4.4, 0.9),
                           (21, 33, 3.4, 0.7), (33, -7, 3, 0.65), (35, 15, 3, 0.55), (25, -13, 3.4, 0.7), (31, 31, 2.6, 0.5), (38, 3, 2.4, 0.45), (13, 38, 2.6, 0.5)]:
        g.append(f'<rect x="{f(x - size / 2)}" y="{f(y - size / 2)}" width="{f(size)}" height="{f(size)}" fill="{YOU}" opacity="{op}"/>')
    return "".join(g)


GHOST_DEFS = f'<radialGradient id="ghostField"><stop offset="0" stop-color="{YOU}" stop-opacity="0.3"/><stop offset="0.8" stop-color="{YOU}" stop-opacity="0.12"/><stop offset="1" stop-color="{YOU}" stop-opacity="0"/></radialGradient>'


def bulwark_mech() -> str:
    g = [_both(lambda s: poly([(s * 24, -20), (s * 37, -17), (s * 41, -4), (s * 41, 8), (s * 36, 19), (s * 24, 17)], fill="url(#metal)", stroke=INK, sw=2.6)
               + path(f"M{s * 39.5} -4 L{s * 39.5} 8", stroke=YOU, sw=3.4) + path(f"M{s * 30} -13 L{s * 34} -4 L{s * 34} 8 L{s * 30} 14", stroke="#8296b2", sw=1.6))]
    # A thick wedge of front armor.
    g.append(poly([(-13, -38), (13, -38), (26, -22), (28, 14), (17, 30), (-17, 30), (-28, 14), (-26, -22)], fill=METAL_2, stroke=INK, sw=3))
    g.append(poly([(-13, -38), (13, -38), (26, -22), (20, -10), (0, -16), (-20, -10), (-26, -22)], fill="#f4f9ff", stroke=INK, sw=2.4))
    g.append(poly([(-7, -39), (7, -39), (9, -31), (-9, -31)], fill=YOU, stroke=INK, sw=1.8))
    g.append(_both(lambda s: path(f"M{s * 14} -31 L{s * 22} -21", stroke=YOU, sw=3)))
    g.append(poly([(-10, -8), (10, -8), (13, 2), (10, 20), (-10, 20), (-13, 2)], fill="url(#metal)", stroke=INK, sw=2.4))
    g.append(path("M-4 -1 L-4 10 M4 -1 L4 10", stroke=YOU, sw=2.8) + path("M-7 25 L7 25", stroke=YOU, sw=3))
    g.append(_both(lambda s: _box(s * 19, 3, 7, 20, 3, fill=STEEL) + _box(s * 19, -9, 5, 7, 1.4, fill=SUIT, sw=1.6)))
    return "".join(g)


def bulwark_mech_legs() -> str:
    """Four legs, one in each quarter; opposite corners step together."""
    g = ""
    for sx in (-1, 1):
        for sy in (-1, 1):
            d = f"M{sx * 14} {sy * 12} L{sx * 27} {sy * 26} L{sx * 34} {sy * 36}"
            g += path(d, stroke=INK, sw=13) + path(d, stroke=STEEL, sw=8)
            g += poly([(sx * 24, sy * 24), (sx * 36, sy * 23), (sx * 44, sy * 36), (sx * 41, sy * 46), (sx * 28, sy * 43)], fill="url(#metal)", stroke=INK, sw=2.6)
            g += path(f"M{sx * 30} {sy * 29} L{sx * 38} {sy * 38}", stroke="#8296b2", sw=1.8)
    return g


def breacher_titan() -> str:
    """170 across. The treads and the drill's thread turn, so the game draws those lines."""
    g = [_both(lambda s: _box(s * 44, 20, 25, 88, 5, fill="#1b263b", sw=3) + _box(s * 44, 30, 31, 46, 6, sw=2.8)
               + path(f"M{s * 34} 40 L{s * 54} 40 M{s * 34} 20 L{s * 54} 20", stroke="#8296b2", sw=2) + _box(s * 44, 30, 7, 13, 1.6, fill=YOU, sw=1.6))]
    # Breaker arms.
    g.append(_both(lambda s: path(f"M{s * 28} -8 L{s * 50} -26 L{s * 49} -52", stroke=INK, sw=19) + path(f"M{s * 28} -8 L{s * 50} -26 L{s * 49} -52", stroke=STEEL, sw=13)
                   + _box(s * 50, -37, 17, 27, 4, sw=2.6) + path(f"M{s * 54.5} -46 L{s * 54.5} -30", stroke=YOU, sw=3.4)
                   + circle(s * 50, -21, 9, fill="url(#metal)", stroke=INK, sw=2.8) + circle(s * 50, -21, 3.4, fill=INK)
                   + poly([(s * 42, -52), (s * 35, -66), (s * 41, -80), (s * 42, -68), (s * 48, -58)], fill=METAL, stroke=INK, sw=2.6)
                   + poly([(s * 50, -58), (s * 57, -68), (s * 57, -81), (s * 66, -66), (s * 58, -51)], fill=METAL, stroke=INK, sw=2.6)))
    g.append(poly([(-16, -40), (16, -40), (4, -78), (0, -84), (-4, -78)], fill=METAL_2, stroke=INK, sw=3))
    g.append(poly([(-16, -40), (-5, -40), (-1, -80), (-4, -78)], fill="#f4f9ff", op=0.8))
    g.append(_box(0, -38, 38, 11, 3, fill=STEEL, sw=2.6))
    g.append(poly([(-20, -34), (20, -34), (35, -12), (36, 34), (22, 58), (-22, 58), (-36, 34), (-35, -12)], fill="url(#metal)", stroke=INK, sw=3.4))
    g.append(_both(lambda s: poly([(s * 14, -28), (s * 21, -26), (s * 29, -13), (s * 27, -3), (s * 15, -13)], fill=YOU, stroke=INK, sw=2)
                   + path(f"M{s * 31} 6 L{s * 31} 28 L{s * 20} 48", stroke="#8296b2", sw=2)
                   + path(f"M{s * 17} 24 Q{s * 28} 28 {s * 22} 46", stroke=INK, sw=8) + path(f"M{s * 17} 24 Q{s * 28} 28 {s * 22} 46", stroke=YOU, sw=4.4)))
    g.append(circle(0, 8, 21, fill=METAL_2, stroke=INK, sw=3) + circle(0, 7, 15, fill="url(#metal)", stroke="#8296b2", sw=1.8))
    g.append(path("M-9 1 Q0 -8 9 1", stroke="#ffffff", sw=3) + circle(0, 8, 5, fill=YOU, stroke=INK, sw=2))
    g.append(_box(0, 44, 20, 19, 2.5, fill=SUIT, sw=2.4) + path("M-7 38 L7 38 M-7 43 L7 43 M-7 48 L7 48", stroke=HEAT, sw=2.2))
    return "".join(g)


# (unit id, name, class, drawing, scale against a tile)
UNITS = [
    ("trooper_squad", "Trooper Squad", "swarm", trooper_squad, 1.05),
    ("hornet_gunship", "Hornet Gunship", "air", hornet_gunship, 1.0),
    ("aegis_walker", "Aegis Walker", "shielded", aegis_walker, 1.0),
    ("ghost_infiltrator", "Ghost Infiltrator", "cloaked", ghost_infiltrator, 0.88),
    ("bulwark_mech", "Bulwark Mech", "armored", bulwark_mech, 0.95),
    ("breacher_titan", "Breacher Titan", "titan", breacher_titan, 1.0),
]
UNIT_UNITS = {"breacher_titan": 170}
UNIT_PARTS = {"aegis_walker_legs": aegis_walker_legs, "bulwark_mech_legs": bulwark_mech_legs, "hornet_rotor": rotor}


def whole_unit(key) -> str:
    """A unit with its moving parts in place, for previews."""
    draw = {k: d for k, _n, _c, d, _s in UNITS}[key]
    if key == "hornet_gunship":
        return draw() + "".join(f'<g transform="translate({x} -4) scale(0.32)">{rotor()}</g>' for x in (-32, 32))
    legs = UNIT_PARTS.get(key + "_legs")
    thread = "".join(path(f"M{f(-15 + i * 2.9)} {-45 - i * 8} L{f(15 - i * 2.9)} {-49 - i * 8}", stroke=INK, sw=2.4) for i in range(5)) if key == "breacher_titan" else ""
    return (legs() if legs else "") + draw() + thread


# --- What a raid leaves behind --------------------------------------------------------------

def dome() -> str:
    """The Aegis shield, 200 across, drawn at its real radius: a bright rim with hexagons
    fading in toward it. The middle stays clear, so two domes over each other still show the units inside."""
    g = [circle(0, 0, 96, fill="url(#domeGlass)")]
    size, rows = 15.0, {}
    pull = lambda px, py: (px * min(1, 93 / max(1, math.hypot(px, py))), py * min(1, 93 / max(1, math.hypot(px, py))))
    for row in range(-7, 8):
        for col in range(-7, 8):
            x, y = (col + (row % 2) * 0.5) * size * math.sqrt(3), row * size * 1.5
            out = math.hypot(x, y)
            if 52 < out <= 92 - size * 0.4:
                pts = [pull(px, py) for px, py in hexagon(x, y, size - 1.2, 30)]
                rows.setdefault(0.2 if out < 68 else 0.45, []).append("M" + " L".join(f"{f(a)} {f(b)}" for a, b in pts) + " Z")
    g += [path(" ".join(cells), stroke=YOU, sw=1.3, op=op) for op, cells in sorted(rows.items())]
    g.append(circle(0, 0, 95, stroke=YOU, sw=6, op=0.25) + circle(0, 0, 95, stroke=YOU, sw=2.6) + circle(0, 0, 92, stroke="#ffffff", sw=0.9, op=0.7))
    g.append(arc(84, 205, 255, stroke="#ffffff", sw=5, op=0.55) + arc(84, 262, 269, stroke="#ffffff", sw=4, op=0.45))
    return "".join(g)


DOME_DEFS = f'<radialGradient id="domeGlass"><stop offset="0.62" stop-color="{YOU}" stop-opacity="0"/><stop offset="0.85" stop-color="{YOU}" stop-opacity="0.08"/><stop offset="1" stop-color="{YOU}" stop-opacity="0.3"/></radialGradient>'
SCORCH_DEFS = ('<radialGradient id="scorch"><stop offset="0" stop-color="#05070d" stop-opacity="0.85"/><stop offset="0.6" stop-color="#05070d" stop-opacity="0.5"/>'
               '<stop offset="1" stop-color="#05070d" stop-opacity="0"/></radialGradient>')


def damage() -> str:
    """Scorches, cracks and embers, laid over anything that's been hit. The game fades it in as health falls."""
    g = [circle(x, y, rad, fill="url(#scorch)") for x, y, rad in ((-20, -14, 21), (23, 18, 24), (13, -28, 14), (-22, 27, 15))]
    for d in ("M-37 -22 L-25 -14 L-18 -19 L-7 -5 L-12 3", "M38 24 L25 17 L20 24 L9 12 L12 4", "M16 -38 L12 -27 L18 -19", "M-25 38 L-21 27 L-28 19"):
        g.append(path(d, stroke="#05070d", sw=4.6) + path(d, stroke=HEAT, sw=1.7))
    g += [circle(x, y, 6, fill="url(#forgeEmber)") + circle(x, y, 1.7, fill="#ffe3b0") for x, y in ((-18, -19), (20, 24), (12, -27), (-7, -5))]
    return "".join(g)


EMBER_DEFS = f'<radialGradient id="forgeEmber"><stop offset="0" stop-color="{HEAT}" stop-opacity="0.9"/><stop offset="1" stop-color="{HEAT}" stop-opacity="0"/></radialGradient>'


def wreck() -> str:
    """What's left of a tower: a split, blackened plate with torn metal on it."""
    g = [circle(0, 0, 49, fill="url(#scorch)")]
    halves = ([(-45, -19), (-19, -46), (2, -44), (-6, -24), (5, -8), (-7, 8), (0, 24), (-10, 45), (-20, 44), (-46, 17)],
              [(9, -44), (21, -44), (43, -20), (45, 17), (17, 46), (-3, 44), (7, 25), (0, 9), (12, -8), (1, -24)])
    for half in halves:
        g.append(poly([(x, y + 4) for x, y in half], fill="#04070d") + poly(half, fill="#1d2738", stroke="#3b4a63", sw=1.8))
    g.append(circle(1, 0, 25, fill="#0a0f1a", stroke="#3b4a63", sw=2) + circle(1, 0, 24, fill="url(#forgeEmber)", op=0.75))
    for x, y, size, deg, tone in ((-15, -11, 19, 24, METAL_2), (16, -8, 16, -40, STEEL), (3, 13, 21, 75, METAL_2), (-19, 16, 13, -15, STEEL), (22, 21, 14, 30, METAL_2), (-28, -25, 10, 60, STEEL), (25, -28, 9, 10, METAL_2)):
        g.append(poly(_turn([(-size * 0.5, -size * 0.25), (size * 0.2, -size * 0.38), (size * 0.55, -size * 0.05), (size * 0.15, size * 0.32), (-size * 0.35, size * 0.22)], x, y, deg), fill=tone, stroke="#0a0f1a", sw=1.8))
    for d in ("M-2 -20 L4 -9 L-5 3 L2 14", "M-12 2 L-20 5", "M10 3 L18 8"):
        g.append(path(d, stroke=HEAT, sw=3.4, op=0.6) + path(d, stroke="#ffe3b0", sw=1.2))
    return "".join(g)


def wall(broken=False) -> str:
    """A barricade across a lane, facing up: three plated posts with gaps units squeeze through."""
    g = [ellipse(0, 6, 49, 19, fill="url(#shadow)")]
    for i, x in enumerate((-33, 0, 33)):
        if broken:
            deg = (-24, 9, 31)[i]
            g.append(poly(_turn([(-11, 9), (-12, -2), (-5, -8), (1, -3), (6, -10), (12, 1), (10, 10)], x, 2 + (i % 2) * 5, deg), fill="#4b5b75", stroke=INK, sw=2.4))
            g.append(path(f"M{x - 4} 4 L{x + 1} 0 L{x + 5} 5", stroke=HEAT, sw=2))
            g.append(poly(_turn([(-5, -3), (4, -4), (5, 3), (-3, 4)], x + (13, -14, -12)[i], (15, 16, -9)[i], deg * 2), fill=METAL_2, stroke=INK, sw=1.8))
            continue
        g.append(poly([(x - 14, -9), (x - 9, -16), (x + 9, -16), (x + 14, -9), (x + 14, 14), (x - 14, 14)], fill="#52657f", stroke=INK, sw=2.6))
        g.append(poly([(x - 13, -8), (x - 8.5, -15), (x + 8.5, -15), (x + 13, -8), (x + 13, 3), (x - 13, 3)], fill="url(#metal)", stroke=INK, sw=1.8))
        g.append(path(f"M{x - 7} -9 L{x + 7} -9", stroke=YOU, sw=3.4) + path(f"M{x - 9} 9 L{x + 9} 9", stroke="#2c3b55", sw=3))
        g.append(circle(x - 9, -1, 1.5, fill=INK) + circle(x + 9, -1, 1.5, fill=INK))
    if not broken:  # a light beam strung between the posts
        g.append(path("M-19 -3 L-14 -3 M14 -3 L19 -3", stroke=YOU, sw=6, op=0.35) + path("M-19 -3 L-14 -3 M14 -3 L19 -3", stroke=YOU, sw=2.4))
    return "".join(g)


def core() -> str:
    """The colony's Core: a cyan reactor in a ring of machined blocks, two tiles wide."""
    g = [circle(0, 0, 96, fill="url(#coreGlow)", op=0.35)]
    g += [arc(94, a, a + 34, stroke=YOU, sw=1.2, op=0.5) for a in range(5, 365, 45)]
    g.append(circle(0, 0, 80, fill="#0d182c", stroke="#2a4470", sw=2))
    g.append(circle(0, 0, 73, stroke="url(#metal)", sw=11) + circle(0, 0, 67, stroke="#4b6186", sw=1.6))
    g += [arc(73, a + 14, a + 31, stroke="#0d182c", sw=6) + arc(73, a + 16, a + 29, stroke=YOU, sw=3) for a in range(0, 360, 45)]
    for a in range(0, 360, 45):  # clamps
        block = _turn([(-10, -90), (10, -90), (12, -70), (7, -58), (-7, -58), (-12, -70)], 0, 0, a)
        g.append(poly(block, fill="url(#metal)", stroke="#3b5074", sw=2))
        g.append(poly(_turn([(-4.5, -84), (4.5, -84), (4.5, -72), (-4.5, -72)], 0, 0, a), fill=YOU))
    g.append(circle(0, 0, 55, fill="url(#base)", stroke=YOU, sw=2.2))
    g += [arc(47, a + 5, a + 40, stroke=YOU, sw=6) for a in range(0, 360, 45)]
    g.append(poly(hexagon(0, 0, 37, 30), fill="#123250", stroke=METAL_2, sw=2.4))
    g += [arc(28, a + 4, a + 26, stroke=YOU, sw=4, op=0.9) for a in range(0, 360, 30)]
    g.append(circle(0, 0, 34, fill="url(#coreGlow)") + circle(0, 0, 16, stroke="#ffffff", sw=2, op=0.8))
    g.append(circle(0, 0, 9, fill="#ffffff"))
    return "".join(g)


def pad() -> str:
    """A build pad: a machined plate on the stone, with clamps on its sides."""
    g = [ellipse(2, 5, 50, 48, fill="url(#shadow)")]
    for deg in (0, 90, 180, 270):
        g.append(poly(_turn([(-7, -47), (7, -47), (9, -38), (-9, -38)], 0, 0, deg), fill="#52657f", stroke="#1a2740", sw=1.4))
    cut = [(-33, -42), (33, -42), (42, -33), (42, 33), (33, 42), (-33, 42), (-42, 33), (-42, -33)]
    g.append(poly(cut, fill="#24344f", stroke="#5d7391", sw=1.6))
    inner = [(-22, -35), (22, -35), (35, -22), (35, 22), (22, 35), (-22, 35), (-35, 22), (-35, -22)]
    g.append(poly(inner, fill="#64788f", stroke="#16223a", sw=2))
    g.append(poly([(x * 0.84, y * 0.84) for x, y in inner], fill="#71869e", stroke="#8ea3b8", sw=1.0))
    g.append(path("M-20 -26 L-26 -20 M20 -26 L26 -20 M-20 26 L-26 20 M20 26 L26 20", stroke="#24344f", sw=2.6))
    return "".join(g)


def pad_light() -> str:
    """The pad's cyan corners, drawn apart so the game can brighten and dim them."""
    g = []
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        d = f"M{sx * 40.5} {sy * 18} L{sx * 40.5} {sy * 32} L{sx * 32} {sy * 40.5} L{sx * 18} {sy * 40.5}"
        g.append(path(d, stroke=YOU, sw=8, op=0.25) + path(d, stroke=YOU, sw=3.4) + path(d, stroke="#ffffff", sw=1.0, op=0.8))
    return "".join(g)


def doc(width, height, body, extra_defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">'
            f"<defs>{DEFS}{extra_defs}</defs>{body}</svg>")


def halo() -> str:
    """A white glow; the game tints it with a class color."""
    return ('<radialGradient id="glow"><stop offset="0" stop-color="#ffffff" stop-opacity="0.9"/>'
            '<stop offset="0.45" stop-color="#ffffff" stop-opacity="0.35"/>'
            '<stop offset="1" stop-color="#ffffff" stop-opacity="0"/></radialGradient>'
            + circle(0, 0, 50, fill="url(#glow)"))


def light() -> str:
    """Every scrap of light the effects draw, in one texture so hundreds of them
    cost one draw call. White; the game tints them. Four cells of 100 across and
    two down: glow, ring, splinter, mark; beam, spark, sound ring, flak puff with a
    solid patch in its corner for bars. client/game/art.gd holds the cells."""
    cell = lambda col, row, body: f'<g transform="translate({col * 100 - 150} {row * 100 - 50})">{body}</g>'
    defs = ('<radialGradient id="glow"><stop offset="0" stop-color="#ffffff" stop-opacity="0.9"/>'
            '<stop offset="0.45" stop-color="#ffffff" stop-opacity="0.35"/><stop offset="1" stop-color="#ffffff" stop-opacity="0"/></radialGradient>'
            '<radialGradient id="spark"><stop offset="0" stop-color="#ffffff"/><stop offset="0.3" stop-color="#ffffff" stop-opacity="0.95"/>'
            '<stop offset="0.5" stop-color="#ffffff" stop-opacity="0.3"/><stop offset="1" stop-color="#ffffff" stop-opacity="0"/></radialGradient>'
            '<linearGradient id="beam" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff" stop-opacity="0"/>'
            '<stop offset="0.36" stop-color="#ffffff" stop-opacity="0.35"/><stop offset="0.5" stop-color="#ffffff"/>'
            '<stop offset="0.64" stop-color="#ffffff" stop-opacity="0.35"/><stop offset="1" stop-color="#ffffff" stop-opacity="0"/></linearGradient>')
    ring = circle(0, 0, 44, stroke="#ffffff", sw=8, op=0.12) + circle(0, 0, 44, stroke="#ffffff", sw=4, op=0.35) + circle(0, 0, 44, stroke="#ffffff", sw=1.8)
    splinter = (poly([(0, -44), (13, -4), (2, 40), (-11, 8)], fill="#ffffff", op=0.5) + poly([(0, -44), (3, 0), (-11, 8)], fill="#ffffff", op=0.75)
                + path("M0 -44 L3 0 L2 40", stroke="#ffffff", sw=2))
    song = "".join(ellipse(0, 0, 45 - i * 8, 45 - i * 8, stroke="#ffffff", sw=1.6, op=0.95 - i * 0.3) for i in range(3))
    mark = "".join(path(f"M{f(a[0])} {f(a[1])} L{f(b[0])} {f(b[1])} L{f(d[0])} {f(d[1])}", stroke="#ffffff", sw=sw, op=op)
                   for deg in range(45, 405, 90) for sw, op in ((10, 0.25), (5, 1.0))
                   for a, b, d in [_turn([(-13, -30), (0, -42), (13, -30)], 0, 0, deg)])
    spikes = [((38 if i % 2 == 0 else 21) * (1 + 0.14 * math.sin(i * 2.7)) * math.cos(math.radians(i * 18)),
               (38 if i % 2 == 0 else 21) * (1 + 0.14 * math.sin(i * 2.7)) * math.sin(math.radians(i * 18))) for i in range(20)]
    puff = poly(spikes, fill="#ffffff", op=0.35) + poly([(x * 0.7, y * 0.7) for x, y in spikes], fill="#ffffff", op=0.55) + circle(0, 0, 12, fill="#ffffff")
    return defs + "".join([
        cell(0, 0, circle(0, 0, 48, fill="url(#glow)")), cell(1, 0, ring), cell(2, 0, splinter),
        cell(0, 1, '<rect x="-49" y="-46" width="98" height="92" fill="url(#beam)"/>'), cell(1, 1, circle(0, 0, 46, fill="url(#spark)")), cell(2, 1, song), cell(3, 0, mark),
        cell(3, 1, puff + '<rect x="-48" y="-47" width="8" height="8" fill="#ffffff"/>')])


def sprite_svg(drawing: str, size=100, defs="", height=None) -> str:
    """A standalone sprite, size units across (and high, unless height is given), centered on (0, 0)."""
    high = height or size
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{f(size)}" height="{f(high)}" '
            f'viewBox="{f(-size / 2)} {f(-high / 2)} {f(size)} {f(high)}"><defs>{DEFS}{defs}</defs>{drawing}</svg>\n')


def sprite_files() -> dict[str, str]:
    """Every sprite the game loads, by path under client/art/."""
    files = {}
    for faction, cast in FACTIONS.items():
        for key, _name, _kind, draw, _scale in cast:
            files[f"aliens/{faction}/{key}.svg"] = sprite_svg(draw(), ALIEN_UNITS.get(key, 100), CHORUS_DEFS if faction == "chorus" else "")
    files["towers/base.svg"] = sprite_svg(tower_base(), 100)
    files["towers/pad.svg"] = sprite_svg(pad(), 100)
    files["towers/pad_light.svg"] = sprite_svg(pad_light(), 100)
    for key, _name, draw in TOWERS:
        files[f"towers/{key}.svg"] = sprite_svg(draw(), 140)
    for key, _name, _kind, draw, _scale in UNITS:
        files[f"units/{key}.svg"] = sprite_svg(draw(), UNIT_UNITS.get(key, 100), GHOST_DEFS if key == "ghost_infiltrator" else "")
    for key, draw in UNIT_PARTS.items():
        files[f"units/parts/{key}.svg"] = sprite_svg(draw(), 100)
    files["fx/dome.svg"] = sprite_svg(dome(), 200, DOME_DEFS)
    files["fx/damage.svg"] = sprite_svg(damage(), 100, SCORCH_DEFS + EMBER_DEFS)
    files["towers/wreck.svg"] = sprite_svg(wreck(), 100, SCORCH_DEFS + EMBER_DEFS)
    files["walls/wall.svg"] = sprite_svg(wall(), 100)
    files["walls/wall_broken.svg"] = sprite_svg(wall(broken=True), 100)
    files["core/core.svg"] = sprite_svg(core(), 200)
    for kind in CLASSES:
        files[f"icons/{kind}.svg"] = sprite_svg(class_icon(kind), 26)
    files["fx/halo.svg"] = sprite_svg(halo(), 100)
    files["fx/light.svg"] = sprite_svg(light(), 400, height=200)
    for wear in (1, 2, 3):
        files[f"fx/cathedral_{wear}.svg"] = sprite_svg(cathedral(wear), ALIEN_UNITS["hive_carrier"], CHORUS_DEFS)
    import world  # it draws with the shapes above
    files |= world.files(sprite_svg)
    files["fx/geode_back.svg"] = sprite_svg(geode(back=True), 100, CHORUS_DEFS)
    return files
