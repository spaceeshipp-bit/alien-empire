"""Renders a walking unit from 16 sides: python tools/art/region/walker.py <unit.glb> <out.webp> [frame to start with] [its file in tools/art/hyper3d]

The model is one that Hyper3D made and rigid.py bound (tools/art/hyper3d): stiff metal, each point on one bone, front +Z
in the file. The steps are those of walk.gd beside this file, worked out from its joints. Same eye, sun, dust and size
as vehicles.py. The sheet has today's vehicles.webp on top, untouched, so all armies stay one draw, and under it a row
for each frame of a step, a column for each direction (east first, then clockwise as seen on the map).
"""

import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image

from finish import shine
from studio import eye, light, node, picture
from vehicles import CELL, DUST, SPAN, TURNS, paint, ring

OLD = Path(__file__).resolve().parents[3] / "client/art/region/vehicles.webp"
FRAMES = 32  # of a step: at the closest zoom a foot moves about a pixel from one to the next
SIZE = 0.33  # Blender units for one of the file's: the guns stay inside the cell from every side
FLOOR = -0.95  # where its feet are in the file
STRIDE = 0.23  # how far a foot is planted before and behind its hip
PLANTED = 0.6  # of a step
RING = ((0.0, 0.575, 0.07), 0.135, 0.028)  # in its neck, as today's walker has: from behind it shows whose it is
LEG = ("thigh_", "link_", "shin_", "foot_")
FILE = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # from the file's axes to Blender's


def smooth(a: float, b: float, x: float) -> float:
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def turn_x(a: float) -> Matrix:
    return Matrix.Rotation(a, 3, "X")


def euler(x: float, y: float, z: float) -> Matrix:
    return Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X") @ Matrix.Rotation(z, 3, "Z")


def phi(v: Vector) -> float:
    return math.atan2(v.z, v.y)


def about(turn: Matrix, joint: Vector, to: Vector) -> Matrix:
    """Turns around a joint, which moves to another place."""
    return Matrix.Translation(to) @ turn.to_4x4() @ Matrix.Translation(-joint)


def step(rest: dict, t: float) -> dict:
    """How each bone has moved from where it rests, t of the way through a step. In the file's axes. As pose() in walk.gd."""
    side, bob, tau = math.sin(math.tau * (t + 0.05)), 0.022 * math.cos(2 * math.tau * (t - 0.05)), math.tau
    move = Vector((0.05 * side, -0.055 + bob, 0.0))
    hip = rest["pelvis"]
    seat = euler(0.05, 0.10 * math.cos(tau * t), -0.05 * side)
    trunk = euler(0.07 + 0.03 * math.cos(2 * tau * (t - 0.12)), -0.05 * math.cos(tau * t), -0.035 * side)
    out = {"pelvis": about(seat, hip, hip + move), "body": about(trunk, hip, hip + move)}
    for s in "LR":
        gun = rest["gun_" + s]
        out["gun_" + s] = about(turn_x(0.045 * math.cos(2 * tau * (t - 0.2))) @ trunk, gun, hip + move + trunk @ (gun - hip))
        p = (t + (0.0 if s == "L" else 0.5)) % 1.0
        j = [rest[n + s] for n in LEG]
        h = move + hip + seat @ (j[0] - hip)
        a, pitch, fold = j[3].copy(), 0.0, 0.0
        if p < PLANTED:
            a.z += STRIDE - 2 * STRIDE * p / PLANTED
            pitch = 0.32 * smooth(0.48, 0.6, p)
            a.y += 0.05 * smooth(0.48, 0.6, p)
        else:
            q = (p - PLANTED) / (1 - PLANTED)
            a.z += -STRIDE + 2 * STRIDE * smooth(0, 1, q)
            a.y += 0.17 * math.sin(math.pi * q) + 0.05 * (1 - q)
            pitch = 0.32 * (1 - smooth(0, 0.45, q)) - 0.16 * math.sin(math.pi * min(max((q - 0.5) * 2, 0), 1))
            fold = 0.5 * math.sin(math.pi * q)
        fold -= 0.22 * (a.z - j[3].z) / STRIDE
        tv, lv, sv = j[1] - j[0], j[2] - j[1], j[3] - j[2]
        k2 = a - turn_x(fold) @ sv
        dy, dz = k2.y - h.y, k2.z - h.z
        la, lb = math.hypot(tv.y, tv.z), math.hypot(lv.y, lv.z)
        d = min(max(math.hypot(dy, dz), abs(la - lb) + 0.01), la + lb - 0.004)
        at, c = math.atan2(dz, dy), math.acos(min(max((la * la + d * d - lb * lb) / (2 * la * d), -1), 1))
        best = at - c if math.sin(at - c) > math.sin(at + c) else at + c  # the front knee points forward
        k = Vector((h.x + tv.x, h.y + math.cos(best) * la, h.z + math.sin(best) * la))
        e = k2 - k
        k2.x = k.x + lv.x
        a.x = k2.x + sv.x
        for name, angle, joint, to in (("thigh_", best - phi(tv), j[0], h), ("link_", phi(e) - phi(lv), j[1], k), ("shin_", phi(a - k2) - phi(sv), j[2], k2), ("foot_", pitch, j[3], a)):
            out[name + s] = about(turn_x(angle), joint, to)
    return out


def dress(mat) -> None:
    """The model's own paint, dusty near the ground and on what faces up, and its lamps lit in pure cyan."""
    tree = mat.node_tree
    skin = next(n for n in tree.nodes if n.type == "TEX_IMAGE").image
    tree.nodes.clear()
    look = node(tree, "ShaderNodeTexImage")
    if skin.size[0] > 1024:  # far finer than a cell shows
        skin.scale(1024, 1024)
    look.image = skin
    split = node(tree, "ShaderNodeSeparateColor")
    tree.links.new(look.outputs[0], split.inputs[0])

    def sums(kind: str, a, b, clamp: bool = False):
        one = node(tree, "ShaderNodeMath", operation=kind, use_clamp=clamp)
        for slot, value in ((0, a), (1, b)):
            if isinstance(value, float):
                one.inputs[slot].default_value = value
            else:
                tree.links.new(value, one.inputs[slot])
        return one.outputs[0]
    lamp = sums("MULTIPLY", sums("SUBTRACT", sums("SUBTRACT", sums("MINIMUM", split.outputs[1], split.outputs[2]), split.outputs[0]), 0.10), 6.0, True)
    place, normal, high = node(tree, "ShaderNodeNewGeometry"), node(tree, "ShaderNodeSeparateXYZ"), node(tree, "ShaderNodeSeparateXYZ")
    tree.links.new(place.outputs["Position"], high.inputs[0])
    tree.links.new(place.outputs["Normal"], normal.inputs[0])
    low = node(tree, "ShaderNodeMapRange")
    for key, value in (("From Min", 0.0), ("From Max", 0.24), ("To Min", 0.60), ("To Max", 0.0)):
        low.inputs[key].default_value = value
    tree.links.new(high.outputs["Z"], low.inputs["Value"])
    dusty = sums("MAXIMUM", low.outputs[0], sums("MULTIPLY", normal.outputs["Z"], 0.25), True)
    mixed = node(tree, "ShaderNodeMix", data_type="RGBA")
    mixed.inputs[7].default_value = (*DUST, 1)
    tree.links.new(dusty, mixed.inputs[0])
    tree.links.new(look.outputs[0], mixed.inputs[6])
    steel = node(tree, "ShaderNodeBsdfPrincipled", Roughness=0.6, Metallic=0.3)
    tree.links.new(mixed.outputs[2], steel.inputs["Base Color"])
    lit = node(tree, "ShaderNodeEmission", Color=(0.0, 0.85, 1.0, 1), Strength=1.3)
    both = node(tree, "ShaderNodeMixShader")
    tree.links.new(lamp, both.inputs[0])
    tree.links.new(steel.outputs[0], both.inputs[1])
    tree.links.new(lit.outputs[0], both.inputs[2])
    tree.links.new(both.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])


def main(model: Path, out: Path, first: int = 0) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=str(model.resolve()))
    bones = next(o for o in scene.objects if o.type == "ARMATURE")
    body = max((o for o in scene.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    back = FILE.inverted()
    rest = {b.name: back @ (bones.matrix_world @ b.head_local) for b in bones.data.bones}
    points = np.array([back @ (body.matrix_world @ v.co) for v in body.data.vertices])
    names = {g.index: g.name for g in body.vertex_groups}
    of = np.array([names[max(v.groups, key=lambda g: g.weight).group] for v in body.data.vertices])
    print("BONES", {n: tuple(round(x, 2) for x in p) for n, p in rest.items()}, "POINTS", points.min(axis=0), points.max(axis=0), flush=True)
    body.modifiers.clear()
    body.parent = None
    body.matrix_world = Matrix()
    body.rotation_mode = "XYZ"
    for other in list(scene.objects):
        if other != body:
            bpy.data.objects.remove(other)
    dress(body.data.materials[0])
    neck = ring(None, paint("lamp", (0.0, 0.85, 1.0), glow=1.3), (0, 0, 0), RING[1], RING[2])
    seat = Matrix.Translation(RING[0]) @ turn_x(math.pi / 2).to_4x4()
    bpy.ops.mesh.primitive_plane_add(size=6)
    bpy.context.object.is_shadow_catcher = True
    light(scene)
    eye(scene, 4, 2, SPAN * 100)
    picture(scene, CELL * 2, CELL * 2, 24, True)
    scene.view_settings.view_transform = "Standard"
    # Its front (+Z in the file) looks east, as every machine's does at turn 0
    stand = Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Scale(SIZE, 4) @ FILE @ Matrix.Translation((0, -FLOOR, 0))
    sheet = Image.new("RGBA", (CELL * TURNS, CELL * FRAMES))
    scene.render.use_persistent_data = True
    cells = out.with_suffix("").resolve()  # each cell is kept, so a stopped run goes on where it was
    cells.mkdir(parents=True, exist_ok=True)
    for frame in [(first + i) % FRAMES for i in range(FRAMES)]:
        moved = step(rest, frame / FRAMES)
        at = np.empty_like(points)
        for bone, move in moved.items():
            m = np.array(stand @ move)
            mine = of == bone
            at[mine] = points[mine] @ m[:3, :3].T + m[:3, 3]
        body.data.vertices.foreach_set("co", at.astype(np.float32).ravel())
        body.data.update()
        for turn in range(TURNS):
            body.rotation_euler = (0, 0, -turn * math.tau / TURNS)
            neck.matrix_world = Matrix.Rotation(-turn * math.tau / TURNS, 4, "Z") @ stand @ moved["body"] @ seat
            cell = cells / f"{frame}_{turn:02d}.png"
            if not cell.exists():
                scene.render.filepath = str(cell)
                bpy.ops.render.render(write_still=True)
            sheet.paste(Image.open(cell).convert("RGBA").resize((CELL, CELL), Image.LANCZOS), (turn * CELL, frame * CELL))
        print("FRAME", frame, flush=True)
    top = Image.open(OLD).convert("RGBA")
    both = Image.new("RGBA", (top.width, top.height + sheet.height))
    both.paste(top, (0, 0))
    both.paste(Image.fromarray(shine(np.asarray(sheet, float)).astype(np.uint8)), (0, top.height))
    both.save(out, quality=94, method=6)
    # One step covers this much land, in land units at size 1: columns.gd's STEP
    print("STEP", round(2 * STRIDE / PLANTED * SIZE / SPAN * 67.0, 2), flush=True)


if __name__ == "__main__":
    if sys.argv[4:]:  # another build: SIZE, FLOOR, STRIDE and RING from the "map" of its file in tools/art/hyper3d
        for name, value in json.loads(Path(sys.argv[4]).read_text())["map"].items():
            globals()[name.upper()] = value
    main(Path(sys.argv[1]), Path(sys.argv[2]), int((sys.argv[3:] or [0])[0]))
