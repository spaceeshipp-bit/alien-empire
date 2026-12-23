"""Builds the places of the map as light 3D models that stand in the land itself:
python tools/art/region/forts.py [--shapes] [kind ...]   (--shapes: the models only, with the light they had; needs `pip install bpy numpy pillow`)

A model is a few thousand triangles. Its light (the land's own sun, the sky, its lamps, every shadow) is
baked once into one shared sheet, so the phone works out none of it. The rock is the land's own rock.
Writes to client/art/region/: forts/<kind>.obj, forts.webp (color; what glows has more alpha) and
forts_ground.webp (the shadow and lamplight each throws on the land around it).
"""

import json
import math
import random
import sys
from pathlib import Path

import bpy  # before bmesh, which it brings
import bmesh  # noqa: I001
import numpy as np
from PIL import Image
from studio import light, node

REPO = Path(__file__).resolve().parents[3]
OUT = REPO / "client/art/region"
SHEET = 2048
## kind: [x, y, size on the sheet, how far the land around it is lit, in Blender units]
SPOTS = {"home": (0, 0, 1024, 7.6), "rival": (1024, 0, 1024, 6.4), "guild": (0, 1024, 1024, 6.4), "deposit": (1024, 1024, 512, 5.0),
         "nest": (1536, 1024, 512, 4.6), "gate": (1024, 1536, 512, 5.2), "camp": (1536, 1536, 256, 3.6), "rift": (1792, 1536, 256, 4.2), "wreck": (1536, 1792, 256, 5.0)}
SUNK = ("home", "rival", "guild", "deposit", "rift")  # they lie in the ground, not on it
CELL = 256  # of a place on the ground sheet, 4 to a row
luck = random.Random(1)
MATS: dict = {}


# --- What things are made of ---------------------------------------------------------------

def rock(name: str, file: str, scale: float, tint: tuple):
    """The land's own pictures, laid on from all sides."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    where = node(tree, "ShaderNodeNewGeometry")
    size = node(tree, "ShaderNodeVectorMath", operation="SCALE", Scale=scale)
    look = node(tree, "ShaderNodeTexImage", projection="BOX", projection_blend=0.3)
    look.image = bpy.data.images.load(str(OUT / file), check_existing=True)
    dye = node(tree, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    dye.inputs[0].default_value = 1.0
    dye.inputs[7].default_value = (*tint, 1)
    bump = node(tree, "ShaderNodeBump", Strength=0.6, Distance=0.06)
    surface = node(tree, "ShaderNodeBsdfDiffuse")
    out = node(tree, "ShaderNodeOutputMaterial")
    for a, b in ((where.outputs["Position"], size.inputs[0]), (size.outputs[0], look.inputs[0]), (look.outputs[0], dye.inputs[6]), (dye.outputs[2], surface.inputs[0]),
                 (look.outputs[0], bump.inputs["Height"]), (bump.outputs[0], surface.inputs["Normal"]), (surface.outputs[0], out.inputs[0])):
        tree.links.new(a, b)
    return mat


def plate(name: str, color: tuple, seam: float = 0.22, dirt: tuple = (0.05, 0.04, 0.035)):
    """Armor plates: seams, a little difference from one to the next, streaks and dirt."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    where = node(tree, "ShaderNodeNewGeometry")
    # Seams run along walls, whichever way those face
    apart = node(tree, "ShaderNodeSeparateXYZ")
    along = node(tree, "ShaderNodeMath", operation="ADD")
    flat = node(tree, "ShaderNodeSeparateXYZ")
    up = node(tree, "ShaderNodeMath", operation="ABSOLUTE")
    is_top = node(tree, "ShaderNodeMath", operation="GREATER_THAN")
    is_top.inputs[1].default_value = 0.7
    side = node(tree, "ShaderNodeMix", data_type="FLOAT")
    lay = node(tree, "ShaderNodeCombineXYZ")
    bricks = node(tree, "ShaderNodeTexBrick", Scale=1.0, squash=1.0, offset=0.37)
    bricks.inputs["Brick Width"].default_value = seam * 1.9
    bricks.inputs["Row Height"].default_value = seam
    bricks.inputs["Mortar Size"].default_value = 0.011
    bricks.inputs["Mortar Smooth"].default_value = 0.3
    bricks.inputs["Color1"].default_value = (*[c * 1.22 for c in color], 1)
    bricks.inputs["Color2"].default_value = (*[c * 0.72 for c in color], 1)
    bricks.inputs["Mortar"].default_value = (*[c * 0.22 for c in color], 1)
    noise = node(tree, "ShaderNodeTexNoise", Scale=3.2, Detail=8.0, Roughness=0.72)
    worn = node(tree, "ShaderNodeMapRange")
    for k, v in ((1, 0.46), (2, 0.72), (3, 0.0), (4, 0.75)):
        worn.inputs[k].default_value = v
    mix = node(tree, "ShaderNodeMix", data_type="RGBA")
    mix.inputs[7].default_value = (*dirt, 1)
    bump = node(tree, "ShaderNodeBump", Strength=0.8, Distance=0.02)
    surface = node(tree, "ShaderNodeBsdfPrincipled", Roughness=0.62, Metallic=0.15)
    out = node(tree, "ShaderNodeOutputMaterial")
    for a, b in ((where.outputs["Position"], apart.inputs[0]), (apart.outputs[0], along.inputs[0]), (apart.outputs[1], along.inputs[1]), (where.outputs["Normal"], flat.inputs[0]),
                 (flat.outputs[2], up.inputs[0]), (up.outputs[0], is_top.inputs[0]), (is_top.outputs[0], side.inputs[0]), (apart.outputs[2], side.inputs[2]), (apart.outputs[1], side.inputs[3]),
                 (along.outputs[0], lay.inputs[0]), (side.outputs[0], lay.inputs[1]), (lay.outputs[0], bricks.inputs[0]), (where.outputs["Position"], noise.inputs[0]),
                 (noise.outputs[0], worn.inputs[0]), (worn.outputs[0], mix.inputs[0]), (bricks.outputs[0], mix.inputs[6]), (mix.outputs[2], surface.inputs["Base Color"]),
                 (bricks.outputs[1], bump.inputs["Height"]), (surface.outputs[0], out.inputs[0])):
        tree.links.new(a, b)
    bump.invert = True
    tree.links.new(bump.outputs[0], surface.inputs["Normal"])
    return mat


def lamp(name: str, color: tuple, strength: float):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    surface = node(tree, "ShaderNodeEmission", Color=(*color, 1), Strength=strength)
    tree.links.new(surface.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    return mat


# --- Shapes ---------------------------------------------------------------------------------

def solid(points: list, faces: list, mat, shut: bool = False) -> None:
    """Faces turn counterclockwise, seen from outside. shut: a closed body, whose faces are turned the right way here."""
    mesh = bpy.data.meshes.new("part")
    mesh.from_pydata(points, [], faces)
    if shut:
        skin = bmesh.new()
        skin.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(skin, faces=skin.faces)
        skin.to_mesh(mesh)
        skin.free()
    mesh.materials.append(MATS[mat])
    obj = bpy.data.objects.new("part", mesh)
    bpy.context.scene.collection.objects.link(obj)


def loft(rings: list, mat, lid: bool = True) -> None:
    """A skin over rings of as many points each, bottom first."""
    n = len(rings[0])
    faces = [(r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i) for r in range(len(rings) - 1) for i in range(n)]
    if lid:
        faces.append(tuple((len(rings) - 1) * n + i for i in range(n)))
    solid([p for ring in rings for p in ring], faces, mat)


def ring(x: float, y: float, r: float, z: float, n: int, turn: float = 0.0, flat: float = 1.0) -> list:
    return [(x + r * math.cos(turn + math.tau * i / n), y + r * flat * math.sin(turn + math.tau * i / n), z) for i in range(n)]


def drum(x, y, r, z, high, mat, n=8, top=1.0, turn=None) -> None:
    turn = math.pi / n if turn is None else turn
    loft([ring(x, y, r, z, n, turn), ring(x, y, r * top, z + high, n, turn)], mat)


def block(x, y, z, long, deep, high, mat, turn=0.0, top=1.0) -> None:
    c, s = math.cos(turn), math.sin(turn)
    rings = []
    for level, k in ((z, 1.0), (z + high, top)):
        rings.append([(x + (dx * long * c - dy * deep * s) * k / 2, y + (dx * long * s + dy * deep * c) * k / 2, level) for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    loft(rings, mat)


def wall(a: tuple, b: tuple, high: float, thick: float, mat, z: float = -0.12, cap: str = "", bays: int = 0) -> None:
    """A wall that leans in, with a walk on top, and ribs along its outer face (outside is right of a to b)."""
    run = math.dist(a, b)
    turn = math.atan2(b[1] - a[1], b[0] - a[0])
    x, y = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
    out = (math.sin(turn), -math.cos(turn))

    def cut(off_out: float, off_in: float, level: float) -> list:
        return [(p[0] + out[0] * o, p[1] + out[1] * o, level) for p, o in ((a, off_out), (b, off_out), (b, -off_in), (a, -off_in))]

    loft([cut(thick * 0.75, thick * 0.6, z), cut(thick * 0.42, thick * 0.42, high)], mat)
    lip = thick * 0.42
    loft([cut(lip + 0.02, -lip + 0.06, high), cut(lip + 0.02, -lip + 0.06, high + 0.09)], cap or mat)  # the parapet
    for i in range(bays):
        t = (i + 0.5) / bays - 0.5
        block(x + math.cos(turn) * run * t + out[0] * thick * 0.6, y + math.sin(turn) * run * t + out[1] * thick * 0.6, z, 0.10, thick * 0.55, high * 0.88 - z, cap or mat, turn, 0.8)


def boulder(x: float, y: float, r: float, high: float, mat: str = "cliff") -> None:
    n = 7
    turn = luck.random() * 6
    wild = [luck.uniform(0.75, 1.25) for _ in range(n)]
    skin = []
    for level, k in ((-0.15, 1.1), (0.55, 0.92), (1.0, 0.5)):
        skin.append([(x + r * k * wild[i] * math.cos(turn + math.tau * i / n) * (1 if level < 1 else 0.9), y + r * k * wild[i] * math.sin(turn + math.tau * i / n),
                      level * high * (1 if level < 1 else luck.uniform(0.8, 1.15))) for i in range(n)])
    loft(skin, mat)


def rubble(r: float, count: int, sizes: tuple, gates: list, flat: float = 1.0, high: float = 0.75) -> None:
    """Rock that has gathered around a place, thickest on the side of the eye. Gates stay open."""
    left = count
    while left:
        turn = luck.random() * math.tau
        if any(abs((turn - g + math.pi) % math.tau - math.pi) < 0.24 for g in gates):
            continue
        size = luck.uniform(*sizes) * (1.25 if math.sin(turn) < 0 else 0.8)
        far = r + luck.uniform(-0.2, 1.0) * size
        boulder(far * math.cos(turn), far * math.sin(turn) * flat, size, size * luck.uniform(0.45, high))
        left -= 1


# --- The places -----------------------------------------------------------------------------

GATES = [math.radians(a) for a in (-128, -52, 24, 112)]  # the breaches in every base's rim, which roads lead to


def gap(turn: float, gates: list) -> float:
    """How far a direction is from the nearest gate, in radians."""
    return min((abs((turn - g + math.pi) % math.tau - math.pi) for g in gates), default=9.0)


def crater(r: float, floor: float, well: float, gates: list, high: float, metal: str, trim: str, glow: str, hole: str, n: int = 60) -> None:
    """A base sunk in the rock: a broken rim, benches down to a floor, and a shaft of light in the middle."""
    wave = [luck.uniform(0, math.tau) for _ in range(4)]
    wild = [1.0 + 0.045 * math.sin(3 * math.tau * i / n + wave[0]) + 0.03 * math.sin(5 * math.tau * i / n + wave[1]) for i in range(n)]
    step = [0.0] * n  # the rim breaks in blocks a few columns wide, each as high as it likes
    i = 0
    while i < n:
        wide, tall, out = luck.choice([2, 2, 3, 3, 4]), luck.uniform(0.58, 1.18), luck.uniform(-0.05, 0.075)
        for k in range(i, min(n, i + wide)):
            step[k] = tall + luck.uniform(-0.04, 0.04)
            wild[k] += out
        i += wide

    def around(share: float, level) -> list:
        out = []
        for i in range(n):
            turn = math.tau * i / n
            open_ = min(1.0, max(0.0, (gap(turn, gates) - 0.10 / r * 1.6) / 0.10))  # 0 in a gate
            z = level(i, open_)
            far = r * wild[i] * share
            out.append((far * math.cos(turn), far * math.sin(turn), z))
        return out

    def sharp(o: float) -> float:
        return 1.0 if o > 0.5 else 0.0

    rows = [
        around(1.30, lambda i, o: -0.04), around(1.17, lambda i, o: 0.10 * o * step[i] - 0.01), around(1.09, lambda i, o: high * 0.62 * step[i] * sharp(o) + 0.005),
        around(1.05, lambda i, o: high * step[i] * sharp(o) + 0.005), around(0.93, lambda i, o: high * step[i] * 0.96 * sharp(o) + floor * 0.35 * (1 - sharp(o))),
        around(0.885, lambda i, o: floor * 0.45), around(0.80, lambda i, o: floor * 0.45 if o > 0.5 else floor * 0.6), around(0.765, lambda i, o: floor)]
    made = ["ground", "cliff", "cliff", "rim", "cliff", "ground", "cliff"]
    for k in range(len(rows) - 1):
        solid(rows[k] + rows[k + 1], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], made[k])
    inner = [(well * r * math.cos(math.tau * i / n), well * r * math.sin(math.tau * i / n), floor) for i in range(n)]
    solid(rows[-1] + inner, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], "ground")
    deep = [(x * 0.9, y * 0.9, floor - 0.5) for x, y, z in inner]
    solid(inner + deep, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], "cliff")
    solid(deep, [tuple(range(n))], hole)
    # Boulders that broke off, outside and on the benches
    for _ in range(int(34 * r)):
        turn = luck.random() * math.tau
        if gap(turn, gates) < 0.2 / r + 0.06:
            continue
        size = luck.uniform(0.05, 0.17) * (1.3 if math.sin(turn) < 0 else 0.9)
        far = r * luck.uniform(1.10, 1.33)
        boulder(far * math.cos(turn), far * math.sin(turn), size, size * luck.uniform(0.6, 1.3))
    for _ in range(int(9 * r)):
        turn = luck.random() * math.tau
        if gap(turn, gates) > 0.25:
            boulder(r * 0.84 * math.cos(turn), r * 0.84 * math.sin(turn), luck.uniform(0.04, 0.09), 0.10)
    # Columns of rock that stand a little apart from the rim
    for i in range(0, n, 2):
        turn = math.tau * i / n
        if gap(turn, gates) < 0.24 / r + 0.05 or luck.random() < 0.3:
            continue
        far = r * wild[i] * luck.uniform(1.03, 1.10)
        boulder(far * math.cos(turn), far * math.sin(turn), luck.uniform(0.10, 0.17), high * step[i] * luck.uniform(0.75, 1.1))
    for g in gates:
        for side in (-1, 1):
            at = g + side * 0.17 / r * 1.25
            block(r * 1.03 * math.cos(at), r * 1.03 * math.sin(at), -0.1, 0.26, 0.13, high * 1.25 + 0.1, metal, g, 0.86)
            block(r * 1.10 * math.cos(at), r * 1.10 * math.sin(at), high * 0.7, 0.05, 0.05, 0.08, glow, g)
        block(r * 1.03 * math.cos(g), r * 1.03 * math.sin(g), high * 0.86, 0.20, 0.42, high * 0.34, trim, g, 0.94)
        block(r * 1.13 * math.cos(g), r * 1.13 * math.sin(g), high * 0.98, 0.03, 0.18, 0.04, glow, g)
    # Guns on the rim
    count = int(4 * r)
    for i in range(count):
        turn = math.tau * (i + 0.5) / count + 0.15
        if gap(turn, gates) < 0.24:
            continue
        x, y, z = r * 0.99 * math.cos(turn), r * 0.99 * math.sin(turn), high * 0.72
        drum(x, y, 0.12, z, 0.24, metal, 6, 0.72)
        gun(x, y, z + 0.24, turn, trim)


def yard(turn: float, near: float, far: float, z: float, wide: float, mat: str = "deck") -> None:
    """A slab for buildings, wider away from the middle."""
    points = [(near, -wide * 0.62), (near, wide * 0.62), (near + (far - near) * 0.7, wide), (far, wide * 0.7), (far, -wide * 0.7), (near + (far - near) * 0.7, -wide)]
    c, s = math.cos(turn), math.sin(turn)
    loft([[(x * c - y * s, x * s + y * c, level) for x, y in points] for level in (z - 0.12, z)], mat)


def span(turn: float, near: float, far: float, z: float, mat: str, trim: str) -> None:
    """A footbridge over the shaft."""
    c, s = math.cos(turn), math.sin(turn)
    x, y = (near + far) / 2 * c, (near + far) / 2 * s
    block(x, y, z - 0.05, far - near, 0.11, 0.05, mat, turn)
    for side in (-0.05, 0.05):
        block(x - side * s, y + side * c, z, far - near, 0.015, 0.035, trim, turn)


def gun(x: float, y: float, z: float, turn: float, mat: str) -> None:
    drum(x, y, 0.11, z, 0.09, mat, 6, 0.8)
    for side in (-0.035, 0.035):
        block(x + 0.15 * math.cos(turn) - side * math.sin(turn), y + 0.15 * math.sin(turn) + side * math.cos(turn), z + 0.05, 0.24, 0.03, 0.035, "dark", turn)


def house(x, y, z, turn, mat, trim, glow, size=1.0) -> None:
    long, deep, high = luck.uniform(0.34, 0.5) * size, luck.uniform(0.24, 0.32) * size, luck.uniform(0.18, 0.34) * size
    block(x, y, z, long, deep, high, mat, turn, 0.94)
    block(x + 0.05 * math.cos(turn), y + 0.05 * math.sin(turn), z + high, long * 0.5, deep * 0.55, high * 0.35, trim, turn, 0.9)
    block(x - long * 0.3 * math.cos(turn), y - long * 0.3 * math.sin(turn), z + high, long * 0.14, deep * 0.4, high * 0.22, "dark", turn)
    for k in (-0.25, 0.1, 0.32):  # lit windows on the side of the eye
        block(x + k * long * math.cos(turn) + deep * 0.49 * math.sin(turn), y + k * long * math.sin(turn) - deep * 0.49 * math.cos(turn), z + high * 0.45, long * 0.13, 0.03, high * 0.18, glow, turn)


def mast(x, y, z, high, trim, glow) -> None:
    block(x, y, z, 0.035, 0.035, high, trim)
    block(x, y, z + high * 0.7, 0.14, 0.02, 0.02, trim, 0.5)
    block(x, y, z + high, 0.05, 0.05, 0.05, glow)


def home() -> None:
    """The Nexus: a spire of light in a crater."""
    r, z = 1.92, -0.26
    crater(r, z, 0.36, GATES, 0.42, "steel", "trim", "cold", "blue")
    for k in range(6):
        turn = math.radians(-90 + 60 * k)
        yard(turn, 0.70, 1.44, z + 0.06, 0.40, "pale")
        span(turn, 0.20, 0.78, z + 0.05, "trim", "steel")
        c, s = math.cos(turn), math.sin(turn)
        if k % 3 == 0:  # a hall with a landing deck
            block(1.16 * c, 1.16 * s, z + 0.06, 0.40, 0.66, 0.26, "pale", turn, 0.86)
            block(1.20 * c, 1.20 * s, z + 0.32, 0.26, 0.42, 0.14, "steel", turn, 0.8)
            for side in (-0.2, 0.0, 0.2):
                block(0.955 * c - side * s, 0.955 * s + side * c, z + 0.12, 0.03, 0.10, 0.08, "warm", turn)
        else:
            house(1.18 * c - 0.16 * s, 1.18 * s + 0.16 * c, z + 0.06, turn + math.pi / 2, "pale", "steel", "warm", 1.12)
            house(1.04 * c + 0.18 * s, 1.04 * s - 0.18 * c, z + 0.06, turn + math.pi / 2, "steel", "pale", "warm", 0.85)
        for side in (-0.26, 0.26):
            block(0.86 * c - side * s, 0.86 * s + side * c, z + 0.06, 0.06, 0.06, 0.05, "warm", turn)
        drum(1.30 * c + 0.3 * s, 1.30 * s - 0.3 * c, 0.09, z + 0.02, 0.24, "pale", 8, 0.92)
    # The spire
    drum(0, 0, 0.34, z - 0.42, 0.46, "trim", 8, 0.82)
    drum(0, 0, 0.27, z + 0.04, 0.20, "steel", 8, 0.78)
    drum(0, 0, 0.115, z + 0.24, 0.96, "core", 8, 0.95)
    drum(0, 0, 0.19, z + 0.62, 0.08, "steel", 8, 0.95)
    drum(0, 0, 0.19, z + 1.06, 0.12, "steel", 8, 1.12)
    drum(0, 0, 0.13, z + 1.18, 0.16, "core", 8, 0.7)
    for i in range(4):
        turn = math.pi / 4 + i * math.pi / 2
        c, s = math.cos(turn), math.sin(turn)
        solid([(c * a - s * w, s * a + c * w, h) for a, h in ((0.52, z), (0.30, z), (0.13, z + 0.7), (0.17, z + 1.5), (0.22, z + 0.85)) for w in (-0.035, 0.035)],
              [(0, 1, 9, 8), (8, 9, 7, 6), (1, 0, 2, 3), (3, 2, 4, 5), (5, 4, 6, 7), (0, 8, 4, 2), (1, 3, 5, 9), (8, 6, 4), (9, 5, 7)], "steel", True)
    for i in range(4):
        turn = i * math.pi / 2
        c, s = math.cos(turn), math.sin(turn)
        loft([ring(0.16 * c, 0.16 * s, 0.035, z + 1.1, 4, turn), ring(0.20 * c, 0.20 * s, 0.008, z + 1.62, 4, turn)], "steel")
    for a in (0.62, 2.55, 4.72):  # beacons on the rim
        x, y = r * 0.99 * math.cos(a), r * 0.99 * math.sin(a)
        drum(x, y, 0.09, 0.28, 0.16, "trim", 6, 0.6)
        drum(x, y, 0.05, 0.44, 0.22, "core", 6, 0.6)


def rival() -> None:
    """Rust piled high around a furnace, in a pit of its own."""
    r, z = 1.58, -0.22
    crater(r, z, 0.30, GATES, 0.38, "rust", "iron", "fire", "fire_deep", 48)
    block(0.02, 0.14, z - 0.1, 0.78, 0.62, 0.52, "rust", 0.12, 0.84)
    block(-0.04, 0.20, z + 0.42, 0.56, 0.44, 0.36, "iron", 0.12, 0.84)
    block(-0.08, 0.24, z + 0.78, 0.36, 0.32, 0.36, "rust", 0.12, 0.8)
    block(-0.08, 0.24, z + 1.14, 0.20, 0.20, 0.14, "iron", 0.12, 1.3)
    for x, y, h in ((-0.2, -0.15, 0.2), (0.02, -0.12, 0.2), (0.24, -0.09, 0.2), (-0.14, 0.0, 0.56), (0.06, 0.025, 0.56), (-0.09, 0.105, 0.92)):
        block(x, y, z + h, 0.11, 0.06, 0.12, "fire", 0.12)
    for x, y, h in ((0.50, 0.42, 1.25), (0.66, 0.24, 0.95), (0.38, 0.60, 1.08)):
        drum(x, y, 0.095, z, h, "iron", 8, 0.72)
        drum(x, y, 0.07, z + h - 0.01, 0.04, "fire", 8)
    for k in range(7):
        turn = math.radians(-88 + 51 * k)
        yard(turn, 0.62, 1.14, z + 0.05, 0.27, "iron")
        house(0.92 * math.cos(turn), 0.92 * math.sin(turn), z + 0.05, turn + luck.uniform(1.3, 1.8), "rust", "iron", "fire", 1.1)
    for i in range(40):  # stakes on the rim, pointing out
        turn = math.tau * i / 40 + 0.05
        if gap(turn, GATES) < 0.24:
            continue
        x, y = r * 1.05 * math.cos(turn), r * 1.05 * math.sin(turn)
        loft([ring(x, y, 0.035, 0.2, 4), ring(x + 0.16 * math.cos(turn), y + 0.16 * math.sin(turn), 0.006, luck.uniform(0.5, 0.72), 4)], "iron")


def guild() -> None:
    """The guild's: the same rock, kept in order, with a command block and dishes."""
    r, z = 1.55, -0.22
    crater(r, z, 0.30, GATES, 0.36, "olive", "trim", "leaf", "leaf_deep", 48)
    drum(0, 0, 0.36, z - 0.35, 0.42, "trim", 6, 0.9)
    drum(0, 0, 0.28, z + 0.07, 0.30, "olive", 6, 0.84)
    drum(0, 0, 0.20, z + 0.37, 0.07, "leaf", 6, 1.0)
    drum(0, 0, 0.24, z + 0.44, 0.16, "olive", 6, 0.8)
    mast(0.05, 0.05, z + 0.6, 0.6, "trim", "leaf")
    for k in range(6):
        turn = math.radians(-90 + 60 * k)
        c, s = math.cos(turn), math.sin(turn)
        yard(turn, 0.58, 1.14, z + 0.05, 0.30)
        span(turn, 0.2, 0.62, z + 0.05, "trim", "olive")
        if k % 2:
            house(0.92 * c, 0.92 * s, z + 0.05, turn + math.pi / 2, "olive", "steel", "leaf", 1.2)
        else:  # a hangar with its door toward the middle
            half = [(-0.17, 0.0), (-0.14, 0.13), (0.0, 0.21), (0.14, 0.13), (0.17, 0.0)]
            solid([(a * c - w * s, a * s + w * c, z + 0.05 + h) for a in (0.74, 1.10) for w, h in half], [(i, i + 1, i + 6, i + 5) for i in range(4)] + [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)], "olive", True)
            block(0.735 * c, 0.735 * s, z + 0.05, 0.02, 0.16, 0.10, "leaf", turn)
    for a, k in ((0.75, 1.0), (2.75, 0.8)):  # dishes on the rim
        x, y = r * 0.99 * math.cos(a), r * 0.99 * math.sin(a)
        drum(x, y, 0.07, 0.2, 0.24, "trim", 6)
        loft([ring(x, y - 0.03, 0.07 * k, 0.44, 10), ring(x, y + 0.02, 0.23 * k, 0.60, 10, 0, 0.8)], "trim", False)
        loft([ring(x, y - 0.03, 0.07 * k, 0.46, 10), ring(x, y + 0.02, 0.225 * k, 0.605, 10, 0, 0.8)][::-1], "deck", False)


def deposit() -> None:
    """A pit in benches, cut into the rock, with machines at work and what they came for at the bottom."""
    n = 18
    wild = [luck.uniform(0.93, 1.09) for _ in range(n)]

    def bench(r: float, z: float) -> list:
        return [(r * wild[i] * math.cos(math.tau * i / n), r * wild[i] * 0.94 * math.sin(math.tau * i / n), z) for i in range(n)]

    levels = [(1.55, -0.04), (1.30, 0.02), (1.22, 0.05), (1.10, 0.03), (1.02, -0.20), (0.82, -0.21), (0.74, -0.42), (0.54, -0.43), (0.46, -0.62)]
    for k in range(len(levels) - 1):
        a, b = bench(*levels[k]), bench(*levels[k + 1])
        steep = abs(levels[k][1] - levels[k + 1][1]) > 0.1
        solid(a + b, [(n + i, i, (i + 1) % n, n + (i + 1) % n) for i in range(n)], "cliff" if steep else "ground")
    solid(bench(*levels[-1]), [tuple(range(n))], "ground")
    for x, y, r in ((0.12, 0.05, 0.13), (0.24, -0.06, 0.09), (0.02, -0.08, 0.08), (0.30, 0.10, 0.07), (-0.85, 0.82, 0.10), (-0.98, 0.72, 0.07)):
        z = -0.62 if abs(x) < 0.5 else 0.0
        for _ in range(3):
            turn = luck.random() * 6
            loft([ring(x, y, r, z, 5, turn), ring(x + luck.uniform(-0.06, 0.06), y, r * 0.35, z + r * luck.uniform(1.2, 2.0), 5, turn)], "ore")
    for x, y, z, turn, k in ((-0.62, 0.30, -0.21, 0.4, 1.0), (0.86, 0.62, 0.02, 2.6, 1.15), (-0.28, -0.14, -0.62, 0.9, 0.8)):  # diggers
        c, s = math.cos(turn), math.sin(turn)
        block(x, y, z, 0.26 * k, 0.17 * k, 0.06 * k, "dark", turn)
        block(x, y, z + 0.06 * k, 0.21 * k, 0.15 * k, 0.12 * k, "yellow", turn, 0.9)
        block(x + 0.08 * k * c, y + 0.08 * k * s, z + 0.16 * k, 0.08 * k, 0.07 * k, 0.07 * k, "warm", turn)
        for (a0, z0), (a1, z1) in (((0.08, 0.14), (0.32, 0.42)), ((0.31, 0.42), (0.50, 0.12))):
            solid([(x + (a * c - w * s) * k, y + (a * s + w * c) * k, z + (h + up) * k) for a, h in ((a0, z0), (a1, z1)) for w, up in ((-0.025, -0.025), (0.025, -0.025), (0.025, 0.03), (-0.025, 0.03))],
                  [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)], "yellow", True)
        block(x + 0.48 * k * c, y + 0.48 * k * s, z + 0.12 * k, 0.09 * k, 0.09 * k, 0.09 * k, "dark", turn)
    house(1.05, -0.55, 0.0, 0.9, "drab", "iron", "warm", 0.6)
    mast(-0.95, -0.55, 0.0, 0.5, "iron", "warm")
    mast(0.70, -0.92, 0.0, 0.45, "iron", "warm")
    rubble(1.36, 30, (0.05, 0.16), [0.0])


def spike(x, y, r, high, lean, mat, z=0.0) -> None:
    turn = luck.random() * 6
    loft([ring(x, y, r * 0.8, z - 0.1, 6, turn), ring(x + lean[0] * 0.62, y + lean[1] * 0.62, r, z + high * 0.62, 6, turn), ring(x + lean[0], y + lean[1], r * 0.06, z + high, 6, turn)], mat)


def nest() -> None:
    """Glass that has grown out of the ground around something hot."""
    loft([ring(0, 0, 0.95, -0.1, 11, 0.2), ring(0, 0, 0.62, 0.16, 11, 0.2), ring(0, 0, 0.34, 0.20, 11, 0.2)], "ground")
    drum(0, -0.12, 0.20, 0.16, 0.12, "heart", 7, 0.7)
    for i in range(26):
        turn = i * 2.39996
        far = 0.14 + 0.66 * (i / 26) ** 0.8
        high = luck.uniform(0.75, 1.0) * (1.35 - 1.15 * i / 26) * (0.72 if math.sin(turn) < -0.2 else 1.0)
        lean = 0.12 + 0.42 * i / 26
        if far < 0.34 and math.sin(turn) < 0.1:
            continue
        spike(far * math.cos(turn), far * math.sin(turn), luck.uniform(0.07, 0.12), high, (lean * math.cos(turn), lean * math.sin(turn)), "glass")
    for i in range(16):
        turn = luck.random() * math.tau
        far = luck.uniform(0.7, 1.12)
        spike(far * math.cos(turn), far * math.sin(turn), luck.uniform(0.03, 0.06), luck.uniform(0.12, 0.3), (0.1 * math.cos(turn), 0.1 * math.sin(turn)), "glass")
    rubble(0.92, 20, (0.07, 0.20), [])


def gate() -> None:
    """An old ring of gold on worn steps."""
    for k, (r, z) in enumerate(((1.05, 0.10), (0.85, 0.20), (0.66, 0.30))):
        loft([ring(0, 0, r, z - 0.16, 10), ring(0, 0, r * 0.97, z, 10)], "cliff")
    n, tube = 26, 6
    for k in range(2):
        big, thick = ((0.62, 0.115), (0.495, 0.055))[k]
        points = []
        for i in range(n):
            t = math.tau * i / n
            bulge = 1.0 + (0.35 if i % 4 == 0 and k == 0 else 0.0)
            for j in range(tube):
                u = math.tau * j / tube
                rr = big + thick * bulge * math.cos(u)
                points.append((rr * math.cos(t), -thick * bulge * 1.1 * math.sin(u), 0.92 + rr * math.sin(t)))
        solid(points, [(i * tube + j, i * tube + (j + 1) % tube, ((i + 1) % n) * tube + (j + 1) % tube, ((i + 1) % n) * tube + j) for i in range(n) for j in range(tube)], ("gold", "sunlight")[k], True)
    for side in (-1, 1):
        block(side * 0.56, 0.0, 0.26, 0.24, 0.38, 0.46, "gold", 0, 0.7)
        block(side * 0.92, -0.45, 0.02, 0.14, 0.14, 0.62, "cliff", 0.2, 0.7)
        block(side * 0.92, -0.45, 0.62, 0.09, 0.09, 0.07, "sunlight", 0.2)
    rubble(1.18, 20, (0.07, 0.22), [-math.pi / 2])


def camp() -> None:
    """Tents behind earth and wire."""
    n = 11
    for i in range(n):
        a, b = math.tau * i / n, math.tau * (i + 1) / n
        if i in (2, 8):
            continue
        wall((0.78 * math.cos(a), 0.72 * math.sin(a)), (0.78 * math.cos(b), 0.72 * math.sin(b)), 0.10, 0.12, "ground", cap="drab")
    for x, y, turn in ((-0.34, 0.22, 0.2), (0.12, 0.36, -0.1), (0.42, 0.02, 1.4), (-0.36, -0.22, -0.3), (0.06, -0.12, 0.1)):
        c, s = math.cos(turn), math.sin(turn)
        points = [(x + (dx * 0.17) * c - (dy * 0.11) * s, y + (dx * 0.17) * s + (dy * 0.11) * c, z) for dx, dy, z in ((-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0), (-1, 0, 0.17), (1, 0, 0.17))]
        solid(points, [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], "canvas")
    mast(0.24, -0.38, 0.0, 0.55, "iron", "warm")
    drum(-0.10, 0.06, 0.05, 0.0, 0.05, "fire", 6)
    rubble(0.92, 14, (0.04, 0.12), [])


def rift() -> None:
    """A wound in the rock, open and burning violet."""
    n = 14
    lip = [(1.12 * luck.uniform(0.8, 1.15) * math.cos(math.tau * i / n), 0.62 * luck.uniform(0.75, 1.2) * math.sin(math.tau * i / n)) for i in range(n)]
    turn = 0.5
    lip = [(x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn)) for x, y in lip]
    rings = [[(x * k, y * k, z) for x, y in lip] for k, z in ((1.7, -0.04), (1.25, 0.03), (1.05, 0.16), (0.92, 0.10), (0.62, -0.22))]
    for k in range(4):
        solid(rings[k] + rings[k + 1], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], "cliff" if k else "ground")
    solid(rings[-1], [tuple(range(n))], "void")
    for i in range(12):
        x, y = lip[luck.randrange(n)]
        k = luck.uniform(0.85, 1.1)
        spike(x * k, y * k, luck.uniform(0.04, 0.08), luck.uniform(0.25, 0.6), (x * 0.12, y * 0.12), "glass")
    rubble(1.12, 18, (0.07, 0.2), [], 0.8)


def wreck() -> None:
    """A hull that came down hard and broke: ribs, plates and the furrow it plowed."""
    n = 9
    for part, (x0, x1, lift, open_end) in enumerate(((-1.35, 0.05, 0.0, 1), (0.30, 1.25, 0.05, 0))):
        rings = []
        for i in range(6):
            t = i / 5
            x = x0 + (x1 - x0) * t
            r = (0.16 + 0.26 * math.sin(math.pi * (0.25 + 0.5 * t))) if part == 0 else 0.42 * (1 - 0.65 * t)
            rings.append([(x, 0.12 * part + r * math.cos(math.pi * j / (n - 1)) * 1.1, lift + 0.05 + r * math.sin(math.pi * j / (n - 1)) * luck.uniform(0.92, 1.06)) for j in range(n)])
        points = [p for one in rings for p in one]
        faces = [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(5) for j in range(n - 1) if luck.random() > 0.10]
        solid(points, faces, "steel")
        solid([(x, y, z * 0.985) for x, y, z in points], [f[::-1] for f in faces], "dark")
    for k in range(5):
        block(0.12 + 0.05 * k, luck.uniform(-0.5, 0.5), 0.0, luck.uniform(0.1, 0.3), 0.06, luck.uniform(0.1, 0.3), "iron", luck.random() * 3)
    for x, y in ((0.18, 0.05), (0.2, -0.16), (-0.5, -0.38)):
        block(x, y, 0.03, 0.14, 0.12, 0.10, "fire", 0.4)
    for side in (-1, 1):
        for k in range(6):
            boulder(-1.5 + 0.5 * k, side * (0.52 + 0.08 * (k % 2)), 0.17, 0.13, "ground")
    rubble(1.1, 14, (0.05, 0.15), [], 0.6)


# --- From models to files -------------------------------------------------------------------

def materials() -> None:
    MATS.clear()
    MATS.update(cliff=rock("cliff", "cliff.webp", 0.13, (2.1, 2.05, 2.0)), ground=rock("ground", "ground.webp", 0.08, (1.5, 1.45, 1.4)), rim=rock("rim", "ground.webp", 0.13, (2.5, 2.45, 2.4)),
                steel=plate("steel", (0.218, 0.237, 0.257)), pale=plate("pale", (0.36, 0.37, 0.38), 0.26), trim=plate("trim", (0.099, 0.110, 0.125), 0.15), deck=plate("deck", (0.118, 0.122, 0.133), 0.3),
                rust=plate("rust", (0.257, 0.148, 0.095), 0.17, (0.03, 0.022, 0.018)), iron=plate("iron", (0.114, 0.091, 0.080), 0.13), olive=plate("olive", (0.167, 0.205, 0.167)),
                drab=plate("drab", (0.190, 0.162, 0.104), 0.12), canvas=plate("canvas", (0.228, 0.199, 0.133), 0.4), yellow=plate("yellow", (0.26, 0.16, 0.045), 0.12), dark=plate("dark", (0.022, 0.022, 0.024), 0.1),
                gold=plate("gold", (0.42, 0.26, 0.09), 0.3), ore=plate("ore", (0.55, 0.62, 0.72), 0.2, (0.2, 0.2, 0.25)),
                warm=lamp("warm", (1.0, 0.50, 0.16), 26.0), cold=lamp("cold", (0.12, 0.66, 1.0), 16.0), core=lamp("core", (0.16, 0.74, 1.0), 13.0), fire=lamp("fire", (1.0, 0.30, 0.05), 18.0),
                leaf=lamp("leaf", (0.14, 1.0, 0.34), 14.0), heart=lamp("heart", (1.0, 0.36, 0.14), 12.0), sunlight=lamp("sunlight", (1.0, 0.62, 0.18), 13.0), blue=lamp("blue", (0.05, 0.50, 0.72), 5.0), fire_deep=lamp("fire_deep", (0.9, 0.22, 0.04), 5.0), leaf_deep=lamp("leaf_deep", (0.04, 0.55, 0.18), 4.0), void=lamp("void", (0.36, 0.06, 0.85), 1.3))
    # Alien glass: violet, brighter toward its tips, and lit from within
    mat = bpy.data.materials.new("glass")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    where = node(tree, "ShaderNodeNewGeometry")
    apart = node(tree, "ShaderNodeSeparateXYZ")
    high = node(tree, "ShaderNodeMapRange")
    for k, v in ((1, 0.0), (2, 1.1), (3, 0.05), (4, 0.62)):
        high.inputs[k].default_value = v
    surface = node(tree, "ShaderNodeBsdfPrincipled", Roughness=0.35)
    surface.inputs["Base Color"].default_value = (0.13, 0.05, 0.27, 1)
    surface.inputs["Emission Color"].default_value = (0.40, 0.10, 0.95, 1)
    tree.links.new(where.outputs["Position"], apart.inputs[0])
    tree.links.new(apart.outputs[2], high.inputs[0])
    tree.links.new(high.outputs[0], surface.inputs["Emission Strength"])
    tree.links.new(surface.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    MATS["glass"] = mat


def target(size: int, name: str):
    image = bpy.data.images.new(name, size, size, alpha=False, float_buffer=True)
    return image


def bake(obj, image, kind: str, samples: int, margin: int) -> np.ndarray:
    for slot in obj.material_slots:
        tree = slot.material.node_tree
        spot = tree.nodes.get("bake") or tree.nodes.new("ShaderNodeTexImage")
        spot.name, spot.image = "bake", image
        tree.nodes.active = spot
    scene = bpy.context.scene
    scene.cycles.samples = samples
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type=kind, margin=margin)
    size = image.size[0]
    out = np.empty(size * size * 4, np.float32)
    image.pixels.foreach_get(out)
    return out.reshape(size, size, 4)[::-1, :, :3].copy()


def build(kind: str, sheet: Image.Image, ground: Image.Image, lit: bool) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    luck.seed(kind)
    scene = bpy.context.scene
    materials()
    globals()[kind]()
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = scene.collection.objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    x, y, size, _span = SPOTS[kind]
    # What the eye never sees: it always looks from the south, from above
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.object.mode_set(mode="OBJECT")
    skin = bmesh.new()
    skin.from_mesh(obj.data)
    gone = [f for f in skin.faces if f.normal.z * 0.5 - f.normal.y * 0.866 < -0.55 or f.normal.z < -0.75 or f.calc_area() < 1e-7]
    bmesh.ops.delete(skin, geom=gone, context="FACES")
    skin.to_mesh(obj.data)
    skin.free()
    obj.data.uv_layers.new(name="sheet")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.0015 if size > 600 else 0.003)
    bpy.ops.object.mode_set(mode="OBJECT")

    if lit:
        shine_on(kind, obj, sheet, ground)
    for name, share in (("", 1.0), ("_far", 0.3), ("_tiny", 0.07)):  # for places that look big, small and tiny
        if share < 1.0:
            small = obj.modifiers.get("small") or obj.modifiers.new("small", "DECIMATE")
            small.ratio = share
        write(obj, kind, name, (x, y, size))


def shine_on(kind: str, obj, sheet: Image.Image, ground: Image.Image) -> None:
    """Bakes the light on a model and on the land around it."""
    scene = bpy.context.scene
    x, y, size, span = SPOTS[kind]
    scene.render.engine = "CYCLES"
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    light(scene)
    bpy.ops.mesh.primitive_plane_add(size=span)
    plane = bpy.context.object
    white = bpy.data.materials.new("white")
    white.use_nodes = True
    tree = white.node_tree
    tree.nodes.clear()
    tree.links.new(node(tree, "ShaderNodeBsdfDiffuse", Color=(0.5, 0.5, 0.5, 1)).outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    plane.data.materials.append(white)
    if kind in SUNK:
        plane.hide_render = True
    look = bake(obj, target(size, "look"), "COMBINED", 28, 4)
    plane.hide_render = False
    glow = bake(obj, target(size, "glow"), "EMIT", 4, 4)
    floor = bake(plane, target(CELL, "floor"), "COMBINED", 64, 0)

    # Open ground in the sun is 1, as on the land
    open_light = np.median(np.concatenate([floor[:4].reshape(-1, 3), floor[-4:].reshape(-1, 3), floor[:, :4].reshape(-1, 3)]), axis=0)
    color = np.clip(look / (open_light / 0.5) * 1.35, 0, 1) ** (1 / 2.2)
    most = glow.max(axis=2, keepdims=True)
    shine = np.clip(most[..., 0] / 5.0, 0, 1)
    pure = (glow / np.maximum(most, 1e-4)) ** (1 / 2.2) * (0.62 + 0.38 * np.clip(most / 16.0, 0, 1))
    color = np.where(most > 1.5, np.clip(pure + 0.10 * np.clip(most / 13.0, 0, 1), 0, 1), color)
    alpha = np.where(shine > 0.02, 0.55 + 0.45 * shine, 0.5)
    sheet.paste(Image.fromarray((np.dstack([color, alpha]) * 255).astype(np.uint8), "RGBA"), (x, y))
    share = floor / open_light
    dark = np.clip(1.0 - share.min(axis=2), 0, 1)
    spill = np.clip((share - share.min(axis=2, keepdims=True)) * 0.6, 0, 1)
    away = np.hypot(*np.meshgrid(np.linspace(-1, 1, CELL), np.linspace(-1, 1, CELL)))
    fade = np.clip((1.0 - away) / 0.25, 0, 1)
    slot = list(SPOTS).index(kind)
    ground.paste(Image.fromarray((np.dstack([spill * fade[..., None], dark * fade]) * 255).astype(np.uint8), "RGBA"), (slot % 4 * CELL, slot // 4 * CELL))


def write(obj, kind: str, name: str, place: tuple) -> None:
    """A plain .obj in land units: x right, y up, z toward the player. Its UVs are on the shared sheet."""
    mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    mesh.calc_loop_triangles()
    uvs = mesh.uv_layers.active.data
    x, y, size = place
    known: dict = {}
    lines, looks, faces = [], [], []
    for tri in mesh.loop_triangles:
        face = []
        for loop, vertex in zip(tri.loops, tri.vertices):
            p = mesh.vertices[vertex].co
            u, v = uvs[loop].uv
            key = (round(p.x * 100, 1), round(p.z * 100, 1), round(-p.y * 100, 1), round((x + u * size) / SHEET, 5), round(1 - (y + (1 - v) * size) / SHEET, 5))
            if key not in known:
                known[key] = len(known) + 1
                lines.append("v %g %g %g" % key[:3])
                looks.append("vt %g %g" % key[3:])
            face.append("%d/%d" % (known[key], known[key]))
        faces.append("f " + " ".join(face))
    (OUT / "forts").mkdir(exist_ok=True)
    (OUT / "forts" / f"{kind}{name}.obj").write_text("\n".join(lines + looks + faces) + "\n")
    print("MADE", kind + name, len(faces), "triangles", len(lines), "points", flush=True)


def main(kinds: list) -> None:
    def old(name: str, wide: int, tall: int) -> Image.Image:
        file = OUT / name
        return Image.open(file).convert("RGBA") if file.exists() else Image.new("RGBA", (wide, tall))

    sheet, ground = old("forts.webp", SHEET, SHEET), old("forts_ground.webp", CELL * 4, CELL * 3)
    lit = "--shapes" not in kinds
    for kind in [k for k in kinds if k in SPOTS] or list(SPOTS):
        build(kind, sheet, ground, lit)
        if not lit:
            continue
        sheet.save(OUT / "forts.webp", quality=92, method=6, exact=True)
        ground.save(OUT / "forts_ground.webp", quality=90, method=6, exact=True)


if __name__ == "__main__":
    main(sys.argv[1:])
