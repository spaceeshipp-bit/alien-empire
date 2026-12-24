"""Renders the armies' vehicles from 16 sides: python tools/art/region/vehicles.py <out.png>

One sheet: a row for each kind, a column for each direction (east first, then clockwise as seen on
the map), and a last row with a soft puff for dust (finish.py puts the Chorus beast beside it). Same eye
and sun as the land. Each unit has the shape of its portrait. Their lamps are pure cyan: the game turns
that into the color of whoever they belong to (columns.gd).
"""

import math
import sys
from pathlib import Path

import bpy
from studio import eye, light, node, picture

CELL, TURNS = 96, 16
DUST = (0.17, 0.12, 0.082)  # the ground's own
SPAN = 1.18  # Blender units a cell shows


def paint(name: str, color: tuple, rough: float = 0.7, metal: float = 0.2, glow: float = 0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    if glow:
        surface = node(tree, "ShaderNodeEmission", Color=(*color, 1), Strength=glow)
    else:
        surface = node(tree, "ShaderNodeBsdfPrincipled", Roughness=rough, Metallic=metal)
        # Worn in patches, and dusty: most near the ground and on what faces up, as everything on this land is
        place, normal = node(tree, "ShaderNodeNewGeometry"), node(tree, "ShaderNodeSeparateXYZ")
        high = node(tree, "ShaderNodeSeparateXYZ")
        tree.links.new(place.outputs["Position"], high.inputs[0])
        tree.links.new(place.outputs["Normal"], normal.inputs[0])
        patches = node(tree, "ShaderNodeTexNoise", Scale=9.0, Detail=6.0, Roughness=0.7)
        spot = node(tree, "ShaderNodeTexCoord")
        tree.links.new(spot.outputs["Object"], patches.inputs["Vector"])
        low = node(tree, "ShaderNodeMapRange")
        for key, value in (("From Min", 0.0), ("From Max", 0.24), ("To Min", 0.75), ("To Max", 0.0)):
            low.inputs[key].default_value = value
        tree.links.new(high.outputs["Z"], low.inputs["Value"])
        up = node(tree, "ShaderNodeMath", operation="MULTIPLY")
        up.inputs[1].default_value = 0.42
        tree.links.new(normal.outputs["Z"], up.inputs[0])
        most = node(tree, "ShaderNodeMath", operation="MAXIMUM")
        tree.links.new(low.outputs[0], most.inputs[0])
        tree.links.new(up.outputs[0], most.inputs[1])
        share = node(tree, "ShaderNodeMath", operation="MULTIPLY", use_clamp=True)
        wear = node(tree, "ShaderNodeMapRange")
        for key, value in (("From Min", 0.35), ("From Max", 0.65), ("To Min", 0.35), ("To Max", 1.35)):
            wear.inputs[key].default_value = value
        tree.links.new(patches.outputs[0], wear.inputs["Value"])
        tree.links.new(most.outputs[0], share.inputs[0])
        tree.links.new(wear.outputs[0], share.inputs[1])
        mixed = node(tree, "ShaderNodeMix", data_type="RGBA")
        mixed.inputs[6].default_value = (*color, 1)
        mixed.inputs[7].default_value = (*DUST, 1)
        tree.links.new(share.outputs[0], mixed.inputs[0])
        tree.links.new(mixed.outputs[2], surface.inputs["Base Color"])
    tree.links.new(surface.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    return mat


def box(parent, mat, at: tuple, size: tuple, turn: tuple = (0, 0, 0), taper: float = 1.0):
    """A bevelled block. taper narrows its top."""
    x, y, z = (s / 2 for s in size)
    corners = [(sx * x * t, sy * y * t, sz * z) for sz, t in ((-1, 1.0), (1, taper)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    mesh = bpy.data.meshes.new("box")
    mesh.from_pydata(corners, [], [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
    obj = bpy.data.objects.new("box", mesh)
    obj.location, obj.rotation_euler, obj.parent = at, turn, parent
    bevel = obj.modifiers.new("bevel", "BEVEL")
    bevel.width, bevel.segments = min(size) * 0.12, 2
    mesh.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def wheels(parent, mat, xs: list, y: float, r: float, wide: float) -> None:
    for x in xs:
        for side in (-1, 1):
            bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=wide, location=(x, side * y, r), rotation=(math.pi / 2, 0, 0), vertices=14)
            wheel = bpy.context.object
            wheel.parent = parent
            wheel.data.materials.append(mat)


def drum(parent, mat, at: tuple, r: float, deep: float, turn: tuple = (0, 0, 0), top: float | None = None):
    """A round one, along z before it's turned. top: how wide its far end is."""
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r if top is None else top, depth=deep, location=at, rotation=turn, vertices=24)
    obj = bpy.context.object
    obj.parent = parent
    obj.data.materials.append(mat)
    return obj


def ring(parent, mat, at: tuple, r: float, thick: float, turn: tuple = (0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, location=at, rotation=turn, major_segments=28, minor_segments=8)
    obj = bpy.context.object
    obj.parent = parent
    obj.data.materials.append(mat)
    return obj


AHEAD = (0, math.pi / 2, 0)  # turns a round part's axis from up to forward


def build(kind: str):
    body = bpy.data.objects.new(kind, None)
    bpy.context.scene.collection.objects.link(body)
    steel, pale, dark = paint("steel", (0.075, 0.077, 0.083), 0.62, 0.45), paint("pale", (0.15, 0.15, 0.155), 0.55, 0.5), paint("dark", (0.018, 0.018, 0.02), 0.85, 0.1)
    lamp = paint("lamp", (0.0, 0.85, 1.0), glow=1.3)
    if kind == "carrier":  # the troopers' and the infiltrators'
        wheels(body, dark, [-0.24, -0.04, 0.20], 0.155, 0.075, 0.07)
        box(body, steel, (-0.02, 0, 0.17), (0.66, 0.31, 0.15), taper=0.84)
        box(body, pale, (0.17, 0, 0.255), (0.20, 0.22, 0.06), taper=0.7)
        box(body, lamp, (0.298, 0, 0.20), (0.03, 0.20, 0.024))  # one band across the brow, as on their helmets
        for side in (-1, 1):
            box(body, lamp, (-0.12, side * 0.085, 0.25), (0.20, 0.016, 0.02))
            drum(body, dark, (-0.29, side * 0.10, 0.34), 0.008, 0.22)
            box(body, pale, (0.02, side * 0.155, 0.17), (0.46, 0.02, 0.06))
        box(body, dark, (-0.12, 0, 0.25), (0.20, 0.09, 0.03))
        box(body, dark, (0.02, 0, 0.27), (0.07, 0.07, 0.05))
    elif kind == "mech":
        for x in (-0.17, 0.12):
            for side in (-1, 1):
                box(body, dark, (x, side * 0.17, 0.07), (0.14, 0.12, 0.15), taper=0.7)
        box(body, steel, (-0.03, 0, 0.22), (0.42, 0.30, 0.18), taper=0.8)
        for side in (-1, 1):
            box(body, pale, (0.25, side * 0.135, 0.17), (0.07, 0.24, 0.30), (0, -0.16, side * -0.12))
            box(body, lamp, (0.295, side * 0.135, 0.18), (0.02, 0.028, 0.17), (0, -0.16, side * -0.12))
            drum(body, dark, (0.08, side * 0.10, 0.36), 0.045, 0.42, AHEAD)
            box(body, pale, (-0.08, side * 0.10, 0.36), (0.18, 0.12, 0.11))
        box(body, lamp, (-0.14, 0, 0.32), (0.14, 0.022, 0.02))
    elif kind == "titan":
        for side in (-1, 1):
            box(body, dark, (-0.04, side * 0.25, 0.11), (0.78, 0.16, 0.22), taper=0.86)
            box(body, lamp, (-0.12, side * 0.15, 0.385), (0.24, 0.014, 0.02))
            box(body, pale, (0.02, side * 0.19, 0.42), (0.10, 0.05, 0.16), taper=0.3)
        box(body, steel, (-0.08, 0, 0.25), (0.62, 0.40, 0.26), taper=0.78)
        box(body, pale, (-0.20, 0, 0.42), (0.24, 0.18, 0.08), taper=0.7)
        for k in range(5):
            for side in (-1, 1):
                box(body, steel, (-0.32 + k * 0.14, side * 0.25, 0.225), (0.10, 0.17, 0.025))
        for k in range(3):
            box(body, dark, (-0.36 + k * 0.05, 0, 0.385), (0.025, 0.22, 0.03))
        ring(body, lamp, (0.27, 0, 0.22), 0.155, 0.013, AHEAD)
        for k in range(4):
            drum(body, dark if k % 2 else pale, (0.29 + k * 0.05, 0, 0.22), 0.15 - k * 0.036, 0.06, AHEAD, 0.12 - k * 0.036)
    elif kind == "aegis":
        for side in (-1, 1):
            box(body, dark, (0.02, side * 0.10, 0.06), (0.20, 0.09, 0.12), taper=0.7)
            box(body, pale, (-0.02, side * 0.22, 0.34), (0.15, 0.11, 0.34), taper=0.85)
            drum(body, dark, (-0.02, side * 0.22, 0.54), 0.03, 0.12)
        box(body, steel, (0, 0, 0.24), (0.26, 0.32, 0.26), taper=0.9)
        ring(body, pale, (0.13, 0, 0.27), 0.125, 0.025, AHEAD)
        drum(body, lamp, (0.14, 0, 0.27), 0.06, 0.04, AHEAD)
        ring(body, lamp, (-0.02, 0, 0.385), 0.075, 0.011)  # seen from behind, too
    elif kind == "hornet":  # it flies: its shadow falls beside it
        high = 0.2
        box(body, steel, (0.02, 0, high), (0.56, 0.12, 0.11), taper=0.7)
        box(body, pale, (0.20, 0, high + 0.05), (0.18, 0.08, 0.05), taper=0.6)
        box(body, dark, (0.33, 0, high - 0.06), (0.16, 0.05, 0.03))
        for side in (-1, 1):
            box(body, pale, (-0.28, side * 0.06, high + 0.07), (0.10, 0.02, 0.14), (side * -0.4, 0, 0))
            box(body, steel, (0.03, side * 0.13, high), (0.10, 0.16, 0.04))
            ring(body, pale, (0.03, side * 0.28, high), 0.155, 0.028)
            ring(body, lamp, (0.03, side * 0.28, high + 0.012), 0.118, 0.011)
            box(body, dark, (0.03, side * 0.28, high), (0.22, 0.03, 0.012), (0, 0, 0.6))
    elif kind == "turret":  # any gun that defends a base
        drum(body, dark, (0, 0, 0.05), 0.24, 0.10, top=0.20)
        ring(body, lamp, (0, 0, 0.11), 0.185, 0.012)
        box(body, steel, (-0.02, 0, 0.22), (0.28, 0.24, 0.18), taper=0.75)
        for side in (-1, 1):
            drum(body, pale, (0.24, side * 0.06, 0.24), 0.026, 0.34, AHEAD)
        box(body, lamp, (-0.04, 0, 0.32), (0.10, 0.02, 0.02))
    else:  # a hauler
        wheels(body, dark, [-0.26, -0.10, 0.22], 0.145, 0.07, 0.065)
        box(body, steel, (0.24, 0, 0.19), (0.18, 0.27, 0.20), taper=0.84)
        box(body, lamp, (0.33, 0, 0.21), (0.02, 0.18, 0.022))
        for x in (-0.24, -0.03):
            box(body, pale, (x, 0, 0.23), (0.19, 0.28, 0.20), taper=0.92)
            box(body, lamp, (x, 0, 0.335), (0.014, 0.16, 0.02))
    return body


def main(out: Path) -> None:
    from PIL import Image, ImageFilter

    kinds = ["carrier", "mech", "titan", "aegis", "hornet", "turret", "hauler"]
    sheet = Image.new("RGBA", (CELL * TURNS, CELL * (len(kinds) + 1)))
    for row, kind in enumerate(kinds):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        body = build(kind)
        bpy.ops.mesh.primitive_plane_add(size=6)
        bpy.context.object.is_shadow_catcher = True
        if kind == "titan":
            body.scale = (1.12, 1.12, 1.12)
        light(scene)
        eye(scene, 4, 2, SPAN * 100)  # a little room for the shadow
        picture(scene, CELL * 2, CELL * 2, 24, True)
        scene.view_settings.view_transform = "Standard"  # the lamps' cyan stays pure
        for turn in range(TURNS):
            body.rotation_euler = (0, 0, -turn * math.tau / TURNS)
            scene.render.filepath = str(out.with_suffix(".cell.png").resolve())
            bpy.ops.render.render(write_still=True)
            cell = Image.open(scene.render.filepath).convert("RGBA").resize((CELL, CELL), Image.LANCZOS)
            sheet.paste(cell, (turn * CELL, row * CELL))
    puff = Image.new("L", (CELL, CELL))
    puff.paste(255, (CELL // 3, CELL // 3, CELL * 2 // 3, CELL * 2 // 3))
    puff = puff.filter(ImageFilter.GaussianBlur(CELL * 0.13))
    puff = puff.point([min(255, v * 2) for v in range(256)])
    sheet.paste(Image.merge("RGBA", [Image.new("L", puff.size, 255)] * 3 + [puff]), (0, CELL * len(kinds)))
    sheet.save(out)
    out.with_suffix(".cell.png").unlink()


if __name__ == "__main__":
    main(Path(sys.argv[1]))
