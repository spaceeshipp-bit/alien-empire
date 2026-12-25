#!/usr/bin/env python3
"""The base's buildings, drawn in code as SVG (D-048, docs/ART.md).

Same rules as sprites.py, but seen from above at a slant, so a building shows its
roof and its front. Shapes are placed in space (x to the right, y toward the
player, z up; 100 units is a tile) and flattened by Doc.p(). Light comes from the
upper left. Every building has four looks, from levels 1, 5, 10 and 15: each adds
parts to the one before, so a colony shows its history."""
from __future__ import annotations

import math

from sprites import CLAN, HEAT, HIVE, ION, METAL, YOU, YOU_DEEP, f

KY, KZ = 0.80, 0.74          # how much of the depth and the height the eye sees
INK = "#0a1322"
DARK, DARK_2 = "#24344f", "#17233a"
STEEL, SLATE = "#8ea5c2", "#566b8a"
GLASS, GLASS_LIT, GLASS_DARK = "#8b6bff", "#d9c9ff", "#3f2596"
LOOKS = (1, 5, 10, 15)


def _rgb(c: str) -> tuple[int, ...]:
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4))


def mix(a: str, b: str, t: float) -> str:
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(_rgb(a), _rgb(b)))


def lit(c: str, t: float) -> str:
    """Lighter for t over 0, darker below."""
    return mix(c, "#ffffff", t) if t >= 0 else mix(c, "#060d1a", -t)


def ngon(x, y, r, n=6, rot=0.0):
    return [(x + r * math.cos(math.radians(360 * i / n + rot)), y + r * math.sin(math.radians(360 * i / n + rot))) for i in range(n)]


def box(x, y, w, d, chip=0.0):
    """A rectangle around (x, y); chip cuts its corners."""
    a, b, c = w / 2, d / 2, chip
    if not c:
        return [(x - a, y - b), (x + a, y - b), (x + a, y + b), (x - a, y + b)]
    return [(x - a + c, y - b), (x + a - c, y - b), (x + a, y - b + c), (x + a, y + b - c),
            (x + a - c, y + b), (x - a + c, y + b), (x - a, y + b - c), (x - a, y - b + c)]


class Doc:
    """One sprite: shapes in the order they're added, and the gradients they use."""

    def __init__(self, size: float, drop: float = 0.0):
        self.size, self.drop = size, drop
        self.out: list[str] = []
        self.under: list = []
        self.defs: dict[str, str] = {}

    def p(self, x, y, z=0.0):
        return x, y * KY - z * KZ + self.drop

    # --- paint
    def _def(self, kind: str, body: str, attrs: str) -> str:
        key = f"{kind}{attrs}{body}"
        if key not in self.defs:
            name = f"g{len(self.defs)}"
            self.defs[key] = f'<{kind} id="{name}"{attrs}>{body}</{kind}>'
        return "url(#" + self.defs[key].split('id="')[1].split('"')[0] + ")"

    @staticmethod
    def _stops(stops) -> str:
        return "".join(f'<stop offset="{f(o * 100) if o else 0}%" stop-color="{c}"' + (f' stop-opacity="{a}"' if a != 1 else "") + "/>"
                       for o, c, a in ((s + (1,))[:3] for s in stops))

    def across(self, *stops):
        return self._def("linearGradient", self._stops(stops), ' x1="0" y1="0" x2="1" y2="0"')

    def down(self, *stops):
        return self._def("linearGradient", self._stops(stops), ' x1="0" y1="0" x2="0" y2="1"')

    def round(self, *stops, at=(0.5, 0.5), r=0.5):
        return self._def("radialGradient", self._stops(stops), f' cx="{at[0]}" cy="{at[1]}" r="{r}"')

    def path(self, d, fill="none", stroke=None, sw=0.0, op=1.0, dash=""):
        s = f' stroke="{stroke}" stroke-width="{f(sw)}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
        s += f' stroke-dasharray="{dash}"' if dash else ""
        s += f' opacity="{op}"' if op != 1.0 else ""
        self.out.append(f'<path d="{d}" fill="{fill}"{s}/>')

    def flat(self, points, **kw):
        """A closed polygon, already on the page."""
        self.path("M" + " L".join(f"{f(x)} {f(y)}" for x, y in points) + " Z", **kw)

    def face(self, points3, **kw):
        self.flat([self.p(*q) for q in points3], **kw)

    def line(self, points3, color, sw=1.5, op=1.0, dash=""):
        d = "M" + " L".join("{} {}".format(*map(f, self.p(*q))) for q in points3)
        self.path(d, stroke=color, sw=sw, op=op, dash=dash)

    def oval(self, x, y, z, r, fill="none", stroke=None, sw=0.0, op=1.0, squash=KY, dash=""):
        cx, cy = self.p(x, y, z)
        s = f' stroke="{stroke}" stroke-width="{f(sw)}"' if stroke else ""
        s += f' stroke-dasharray="{dash}"' if dash else ""
        s += f' opacity="{op}"' if op != 1.0 else ""
        self.out.append(f'<ellipse cx="{f(cx)}" cy="{f(cy)}" rx="{f(r)}" ry="{f(r * squash)}" fill="{fill}"{s}/>')

    def glow(self, x, y, z, r, color, op=0.8, squash=1.0):
        self.oval(x, y, z, r, fill=self.round((0, color, op), (0.45, color, round(op * 0.35, 2)), (1, color, 0)), squash=squash)

    def lamp(self, x, y, z, r=2.2, color=YOU):
        self.glow(x, y, z, r * 4, color, 0.6)
        self.oval(x, y, z, r, fill=lit(color, 0.65), squash=1.0)

    # --- solids
    def shadow(self, points, z=0.0, reach=16.0):
        """What a footprint throws to its lower right."""
        self.face([(x + reach, y + reach * 0.5, z) for x, y in points], fill="#02060e", op=0.35)

    def prism(self, points, z0, z1, wall=STEEL, top=None, taper=1.0, ink=1.4, middle=None, edge=True):
        """A footprint raised from z0 to z1; its top is taper times as wide."""
        mx = middle[0] if middle else sum(q[0] for q in points) / len(points)
        my = middle[1] if middle else sum(q[1] for q in points) / len(points)
        up = [(mx + (x - mx) * taper, my + (y - my) * taper) for x, y in points]
        n = len(points)
        faces = []
        for i in range(n):
            a, b = points[i], points[(i + 1) % n]
            nx, ny = (a[0] + b[0]) / 2 - mx, (a[1] + b[1]) / 2 - my
            ln = math.hypot(b[0] - a[0], b[1] - a[1]) or 1
            ox, oy = (b[1] - a[1]) / ln, -(b[0] - a[0]) / ln
            if ox * nx + oy * ny < 0:
                ox, oy = -ox, -oy
            faces.append((oy, i, ox))
        for oy, i, ox in sorted(faces):
            if oy < -0.05 and taper > 0.93:
                continue
            j = (i + 1) % n
            shade = -0.12 - 0.30 * ox - 0.16 * max(0.0, oy) + (0.22 if oy < 0 else 0)
            c = lit(wall, max(-0.6, min(0.4, shade)))
            q = [(*points[i], z0), (*points[j], z0), (*up[j], z1), (*up[i], z1)]
            self.face(q, fill=self.down((0, lit(c, 0.10)), (1, lit(c, -0.22))), stroke=INK, sw=ink)
        top = top or lit(wall, 0.35)
        self.face([(*q, z1) for q in up], fill=self.across((0, lit(top, 0.18)), (1, lit(top, -0.10))) if top.startswith("#") else top, stroke=INK, sw=ink)
        if edge and len(up) >= 3:
            left = min(range(n), key=lambda i: up[i][0] + up[i][1])
            a, b, c = up[left - 1], up[left], up[(left + 1) % n]
            self.line([(*a, z1), (*b, z1), (*c, z1)], "#ffffff", 1.1, 0.55)

    def slab(self, x, y, w, d, z0, z1, wall=STEEL, top=None, chip=0.0, **kw):
        self.prism(box(x, y, w, d, chip), z0, z1, wall, top, **kw)

    def drum(self, x, y, r, z0, z1, wall=STEEL, top=None, r1=None, ink=1.4):
        """An upright cylinder, or a cone cut off at r1."""
        r1 = r if r1 is None else r1
        (ax, ay), (bx, by) = self.p(x, y, z0), self.p(x, y, z1)
        paint = self.across((0, lit(wall, 0.12)), (0.25, lit(wall, 0.4)), (0.6, lit(wall, -0.12)), (1, lit(wall, -0.5)))
        d = (f"M{f(ax - r)} {f(ay)} A{f(r)} {f(r * KY)} 0 0 0 {f(ax + r)} {f(ay)} L{f(bx + r1)} {f(by)} "
             f"A{f(r1)} {f(r1 * KY)} 0 0 0 {f(bx - r1)} {f(by)} Z")
        self.path(d, fill=paint, stroke=INK, sw=ink)
        top = top or lit(wall, 0.35)
        self.oval(x, y, z1, r1, fill=self.across((0, lit(top, 0.18)), (1, lit(top, -0.12))) if top.startswith("#") else top, stroke=INK, sw=ink)

    def dome(self, x, y, r, z, color=METAL, high=0.85, ink=1.4, op=1.0, shine=True):
        cx, cy = self.p(x, y, z)
        h = r * high
        paint = self.round((0, lit(color, 0.75)), (0.4, color), (1, lit(color, -0.55)), at=(0.34, 0.24), r=0.85)
        self.path(f"M{f(cx - r)} {f(cy)} A{f(r)} {f(h)} 0 0 1 {f(cx + r)} {f(cy)} A{f(r)} {f(r * KY)} 0 0 1 {f(cx - r)} {f(cy)} Z",
                  fill=paint, stroke=INK, sw=ink, op=op)
        if shine:
            self.path(f"M{f(cx - r * 0.66)} {f(cy - h * 0.38)} Q{f(cx - r * 0.45)} {f(cy - h * 0.78)} {f(cx - r * 0.02)} {f(cy - h * 0.84)}",
                      stroke="#ffffff", sw=max(1.2, r * 0.07), op=0.75)

    def ball(self, x, y, z, r, color, glow=0.8):
        if glow:
            self.glow(x, y, z, r * 2.4, color, glow)
        self.oval(x, y, z, r, fill=self.round((0, "#ffffff"), (0.45, lit(color, 0.35)), (1, color), at=(0.42, 0.38), r=0.62), squash=1.0)

    def ring(self, x, y, z, r, width, color=STEEL, squash=KY, ink=1.4):
        """A flat hoop."""
        self.oval(x, y, z, r, stroke=INK, sw=width + ink * 2, squash=squash)
        self.oval(x, y, z, r, stroke=lit(color, -0.12), sw=width, squash=squash)
        self.oval(x, y - 1, z + 1, r, stroke=lit(color, 0.45), sw=width * 0.35, squash=squash)

    def rod(self, a, b, width=3.0, color=STEEL, ink=1.2):
        self.line([a, b], INK, width + ink * 2)
        self.line([a, b], lit(color, -0.1), width)
        self.line([a, b], lit(color, 0.5), width * 0.35)

    def crystal(self, x, y, z, w, h, lean=0.0, tones=(GLASS_LIT, GLASS, GLASS_DARK)):
        fx, fy = self.p(x, y, z)
        w2, cap = w / 2, min(w * 1.1, h * 0.42)
        co, si = math.cos(math.radians(lean)), math.sin(math.radians(lean))

        def at(u, v):
            return fx + u * co - v * si, fy + u * si + v * co
        a, b, c, d, e = at(-w2, 0), at(-w2, cap - h), at(-w * 0.05, -h), at(w2, cap * 1.15 - h), at(w2, 0)
        g, i, j, k = at(-w2 * 0.3, w2 * 0.4), at(-w2 * 0.3, cap * 1.3 - h), at(w2 * 0.45, w2 * 0.3), at(w2 * 0.45, cap * 1.4 - h)
        self.flat([a, b, c, d, e, j, g], fill=tones[1], stroke=INK, sw=1.6)
        self.flat([a, b, i, g], fill=self.down((0, tones[0]), (1, mix(tones[0], tones[2], 0.6))))
        self.flat([g, i, k, j], fill=self.down((0, tones[1]), (1, mix(tones[1], tones[2], 0.6))))
        self.flat([j, k, d, e], fill=self.down((0, mix(tones[1], tones[2], 0.5)), (1, tones[2])))
        self.flat([b, c, i], fill="#ffffff", op=0.85)
        self.flat([i, c, k], fill=lit(tones[0], 0.3))
        self.flat([k, c, d], fill=tones[1])

    # --- details on a front wall (the plane y)
    def panes(self, x0, x1, y, z0, z1, count, color=YOU, gap=0.3, op=0.95):
        """A row of lit windows."""
        step = (x1 - x0) / count
        for i in range(count):
            a = x0 + step * (i + gap / 2)
            b = a + step * (1 - gap)
            self.face([(a, y, z0), (b, y, z0), (b, y, z1), (a, y, z1)], fill=self.down((0, lit(color, 0.6)), (1, color)), op=op)

    def door(self, x, y, w, h, color=YOU, dark=DARK_2):
        self.face([(x - w / 2, y, 0), (x + w / 2, y, 0), (x + w / 2, y, h), (x - w / 2, y, h)], fill=dark, stroke=INK, sw=1.4)
        self.line([(x - w / 2, y, h), (x + w / 2, y, h)], color, 2.0)

    def deck(self, points, look, color=YOU, tone="#4a5d7c"):
        """The pad a building stands on: a low plate with a lit edge that brightens with its look."""
        self.under = points  # its shadow on the ground is a picture of its own
        self.prism(points, 0, 7, wall=SLATE, top=tone, edge=False)
        mx = sum(q[0] for q in points) / len(points)
        my = sum(q[1] for q in points) / len(points)
        inner = [(mx + (x - mx) * 0.93, my + (y - my) * 0.93, 7) for x, y in points]
        if look >= 1:
            self.line([*inner, inner[0]], color, 5.0, 0.16)
        self.line([*inner, inner[0]], color, 1.3 + 0.3 * look, 0.45 + 0.17 * look, dash="" if look else "10 7")

    def svg(self) -> str:
        s, h = f(self.size), f(-self.size / 2)
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{s}" height="{s}" viewBox="{h} {h} {s} {s}">'
                f'<defs>{"".join(self.defs.values())}</defs>{"".join(self.out)}</svg>\n')


# --- The twelve ----------------------------------------------------------------------
# look is 0 to 3, for levels 1, 5, 10 and 15.

def command_nexus(d: Doc, look: int):
    d.deck(ngon(0, 0, 132, 6), look)
    d.shadow(ngon(0, 0, 98, 6), 7, 22)
    if look >= 1:
        for i in (4, 5, 3):  # the far pylons
            x, y = ngon(0, 0, 112, 6)[i % 6]
            _pylon(d, x, y, 40 + 14 * look)
    _spire(d, 240 + 14 * look)
    d.prism(ngon(0, 0, 100, 6), 7, 24, STEEL, "#b9c9de")
    d.prism(ngon(0, 0, 88, 6), 24, 62, METAL, "#dfe9f6", taper=0.74)
    # Buttresses down each slope, and lit panels between them.
    outer, inner = ngon(0, 0, 90, 6), ngon(0, 0, 63, 6)
    for i in range(6):
        d.rod((*outer[i], 25), (*inner[i], 63), 7, METAL)
    for i in (0, 1, 2):
        a, b, c, e = outer[i], outer[i + 1], inner[i + 1], inner[i]
        quad = []
        for (u, v) in ((0.2, 0.25), (0.8, 0.25), (0.74, 0.75), (0.26, 0.75)):
            low = (a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u)
            high = (e[0] + (c[0] - e[0]) * u, e[1] + (c[1] - e[1]) * u)
            quad.append((low[0] + (high[0] - low[0]) * v, low[1] + (high[1] - low[1]) * v, 24 + 38 * v))
        d.face(quad, fill=d.down((0, "#12355a"), (1, "#2a86b8")), stroke=INK, sw=1.2)
        d.line([quad[0], quad[1]], YOU, 2.4, 0.9)
        d.line([[(quad[0][k] + quad[3][k]) / 2 for k in range(3)], [(quad[1][k] + quad[2][k]) / 2 for k in range(3)]], ION, 1.6, 0.7)
    z = 62
    if look >= 2:
        d.prism(ngon(0, 0, 58, 6, 30), 62, 88, STEEL, "#c9d7e8", taper=0.86)
        d.panes(-22, 22, 46, 68, 80, 5)
        z = 88
    d.drum(0, 0, 42, z, z + 10, SLATE, DARK_2)
    d.oval(0, 0, z + 10, 34, stroke=YOU, sw=2.6)
    d.glow(0, 0, z + 14, 60 + 10 * look, YOU, 0.75)
    if look == 3:
        for i in range(3):
            x, y = ngon(0, 0, 30, 3, 90)[i]
            d.rod((x, y, z + 8), (x * 0.3, y * 0.3, z + 92), 5, METAL)
        d.ring(0, 0, z + 48, 40, 5, METAL)
        d.oval(0, 0, z + 48, 40, stroke=YOU, sw=1.8, op=0.9)
        d.ring(0, 0, z + 74, 24, 4, METAL)
        d.ball(0, 0, z + 100, 13, YOU)
    d.ball(0, 0, z + 18, 22, YOU, 0.5)
    if look >= 1:
        # A dish and masts on the shoulder.
        d.rod((-46, -22, 60), (-46, -22, 96 + 8 * look), 3, STEEL)
        d.lamp(-46, -22, 98 + 8 * look)
        d.rod((-38, -30, 60), (-38, -30, 84 + 8 * look), 2.4, STEEL)
        d.rod((48, -18, 60), (48, -18, 80), 4, STEEL)
        _dish(d, 48, -18, 88, 17)
        for i in (0, 1, 2):
            x, y = ngon(0, 0, 112, 6)[i]
            _pylon(d, x, y, 40 + 14 * look)
    d.door(0, 87 * 0.866 + 11, 26, 20)


def _spire(d: Doc, h):
    """Two blades around the beam, far over everything else in the base."""
    for side in (-1, 1):
        foot, waist, tip = (side * 92, -34), (side * 44, -34), (side * 26, -34)
        near = (side * 30, -34)
        d.face([(*foot, 7), (*waist, h * 0.55), (*tip, h), (side * 18, -34, h * 0.5), (*near, 7)], fill=d.down((0, "#6f86a6"), (1, "#222f48")), stroke=INK, sw=2.0)
        d.face([(*foot, 7), (*waist, h * 0.55), (*tip, h), (side * 34, -34, h * 0.5), (side * 62, -34, 7)], fill=d.down((0, "#b9c9de") if side < 0 else (0, "#57698a"), (1, "#3a4a68") if side < 0 else (1, "#1b263c")))
        d.line([(side * 18, -34, h * 0.5), (side * 25, -34, h * 0.93)], YOU, 3.0)
        d.line([(side * 18, -34, h * 0.5), (side * 25, -34, h * 0.93)], YOU, 9.0, 0.25)


def _pylon(d: Doc, x, y, h, color=YOU):
    d.prism(box(x, y, 20, 20, 5), 7, 14, SLATE)
    d.prism(box(x, y, 14, 14, 3), 14, h, METAL, taper=0.7)
    d.lamp(x, y, h + 5, 3.2, color)


def _dish(d: Doc, x, y, z, r, color=METAL):
    cx, cy = d.p(x, y, z)
    d.out.append(f'<g transform="translate({f(cx)} {f(cy)}) rotate(-28)">'
                 f'<ellipse cx="0" cy="0" rx="{f(r)}" ry="{f(r * 0.62)}" fill="{lit(color, -0.35)}" stroke="{INK}" stroke-width="1.6"/>'
                 f'<ellipse cx="0" cy="-1.5" rx="{f(r * 0.86)}" ry="{f(r * 0.48)}" fill="{color}"/>'
                 f'<ellipse cx="{f(r * 0.12)}" cy="0" rx="{f(r * 0.5)}" ry="{f(r * 0.24)}" fill="{lit(color, -0.2)}"/>'
                 f'<path d="M0 0 L0 {f(-r * 0.8)}" stroke="{INK}" stroke-width="3" fill="none"/>'
                 f'<circle cx="0" cy="{f(-r * 0.8)}" r="{f(r * 0.16)}" fill="{YOU}"/></g>')


ORE = ("#d6fbff", "#5fb7c9", "#23566e")


def alloy_extractor(d: Doc, look: int):
    d.deck(box(0, 0, 210, 170, 34), look)
    # The pit, cut in steps, with ore glinting at the bottom.
    d.oval(-26, 6, 7, 62, fill="#2b2f42", stroke=INK, sw=2)
    d.oval(-26, 9, 5, 52, fill="#1d2234")
    d.oval(-26, 13, 2, 40, fill="#121726")
    d.oval(-26, 17, 0, 27, fill="#070b16")
    d.glow(-26, 17, 0, 34, HEAT, 0.55, squash=0.7)
    for x, y, s in ((-66, 22, 9), (8, 26, 8), (-52, -30, 7), (-8, 48, 9), (-70, 4, 6)):
        d.crystal(x, y, 6, s, s * 1.7, x * 0.3, ORE)
    # The derrick straddles it.
    feet = [(-72, -26), (20, -26), (20, 48), (-72, 48)]
    top = (-26, 10)
    h = 96 + look * 10
    for i in (0, 1):
        d.rod((*feet[i], 7), (top[0] + (feet[i][0] - top[0]) * 0.18, top[1] + (feet[i][1] - top[1]) * 0.18, h), 6, METAL)
    d.rod((-26, 14, h - 6), (-26, 14, 10), 11, STEEL)
    for k in range(6):  # the drill's thread
        z = 14 + k * 9
        d.line([(-35 + k * 0.4, 14, z), (-17 - k * 0.4, 14, z + 5)], INK, 2.4)
    d.flat([d.p(-36, 14, 16), d.p(-16, 14, 16), d.p(-26, 14, -8)], fill=HEAT, stroke=INK, sw=1.4)
    for i in (3, 2):
        d.rod((*feet[i], 7), (top[0] + (feet[i][0] - top[0]) * 0.18, top[1] + (feet[i][1] - top[1]) * 0.18, h), 7, METAL)
    for z in (36, 64):
        s = 1 - z / h * 0.82
        d.rod((-26 - 46 * s, 10 + 38 * s, z), (-26 + 46 * s, 10 + 38 * s, z), 3.4, STEEL)
    d.slab(-26, 10, 34, 28, h - 4, h + 12, SLATE, METAL, 5)
    d.oval(-26, 10, h + 12, 9, fill=DARK, stroke=INK, sw=1.4)
    d.lamp(-26, 10, h + 20, 3, HEAT)
    # The hoist house and its ore cart.
    d.shadow(box(72, -22, 48, 62), 7)
    d.slab(72, -22, 48, 62, 7, 44, METAL, "#cbd8e8", 6)
    d.panes(56, 88, 9, 18, 30, 3, HEAT)
    d.rod((60, -30, 44), (-10, 6, h + 2), 2.4, STEEL)
    _heap(d, 70, 50, 1 + look)
    if look >= 1:
        for x in (54, 88):
            d.drum(x, -44, 11, 40, 66, STEEL)
        d.rod((14, 58, 14), (62, 40, 34), 9, SLATE)  # the belt
        for t in (0.15, 0.45, 0.75):
            d.crystal(14 + 48 * t, 58 - 18 * t, 18 + 20 * t, 7, 9, 10, ORE)
    if look >= 2:
        d.slab(72, -26, 34, 34, 44, 72, METAL, "#dfe9f6", 6)
        d.panes(58, 86, -9, 52, 64, 3)
        d.rod((-80, -58, 7), (-80, -58, 88), 4, STEEL)
        d.rod((-80, -58, 86), (-34, -36, 100), 4, HEAT)
        d.line([(-34, -36, 100), (-34, -36, 62)], INK, 1.6)
        d.crystal(-34, -36, 48, 12, 16, 0, ORE)
    if look >= 3:
        d.ring(-26, 10, h - 30, 40, 5, METAL)
        d.oval(-26, 10, h - 30, 40, stroke=HEAT, sw=1.8)
        d.lamp(72, -26, 80, 3.4)
        d.glow(-26, 14, 20, 70, HEAT, 0.35)


def _heap(d: Doc, x, y, n):
    for i, (u, v, s) in enumerate(((0, 0, 13), (-13, 5, 10), (13, 6, 11), (3, 12, 9), (-18, -6, 9))[:n + 1]):
        d.crystal(x + u, y + v, 7, s, s * 1.4, -12 + i * 9, ORE)


def fusion_reactor(d: Doc, look: int):
    d.deck(ngon(0, 0, 110, 8, 22.5), look)
    h = 34
    if look >= 1:
        for x in ((-74, 74) if look < 3 else (-78, 78)):
            _cooler(d, x, -48, 20 + look, 58 + 10 * look)
    d.shadow(ngon(0, 4, 66, 12), 7, 18)
    d.drum(0, 4, 72, 7, 20, SLATE, DARK)
    # The torus: plasma in a ring of magnets.
    d.oval(0, 4, 20, 56, stroke=INK, sw=26)
    d.oval(0, 4, 20, 56, stroke="#0e3a55", sw=22)
    d.oval(0, 4, 22, 56, stroke=ION, sw=15, op=0.9)
    d.oval(0, 4, 24, 56, stroke=YOU, sw=8)
    d.oval(0, 4, 25, 56, stroke="#ffffff", sw=3)
    d.glow(0, 4, 24, 96, YOU, 0.45, squash=0.8)
    n = 8
    ring = sorted(ngon(0, 4, 56, n, 22.5), key=lambda q: q[1])
    for i, (x, y) in enumerate(ring):
        if i == n // 2:
            _reactor_heart(d, look, h)
        a = math.atan2(y - 4, x)
        dx, dy = math.cos(a), math.sin(a)
        d.prism([(x + dx * u - dy * v, y + dy * u + dx * v) for u, v in ((-17, -7), (17, -9), (17, 9), (-17, 7))], 12, h, METAL, "#eef5fd")
        d.line([(x - dx * 8, y - dy * 8, h), (x + dx * 10, y + dy * 10, h)], YOU, 2.2, 0.9)
    d.slab(0, 84, 46, 20, 7, 24, METAL, None, 5)
    d.panes(-18, 18, 94, 11, 19, 4)
    if look >= 2:
        for x in (-92, 92):
            d.rod((x, 30, 12), (x * 0.72, 22, 22), 7, STEEL)
            d.drum(x, 34, 13, 7, 34, METAL)
            d.lamp(x, 34, 38, 3)


def _reactor_heart(d: Doc, look, h):
    top = 40 + 16 * look
    d.drum(0, 4, 26, 18, top, METAL, DARK, 22)
    d.ball(0, 4, top + 10, 17 + 2 * look, YOU, 0.9)
    if look >= 2:
        for x, y in ngon(0, 4, 26, 4, 45):
            d.rod((x, y, top - 4), (x * 0.45, 4 + (y - 4) * 0.45, top + 40), 4.5, METAL)
        d.ring(0, 4, top + 10, 30, 4, METAL)
    if look >= 3:
        d.ring(0, 4, top + 30, 20, 4, METAL)
        d.ball(0, 4, top + 46, 7, "#ffffff", 0.9)


def _cooler(d: Doc, x, y, r, h, wall=METAL):
    d.shadow(ngon(x, y, r, 10), 7)
    d.drum(x, y, r, 7, h * 0.62, wall, None, r * 0.68)
    d.drum(x, y, r * 0.68, h * 0.62, h, wall, DARK_2, r * 0.82)
    d.oval(x, y, h, r * 0.6, fill=self_glow(d, ION))
    for z in (h * 0.25,):
        d.line([(x - r * 0.84, y + r * 0.2, z), (x, y + r * 0.86, z), (x + r * 0.84, y + r * 0.2, z)], YOU, 1.8, 0.7)


def self_glow(d: Doc, color):
    return d.round((0, lit(color, 0.6)), (1, lit(color, -0.6)))


def warehouse(d: Doc, look: int):
    """The yard in front stays empty here: the game stacks the containers it holds (container_*.svg)."""
    d.deck(box(0, 0, 230, 180, 26), look)
    w = 176 + 8 * look
    d.shadow(box(0, -36, w, 76), 7, 20)
    d.slab(0, -36, w, 76, 7, 40, STEEL, None)
    # A ribbed barrel roof.
    ribs = 7
    x0, step = -w / 2, w / ribs
    tall = 30 + 5 * look
    for i in range(ribs):
        a, b = x0 + step * i, x0 + step * (i + 1)
        c = METAL if i % 2 == 0 else "#b4c6dd"
        back, front = [], []
        for k in range(9):
            t = k / 8
            y = -36 - 38 + 76 * t
            z = 40 + tall * math.sin(math.pi * t)
            back.append((a, y, z))
            front.append((b, y, z))
        d.face(back + front[::-1], fill=d.down((0, lit(c, 0.25)), (0.5, lit(c, 0.05)), (1, lit(c, -0.45))), stroke=INK, sw=1.3)
    d.line([(x0, 2, 40), (-x0, 2, 40)], YOU, 2.0, 0.8)
    doors = 3 if look < 2 else 4
    for i in range(doors):
        x = x0 + w * (i + 0.5) / doors
        d.face([(x - 17, 2, 7), (x + 17, 2, 7), (x + 17, 2, 33), (x - 17, 2, 33)], fill=DARK_2, stroke=INK, sw=1.6)
        for z in (13, 19, 25):
            d.line([(x - 15, 2, z), (x + 15, 2, z)], SLATE, 1.4)
        d.line([(x - 17, 2, 35), (x + 17, 2, 35)], HEAT if i == 0 else YOU, 2.4)
    # Yard markings.
    for x in (-84, -28, 28, 84):
        d.line([(x, 18, 7), (x, 76, 7)], "#9db0c8", 1.4, 0.5, dash="6 6")
    if look >= 1:
        for x in (-98, 98):
            d.drum(x, -24, 15, 7, 62 + 8 * look, METAL, None)
            d.dome(x, -24, 15, 62 + 8 * look, METAL, 0.7)
    if look >= 2:  # the gantry
        for x in (-104, 104):
            d.rod((x, 72, 7), (x, 72, 78), 6, HEAT)
        d.rod((-104, 72, 78), (104, 72, 78), 8, HEAT)
        d.slab(30, 72, 22, 14, 70, 84, METAL)
        d.line([(30, 74, 68), (30, 74, 46)], INK, 1.8)
    if look >= 3:
        d.slab(0, -36, 60, 34, 66, 92, METAL, "#eef5fd", 8)
        d.panes(-24, 24, -19, 74, 84, 5)
        d.lamp(-22, -36, 96)
        d.lamp(22, -36, 96)


def _hut(d: Doc, x, y, w, dep, h, color=METAL):
    """A bunkhouse: a barrel roof end-on to the player, with a lit door."""
    d.shadow(box(x, y, w, dep), 7, 10)
    n = 8
    arc = [(x - w / 2 * math.cos(math.pi * k / n), h * math.sin(math.pi * k / n)) for k in range(n + 1)]
    for k in range(n):
        (xa, za), (xb, zb) = arc[k], arc[k + 1]
        shade = 0.32 - 0.62 * (k / (n - 1))
        d.face([(xa, y - dep / 2, 7 + za), (xb, y - dep / 2, 7 + zb), (xb, y + dep / 2, 7 + zb), (xa, y + dep / 2, 7 + za)],
               fill=lit(color, shade), stroke=lit(color, shade), sw=0.6)
    d.face([(xa, y - dep / 2, 7 + za) for xa, za in arc] + [(arc[-1][0], y + dep / 2, 7), (arc[0][0], y + dep / 2, 7)][:0]
           + [(xa, y + dep / 2, 7 + za) for xa, za in reversed(arc)], stroke=INK, sw=1.4)
    for t in (0.25, 0.5, 0.75):
        d.line([(xa, y - dep / 2 + dep * t, 7 + za) for xa, za in arc], INK, 1.2, 0.45)
    d.face([(xa, y + dep / 2, 7 + za) for xa, za in arc], fill=d.down((0, lit(color, 0.1)), (1, lit(color, -0.35))), stroke=INK, sw=1.4)
    d.face([(x - 8, y + dep / 2, 7), (x + 8, y + dep / 2, 7), (x + 8, y + dep / 2, 7 + h * 0.55), (x - 8, y + dep / 2, 7 + h * 0.55)],
           fill=d.down((0, lit(YOU, 0.6)), (1, YOU_DEEP)), stroke=INK, sw=1.2)


def _flag(d: Doc, x, y, h, color=YOU):
    d.rod((x, y, 7), (x, y, h), 2.6, METAL)
    ax, ay = d.p(x, y, h - 2)
    d.path(f"M{f(ax)} {f(ay)} q12 -7 22 0 t20 -1 l-6 9 l6 9 q-10 6 -20 1 t-22 0 Z", fill=d.across((0, lit(color, 0.25)), (1, lit(color, -0.25))), stroke=INK, sw=1.3)


def barracks(d: Doc, look: int):
    d.deck(box(0, 0, 216, 176, 30), look)
    # The drill square, with chevrons.
    d.face([(-80, 28, 7), (80, 28, 7), (80, 74, 7), (-80, 74, 7)], fill="#38496a", stroke=YOU, sw=1.4, op=0.9)
    for x in (-44, 0, 44):
        d.line([(x - 13, 62, 7), (x, 42, 7), (x + 13, 62, 7)], YOU, 4, 0.55)
    if look >= 2:  # the hall behind
        d.shadow(box(0, -54, 120, 46), 7, 18)
        d.slab(0, -54, 124, 44, 7, 62 + 8 * (look - 2), STEEL, "#c3d2e6", 10)
        d.panes(-52, 52, -32, 44, 54, 8)
    huts = (-62, 0, 62) if look >= 1 else (-46, 30)
    for x in huts:
        _hut(d, x, -20, 50, 66, 34)
    if look >= 3:
        for x in (-92, 92):
            d.slab(x, -58, 32, 32, 7, 84, METAL, "#dfe9f6", 6)
            d.panes(x - 11, x + 11, -42, 62, 74, 2)
            d.slab(x, -58, 38, 38, 84, 94, STEEL, None, 7)
            d.lamp(x, -58, 99, 3)
    elif look >= 1:
        d.slab(-94, -58, 26, 26, 7, 66, METAL, "#dfe9f6", 5)
        d.panes(-104, -84, -45, 48, 58, 2)
        d.lamp(-94, -58, 71, 3)
    _flag(d, 92, 22, 70 + 10 * look)
    if look >= 2:
        _flag(d, -92, 22, 70 + 10 * look)


def vehicle_factory(d: Doc, look: int):
    d.deck(box(0, 0, 230, 184, 26), look)
    for i in range(1 + min(look, 2)):  # the stacks
        x = -84 + 26 * i
        d.drum(x, -66, 9, 7, 96 + 10 * look, STEEL, DARK_2, 7.5)
        d.line([(x - 8, -62, 84 + 8 * look), (x, -58, 84 + 8 * look), (x + 8, -62, 84 + 8 * look)], HEAT, 3)
    w = 190
    d.shadow(box(0, -24, w, 88), 7, 22)
    d.slab(0, -24, w, 88, 7, 50, SLATE, "#5c7191")
    # The saw-tooth roof with skylights: nothing else in the base has one.
    teeth = 4
    step = w / teeth
    for i in range(teeth):
        a, b = -w / 2 + step * i, -w / 2 + step * (i + 1)
        d.face([(a, -68, 50), (a, 20, 50), (a, 20, 80), (a, -68, 80)], fill=DARK, stroke=INK, sw=1.2)
        d.face([(a, -68, 80), (b, -68, 52), (b, 20, 52), (a, 20, 80)], fill=d.across((0, "#f2f7fd"), (1, "#8fa5c1")), stroke=INK, sw=1.4)
        d.face([(a + 7, -56, 76), (a + 21, -56, 68), (a + 21, 8, 68), (a + 7, 8, 76)], fill=d.down((0, lit(HEAT, 0.5)), (1, HEAT)), stroke=INK, sw=1.1)
        d.face([(a, 20, 50), (b, 20, 50), (a, 20, 80)], fill=d.down((0, "#a9bdd6"), (1, SLATE)), stroke=INK, sw=1.4)
    # The assembly door, hot inside, with a Bulwark's hull rolling out.
    d.face([(-38, 20, 7), (38, 20, 7), (38, 20, 48), (-38, 20, 48)], fill=d.down((0, "#5a2410"), (0.6, HEAT), (1, "#ffd08a")), stroke=INK, sw=2)
    d.glow(0, 34, 10, 54, HEAT, 0.6, squash=0.6)
    for x in (-70, 70):
        d.panes(x - 18, x + 18, 20, 20, 32, 4)
    for x in (-24, 24):
        d.line([(x, 22, 7), (x, 84, 7)], INK, 4)
        d.line([(x, 22, 7), (x, 84, 7)], STEEL, 1.6)
    d.slab(0, 52, 44, 34, 9, 22, DARK, SLATE, 8)
    d.slab(0, 50, 30, 24, 22, 34, METAL, "#eef5fd", 7)
    d.rod((0, 60, 29), (0, 80, 29), 5, STEEL)
    d.lamp(0, 48, 36, 2.6)
    if look >= 1:
        d.rod((-104, 40, 7), (-104, 40, 86), 6, HEAT)
        d.rod((-104, 40, 84), (-40, 52, 96), 6, HEAT)
        d.line([(-44, 52, 94), (-44, 54, 60)], INK, 1.8)
        d.slab(-44, 54, 18, 14, 48, 60, STEEL)
    if look >= 2:
        d.slab(88, 58, 36, 40, 7, 32, METAL, "#dfe9f6", 6)
        d.panes(74, 102, 78, 14, 24, 3)
    if look >= 3:
        d.slab(66, -40, 46, 34, 70, 104, METAL, "#eef5fd", 8)
        d.panes(48, 84, -23, 82, 94, 4)
        d.lamp(66, -40, 110, 3.4)


def _helipad(d: Doc, x, y, r, z=7.0, light=YOU):
    d.drum(x, y, r, z, z + 6, SLATE, "#33456a")
    d.oval(x, y, z + 6, r * 0.82, stroke=light, sw=2.6)
    d.oval(x, y, z + 6, r * 0.52, stroke="#ffffff", sw=1.6, op=0.6, dash="7 6")
    s = r * 0.34
    d.line([(x - s, y + s * 0.8, z + 6), (x, y - s, z + 6), (x + s, y + s * 0.8, z + 6)], "#ffffff", 4.5, 0.9)
    for q in ngon(x, y, r * 0.93, 6, 30):
        d.lamp(*q, z + 7, 1.6, light)


def _parked_hornet(d: Doc, x, y, z, s=1.0):
    d.oval(x + 5, y + 6, z, 22 * s, fill="#02060e", op=0.35)
    d.prism([(x - 5 * s, y - 24 * s), (x + 5 * s, y - 24 * s), (x + 9 * s, y), (x + 5 * s, y + 20 * s), (x - 5 * s, y + 20 * s), (x - 9 * s, y)], z + 4, z + 13, METAL)
    for q in (-1, 1):
        d.rod((x + 8 * s * q, y - 4 * s, z + 12), (x + 24 * s * q, y - 4 * s, z + 12), 4 * s, STEEL)
        d.oval(x + 26 * s * q, y - 4 * s, z + 15, 13 * s, fill="#bfe9f5", stroke=INK, sw=1, op=0.45)
        d.oval(x + 26 * s * q, y - 4 * s, z + 15, 3 * s, fill=DARK)
    d.oval(x, y + 11 * s, z + 14, 4.5 * s, fill=YOU, stroke=INK, sw=1)


def airfield(d: Doc, look: int):
    d.deck(box(0, 0, 240, 180, 40), look)
    # The runway crosses it on the slant.
    d.face([(-112, 72, 7), (-84, 84, 7), (112, -48, 7), (96, -72, 7)], fill="#2a3853", stroke=INK, sw=1.4)
    for t in range(9):
        a, b = t / 9 + 0.02, t / 9 + 0.07
        d.line([(-98 + 202 * a, 78 - 138 * a, 7), (-98 + 202 * b, 78 - 138 * b, 7)], "#ffffff", 2.6, 0.75)
    # Hangar with an open arch.
    d.shadow(box(-52, -40, 92, 62), 7, 14)
    n, w, y0, y1 = 10, 92, -72, -10
    arc = [(-52 - w / 2 * math.cos(math.pi * k / n), 46 * math.sin(math.pi * k / n)) for k in range(n + 1)]
    for k in range(n):
        (xa, za), (xb, zb) = arc[k], arc[k + 1]
        c = lit(METAL, 0.3 - 0.62 * k / (n - 1))
        d.face([(xa, y0, 7 + za), (xb, y0, 7 + zb), (xb, y1, 7 + zb), (xa, y1, 7 + za)], fill=c, stroke=lit(c, -0.25), sw=1)
    d.face([(x, y0, 7 + z) for x, z in arc] + [(x, y1, 7 + z) for x, z in reversed(arc)], stroke=INK, sw=1.5)
    d.face([(x, y1, 7 + z) for x, z in arc], fill=STEEL, stroke=INK, sw=1.5)
    d.face([(-52 + (x + 52) * 0.8, y1, 7 + z * 0.8) for x, z in arc], fill=d.down((0, DARK_2), (1, "#0e4a63")), stroke=YOU, sw=1.8)
    _parked_hornet(d, -52, 6, 7, 0.9)
    # The control tower.
    h = 62 + 12 * look
    d.shadow(box(74, -58, 26, 26), 7)
    d.prism(box(76, -56, 24, 24, 6), 7, h, METAL, taper=0.8)
    d.prism(ngon(76, -56, 17, 8, 22.5), h, h + 5, STEEL, taper=1.25)
    d.prism(ngon(76, -56, 21, 8, 22.5), h + 5, h + 18, "#2b7f9d", YOU_DEEP, taper=1.12)
    d.prism(ngon(76, -56, 25, 8, 22.5), h + 18, h + 23, METAL)
    d.rod((76, -56, h + 23), (76, -56, h + 40), 2.2, STEEL)
    d.lamp(76, -56, h + 42, 2.8, HEAT)
    _helipad(d, 66, 42, 36)
    if look >= 1:
        _parked_hornet(d, 66, 42, 13, 1.0)
    if look >= 2:
        _helipad(d, -14, 60, 26)
        _parked_hornet(d, -14, 60, 13, 0.8)
        d.slab(24, -62, 46, 30, 7, 34, METAL, "#dfe9f6", 5)
        d.panes(6, 42, -47, 15, 26, 5)
    if look >= 3:
        d.rod((24, -62, 34), (24, -62, 60), 4, STEEL)
        _dish(d, 24, -62, 70, 19)
        for t in range(6):
            x, y = -104 + 190 * t / 5, 62 - 128 * t / 5
            d.lamp(x, y, 10, 2.4)


def hospital(d: Doc, look: int):
    d.deck(ngon(0, 0, 108, 8, 22.5), look)
    d.shadow(box(0, -10, 120, 90), 7, 18)
    if look >= 1:  # the wards
        for x in (-66, 66):
            d.slab(x, 4, 54, 62, 7, 34 + 6 * look, METAL, "#eaf1fa", 14)
            d.panes(x - 18, x + 18, 35, 16, 27, 4)
            if look >= 2:
                d.dome(x, 2, 19, 34 + 6 * look, "#7fd8e8", 0.8)
    h = 50 + 10 * look
    d.prism(ngon(0, -8, 62, 8, 22.5), 7, 16, YOU_DEEP, None)
    d.prism(ngon(0, -8, 58, 8, 22.5), 16, h, "#eef4fb", "#f8fbff")
    d.prism(ngon(0, -8, 62, 8, 22.5), h, h + 7, METAL, "#ffffff")
    for z in ((28,) if look < 2 else (26, 44)):
        d.panes(-22, 22, 46, z, z + 9, 5)
        for q in (-1, 1):
            d.face([(q * 28, 44.5, z), (q * 51, 21, z), (q * 51, 21, z + 9), (q * 28, 44.5, z + 9)], fill=YOU, op=0.75)
    # The cross on the roof, big enough to read on a phone.
    z, a, b = h + 7, 32, 12
    cross = [(-b, -a), (b, -a), (b, -b), (a, -b), (a, b), (b, b), (b, a), (-b, a), (-b, b), (-a, b), (-a, -b), (-b, -b)]
    d.glow(0, -8, z, 60, YOU, 0.35, squash=0.8)
    d.prism([(x, y - 8) for x, y in cross], z, z + 5, YOU_DEEP, YOU, ink=1.8)
    d.door(0, 46, 24, 18)
    d.slab(0, 58, 40, 24, 16, 20, METAL, "#eef5fd", 5)  # the canopy
    if look >= 3:
        for x in (-66, 66):
            d.drum(x, -50, 13, 7, 74, METAL)
            d.oval(x, -50, 74, 9, fill=self_glow(d, YOU))
        d.oval(0, -8, h + 1, 70, stroke=YOU, sw=2.2, op=0.8)
    for x in (-30, 30):
        d.slab(x, 86, 26, 12, 7, 15, "#3b8c6e", "#58c498", 3)


def watchtower(d: Doc, look: int):
    """The dish on top is a sprite of its own (radar.svg) that the game turns."""
    d.deck(ngon(0, 0, 84, 6, 30), look)
    d.shadow(box(6, 0, 50, 44), 7, 40)
    d.prism(ngon(0, 0, 56, 6, 30), 7, 26, SLATE, "#b4c6dd", taper=0.86)
    d.panes(-20, 20, 47, 12, 20, 4)
    h = 118 + 14 * look
    feet = [(-32, -26), (32, -26), (32, 28), (-32, 28)]
    ts = 0.52

    def leg(i, z):
        t = (z - 26) / (h - 26)
        return feet[i][0] * (1 - t * ts), feet[i][1] * (1 - t * ts), z
    for i in (0, 1):
        d.rod(leg(i, 26), leg(i, h), 5, STEEL)
    levels = [26, 56, 84, h]
    for a, b in zip(levels, levels[1:]):
        d.line([leg(0, a), leg(1, b)], SLATE, 2.6)
    if look >= 1:  # the lift shaft
        d.prism(box(0, 0, 16, 14, 3), 26, h, METAL, taper=0.9)
        for z in (50, 80, 108):
            d.lamp(0, 8, z, 2)
    for a, b in zip(levels, levels[1:]):
        d.rod(leg(3, a), leg(2, b), 2.8, STEEL)
        d.rod(leg(2, a), leg(3, b), 2.8, STEEL)
    for i in (3, 2):
        d.rod(leg(i, 26), leg(i, h), 6, METAL)
    d.prism(ngon(0, 0, 30, 8, 22.5), h, h + 6, STEEL, taper=1.4)
    d.prism(ngon(0, 0, 38, 8, 22.5), h + 6, h + 22, "#2b7f9d", YOU_DEEP, taper=1.06)
    d.line([(-34, 16, h + 14), (-14, 35, h + 14), (14, 35, h + 14), (34, 16, h + 14)], lit(YOU, 0.5), 4, 0.9)
    d.prism(ngon(0, 0, 45, 8, 22.5), h + 22, h + 29, METAL, "#eef5fd")
    d.drum(0, 0, 9, h + 29, h + 40, STEEL)
    if look >= 2:
        for x in (-34, 34):
            d.rod((x, -6, h + 28), (x, -6, h + 58), 2.4, STEEL)
            d.lamp(x, -6, h + 60, 2.6, HEAT)
    if look >= 3:
        for x in (-62, 62):
            d.slab(x, 26, 26, 24, 7, 48, METAL, "#eef5fd", 5)
            d.panes(x - 9, x + 9, 38, 30, 40, 2)
            d.lamp(x, 26, 53, 2.8)


def relay_hall(d: Doc, look: int):
    """Teal, because it belongs to your guild: a round hall under a ring that calls to them."""
    d.deck(ngon(0, 0, 112, 10, 18), look, CLAN)
    h = 40
    ring_z = 104 + 10 * look
    # The ring stands behind the hall, so the hall is drawn over its foot.
    cx, cy = d.p(0, -30, ring_z)
    r = 48 + 5 * look
    d.glow(0, -30, ring_z, r * 1.5, CLAN, 0.45)
    for sw, c in ((17, INK), (13, SLATE), (9, METAL)):
        d.out.append(f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" fill="none" stroke="{c}" stroke-width="{sw}"/>')
    d.out.append(f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r - 6)}" fill="none" stroke="{CLAN}" stroke-width="3"/>')
    d.out.append(f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r * 0.62)}" fill="none" stroke="{lit(CLAN, 0.4)}" stroke-width="1.6" stroke-dasharray="5 7" opacity="0.8"/>')
    d.out.append(f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r * 0.36)}" fill="none" stroke="{lit(CLAN, 0.4)}" stroke-width="1.6" opacity="0.8"/>')
    d.ball(0, -30, ring_z, 8 + look, CLAN, 0.8)
    for a in range(0, 360, 45):
        x, y = cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))
        d.out.append(f'<circle cx="{f(x)}" cy="{f(y)}" r="4.6" fill="{DARK}" stroke="{INK}" stroke-width="1.2"/><circle cx="{f(x)}" cy="{f(y)}" r="2.2" fill="{lit(CLAN, 0.5)}"/>')
    d.shadow(ngon(0, 8, 70, 12), 7, 18)
    d.drum(0, 8, 80, 7, 15, SLATE)
    d.drum(0, 8, 70, 15, h, METAL, "#c3d2e6")
    # Columns round the front.
    for a in range(15, 180, 25):
        x, y = 74 * math.cos(math.radians(a)), 8 + 74 * math.sin(math.radians(a))
        d.drum(x, y, 5, 15, h + 2, METAL)
    d.panes(-20, 20, 78, 16, 32, 3, CLAN)
    d.drum(0, 8, 78, h, h + 7, STEEL, "#dfe9f6")
    d.oval(0, 8, h + 7, 66, stroke=CLAN, sw=2.4)
    d.dome(0, 8, 46, h + 7, mix(CLAN, METAL, 0.45), 0.62)
    for a in (-0.5, 0, 0.5):
        d.line([(46 * a * 1.6, 8 + 36 * math.cos(a), h + 9), (30 * a, 8, h + 38)], lit(CLAN, 0.5), 1.4, 0.7)
    if look >= 1:
        for x in (-90, 90):
            _flag(d, x - 12, 30, 78 + 6 * look, CLAN)
    if look >= 2:
        for x in (-78, 78):
            _pylon(d, x, -48, 72 + 10 * (look - 2), CLAN)
    if look >= 3:
        for x in (-44, 44):
            d.slab(x, 88, 34, 22, 7, 28, METAL, "#eef5fd", 5)
            d.panes(x - 12, x + 12, 99, 12, 21, 3, CLAN)


def resonance_chamber(d: Doc, look: int):
    """An open bowl of Chorus glass pipes around two tines. The glass that sings between
    them is a sprite of its own (glass_heart.svg), so the game can color and float it."""
    d.deck(ngon(0, 0, 130, 12, 15), look, GLASS_LIT)
    d.shadow(ngon(0, 0, 96, 12), 7, 16)
    d.drum(0, 0, 106, 7, 18, SLATE, "#3a4568")
    d.oval(0, 0, 18, 92, fill=d.round((0, "#6b3fe6"), (0.6, "#2c1d63"), (1, "#141a35")), stroke=INK, sw=2)
    for r in (74, 54, 34):  # sound rings cut in the floor
        d.oval(0, 0, 18, r, stroke=GLASS_LIT, sw=1.8, op=0.75)
    d.glow(0, 0, 18, 90, GLASS, 0.7, squash=0.8)
    # Organ pipes of glass round the back, tallest in the middle.
    pipes = 9 + 2 * look
    spots = []
    for i in range(pipes):
        a = math.radians(188 + 164 * i / (pipes - 1))
        mid = 1 - abs(i / (pipes - 1) - 0.5) * 2
        spots.append((94 * math.cos(a), 94 * math.sin(a), 44 + (46 + 14 * look) * mid ** 0.8, i))
    for x, y, h, i in sorted(spots, key=lambda q: q[1]):
        d.crystal(x, y, 16, 17, h * KZ + 14, x * 0.10, (GLASS_LIT, GLASS, GLASS_DARK) if i % 2 == 0 else ("#c9f4ff", "#5b8fe0", "#2a3a8f"))
    # The tuning fork: metal tines out of one block.
    h = 112 + 16 * look
    d.drum(0, -2, 28, 18, 32, METAL, DARK)
    for x in (-25, 25):
        d.prism(box(x, -2, 14, 16, 4), 26, h, METAL, "#ffffff", taper=0.9)
        d.line([(x, 6, 40), (x * 0.99, 5.4, h - 8)], GLASS_LIT, 2.6, 0.9)
        d.lamp(x * 0.98, -2, h + 5, 3.4, GLASS_LIT)
    d.slab(0, -2, 64, 18, 26, 38, METAL, "#eef5fd", 5)
    if look >= 2:
        d.ring(0, -2, h * 0.62, 56, 4.5, METAL)
        d.oval(0, -2, h * 0.62, 56, stroke=GLASS_LIT, sw=1.8)
    # The near rim: low steps, and glass growing over it.
    for i in range(1 + look):
        for q in (-1, 1):
            a = math.radians(90 - q * (24 + 19 * i))
            d.crystal(100 * math.cos(a), 98 * math.sin(a), 14, 12 + 2 * (i % 2), 20 + 6 * look - 3 * i, q * 14)
    d.slab(0, 104, 40, 18, 7, 13, METAL, "#dfe9f6", 4)
    d.slab(0, 94, 32, 14, 13, 19, METAL, "#eef5fd", 4)
    if look >= 3:
        for x in (-112, 112):
            d.crystal(x, 10, 7, 24, 78, x * 0.06)


def rift_gate(d: Doc, look: int):
    """A tear in the world, held open. The game draws the light inside the arch (rift.svg)."""
    d.deck(ngon(0, 10, 140, 10, 18), look, HIVE, "#3b4263")
    d.glow(0, 24, 7, 120, HIVE, 0.5, squash=0.7)
    # Broken ground the light leaks through.
    for pts in (((-20, 60), (-52, 78), (-60, 100)), ((14, 62), (36, 84), (30, 106)), ((-60, 30), (-96, 40), (-118, 30)), ((62, 26), (92, 44), (120, 40))):
        line = [(x, y, 7) for x, y in pts]
        d.line(line, HIVE, 7, 0.3)
        d.line(line, HIVE, 3, 0.95)
        d.line(line, "#ffd9f6", 1.1)
    for i, (x, y, h, lean) in enumerate(((-112, -20, 64, -14), (110, -24, 72, 13), (-126, 14, 40, -20), (126, 16, 44, 22), (-96, -44, 90, -8), (96, -46, 84, 9))[:2 + look * 2 if look < 3 else 6]):
        d.crystal(x, y, 7, 22, h, lean, ("#ffc4f0", "#b04ae0", "#4a1c86"))
    # Two leaning horns of black iron, ribbed, that all but meet at the top.
    h = 168 + 12 * look
    for q in (-1, 1):
        d.prism(box(q * 74, 0, 54, 46, 10), 7, 26, SLATE, "#7f93b3")
        d.prism(box(q * 74, 0, 42, 36, 8), 26, 38, STEEL)
    joints = [(74, 38, 20), (86, 74, 19), (82, 112, 17), (62, 146, 14), (30, h, 9)]
    for q in (-1, 1):
        for (xa, za, wa), (xb, zb, wb) in zip(joints, joints[1:]):
            (ax, ay), (bx, by) = d.p(q * xa, 0, za), d.p(q * xb, 0, zb)
            ln = math.hypot(bx - ax, by - ay)
            nx, ny = -(by - ay) / ln, (bx - ax) / ln
            quad = [(ax + nx * wa, ay + ny * wa), (bx + nx * wb, by + ny * wb), (bx - nx * wb, by - ny * wb), (ax - nx * wa, ay - ny * wa)]
            d.flat(quad, fill=d.across((0, "#9db4d2"), (0.45, "#50658a"), (1, "#1d2a45")), stroke=INK, sw=1.8)
            inner = 1 if nx * q < 0 else -1
            d.path(f"M{f(ax + nx * wa * 0.72 * inner)} {f(ay + ny * wa * 0.72 * inner)} L{f(bx + nx * wb * 0.72 * inner)} {f(by + ny * wb * 0.72 * inner)}", stroke=HIVE, sw=4)
            d.path(f"M{f(ax + nx * wa * 0.72 * inner)} {f(ay + ny * wa * 0.72 * inner)} L{f(bx + nx * wb * 0.72 * inner)} {f(by + ny * wb * 0.72 * inner)}", stroke="#ffd9f6", sw=1.4)
        for x, z, w in joints[1:-1]:
            cx, cy = d.p(q * x, 0, z)
            d.out.append(f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(w * 0.86)}" fill="{SLATE}" stroke="{INK}" stroke-width="1.8"/>'
                         f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(w * 0.44)}" fill="{YOU}" stroke="{INK}" stroke-width="1.2"/>')
    d.crystal(0, 0, h + 2, 20 + 3 * look, 38 + 8 * look, 0, ("#ffe3f9", "#ff6fdf", "#7a2bb0"))
    # Steps up to it, and the clamps that hold it.
    d.slab(0, 62, 86, 24, 7, 13, STEEL, "#a9bdd6", 6)
    d.slab(0, 44, 70, 24, 13, 20, STEEL, "#c3d2e6", 6)
    if look >= 1:
        for q in (-1, 1):
            d.rod((q * 122, 62, 7), (q * 90, 6, 72), 6, METAL)
            d.prism(box(q * 122, 64, 26, 24, 6), 7, 24, METAL)
            d.lamp(q * 122, 64, 28, 3)
    if look >= 3:
        for q in (-1, 1):
            _pylon(d, q * 60, 84, 60)


def research_lab(d: Doc, look: int):
    """White halls round a dark drum, and in its open top a small sun with rings turning about it."""
    d.deck(ngon(0, 0, 112, 8, 22.5), look, ION)
    h = 46 + 6 * look
    for x in (-72, 72):  # tanks of what is being tried
        d.drum(x, -46, 14, 7, 16, SLATE)
        d.drum(x, -46, 11, 16, 58 + 8 * look, "#2f7fd0", lit(ION, 0.35))
        d.drum(x, -46, 14, 58 + 8 * look, 66 + 8 * look, METAL, "#eef5fd")
    d.shadow(ngon(0, -4, 66, 10), 7, 20)
    if look >= 1:  # the wings
        for x in (-66, 66):
            d.slab(x, 18, 50, 52, 7, 30 + 4 * look, METAL, "#eaf1fa", 10)
            d.panes(x - 17, x + 17, 44, 14, 23, 3, ION)
    d.drum(0, -4, 64, 7, 16, SLATE)
    d.drum(0, -4, 58, 16, h, METAL, "#c3d2e6")
    d.panes(-26, 26, 53, 26, 38, 5, ION)
    d.drum(0, -4, 63, h, h + 8, STEEL, "#22324d")
    z = h + 8
    d.oval(0, -4, z, 50, fill=d.round((0, "#2a6fc0"), (0.7, "#16305c"), (1, "#0f1d38")), stroke=ION, sw=2.2)
    top = z + 34 + 4 * look
    for q in (-1, 1):  # the arms that hold the rings
        d.rod((q * 54, -4, z), (q * 46, -4, top + 6), 5, METAL)
    d.glow(0, -4, top, 54 + 6 * look, ION, 0.6)
    cx, cy = d.p(0, -4, top)
    for i in range(2 + (look >= 2)):
        turn = (-24, 24, 90)[i]
        for sw, c in ((6, INK), (3.4, "#e8f3ff")):
            d.out.append(f'<ellipse cx="{f(cx)}" cy="{f(cy)}" rx="{f(44 + 2 * look)}" ry="13" fill="none" stroke="{c}" stroke-width="{sw}" transform="rotate({turn} {f(cx)} {f(cy)})"/>')
    d.ball(0, -4, top, 12 + 1.5 * look, "#bfe0ff", 0.9)
    d.door(0, 60, 24, 17)
    if look >= 3:
        for x in (-40, 40):
            d.slab(x, 84, 32, 20, 7, 24, METAL, "#eef5fd", 5)
            d.lamp(x, 84, 27, 3, ION)


BUILDINGS = {
    "command_nexus": (command_nexus, 360, 40),
    "alloy_extractor": (alloy_extractor, 260, 24),
    "fusion_reactor": (fusion_reactor, 260, 24),
    "warehouse": (warehouse, 260, 24),
    "barracks": (barracks, 280, 24),
    "vehicle_factory": (vehicle_factory, 260, 24),
    "airfield": (airfield, 280, 34),
    "hospital": (hospital, 260, 24),
    "watchtower": (watchtower, 300, 74),
    "relay_hall": (relay_hall, 300, 54),
    "resonance_chamber": (resonance_chamber, 320, 44),
    "research_lab": (research_lab, 280, 44),
    "rift_gate": (rift_gate, 380, 60),
}


# --- Parts the game moves -----------------------------------------------------------------

def _container(color: str, lamp: str) -> str:
    d = Doc(40, 6)
    d.shadow(box(0, 0, 30, 16), 0, 4)
    d.slab(0, 0, 30, 16, 0, 14, color, lit(color, 0.3), ink=1.2)
    for x in (-9, -3, 3, 9):
        d.line([(x, 8, 1), (x, 8, 13)], INK, 1, 0.5)
        d.line([(x, -8, 14), (x, 8, 14)], INK, 0.9, 0.3)
    d.oval(-11.5, 8, 7, 1.7, fill=lamp, squash=1.0)
    return d.svg()


def _drone() -> str:
    d = Doc(48)
    for x, y in ((-15, -13), (15, -13), (15, 13), (-15, 13)):
        d.rod((0, 0, 0), (x, y, 0), 3, STEEL, 0.9)
    for x, y in ((-15, -13), (15, -13), (15, 13), (-15, 13)):
        d.oval(x, y, 1, 7.5, fill="#bfe9f5", stroke=INK, sw=0.9, op=0.55)
        d.oval(x, y, 1, 1.8, fill=INK)
    d.prism(box(0, 0, 17, 17, 5), -2, 5, METAL, "#eef5fd", ink=1.2)
    d.ball(0, 0, 5, 3.6, YOU, 0.6)
    return d.svg()


def _scaffold(size: float) -> str:
    """Around a building being upgraded: posts and rails in work orange, seen over it."""
    d = Doc(260, 24)
    p = box(0, 0, 214, 168)
    for a, b in ((0, 1), (3, 0), (1, 2)):
        for z in (30, 62):
            d.rod((*p[a], z), (*p[b], z), 2.4, HEAT)
    for x, y in p[:2]:
        d.rod((x, y, 4), (x, y, 72), 4, HEAT)
    for z in (30, 62):
        d.rod((*p[3], z), (*p[2], z), 2.6, HEAT)
    for i in range(4):
        x = p[3][0] + (p[2][0] - p[3][0]) * i / 4
        w = (p[2][0] - p[3][0]) / 4
        y = p[3][1]
        d.line([(x, y, 4), (x + w, y, 30)], lit(HEAT, -0.15), 2.2)
        d.line([(x + w, y, 30), (x, y, 62)], lit(HEAT, -0.15), 2.2)
    for x, y in p[2:]:
        d.rod((x, y, 4), (x, y, 72), 4.4, HEAT)
        d.lamp(x, y, 76, 3, HEAT)
    return d.svg()


def _radar() -> str:
    d = Doc(80)
    d.rod((0, 0, -14), (0, 0, 0), 5, STEEL)
    pts = [(math.cos(math.radians(a)) * 32, math.sin(math.radians(a)) * 14) for a in range(200, 341, 20)]
    d.flat([(-30, 8), *pts, (30, 8)], fill=d.across((0, "#ffffff"), (1, STEEL)), stroke=INK, sw=1.6)
    for x in (-20, -10, 0, 10, 20):
        d.path(f"M{x} 7 L{f(x * 1.02)} {f(-13 + abs(x) * 0.18)}", stroke=SLATE, sw=1.2)
    d.path("M-31 8 L31 8", stroke=YOU, sw=3)
    return d.svg()


def _glass_heart() -> str:
    """White glass: the game tints it with the note that's playing."""
    d = Doc(80)
    tones = ("#ffffff", "#d8d4f2", "#8f88c4")
    d.flat([(0, -36), (15, -8), (0, 36), (-15, -8)], fill=tones[1], stroke=INK, sw=1.8)
    d.flat([(0, -36), (-15, -8), (-4, 2)], fill=tones[0])
    d.flat([(0, -36), (-4, 2), (15, -8)], fill="#ece9ff")
    d.flat([(-15, -8), (-4, 2), (0, 36)], fill=tones[1])
    d.flat([(-4, 2), (15, -8), (0, 36)], fill=tones[2])
    d.path("M-11 -10 L-1 -31", stroke="#ffffff", sw=1.6)
    return d.svg()


def _rift() -> str:
    """The tear itself: layered light the game turns and breathes."""
    d = Doc(200)
    d.oval(0, 0, 0, 96, fill=d.round((0, HIVE, 0.6), (0.6, "#a02bd8", 0.35), (1, "#6b3fe6", 0)), squash=1.0)

    def blade(scale, turn, fill, op):
        pts = []
        for i in range(24):
            a = math.radians(15 * i + turn)
            r = scale * (1.0 + 0.16 * math.sin(i * 2.3) + 0.12 * math.cos(i * 3.7 + 1))
            pts.append((math.cos(a) * r * 0.72, math.sin(a) * r))
        d.flat(pts, fill=fill, op=op)
    blade(78, 0, "#3a0f63", 1.0)
    blade(66, 40, "#8a1fb8", 0.9)
    blade(52, 95, HIVE, 0.9)
    blade(36, 150, "#ff9cec", 0.95)
    blade(20, 210, "#ffffff", 0.95)
    return d.svg()


# --- Icons for the resources, the navigation and the alerts (24 units, drawn at 3 pixels a unit) ---------

def _icon(draw) -> str:
    d = Doc(26)
    draw(d)
    return d.svg()


def _i_alloy(d):
    d.flat([(-11, 5), (-7, -4), (5, -4), (9, 5)], fill="#dbe7f5", stroke=INK, sw=1)
    d.flat([(-7, -4), (-4, -7), (8, -7), (5, -4)], fill="#ffffff", stroke=INK, sw=1)
    d.flat([(5, -4), (8, -7), (11.5, 2), (9, 5)], fill="#8ea5c2", stroke=INK, sw=1)


def _i_energy(d):
    d.flat([(2, -12), (-8, 2), (-1, 2), (-3, 12), (8, -3), (1, -3)], fill=YOU, stroke=INK, sw=1)


def _i_xenite(d):
    d.flat([(0, -12), (7, -3), (4, 11), (-4, 11), (-7, -3)], fill=GLASS, stroke=INK, sw=1)
    d.flat([(0, -12), (-7, -3), (-1, 0)], fill="#ffffff", op=0.85)
    d.flat([(-1, 0), (7, -3), (4, 11)], fill=GLASS_DARK)


def _i_glass(d):
    d.flat([(-3, -12), (4, -4), (0, 12), (-7, 1)], fill="#ff9cec", stroke=INK, sw=1)
    d.flat([(-3, -12), (-7, 1), (-2, 0)], fill="#ffffff", op=0.85)
    d.flat([(8, -5), (11, 1), (7, 9), (4, 3)], fill=HIVE, stroke=INK, sw=1)


def _i_base(d):
    d.path("M-10 10 L-10 -1 L0 -10 L10 -1 L10 10 L4 10 L4 2 L-4 2 L-4 10 Z", fill=YOU)


def _i_map(d):
    d.path("M-11 -7 L-4 -10 L4 -7 L11 -10 L11 7 L4 10 L-4 7 L-11 10 Z M-4 -10 L-4 7 M4 -7 L4 10", stroke=YOU, sw=2.2)


def _i_reports(d):
    d.path("M-8 -11 L5 -11 L9 -7 L9 11 L-8 11 Z", stroke=YOU, sw=2.2)
    d.path("M-4 -4 L5 -4 M-4 1 L5 1 M-4 6 L2 6", stroke=YOU, sw=2)


def _i_guild(d):
    d.path("M0 -11 L10 -7 L8 4 Q5 9 0 11 Q-5 9 -8 4 L-10 -7 Z", stroke=YOU, sw=2.2)
    d.path("M-4 0 L0 -4 L4 0 M-4 5 L0 1 L4 5", stroke=YOU, sw=2)


def _i_army(d):
    d.path("M-9 1 Q-9 -10 0 -10 Q9 -10 9 1 Z", stroke=YOU, sw=2.2)
    d.path("M-11 2 L11 2 M-6 6 L-6 11 L6 11 L6 6", stroke=YOU, sw=2.2)


def _i_clock(d):
    d.oval(0, 0, 0, 10, stroke=YOU, sw=2.2, squash=1.0)
    d.path("M0 -6 L0 0 L4 3", stroke=YOU, sw=2.2)


def _i_builder(d):
    d.path("M-9 9 L3 -3 M-1 -7 L7 1 L10 -2 L2 -10 Z", stroke=HEAT, sw=2.6)


def _i_alert(d):
    d.path("M0 -11 L11 9 L-11 9 Z", fill="#ff5a5f", stroke=INK, sw=1)
    d.path("M0 -4 L0 3", stroke="#ffffff", sw=2.8)
    d.oval(0, 6.4 / KY, 0, 1.5, fill="#ffffff", squash=1.0)


def _i_up(d):
    d.path("M-7 1 L0 -7 L7 1 M-7 8 L0 0 L7 8", stroke=YOU, sw=2.8)


def _i_shelter(d):
    d.path("M-10 -9 L10 -9 M-10 -9 L-10 9 L10 9 L10 -9", stroke=YOU, sw=2.2)
    d.path("M0 -5 L0 4 M-4 0 L0 4 L4 0", stroke=YOU, sw=2.4)


def _i_strike(d):
    d.path("M-9 -9 L6 6 M9 -9 L-6 6", stroke="#ff5a5f", sw=2.8)
    d.path("M-9 3 L-3 9 M9 3 L3 9", stroke="#ff5a5f", sw=2.6)


def _i_ranks(d):
    d.path("M-10 10 L-10 1 L-4 1 L-4 10 M-3 10 L-3 -9 L3 -9 L3 10 M4 10 L4 -3 L10 -3 L10 10", stroke=YOU, sw=2.0)


def _i_recall(d):
    d.path("M9 8 Q9 -5 -6 -5 M-1 -10 L-7 -5 L-1 0", stroke=YOU, sw=2.6)


def _i_gear(d):
    d.oval(0, 0, 0, 7, stroke="#9db0c8", sw=2.6, squash=1.0)
    for a in range(0, 360, 45):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        d.path(f"M{f(c * 8.5)} {f(s * 8.5)} L{f(c * 10.4)} {f(s * 10.4)}", stroke="#9db0c8", sw=3.2)


def _i_gate(d):
    d.path("M-11 4 H11 M-7 4 V9 M7 4 V9 M-11 4 Q0 -9 11 4", stroke=YOU, sw=2.4)


def _i_letgo(d):
    d.oval(0, 0, 0, 9, stroke="#9db0c8", sw=2.4, squash=1.0)
    d.path("M-6 6 L6 -6", stroke="#9db0c8", sw=2.4)


def _i_hull(d):
    d.flat([(-12, 3), (-6, -6), (6, -8), (12, -1), (7, 6), (-7, 8)], fill="#7d6bb8", stroke=INK, sw=1)
    d.flat([(-6, -6), (6, -8), (2, -1), (-7, 1)], fill="#b9a8ee")
    d.path("M3 -1 L7 6 M-4 1 L-2 7", stroke=INK, sw=1.6)


def _i_core(d):
    d.oval(0, 0, 0, 10, fill="#2b2350", stroke="#b9a8ee", sw=2, squash=1.0)
    d.flat([(0, -7), (4, -1), (2, 6), (-2, 6), (-4, -1)], fill=GLASS, stroke=INK, sw=0.8)


def _i_convoy(d):
    d.flat([(-11, -6), (3, -6), (3, 5), (-11, 5)], fill="#dbe7f5", stroke=INK, sw=1)
    d.flat([(3, -2), (8, -2), (11, 2), (11, 5), (3, 5)], fill="#8ea5c2", stroke=INK, sw=1)
    for x in (-7, 6):
        d.oval(x, 6, 0, 3, fill=INK, stroke="#dbe7f5", sw=1.4, squash=1.0)


def _i_throne(d):
    d.flat([(-10, 9), (-8, -2), (-4, 4), (0, -12), (4, 4), (8, -2), (10, 9)], fill="#ffe14d", stroke=INK, sw=1)
    d.oval(0, 4, 0, 2.4, fill="#ff5a5f", stroke=INK, sw=0.8, squash=1.0)


def _i_list(d):  # a town from above, as a page
    for x, y, c in ((-6.5, -6, YOU), (6.5, -6, YOU), (-6.5, 7, YOU), (6.5, 7, "#ffe14d")):
        d.flat([(x - 5.5, y + 5), (x - 5.5, y - 1), (x, y - 6), (x + 5.5, y - 1), (x + 5.5, y + 5)], fill=c, stroke=INK, sw=1)


def _i_lab(d):
    d.path("M-4 -11 L4 -11 M-2.5 -11 L-2.5 -3 L-9 8 Q-10 11 -7 11 L7 11 Q10 11 9 8 L2.5 -3 L2.5 -11", stroke="#4aa8ff", sw=2.2)
    d.path("M-5.5 4 L5.5 4", stroke="#4aa8ff", sw=2.2)


ICONS = {"list": _i_list, "lab": _i_lab, "alloy": _i_alloy, "energy": _i_energy, "xenite": _i_xenite, "glass": _i_glass, "base": _i_base, "map": _i_map,
         "reports": _i_reports, "guild": _i_guild, "army": _i_army, "clock": _i_clock, "builder": _i_builder, "alert": _i_alert,
         "up": _i_up, "shelter": _i_shelter, "strike": _i_strike, "ranks": _i_ranks, "recall": _i_recall, "gear": _i_gear, "gate": _i_gate, "letgo": _i_letgo, "hull": _i_hull, "core": _i_core, "convoy": _i_convoy, "throne": _i_throne}


def files() -> dict[str, str]:
    out = {}
    for key, (draw, size, drop) in BUILDINGS.items():
        for look, level in enumerate(LOOKS):
            d = Doc(size, drop)
            draw(d, look)
            out[f"buildings/{key}_{level}.svg"] = d.svg()
        out[f"buildings/{key}_shadow.svg"] = _ground_shadow(d.under, size, drop)
    out["buildings/parts/container_alloy.svg"] = _container("#7f9cc0", YOU)
    out["buildings/parts/container_energy.svg"] = _container("#2f8fb0", "#ffffff")
    out["buildings/parts/container_xenite.svg"] = _container("#7a5ad8", "#ffd9f6")
    out["buildings/parts/drone.svg"] = _drone()
    out["buildings/parts/scaffold.svg"] = _scaffold(260)
    out["buildings/parts/radar.svg"] = _radar()
    out["buildings/parts/glass_heart.svg"] = _glass_heart()
    out["buildings/parts/rift.svg"] = _rift()
    for key, draw in ICONS.items():
        out[f"buildings/icons/{key}.svg"] = _icon(draw)
    out["buildings/info.gd"] = _info()
    return out


def _ground_shadow(points, size: float, drop: float) -> str:
    """What a whole building throws on the ground to its lower right, soft-edged, on the building's own canvas."""
    d = Doc(size, drop)
    mx = sum(x for x, _y in points) / len(points)
    my = sum(y for _x, y in points) / len(points)
    for grow in (1.16, 1.10, 1.04, 0.98):
        d.face([(mx + (x - mx) * grow + 15, my + (y - my) * grow + 11, 0) for x, y in points], fill="#02060e", op=0.17)
    return d.svg()


def _info() -> str:
    """What the game needs to place the sprites."""
    lines = ["extends RefCounted", "## Generated by tools/art/build_art.py from tools/art/buildings.py. Don't edit.", "",
             "## The levels at which a building's look changes.", f"const LOOKS := [{', '.join(map(str, LOOKS))}]", "",
             "## How wide each sprite is, in units.", "const WIDE := {",
             *(f'\t"{key}": {size[0] if isinstance(size, tuple) else size},' for key, (_draw, size, _drop) in BUILDINGS.items()), "}", "",
             "## How far below a sprite's middle the middle of its footprint is, in units.", "const DROP := {"]
    lines += [f'\t"{key}": {drop},' for key, (_draw, _size, drop) in BUILDINGS.items()]
    return "\n".join([*lines, "}", ""])
