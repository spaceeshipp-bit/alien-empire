"""What the map's models are built from: materials that take the land's own rock, and simple solids.
One unit is 100 land units; x is right, y is away from the player, z is up. Needs `pip install bpy`.
"""

import math
import random
from pathlib import Path

import bpy  # before bmesh, which it brings
import bmesh  # noqa: I001
from studio import node

OUT = Path(__file__).resolve().parents[3] / "client/art/region"
luck = random.Random(1)
MATS: dict = {}
STAGE = [0]  # which stage of growth what is built now belongs to: 0 is always there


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


def lit_rock(name: str, color: tuple, strength: float):
    """The rock of a shaft: light climbs it from below."""
    mat = rock("lit_" + name, "cliff.webp", 0.17, (2.2, 2.1, 2.1))
    tree = mat.node_tree
    apart = node(tree, "ShaderNodeSeparateXYZ")
    fade = node(tree, "ShaderNodeMapRange")
    for k, v in ((1, -0.38), (2, -1.5), (3, 0.0), (4, strength)):
        fade.inputs[k].default_value = v
    glow = node(tree, "ShaderNodeEmission", Color=(*color, 1))
    both = node(tree, "ShaderNodeAddShader")
    where = next(n for n in tree.nodes if n.type == "NEW_GEOMETRY")
    skin = next(n for n in tree.nodes if n.type == "BSDF_DIFFUSE")
    out = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
    for a, b in ((where.outputs["Position"], apart.inputs[0]), (apart.outputs[2], fade.inputs[0]), (fade.outputs[0], glow.inputs[1]), (skin.outputs[0], both.inputs[0]), (glow.outputs[0], both.inputs[1]), (both.outputs[0], out.inputs[0])):
        tree.links.new(a, b)
    return mat


def lamp(name: str, color: tuple, strength: float):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    surface = node(tree, "ShaderNodeEmission", Color=(*color, 1), Strength=strength)
    tree.links.new(surface.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    return mat


def materials() -> None:
    MATS.clear()
    MATS.update(cliff=rock("cliff", "cliff.webp", 0.13, (2.1, 2.05, 2.0)), ground=rock("ground", "ground.webp", 0.08, (1.5, 1.45, 1.4)), basalt=rock("basalt", "cliff.webp", 0.17, (2.3, 2.2, 2.15)), track=rock("track", "ground.webp", 0.05, (2.6, 2.1, 1.6)), worn=rock("worn", "cliff.webp", 0.3, (2.4, 2.2, 1.9)), rim=rock("rim", "ground.webp", 0.13, (2.5, 2.45, 2.4)),
                steel=plate("steel", (0.218, 0.237, 0.257)), pale=plate("pale", (0.36, 0.37, 0.38), 0.26), trim=plate("trim", (0.099, 0.110, 0.125), 0.15), deck=plate("deck", (0.118, 0.122, 0.133), 0.3),
                rust=plate("rust", (0.257, 0.148, 0.095), 0.17, (0.03, 0.022, 0.018)), iron=plate("iron", (0.114, 0.091, 0.080), 0.13), olive=plate("olive", (0.167, 0.205, 0.167)),
                drab=plate("drab", (0.190, 0.162, 0.104), 0.12), canvas=plate("canvas", (0.228, 0.199, 0.133), 0.4), yellow=plate("yellow", (0.26, 0.16, 0.045), 0.12), dark=plate("dark", (0.022, 0.022, 0.024), 0.1),
                gold=plate("gold", (0.42, 0.26, 0.09), 0.3), ore=plate("ore", (0.55, 0.62, 0.72), 0.2, (0.2, 0.2, 0.25)),
                warm=lamp("warm", (1.0, 0.50, 0.16), 26.0), cold=lamp("cold", (0.12, 0.66, 1.0), 16.0), core=lamp("core", (0.16, 0.74, 1.0), 13.0), fire=lamp("fire", (1.0, 0.30, 0.05), 18.0),
                leaf=lamp("leaf", (0.14, 1.0, 0.34), 14.0), heart=lamp("heart", (1.0, 0.36, 0.14), 12.0), sunlight=lamp("sunlight", (1.0, 0.62, 0.18), 13.0), blue=lamp("blue", (0.05, 0.50, 0.72), 5.0), fire_deep=lamp("fire_deep", (0.9, 0.22, 0.04), 5.0), leaf_deep=lamp("leaf_deep", (0.04, 0.55, 0.18), 4.0), void=lamp("void", (0.36, 0.06, 0.85), 1.3))
    for name, (color, strength) in {"blue": ((0.05, 0.50, 0.72), 3.0), "fire_deep": ((0.9, 0.22, 0.04), 3.0), "leaf_deep": ((0.04, 0.55, 0.18), 2.2), "void": ((0.36, 0.06, 0.85), 2.0)}.items():
        MATS["lit_" + name] = lit_rock(name, color, strength)
    # Alien glass: violet, brighter toward its tips, and lit from within
    mat = bpy.data.materials.new("glass")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    where = node(tree, "ShaderNodeNewGeometry")
    apart = node(tree, "ShaderNodeSeparateXYZ")
    high = node(tree, "ShaderNodeMapRange")
    for k, v in ((1, 0.0), (2, 1.1), (3, 0.0), (4, 0.42)):
        high.inputs[k].default_value = v
    surface = node(tree, "ShaderNodeBsdfPrincipled", Roughness=0.35)
    surface.inputs["Base Color"].default_value = (0.13, 0.05, 0.27, 1)
    surface.inputs["Emission Color"].default_value = (0.40, 0.10, 0.95, 1)
    tree.links.new(where.outputs["Position"], apart.inputs[0])
    tree.links.new(apart.outputs[2], high.inputs[0])
    tree.links.new(high.outputs[0], surface.inputs["Emission Strength"])
    tree.links.new(surface.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    MATS["glass"] = mat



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
    mesh.attributes.new("stage", "INT", "FACE").data.foreach_set("value", [STAGE[0]] * len(mesh.polygons))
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


def boulder(x: float, y: float, r: float, high: float, mat: str = "cliff") -> None:
    n = 7
    turn = luck.random() * 6
    wild = [luck.uniform(0.75, 1.25) for _ in range(n)]
    skin = []
    for level, k in ((-0.15, 1.1), (0.55, 0.92), (1.0, 0.5)):
        skin.append([(x + r * k * wild[i] * math.cos(turn + math.tau * i / n) * (1 if level < 1 else 0.9), y + r * k * wild[i] * math.sin(turn + math.tau * i / n),
                      level * high * (1 if level < 1 else luck.uniform(0.8, 1.15))) for i in range(n)])
    loft(skin, mat)


def prism(x: float, y: float, r: float, low: float, high: float, mat: str, n: int = 6, wild: float = 0.12, tilt: float = 0.035, top: float = 0.90) -> None:
    """A column of basalt: uneven sides and a broken, tilted top."""
    turn = luck.random() * 6
    far = [r * luck.uniform(1 - wild, 1 + wild) for _ in range(n)]
    lean = (luck.uniform(-tilt, tilt), luck.uniform(-tilt, tilt))
    at = [(math.cos(turn + math.tau * i / n) * far[i], math.sin(turn + math.tau * i / n) * far[i]) for i in range(n)]
    loft([[(x + a, y + b, low) for a, b in at], [(x + a * top, y + b * top, high + (a * lean[0] + b * lean[1]) / r) for a, b in at]], mat)


def shard(x: float, y: float, r: float, high: float, lean: tuple, mat: str, z: float = 0.0) -> None:
    """A crystal: straight uneven sides, and a point cut by facets of different heights."""
    n = luck.choice([5, 6, 6])
    turn = luck.random() * 6
    far = [r * luck.uniform(0.72, 1.2) for _ in range(n)]
    foot, neck = [], []
    for i in range(n):
        a, b = math.cos(turn + math.tau * i / n) * far[i], math.sin(turn + math.tau * i / n) * far[i]
        up = luck.uniform(0.62, 0.86)
        foot.append((x + a * 0.8, y + b * 0.8, z - 0.1))
        neck.append((x + a + lean[0] * up, y + b + lean[1] * up, z + high * up))
    tip = (x + lean[0] + luck.uniform(-0.3, 0.3) * r, y + lean[1] + luck.uniform(-0.3, 0.3) * r, z + high)
    solid([*foot, *neck, tip], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [(n + i, n + (i + 1) % n, 2 * n) for i in range(n)], mat)


class Spot:
    """A place to build at: moves, turns and scales what is put there. Its front looks along -y."""

    def __init__(self, x: float, y: float, z: float, turn: float = 0.0, size: float = 1.0):
        self.x, self.y, self.z, self.turn, self.size = x, y, z, turn, size

    def at(self, x: float, y: float) -> tuple:
        c, s = math.cos(self.turn), math.sin(self.turn)
        return self.x + (x * c - y * s) * self.size, self.y + (x * s + y * c) * self.size

    def box(self, x, y, z, long, deep, high, mat, top=1.0, turn=0.0) -> None:
        k = self.size
        block(*self.at(x, y), self.z + z * k, long * k, deep * k, high * k, mat, self.turn + turn, top)

    def drum(self, x, y, z, r, high, mat, n=8, top=1.0) -> None:
        k = self.size
        drum(*self.at(x, y), r * k, self.z + z * k, high * k, mat, n, top, self.turn + math.pi / n)

    def hull(self, side: list, from_x: float, to_x: float, mat: str, across: bool = False) -> None:
        """A body with the same outline all along it: side is (y, z), from its front foot over the top to its back foot."""
        n = len(side)
        points = []
        for x in (from_x, to_x):
            for y, z in side:
                points.append((*(self.at(y, x) if across else self.at(x, y)), self.z + z * self.size))
        faces = [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)] + [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
        solid(points, faces, mat, True)
