"""Renders the armies' vehicles from 16 sides: python tools/art/region/vehicles.py <out.png>

One sheet: a row for each kind, a column for each direction (east first, then clockwise as seen on
the map), and a last row with a soft puff for dust. Same eye and sun as the land.
"""

import math
import sys
from pathlib import Path

import bpy
from studio import eye, light, node, picture

CELL, TURNS = 96, 16
SPAN = 1.0  # Blender units a cell shows


def paint(name: str, color: tuple, rough: float = 0.7, metal: float = 0.2, glow: float = 0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    if glow:
        surface = node(tree, "ShaderNodeEmission", Color=(*color, 1), Strength=glow)
    else:
        surface = node(tree, "ShaderNodeBsdfPrincipled", Roughness=rough, Metallic=metal)
        surface.inputs["Base Color"].default_value = (*color, 1)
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


def build(kind: str):
    body = bpy.data.objects.new(kind, None)
    bpy.context.scene.collection.objects.link(body)
    steel, dark, canvas = paint("steel", (0.23, 0.22, 0.19)), paint("dark", (0.035, 0.035, 0.038), 0.9), paint("canvas", (0.20, 0.19, 0.12), 0.95, 0)
    lamp = paint("lamp", (1.0, 0.82, 0.5), glow=9.0)
    if kind == "tank":
        for side in (-1, 1):
            box(body, dark, (0, side * 0.15, 0.065), (0.62, 0.10, 0.12), taper=0.9)
        box(body, steel, (0, 0, 0.13), (0.56, 0.26, 0.10), taper=0.86)
        box(body, steel, (-0.04, 0, 0.215), (0.27, 0.21, 0.09), taper=0.72)
        box(body, dark, (0.24, 0, 0.225), (0.36, 0.032, 0.032))
        box(body, dark, (-0.10, 0.04, 0.275), (0.07, 0.07, 0.03))
    elif kind == "carrier":
        wheels(body, dark, [-0.20, -0.02, 0.18], 0.145, 0.065, 0.06)
        box(body, steel, (-0.02, 0, 0.15), (0.58, 0.27, 0.13), taper=0.85)
        box(body, steel, (0.14, 0, 0.235), (0.17, 0.20, 0.06), taper=0.7)
        box(body, dark, (-0.12, 0, 0.24), (0.11, 0.11, 0.05))
        box(body, dark, (0.0, 0, 0.255), (0.20, 0.02, 0.02))
    else:
        wheels(body, dark, [-0.24, -0.10, 0.20], 0.135, 0.06, 0.055)
        box(body, steel, (0.22, 0, 0.17), (0.17, 0.25, 0.17), taper=0.86)
        box(body, dark, (0.29, 0, 0.21), (0.05, 0.20, 0.05))
        box(body, canvas, (-0.10, 0, 0.20), (0.42, 0.27, 0.21), taper=0.88)
    for side in (-1, 1):
        box(body, lamp, (0.31, side * 0.09, 0.12), (0.02, 0.035, 0.03))
    return body


def main(out: Path) -> None:
    from PIL import Image, ImageFilter

    kinds = ["tank", "carrier", "truck"]
    sheet = Image.new("RGBA", (CELL * TURNS, CELL * (len(kinds) + 1)))
    for row, kind in enumerate(kinds):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        body = build(kind)
        bpy.ops.mesh.primitive_plane_add(size=6)
        bpy.context.object.is_shadow_catcher = True
        light(scene)
        eye(scene, 0, 0, SPAN * 100)
        picture(scene, CELL * 2, CELL * 2, 48, True)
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
